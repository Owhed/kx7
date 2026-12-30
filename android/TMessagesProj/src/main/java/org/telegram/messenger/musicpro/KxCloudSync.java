package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;
import android.text.TextUtils;

import org.telegram.messenger.AccountInstance;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessageObject;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.SendMessagesHelper;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tgnet.TLRPC;
import org.telegram.tlgen.*;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;

/**
 * Keeps the account's statistics (music and time in the app) in the account itself: a JSON file in Saved Messages,
 * tagged {@link #TAG}. On a new phone or after a reinstall the newest copy is downloaded and merged in (each day keeps
 * the larger value, so nothing is counted twice); after that a fresh copy replaces the old one at most every 30
 * minutes when the app goes to the background. The iPhone build reads and writes the same file.
 */
public final class KxCloudSync {

    public static final String TAG = "#kx7sync";
    private static final String CAPTION = TAG + "\n" + "kx7: статистика музыки и времени в приложении. Не удаляйте — так она сохраняется в аккаунте и переносится на другие устройства.";
    private static final long UPLOAD_INTERVAL_MS = 30 * 60 * 1000L;
    private static final int DOWNLOAD_WAIT_SECONDS = 60;

    private static final String PREFS = "musicpro";
    private static final String KEY_ENABLED = "kx_sync_enabled";

    private static boolean busy;
    private static long uploadedStamp = -1;

    private KxCloudSync() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static boolean isEnabled() {
        return prefs().getBoolean(KEY_ENABLED, true);
    }

    public static void setEnabled(boolean enabled) {
        prefs().edit().putBoolean(KEY_ENABLED, enabled).apply();
        if (enabled) {
            syncNow(null);
        }
    }

    private static boolean isRestored(long owner) {
        return prefs().getBoolean("kx_sync_restored_" + owner, false);
    }

    /** Time of the last successful upload for the account, or 0. */
    public static long lastUpload(long owner) {
        return prefs().getLong("kx_sync_uploaded_" + owner, 0);
    }

    private static int account() {
        return UserConfig.selectedAccount;
    }

    private static long ownerIfReady(int account) {
        final UserConfig config = UserConfig.getInstance(account);
        return config.isClientActivated() ? config.getClientUserId() : 0;
    }

    static void onAppResumed() {
        if (!isEnabled()) {
            return;
        }
        final int account = account();
        final long owner = ownerIfReady(account);
        if (owner != 0 && !isRestored(owner)) {
            restore(account, owner, null);
        }
    }

    static void onAppPaused() {
        if (!isEnabled()) {
            return;
        }
        final int account = account();
        final long owner = ownerIfReady(account);
        if (owner == 0 || !isRestored(owner)) {
            return;
        }
        if (uploadedStamp == MusicStats.changeStamp) {
            return;
        }
        if (System.currentTimeMillis() - lastUpload(owner) < UPLOAD_INTERVAL_MS) {
            return;
        }
        upload(account, owner, null);
    }

    /** Merges the account's cloud copy and then uploads a fresh one. onDone gets a short result for the user. */
    public static void syncNow(Utilities.Callback<String> onDone) {
        final int account = account();
        final long owner = ownerIfReady(account);
        if (owner == 0) {
            done(onDone, MusicProText.t("Sign in first", "Сначала войдите в аккаунт"));
            return;
        }
        upload(account, owner, onDone);
    }

    private static void done(Utilities.Callback<String> onDone, String text) {
        if (onDone != null) {
            AndroidUtilities.runOnUIThread(() -> onDone.run(text));
        }
    }

    /** Finds the account's sync messages in Saved Messages, newest first. */
    private static void findSyncMessages(int account, long owner, Utilities.Callback<ArrayList<TLRPC.Message>> onFound) {
        final TLMethod_messages_search req = new TLMethod_messages_search();
        req.peer = MessagesController.getInstance(account).getInputPeer(owner);
        req.q = TAG;
        req.filter = new TLGen_MessagesFilter_inputMessagesFilterDocument();
        req.limit = 20;
        ConnectionsManager.getInstance(account).sendRequest(req, (response, error) -> AndroidUtilities.runOnUIThread(() -> {
            if (error != null || !(response instanceof TLGen_messages_Messages)) {
                onFound.run(null);
                return;
            }
            final ArrayList<TLRPC.Message> found = new ArrayList<>();
            for (TLRPC.Message m : ((TLGen_messages_Messages) response).messages) {
                if (m != null && m.message != null && m.message.startsWith(TAG)
                        && m.media != null && m.media.document != null) {
                    found.add(m);
                }
            }
            found.sort((a, b) -> Integer.compare(b.id, a.id));
            onFound.run(found);
        }));
    }

    private static void restore(int account, long owner, Utilities.Callback<Boolean> onDone) {
        if (busy) {
            if (onDone != null) {
                onDone.run(false);
            }
            return;
        }
        busy = true;
        mergeNewest(account, owner, found -> {
            busy = false;
            if (onDone != null) {
                onDone.run(found != null);
            }
        });
    }

