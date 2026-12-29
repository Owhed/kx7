package org.telegram.messenger.musicpro;

import android.net.Uri;
import android.text.TextUtils;

import org.json.JSONArray;
import org.json.JSONObject;
import org.telegram.messenger.AccountInstance;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.FileLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.SendMessagesHelper;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.tgnet.TLRPC;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Music search. The user's Telegram bot is asked first ({@link KxMusicBot}); when it has no answer, the open
 * internet is searched, from sources that allow it:
 *  - Audius (open music platform; any track can be streamed through its public API,
 *    and downloaded only when its artist allowed downloads);
 *  - Internet Archive (public-domain and Creative Commons recordings, free to download);
 *  - ccMixter (Creative Commons music, free to download);
 *  - Apple Music catalogue through the public iTunes Search API: 30-second previews only,
 *    with a link to the full track in Apple Music.
 * Sites that host music without the rights holders' permission are deliberately not used.
 */
public final class InternetMusic {

    public static final int SOURCE_AUDIUS = 1;
    public static final int SOURCE_ARCHIVE = 2;
    public static final int SOURCE_CCMIXTER = 3;
    public static final int SOURCE_ITUNES = 4;
    public static final int SOURCE_BOT = 5;

    private static final String APP_NAME = "kx7";
    private static final String AUDIUS_API = "https://api.audius.co/v1";

    public static final class Track {
        public int source;
        public String id;
        public String title;
        public String artist;
        public int durationSec;
        public String artworkUrl;
        public boolean downloadable;
        /** Known up front for Audius; resolved on first use for the Internet Archive. */
        public String audioUrl;
        public String license;
        /** True when only a short preview can be played (the full track lives in the service). */
        public boolean previewOnly;
        /** The track's page in its service, opened by the "open" button. */
        public String pageUrl;
        /** The bot's track: a file in Telegram, or a web link Telegram fetches for us; downloaded on first use. */
        public org.telegram.tgnet.TLRPC.Document document;
        public org.telegram.messenger.WebFile webFile;
        /** The account the bot's track was found with. */
        public int account;
        /** The bot can get the full version of this preview by this id ({@link KxMusicBot#loadFull}). */
        public String fullId;
        /** The bot had no full version when it was asked, so the 30-second preview plays. */
        public boolean playsPreview;
        /** Who waits for the full version right now; null when nobody asked for it. */
        ArrayList<Runnable> fullWaiters;

        public boolean isLoadingFull() {
            return fullWaiters != null;
        }

        /** Whether to call the track a preview: one that turns into the full track when played is not. */
        public boolean isShownAsPreview() {
            return previewOnly && (fullId == null || playsPreview);
        }

        public String statsKey() {
            if (!TextUtils.isEmpty(artist) && !TextUtils.isEmpty(title)) {
                return MusicStats.trackKey(artist, title);
            }
            return sourceKey(source) + ":" + id;
        }

        public String sourceName() {
            switch (source) {
                case SOURCE_AUDIUS: return "Audius";
                case SOURCE_CCMIXTER: return "ccMixter";
                case SOURCE_ITUNES: return "Apple Music";
                case SOURCE_BOT: return "@" + musicBot();
                default: return "Internet Archive";
            }
        }
    }

    private static String sourceKey(int source) {
        switch (source) {
            case SOURCE_AUDIUS: return "audius";
            case SOURCE_CCMIXTER: return "ccmixter";
            case SOURCE_ITUNES: return "itunes";
            case SOURCE_BOT: return "bot";
            default: return "archive";
        }
    }

    private static final ExecutorService executor = Executors.newFixedThreadPool(3);

    private InternetMusic() {
    }

    /** The Telegram bot that searches music: it gets an inline query and answers with tracks. */
    public static final String DEFAULT_MUSIC_BOT = "owhedsavebot";

