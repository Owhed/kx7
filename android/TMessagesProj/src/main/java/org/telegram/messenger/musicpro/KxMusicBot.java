package org.telegram.messenger.musicpro;

import android.text.TextUtils;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.FileLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.messenger.WebFile;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tgnet.TLObject;
import org.telegram.tgnet.TLRPC;

import java.io.File;
import java.util.ArrayList;

/**
 * Music search through a Telegram bot (@owhedsavebot by default), the way Telegram's own music search works:
 * an inline query goes to the bot and the tracks it answers with are shown in kx7's list. Nothing is written
 * to any chat. The bot has to have inline mode switched on and answer with audio results.
 */
public final class KxMusicBot {

    private static final int SEARCH_TIMEOUT = 15_000;
    private static final int FILE_TIMEOUT = 120_000;

    private KxMusicBot() {
    }

    /** Calls back once on the UI thread: the bot's tracks, or null when the bot could not be asked. */
    public static void search(String query, Utilities.Callback<ArrayList<InternetMusic.Track>> onResult) {
        final int account = UserConfig.selectedAccount;
        final boolean[] answered = new boolean[1];
        final Utilities.Callback<ArrayList<InternetMusic.Track>> finish = result -> {
            if (!answered[0]) {
                answered[0] = true;
                onResult.run(result);
            }
        };
        AndroidUtilities.runOnUIThread(() -> finish.run(null), SEARCH_TIMEOUT);

        final MessagesController controller = MessagesController.getInstance(account);
        controller.getUserNameResolver().resolve(InternetMusic.musicBot(), botId -> AndroidUtilities.runOnUIThread(() -> {
            final TLRPC.User bot = botId == null || botId <= 0 ? null : controller.getUser(botId);
            if (bot == null) {
                finish.run(null);
                return;
            }
            final TLRPC.TL_messages_getInlineBotResults req = new TLRPC.TL_messages_getInlineBotResults();
            req.bot = controller.getInputUser(bot);
            req.peer = MessagesController.getInputPeer(UserConfig.getInstance(account).getCurrentUser());
            req.query = query;
            req.offset = "";
            ConnectionsManager.getInstance(account).sendRequestTyped(req, AndroidUtilities::runOnUIThread, (res, err) -> {
                if (res == null) {
                    FileLog.d("kx7 music bot: " + (err != null ? err.text : "no answer"));
                    finish.run(null);
                    return;
                }
                controller.putUsers(res.users, false);
                final ArrayList<InternetMusic.Track> tracks = new ArrayList<>();
                for (TLRPC.BotInlineResult r : res.results) {
                    final InternetMusic.Track track = toTrack(r, account);
                    if (track != null) {
                        tracks.add(track);
                    }
                }
                finish.run(tracks);
            });
        }));
    }

    private static InternetMusic.Track toTrack(TLRPC.BotInlineResult r, int account) {
        final ArrayList<TLRPC.DocumentAttribute> attributes;
        final InternetMusic.Track track = new InternetMusic.Track();
        track.source = InternetMusic.SOURCE_BOT;
        if (r.document != null) {
            track.document = r.document;
            track.account = account;
            track.id = String.valueOf(r.document.id);
            track.downloadable = true;
            attributes = r.document.attributes;
        } else if (r.content != null && r.content.url != null && r.content.url.startsWith("https://")
                && ("audio".equals(r.type) || r.content.mime_type != null && r.content.mime_type.startsWith("audio/"))) {
            track.id = r.content.url;
            track.account = account;
            // through Telegram's servers when they allow it: the link itself may not open from the user's network
            track.webFile = r.content instanceof TLRPC.TL_webDocument ? WebFile.createWithWebDocument(r.content) : null;
            if (track.webFile == null) {
                track.audioUrl = r.content.url;
            }
            track.previewOnly = isPreview(r.content.url);
            track.downloadable = !track.previewOnly;
            attributes = r.content.attributes;
        } else {
            return null;
        }
        boolean audio = r.document == null;
        for (TLRPC.DocumentAttribute a : attributes) {
            if (a instanceof TLRPC.TL_documentAttributeAudio) {
                if (a.voice) {
                    return null;
                }
                audio = true;
                track.title = a.title;
                track.artist = a.performer;
                track.durationSec = (int) a.duration;
            }
        }
        if (!audio) {
            return null;
        }
        if (TextUtils.isEmpty(track.title)) {
            track.title = !TextUtils.isEmpty(r.title) ? r.title
                    : r.document != null ? FileLoader.getDocumentFileName(r.document) : "";
        }
        if (TextUtils.isEmpty(track.title)) {
            track.title = MusicProText.t("Untitled", "Без названия");
        }
        if (TextUtils.isEmpty(track.artist)) {
            track.artist = r.description;
        }
        if (r.thumb != null) {
            track.artworkUrl = r.thumb.url;
        }
        return track;
    }

    /** Deezer's and Apple's catalogue links play 30 seconds only. */
    private static boolean isPreview(String url) {
        final String host = AndroidUtilities.getHostAuthority(url);
        return host != null && (host.endsWith("dzcdn.net") || host.endsWith("itunes.apple.com"));
    }

    /** Downloads the bot's file through Telegram and sets {@link InternetMusic.Track#audioUrl} to its path. UI thread. */
    static void loadFile(InternetMusic.Track track, Utilities.Callback<Boolean> onDone) {
        final FileLoader loader = FileLoader.getInstance(track.account);
        final TLObject attach = track.document != null ? track.document : track.webFile;
        File ready = loader.getPathToAttach(attach);
        if (ready == null || !ready.exists()) {
            ready = loader.getPathToAttach(attach, true);
        }
        if (ready != null && ready.exists()) {
            track.audioUrl = ready.getAbsolutePath();
            onDone.run(true);
            return;
        }
        final String name = FileLoader.getAttachFileName(attach);
        final NotificationCenter center = NotificationCenter.getInstance(track.account);
        final boolean[] finished = new boolean[1];
        final NotificationCenter.NotificationCenterDelegate[] observer = new NotificationCenter.NotificationCenterDelegate[1];
        final Utilities.Callback<File> finish = file -> {
            if (finished[0]) {
                return;
            }
            finished[0] = true;
            center.removeObserver(observer[0], NotificationCenter.fileLoaded);
            center.removeObserver(observer[0], NotificationCenter.fileLoadFailed);
            if (file != null && file.exists()) {
                track.audioUrl = file.getAbsolutePath();
                onDone.run(true);
            } else if (track.webFile != null) {
                track.audioUrl = track.webFile.url;
                onDone.run(true);
            } else {
                onDone.run(false);
            }
        };
        observer[0] = (id, account, args) -> {
            if (args.length == 0 || !name.equals(args[0])) {
                return;
            }
            // removing an observer while it is being notified is left to the next loop
            final File file = id == NotificationCenter.fileLoaded && args.length > 1 && args[1] instanceof File ? (File) args[1] : null;
            AndroidUtilities.runOnUIThread(() -> finish.run(file));
        };
        center.addObserver(observer[0], NotificationCenter.fileLoaded);
        center.addObserver(observer[0], NotificationCenter.fileLoadFailed);
        AndroidUtilities.runOnUIThread(() -> finish.run(null), FILE_TIMEOUT);
        if (track.document != null) {
            loader.loadFile(track.document, "kx7_music_bot", FileLoader.PRIORITY_HIGH, 0);
        } else {
            loader.loadFile(track.webFile, FileLoader.PRIORITY_HIGH, 0);
        }
    }
}