    /**
     * Merges the newest cloud copy into local statistics unless this phone has already merged it. Gives the sync
     * messages found (newest first), or null when the account could not be reached or the copy not read.
     */
    private static void mergeNewest(int account, long owner, Utilities.Callback<ArrayList<TLRPC.Message>> onDone) {
        findSyncMessages(account, owner, found -> {
            if (found == null) {
                onDone.run(null);
                return;
            }
            if (found.isEmpty() || prefs().getInt("kx_sync_seen_" + owner, 0) == found.get(0).id) {
                markRestored(owner);
                onDone.run(found);
                return;
            }
            final TLRPC.Message newest = found.get(0);
            final TLRPC.Document document = newest.media.document;
            final FileLoader loader = FileLoader.getInstance(account);
            loader.loadFile(document, new MessageObject(account, newest, false, false), FileLoader.PRIORITY_HIGH, 1);
            waitForFile(loader, document, 0, file -> {
                final String json = file == null ? null : readFile(file);
                if (json == null) {
                    onDone.run(null);
                    return;
                }
                MusicStats.getInstance().importBackup(owner, json, count -> {
                    if (count < 0) {
                        onDone.run(null);
                        return;
                    }
                    prefs().edit().putInt("kx_sync_seen_" + owner, newest.id).apply();
                    markRestored(owner);
                    onDone.run(found);
                });
            });
        });
    }

    private static void markRestored(long owner) {
        prefs().edit().putBoolean("kx_sync_restored_" + owner, true).apply();
    }

    private static void waitForFile(FileLoader loader, TLRPC.Document document, int attempt, Utilities.Callback<File> onReady) {
        final File cached = loader.getPathToAttach(document, true);
        final File stored = loader.getPathToAttach(document, false);
        if (cached != null && cached.exists() && cached.length() > 0) {
            onReady.run(cached);
        } else if (stored != null && stored.exists() && stored.length() > 0) {
            onReady.run(stored);
        } else if (attempt >= DOWNLOAD_WAIT_SECONDS) {
            onReady.run(null);
        } else {
            AndroidUtilities.runOnUIThread(() -> waitForFile(loader, document, attempt + 1, onReady), 1000);
        }
    }

    private static String readFile(File file) {
        try (FileInputStream in = new FileInputStream(file)) {
            final byte[] data = new byte[(int) file.length()];
            int read = 0;
            while (read < data.length) {
                final int n = in.read(data, read, data.length - read);
                if (n < 0) {
                    break;
                }
                read += n;
            }
            return new String(data, 0, read, StandardCharsets.UTF_8);
        } catch (Exception e) {
            FileLog.e(e);
            return null;
        }
    }

    private static void upload(int account, long owner, Utilities.Callback<String> onDone) {
        if (busy) {
            done(onDone, MusicProText.t("Sync is already running", "Синхронизация уже идёт"));
            return;
        }
        busy = true;
        // merge what other devices saved first, so this upload never drops their data
        mergeNewest(account, owner, old -> {
            if (old == null) {
                busy = false;
                done(onDone, MusicProText.t("Could not reach the cloud copy, try later", "Не удалось получить копию из аккаунта, попробуйте позже"));
                return;
            }
            final long stamp = MusicStats.changeStamp;
            MusicStats.getInstance().export(owner, json -> {
                if (TextUtils.isEmpty(json)) {
                    busy = false;
                    done(onDone, MusicProText.t("Nothing to save", "Нечего сохранять"));
                    return;
                }
                final File dir = new File(ApplicationLoader.applicationContext.getCacheDir(), "kx7-sync");
                final File file = new File(dir, "kx7-stats.json");
                try {
                    dir.mkdirs();
                    try (FileOutputStream out = new FileOutputStream(file)) {
                        out.write(json.getBytes(StandardCharsets.UTF_8));
                    }
                } catch (Exception e) {
                    FileLog.e(e);
                    busy = false;
                    done(onDone, MusicProText.t("Could not write the file", "Не удалось записать файл"));
                    return;
                }
                SendMessagesHelper.prepareSendingDocument(AccountInstance.getInstance(account), file.getAbsolutePath(), file.getAbsolutePath(), null,
                        CAPTION, "application/json", owner, null, null, null, null, null, false, 0, null, null, false);
                uploadedStamp = stamp;
                prefs().edit().putLong("kx_sync_uploaded_" + owner, System.currentTimeMillis()).apply();
                if (!old.isEmpty()) {
                    final ArrayList<Integer> ids = new ArrayList<>();
                    for (TLRPC.Message m : old) {
                        ids.add(m.id);
                    }
                    // the new copy uploads first; the old ones go once it has had time to arrive
                    AndroidUtilities.runOnUIThread(() -> MessagesController.getInstance(account).deleteMessages(ids, null, null, owner, 0, true, 0), 30_000);
                }
                busy = false;
                done(onDone, MusicProText.t("Saved to your account", "Сохранено в аккаунте"));
            });
        });
    }
}