    public static String musicBot() {
        try {
            final String bot = org.telegram.messenger.ApplicationLoader.applicationContext
                    .getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE)
                    .getString("kx_music_bot", DEFAULT_MUSIC_BOT);
            return TextUtils.isEmpty(bot) ? DEFAULT_MUSIC_BOT : bot.replace("@", "").trim();
        } catch (Throwable ignore) {
            return DEFAULT_MUSIC_BOT;
        }
    }

    private interface Searcher {
        ArrayList<Track> run(String query) throws Exception;
    }

    /** Asks the bot; the open sources are searched only when it found nothing or could not be asked. */
    public static void search(String query, Utilities.Callback<ArrayList<Track>> onResult) {
        KxMusicBot.search(query, tracks -> {
            if (tracks != null && !tracks.isEmpty()) {
                onResult.run(tracks);
            } else {
                searchOpenSources(query, onResult);
            }
        });
    }

    /**
     * Searches all open sources at once: full downloadable tracks first (Audius, ccMixter, Internet Archive),
     * then Apple Music previews. Calls back on the UI thread with null when no source answered.
     */
    private static void searchOpenSources(String query, Utilities.Callback<ArrayList<Track>> onResult) {
        new Thread(() -> {
            final Searcher[] searchers = {
                    InternetMusic::searchAudius,
                    InternetMusic::searchCcMixter,
                    InternetMusic::searchArchive,
                    InternetMusic::searchItunes,
            };
            @SuppressWarnings("unchecked")
            final ArrayList<Track>[] parts = new ArrayList[searchers.length];
            final Thread[] threads = new Thread[searchers.length];
            for (int i = 0; i < searchers.length; i++) {
                final int k = i;
                threads[i] = new Thread(() -> {
                    try {
                        parts[k] = searchers[k].run(query);
                    } catch (Exception e) {
                        FileLog.e(e);
                    }
                });
                threads[i].start();
            }
            final ArrayList<Track> result = new ArrayList<>();
            boolean anyOk = false;
            for (int i = 0; i < searchers.length; i++) {
                try {
                    threads[i].join(30000);
                } catch (InterruptedException ignore) {
                }
                if (parts[i] != null) {
                    anyOk = true;
                    result.addAll(parts[i]);
                }
            }
            final ArrayList<Track> finalResult = anyOk ? result : null;
            AndroidUtilities.runOnUIThread(() -> onResult.run(finalResult));
        }, "kx7-music-search").start();
    }

    /** Web search pages of big streaming services, for the "find in…" buttons. Opening them streams nothing here. */
    public static String[][] externalSearchLinks(String query) {
        final String q = Uri.encode(query);
        return new String[][]{
                {"Spotify", "https://open.spotify.com/search/" + q},
                {"Яндекс Музыка", "https://music.yandex.ru/search?text=" + q},
                {"YouTube Music", "https://music.youtube.com/search?q=" + q},
                {"VK Музыка", "https://vk.com/audio?q=" + q},
                {"Apple Music", "https://music.apple.com/search?term=" + q},
                {"SoundCloud", "https://soundcloud.com/search/sounds?q=" + q},
        };
    }

    /**
     * Makes sure {@link Track#audioUrl} is set, with the full version when the bot can get one ({@link Track#previewOnly}
     * tells whether it did). Calls back on the UI thread with false on failure.
     */
    public static void resolve(Track track, Utilities.Callback<Boolean> onDone) {
        if (track.fullId != null) {
            KxMusicBot.loadFull(track, () -> resolveFile(track, onDone));
        } else {
            resolveFile(track, onDone);
        }
    }

    /** Sends the resolved track to Saved Messages: the bot's file as it is, others are downloaded first. */
    public static void sendToSavedMessages(Track track, String fileName) {
        final int account = track.document != null ? track.account : UserConfig.selectedAccount;
        final long self = UserConfig.getInstance(account).getClientUserId();
        if (track.document instanceof TLRPC.TL_document) {
            SendMessagesHelper.getInstance(account).sendMessage(SendMessagesHelper.SendMessageParams.of((TLRPC.TL_document) track.document,
                    null, null, self, null, null, null, null, null, null, true, 0, 0, 0, null, null, false));
            return;
        }
        final String url = track.audioUrl;
        executor.execute(() -> {
            try {
                File file = new File(url);
                if (!url.startsWith("/")) {
                    final File dir = new File(FileLoader.getDirectory(FileLoader.MEDIA_DIR_CACHE), "kx7_music");
                    dir.mkdirs();
                    file = new File(dir, fileName);
                    try (OutputStream out = new FileOutputStream(file)) {
                        copy(url, "*/*", out);
                    }
                }
                final String path = file.getAbsolutePath();
                AndroidUtilities.runOnUIThread(() -> SendMessagesHelper.prepareSendingDocument(AccountInstance.getInstance(account), path, path, null,
                        null, "audio/mpeg", self, null, null, null, null, null, true, 0, null, null, false));
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    private static void resolveFile(Track track, Utilities.Callback<Boolean> onDone) {
        if (!TextUtils.isEmpty(track.audioUrl)) {
            onDone.run(true);
            return;
        }
        if (track.document != null || track.webFile != null) {
            KxMusicBot.loadFile(track, onDone);
            return;
        }
        executor.execute(() -> {
            boolean ok = false;
            try {
                if (track.source == SOURCE_ARCHIVE) {
                    final JSONObject meta = new JSONObject(get("https://archive.org/metadata/" + Uri.encode(track.id) + "/files"));
                    final JSONArray files = meta.getJSONArray("result");
                    String best = null;
                    for (int i = 0; i < files.length(); i++) {
                        final JSONObject f = files.getJSONObject(i);
                        final String name = f.optString("name");
                        if (name.toLowerCase().endsWith(".mp3")) {
                            if (best == null || "VBR MP3".equals(f.optString("format"))) {
                                best = name;
                            }
                            if (track.durationSec == 0) {
                                track.durationSec = parseLength(f.optString("length"));
                            }
                        }
                    }
                    if (best != null) {
                        track.audioUrl = "https://archive.org/download/" + Uri.encode(track.id) + "/" + Uri.encode(best, "/");
                        ok = true;
                    }
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            final boolean finalOk = ok;
            AndroidUtilities.runOnUIThread(() -> onDone.run(finalOk));
        });
    }

    private static ArrayList<Track> searchAudius(String query) throws Exception {
        final ArrayList<Track> result = new ArrayList<>();
        final JSONObject json = new JSONObject(get(AUDIUS_API + "/tracks/search?app_name=" + APP_NAME + "&limit=25&query=" + Uri.encode(query)));
        final JSONArray data = json.getJSONArray("data");
        for (int i = 0; i < data.length(); i++) {
            final JSONObject o = data.getJSONObject(i);
            final Track t = new Track();
            t.source = SOURCE_AUDIUS;
            t.id = o.getString("id");
            t.title = o.optString("title");
            final JSONObject user = o.optJSONObject("user");
            t.artist = user != null ? user.optString("name") : "";
            t.durationSec = o.optInt("duration");
            t.downloadable = o.optBoolean("is_downloadable", false);
            t.license = o.optString("license", "");
            final JSONObject art = o.optJSONObject("artwork");
            if (art != null) {
                t.artworkUrl = art.optString("150x150", null);
            }
            t.audioUrl = AUDIUS_API + "/tracks/" + Uri.encode(t.id) + "/stream?app_name=" + APP_NAME;
            result.add(t);
        }
        return result;
    }

    private static ArrayList<Track> searchCcMixter(String query) throws Exception {
        final ArrayList<Track> result = new ArrayList<>();
        final JSONArray data = new JSONArray(get("https://ccmixter.org/api/query?f=json&search_type=any&limit=20&search=" + Uri.encode(query)));
        for (int i = 0; i < data.length(); i++) {
            final JSONObject o = data.getJSONObject(i);
            final JSONArray files = o.optJSONArray("files");
            String audio = null;
            int duration = 0;
            if (files != null) {
                for (int j = 0; j < files.length() && audio == null; j++) {
                    final JSONObject f = files.getJSONObject(j);
                    final JSONObject info = f.optJSONObject("file_format_info");
                    if (info != null && "audio/mpeg".equals(info.optString("mime_type")) && !TextUtils.isEmpty(f.optString("download_url"))) {
                        audio = f.optString("download_url");
                        duration = parseLength(info.optString("ps"));
                    }
                }
            }
            if (audio == null) {
                continue;
            }
            final Track t = new Track();
            t.source = SOURCE_CCMIXTER;
            t.id = String.valueOf(o.optLong("upload_id"));
            t.title = o.optString("upload_name");
            t.artist = o.optString("user_real_name", o.optString("user_name"));
            t.license = o.optString("license_name");
            t.durationSec = duration;
            t.audioUrl = audio;
            t.downloadable = true;
            t.pageUrl = o.optString("file_page_url", null);
            result.add(t);
        }
        return result;
    }

    private static ArrayList<Track> searchItunes(String query) throws Exception {
        final ArrayList<Track> result = new ArrayList<>();
        final JSONObject json = new JSONObject(get("https://itunes.apple.com/search?media=music&entity=song&limit=20&term=" + Uri.encode(query)));
        final JSONArray data = json.optJSONArray("results");
        if (data == null) {
            return result;
        }
        for (int i = 0; i < data.length(); i++) {
            final JSONObject o = data.getJSONObject(i);
            final String preview = o.optString("previewUrl", "");
            if (TextUtils.isEmpty(preview)) {
                continue;
            }
            final Track t = new Track();
            t.source = SOURCE_ITUNES;
            t.id = String.valueOf(o.optLong("trackId"));
            t.title = o.optString("trackName");
            t.artist = o.optString("artistName");
            t.durationSec = (int) (o.optLong("trackTimeMillis") / 1000);
            t.artworkUrl = o.optString("artworkUrl100", null);
            t.audioUrl = preview;
            t.previewOnly = true;
            t.downloadable = false;
            t.pageUrl = o.optString("trackViewUrl", null);
            result.add(t);
        }
        return result;
    }

    private static ArrayList<Track> searchArchive(String query) throws Exception {
        final ArrayList<Track> result = new ArrayList<>();
        final String q = "(title:(" + query + ") OR creator:(" + query + ")) AND mediatype:audio";
        final JSONObject json = new JSONObject(get("https://archive.org/advancedsearch.php?q=" + Uri.encode(q)
                + "&fl%5B%5D=identifier&fl%5B%5D=title&fl%5B%5D=creator&fl%5B%5D=licenseurl&rows=25&output=json"));
        final JSONArray docs = json.getJSONObject("response").getJSONArray("docs");
        for (int i = 0; i < docs.length(); i++) {
            final JSONObject o = docs.getJSONObject(i);
            final Track t = new Track();
            t.source = SOURCE_ARCHIVE;
            t.id = o.getString("identifier");
            t.title = firstString(o, "title");
            t.artist = firstString(o, "creator");
            t.license = firstString(o, "licenseurl");
            t.downloadable = true;
            t.artworkUrl = "https://archive.org/services/img/" + Uri.encode(t.id);
            result.add(t);
        }
        return result;
    }

    /** archive.org returns a field as a string or as an array of strings. */
    private static String firstString(JSONObject o, String name) {
        final Object v = o.opt(name);
        if (v instanceof JSONArray) {
            return ((JSONArray) v).optString(0, "");
        }
        return v == null ? "" : String.valueOf(v);
    }

    static int parseLength(String length) {
        if (TextUtils.isEmpty(length)) {
            return 0;
        }
        try {
            if (length.contains(":")) {
                int total = 0;
                for (String part : length.split(":")) {
                    total = total * 60 + (int) Double.parseDouble(part);
                }
                return total;
            }
            return (int) Double.parseDouble(length);
        } catch (Exception e) {
            return 0;
        }
    }

    private static String get(String url) throws Exception {
        final ByteArrayOutputStream out = new ByteArrayOutputStream();
        copy(url, "application/json", out);
        return out.toString("UTF-8");
    }

    private static void copy(String url, String accept, OutputStream out) throws Exception {
        HttpURLConnection connection = null;
        try {
            connection = (HttpURLConnection) new URL(url).openConnection();
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(20000);
            connection.setRequestProperty("User-Agent", "kx7-Android");
            connection.setRequestProperty("Accept", accept);
            final int code = connection.getResponseCode();
            if (code / 100 != 2) {
                throw new IllegalStateException("HTTP " + code + " for " + url);
            }
            try (InputStream in = connection.getInputStream()) {
                final byte[] buf = new byte[16384];
                int n;
                while ((n = in.read(buf)) > 0) {
                    out.write(buf, 0, n);
                }
            }
        } finally {
            if (connection != null) {
                connection.disconnect();
            }
        }
    }
}
