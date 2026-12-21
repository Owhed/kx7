package org.telegram.messenger.musicpro;

import android.app.Activity;
import android.text.TextUtils;

import org.json.JSONArray;
import org.json.JSONObject;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.BuildVars;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.Utilities;
import org.telegram.messenger.browser.Browser;
import org.telegram.ui.ActionBar.AlertDialog;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/**
 * kx7 updates: when the app starts, kx7 asks GitHub for the newest release of Owhed/kx7. When it is newer than the
 * installed version and already has kx7.apk, kx7 asks whether to update; "Update" opens that release on GitHub.
 * Only api.github.com is asked, at most once in 6 hours, without any account data.
 */
public final class KxUpdateCheck {

    public static final String REPO = "Owhed/kx7";
    public static final String CREATOR = "owhed";
    public static final String CREATOR_LINK = "https://t.me/" + CREATOR;
    /** The author of the idea of kx7, shown under the creator in Settings. */
    public static final String IDEA_AUTHOR = "y0kx7";
    public static final String IDEA_AUTHOR_LINK = "https://t.me/" + IDEA_AUTHOR;

    private static final String LATEST_RELEASE = "https://api.github.com/repos/" + REPO + "/releases/latest";
    private static final String RELEASES_PAGE = "https://github.com/" + REPO + "/releases/latest";
    private static final String PLATFORM_FILE = "kx7.apk";

    /** Opening the app again soon (or coming back from the browser after "Update") does not ask again. */
    private static final long MINIMUM_INTERVAL = 6 * 60 * 60 * 1000L;

    private static long lastCheck;
    private static boolean inProgress;

    private KxUpdateCheck() {
    }

    /** Called on the UI thread when kx7 is opened. */
    public static void checkOnStart(Activity activity) {
        if (activity == null || inProgress || lastCheck != 0 && Math.abs(System.currentTimeMillis() - lastCheck) < MINIMUM_INTERVAL) {
            return;
        }
        inProgress = true;
        final String installed = BuildVars.BUILD_VERSION_STRING;
        Utilities.globalQueue.postRunnable(() -> {
            try {
                final String answer = get(LATEST_RELEASE);
                AndroidUtilities.runOnUIThread(() -> lastCheck = System.currentTimeMillis());
                final JSONObject release = new JSONObject(answer);
                if (release.optBoolean("draft") || release.optBoolean("prerelease")) {
                    return;
                }
                final String latest = release.optString("tag_name", "").replaceFirst("^[vV]", "").trim();
                if (TextUtils.isEmpty(latest) || compareVersions(latest, installed) <= 0 || !hasAsset(release, PLATFORM_FILE)) {
                    return;
                }
                String page = release.optString("html_url", "");
                if (!page.startsWith("https://github.com/")) {
                    page = RELEASES_PAGE;
                }
                final String link = page;
                AndroidUtilities.runOnUIThread(() -> showDialog(activity, installed, latest, link));
            } catch (Throwable e) {
                FileLog.d("kx7 update check: " + e);
            } finally {
                AndroidUtilities.runOnUIThread(() -> inProgress = false);
            }
        });
    }

    private static void showDialog(Activity activity, String installed, String latest, String link) {
        if (activity.isFinishing() || activity.isDestroyed()) {
            return;
        }
        try {
            final AlertDialog.Builder builder = new AlertDialog.Builder(activity);
            builder.setTitle(MusicProText.t("kx7 " + latest + " is out", "Вышла kx7 " + latest));
            builder.setMessage(MusicProText.t(
                    "You have version " + installed + ". Open the new version on GitHub to download it?",
                    "У вас версия " + installed + ". Открыть новую версию на GitHub, чтобы скачать её?"));
            builder.setPositiveButton(MusicProText.t("Update", "Обновить"), (dialog, which) -> Browser.openUrl(activity, link));
            builder.setNegativeButton(MusicProText.t("Later", "Позже"), null);
            builder.show();
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    private static boolean hasAsset(JSONObject release, String name) {
        final JSONArray assets = release.optJSONArray("assets");
        if (assets == null) {
            return false;
        }
        for (int i = 0; i < assets.length(); i++) {
            final JSONObject asset = assets.optJSONObject(i);
            if (asset != null && name.equalsIgnoreCase(asset.optString("name"))) {
                return true;
            }
        }
        return false;
    }

    /** Compares versions like 1.3.2 and 1.10 part by part; a missing part counts as 0. */
    static int compareVersions(String a, String b) {
        final String[] pa = a.split("\\.");
        final String[] pb = (b == null ? "" : b).split("\\.");
        final int n = Math.max(pa.length, pb.length);
        for (int i = 0; i < n; i++) {
            final int x = i < pa.length ? number(pa[i]) : 0;
            final int y = i < pb.length ? number(pb[i]) : 0;
            if (x != y) {
                return x < y ? -1 : 1;
            }
        }
        return 0;
    }

    private static int number(String part) {
        int value = 0;
        for (int i = 0; i < part.length(); i++) {
            final char c = part.charAt(i);
            if (c < '0' || c > '9') {
                break;
            }
            value = Math.min(value * 10 + (c - '0'), 1_000_000);
        }
        return value;
    }

    private static String get(String url) throws Exception {
        HttpURLConnection connection = null;
        try {
            connection = (HttpURLConnection) new URL(url).openConnection();
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(20000);
            connection.setRequestProperty("User-Agent", "kx7-Android");
            connection.setRequestProperty("Accept", "application/vnd.github+json");
            final int code = connection.getResponseCode();
            if (code / 100 != 2) {
                throw new IllegalStateException("HTTP " + code);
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
