package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.UserConfig;

/**
 * Client-side "Pro" switches. They change only what the app decides on the device
 * (app icons, the account slot limit, hidden menus, search layout). Anything Telegram's
 * servers check for Premium is not affected.
 */
public final class ProMode {

    private static final String PREFS = "musicpro";
    private static final String KEY_ENABLED = "pro_enabled";
    private static final String KEY_HIDE_PREMIUM_UPSELL = "hide_premium_upsell";
    private static final String KEY_MUSIC_TAB_FIRST = "music_tab_first";
    private static final String KEY_SEARCH_ARCHIVE = "music_search_archive";
    private static final String KEY_LOCAL_RESULTS = "music_local_results";

    private ProMode() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    private static boolean get(String key, boolean def) {
        if (ApplicationLoader.applicationContext == null) {
            return def;
        }
        return prefs().getBoolean(key, def);
    }

    private static void set(String key, boolean value) {
        prefs().edit().putBoolean(key, value).apply();
    }

    public static boolean isEnabled() {
        return get(KEY_ENABLED, true);
    }

    public static void setEnabled(boolean value) {
        set(KEY_ENABLED, value);
    }

    /** All app icons and the 4th account slot, without a Premium subscription. */
    public static boolean hasLocalPremiumFeatures() {
        return isEnabled() || UserConfig.hasPremiumOnAccounts();
    }

    public static boolean hidePremiumUpsell() {
        return isEnabled() && get(KEY_HIDE_PREMIUM_UPSELL, false);
    }

    public static void setHidePremiumUpsell(boolean value) {
        set(KEY_HIDE_PREMIUM_UPSELL, value);
    }

    public static boolean musicTabFirst() {
        return get(KEY_MUSIC_TAB_FIRST, true);
    }

    public static void setMusicTabFirst(boolean value) {
        set(KEY_MUSIC_TAB_FIRST, value);
    }

    /** Global music search also looks into archived chats. */
    public static boolean musicSearchIncludesArchive() {
        return get(KEY_SEARCH_ARCHIVE, true);
    }

    public static void setMusicSearchIncludesArchive(boolean value) {
        set(KEY_SEARCH_ARCHIVE, value);
    }

    /** Global music search also shows tracks found in the local message cache. */
    public static boolean musicLocalResults() {
        return get(KEY_LOCAL_RESULTS, true);
    }

    public static void setMusicLocalResults(boolean value) {
        set(KEY_LOCAL_RESULTS, value);
    }
}
