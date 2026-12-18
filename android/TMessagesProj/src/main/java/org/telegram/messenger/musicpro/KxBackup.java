package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Base64;

import org.json.JSONArray;
import org.json.JSONObject;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;

import java.nio.charset.StandardCharsets;
import java.util.Iterator;
import java.util.Map;

/**
 * "Settings backup": every kx7 look and switch as one text code, to keep in Saved Messages or move to another phone.
 * Only settings travel: no statistics, no counters, no account data. Each value keeps its type, so a code can only
 * set what kx7 itself would store.
 */
public final class KxBackup {

    private static final String PREFIX = "KX7SET:";
    private static final String MAIN = "musicpro";
    private static final String THEME = "kx_theme";

    /** Day markers, counters and sync state: they belong to this phone and are never part of a code. */
    private static final String[] SKIP_PARTS = {"_day", "_run", "recap", "seen", "sync", "dnd_until", "quiz_best", "defaults", "theme_version", "night_saved_bg"};

    private KxBackup() {
    }

    private static boolean shareable(String key, boolean main) {
        if (main && !key.startsWith("kx_")) {
            return false;
        }
        for (String part : SKIP_PARTS) {
            if (key.contains(part)) {
                return false;
            }
        }
        return true;
    }

    private static JSONObject dump(String file, boolean main) throws Exception {
        final JSONObject out = new JSONObject();
        final SharedPreferences prefs = ApplicationLoader.applicationContext.getSharedPreferences(file, Context.MODE_PRIVATE);
        for (Map.Entry<String, ?> e : prefs.getAll().entrySet()) {
            final Object v = e.getValue();
            if (v == null || !shareable(e.getKey(), main)) {
                continue;
            }
            final String type = v instanceof Boolean ? "b" : v instanceof Integer ? "i" : v instanceof Long ? "l" : v instanceof Float ? "f" : v instanceof String ? "s" : null;
            if (type == null) {
                continue;
            }
            final JSONArray pair = new JSONArray();
            pair.put(type);
            pair.put(v);
            out.put(e.getKey(), pair);
        }
        return out;
    }

    /** The code of the current settings, or null if it could not be made. */
    public static String export() {
        try {
            final JSONObject root = new JSONObject();
            root.put("v", 1);
            root.put("m", dump(MAIN, true));
            root.put("t", dump(THEME, false));
            return PREFIX + Base64.encodeToString(root.toString().getBytes(StandardCharsets.UTF_8), Base64.NO_WRAP);
        } catch (Throwable e) {
            FileLog.e(e);
            return null;
        }
    }

    private static int restore(JSONObject values, String file, boolean main) throws Exception {
        if (values == null) {
            return 0;
        }
        final SharedPreferences.Editor editor = ApplicationLoader.applicationContext.getSharedPreferences(file, Context.MODE_PRIVATE).edit();
        int n = 0;
        final Iterator<String> keys = values.keys();
        while (keys.hasNext()) {
            final String key = keys.next();
            final JSONArray pair = values.optJSONArray(key);
            if (pair == null || pair.length() != 2 || !shareable(key, main) || key.length() > 64) {
                continue;
            }
            switch (pair.optString(0)) {
                case "b":
                    editor.putBoolean(key, pair.optBoolean(1));
                    break;
                case "i":
                    editor.putInt(key, pair.optInt(1));
                    break;
                case "l":
                    editor.putLong(key, pair.optLong(1));
                    break;
                case "f":
                    editor.putFloat(key, (float) pair.optDouble(1));
                    break;
                case "s": {
                    final String s = pair.optString(1, "");
                    if (s.length() > 2000) {
                        continue;
                    }
                    editor.putString(key, s);
                    break;
                }
                default:
                    continue;
            }
            n++;
        }
        editor.apply();
        return n;
    }

    /** Applies a code; returns how many settings it set, or -1 when the text is not a kx7 settings code. */
    public static int importCode(String text) {
        if (text == null) {
            return -1;
        }
        String code = text.trim();
        final int start = code.indexOf(PREFIX);
        if (start < 0) {
            return -1;
        }
        code = code.substring(start + PREFIX.length()).trim();
        final int space = code.indexOf(' ');
        if (space > 0) {
            code = code.substring(0, space);
        }
        try {
            final JSONObject root = new JSONObject(new String(Base64.decode(code, Base64.DEFAULT), StandardCharsets.UTF_8));
            if (root.optInt("v") != 1) {
                return -1;
            }
            final int n = restore(root.optJSONObject("m"), MAIN, true) + restore(root.optJSONObject("t"), THEME, false);
            KxStyle.version++;
            KxTheme.apply();
            return n;
        } catch (Throwable e) {
            FileLog.e(e);
            return -1;
        }
    }
}
