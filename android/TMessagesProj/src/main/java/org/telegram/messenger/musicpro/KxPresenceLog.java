package org.telegram.messenger.musicpro;

import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.DialogObject;
import org.telegram.messenger.DispatchQueue;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.messenger.support.LongSparseIntArray;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tlgen.*;

import java.util.ArrayList;
import java.util.HashMap;

/**
 * When your chat partners were online and when they opened your chat and read your messages, kept on this phone.
 * Telegram tells the app when a person's status changes and when they read your messages; kx7 writes both down as they
 * come (the background connection keeps it receiving while the app is closed). Online times are only known for people
 * whose last seen you can see.
 */
public final class KxPresenceLog implements NotificationCenter.NotificationCenterDelegate {

    public static final int TYPE_ONLINE = 1;
    public static final int TYPE_READ = 2;
    private static final long KEEP_MS = 30L * 24 * 60 * 60 * 1000;

    public static final class Event {
        public int type;
        public long start;
        public long end;
    }

    private static final KxPresenceLog[] instances = new KxPresenceLog[UserConfig.MAX_ACCOUNT_COUNT];
    private static final DispatchQueue queue = new DispatchQueue("kx7PresenceLog");
    private static Helper helper;

    private final int account;
    /** user id -> since when we have seen them online (0: offline) */
    private final HashMap<Long, Long> onlineSince = new HashMap<>();

    /** A busy group reloads the chat list many times a second; the statuses are compared once for all of them. */
    private final KxThrottle statusCheck = new KxThrottle(this::checkStatuses, 1000);

    private KxPresenceLog(int account) {
        this.account = account;
    }

    /** Starts listening for every signed-in account. Call on the main thread; safe to call again. */
    public static void startAll() {
        for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
            if (instances[a] == null && UserConfig.getInstance(a).isClientActivated()) {
                instances[a] = new KxPresenceLog(a);
                NotificationCenter.getInstance(a).addObserver(instances[a], NotificationCenter.updateInterfaces);
                NotificationCenter.getInstance(a).addObserver(instances[a], NotificationCenter.messagesRead);
                NotificationCenter.getInstance(a).addObserver(instances[a], NotificationCenter.dialogsNeedReload);
            }
        }
        queue.postRunnable(() -> {
            try {
                db().delete("events", "start < ?", new String[]{String.valueOf(System.currentTimeMillis() - KEEP_MS)});
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    private long owner() {
        return UserConfig.getInstance(account).getClientUserId();
    }

    @Override
    public void didReceivedNotification(int id, int account, Object... args) {
        if (id == NotificationCenter.updateInterfaces) {
            final int mask = args.length > 0 && args[0] instanceof Integer ? (Integer) args[0] : 0;
            if ((mask & MessagesController.UPDATE_MASK_STATUS) != 0) {
                statusCheck.request();
            }
        } else if (id == NotificationCenter.dialogsNeedReload) {
            statusCheck.request();
        } else if (id == NotificationCenter.messagesRead) {
            if (args.length > 1 && args[1] instanceof LongSparseIntArray) {
                final LongSparseIntArray outbox = (LongSparseIntArray) args[1];
                final long now = System.currentTimeMillis();
                for (int i = 0; i < outbox.size(); i++) {
                    final long dialogId = outbox.keyAt(i);
                    if (DialogObject.isUserDialog(dialogId) && dialogId != owner()) {
                        write(dialogId, TYPE_READ, now, now);
                    }
                }
            }
        }
    }

    /** Compares the private chats' online statuses with the last look and writes down the changes. */
    private void checkStatuses() {
        final MessagesController controller = MessagesController.getInstance(account);
        final int serverNow = ConnectionsManager.getInstance(account).getCurrentTime();
        final long now = System.currentTimeMillis();
        final ArrayList<TLGen_Dialog> dialogs = controller.getDialogs(0);
        final int count = Math.min(dialogs.size(), 300);
        for (int i = 0; i < count; i++) {
            final TLGen_Dialog d = dialogs.get(i);
            if (!DialogObject.isUserDialog(d.id) || d.id == owner()) {
                continue;
            }
            final TLGen_User user = controller.getUser(d.id);
            if (user == null || user.bot || user.self) {
                continue;
            }
            final boolean online = user.status instanceof TLGen_UserStatus_userStatusOnline && user.status.expires > serverNow;
            final Long since = onlineSince.get(user.id);
            if (online && (since == null || since == 0)) {
                onlineSince.put(user.id, now);
            } else if (!online && since != null && since > 0) {
                onlineSince.put(user.id, 0L);
                long end = now;
                if (user.status instanceof TLGen_UserStatus_userStatusOffline && user.status.expires > 0) {
                    // for an offline status, expires is the time they were last online
                    end = Math.min(now, user.status.expires * 1000L);
                }
                write(user.id, TYPE_ONLINE, since, Math.max(since, end));
            } else if (since == null) {
                onlineSince.put(user.id, 0L);
            }
        }
    }

    private void write(long peer, int type, long start, long end) {
        final long owner = owner();
        queue.postRunnable(() -> {
            try {
                final SQLiteDatabase db = db();
                db.execSQL("INSERT INTO events(owner, peer, type, start, end) VALUES(?, ?, ?, ?, ?)", new Object[]{owner, peer, type, start, end});
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    /** The events for a chat partner, newest first; a session still going on comes first with end = 0. */
    public static void load(int account, long peer, Utilities.Callback<ArrayList<Event>> onLoaded) {
        final long owner = UserConfig.getInstance(account).getClientUserId();
        final KxPresenceLog log = instances[account];
        final Long since = log != null ? log.onlineSince.get(peer) : null;
        queue.postRunnable(() -> {
            final ArrayList<Event> result = new ArrayList<>();
            if (since != null && since > 0) {
                final Event current = new Event();
                current.type = TYPE_ONLINE;
                current.start = since;
                current.end = 0;
                result.add(current);
            }
            try (Cursor c = db().rawQuery("SELECT type, start, end FROM events WHERE owner = ? AND peer = ? ORDER BY start DESC LIMIT 500",
                    new String[]{String.valueOf(owner), String.valueOf(peer)})) {
                while (c.moveToNext()) {
                    final Event e = new Event();
                    e.type = c.getInt(0);
                    e.start = c.getLong(1);
                    e.end = c.getLong(2);
                    result.add(e);
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(() -> onLoaded.run(result));
        });
    }

    private static SQLiteDatabase db() {
        if (helper == null) {
            helper = new Helper(ApplicationLoader.applicationContext);
        }
        return helper.getWritableDatabase();
    }

    private static final class Helper extends SQLiteOpenHelper {
        Helper(Context context) {
            super(context, "kx7_presence.db", null, 1);
        }

        @Override
        public void onCreate(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE events(owner INTEGER NOT NULL, peer INTEGER NOT NULL, type INTEGER NOT NULL, start INTEGER NOT NULL, end INTEGER NOT NULL)");
            db.execSQL("CREATE INDEX events_peer ON events(owner, peer, start)");
        }

        @Override
        public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
        }
    }
}
