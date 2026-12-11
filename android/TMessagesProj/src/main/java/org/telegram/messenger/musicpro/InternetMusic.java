package org.telegram.messenger.musicpro;

import android.net.Uri;
import android.text.TextUtils;

import org.json.JSONArray;
import org.json.JSONObject;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.Utilities;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Music search on the open internet, from sources that allow it:
 *  - Audius (open music platform; any track can be streamed through its public API,
 *    and downloaded only when its artist allowed downloads);
 *  - Internet Archive (public-domain and Creative Commons recordings, free to download).
 * Sites that host music without the rights holders' permission are deliberately not used.
 */
public final class InternetMusic {

    public static final int SOURCE_AUDIUS = 1;
    public static final int SOURCE_ARCHIVE = 2;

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

        public String statsKey() {
            if (!TextUtils.isEmpty(artist) && !TextUtils.isEmpty(title)) {
                return MusicStats.trackKey(artist, title);
            }
            return (source == SOURCE_AUDIUS ? "audius:" : "archive:") + id;
        }

        public String sourceName() {
            return source == SOURCE_AUDIUS ? "Audius" : "Internet Archive";
        }
    }

    private static final ExecutorService executor = Executors.newFixedThreadPool(3);

    private InternetMusic() {
    }

    /** Searches both sources; Audius results first. Calls back on the UI thread with null on network error. */
    public static void search(String query, Utilities.Callback<ArrayList<Track>> onResult) {
        executor.execute(() -> {
            final ArrayList<Track> result = new ArrayList<>();
            boolean anyOk = false;
            try {
                result.addAll(searchAudius(query));
                anyOk = true;
            } catch (Exception e) {
                FileLog.e(e);
            }
            try {
                result.addAll(searchArchive(query));
                anyOk = true;
            } catch (Exception e) {
                FileLog.e(e);
            }
            final ArrayList<Track> finalResult = anyOk ? result : null;
            AndroidUtilities.runOnUIThread(() -> onResult.run(finalResult));
        });
    }

    /** Makes sure {@link Track#audioUrl} is set. Calls back on the UI thread with false on failure. */
    public static void resolve(Track track, Utilities.Callback<Boolean> onDone) {
        if (!TextUtils.isEmpty(track.audioUrl)) {
            onDone.run(true);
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
        HttpURLConnection connection = null;
        try {
            connection = (HttpURLConnection) new URL(url).openConnection();
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(20000);
            connection.setRequestProperty("User-Agent", "kx7-Android");
            connection.setRequestProperty("Accept", "application/json");
            final int code = connection.getResponseCode();
            if (code / 100 != 2) {
                throw new IllegalStateException("HTTP " + code + " for " + url);
            }
            try (InputStream in = connection.getInputStream()) {
                final ByteArrayOutputStream out = new ByteArrayOutputStream();
                final byte[] buf = new byte[16384];
                int n;
                while ((n = in.read(buf)) > 0) {
                    out.write(buf, 0, n);
                }
                return out.toString("UTF-8");
            }
        } finally {
            if (connection != null) {
                connection.disconnect();
            }
        }
    }
}
