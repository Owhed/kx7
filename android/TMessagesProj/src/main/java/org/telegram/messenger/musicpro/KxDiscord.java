package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.DialogObject;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.SharedConfig;
import org.telegram.tgnet.TLRPC;
import org.telegram.ui.ActionBar.Theme;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.util.ArrayList;

/**
 * kx7's Discord look, on by default: the dark Discord theme, messages without bubbles, and the home screen split like
 * Discord's: groups and channels in a column of round icons on the left, personal chats in the list on the right.
 */
public final class KxDiscord {

    private static final String PREFS = "musicpro";
    private static final String KEY_LAYOUT = "kx_discord_layout";
    private static final String KEY_DEFAULTS_APPLIED = "kx_discord_defaults_v2";
    public static final String THEME_NAME = "kx7 Discord";

    private KxDiscord() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    /** Channels and groups in a column on the left, personal chats in the list. */
    public static boolean isLayoutEnabled() {
        return ApplicationLoader.applicationContext == null || prefs().getBoolean(KEY_LAYOUT, true);
    }

    public static void setLayoutEnabled(boolean enabled) {
        prefs().edit().putBoolean(KEY_LAYOUT, enabled).apply();
    }

    /** Layout choices (after a restart): the column on the right, the friends row, the user panel. */
    public static boolean railRight() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_rail_right", false);
    }

    public static void setRailRight(boolean value) {
        prefs().edit().putBoolean("kx_rail_right", value).apply();
    }

    public static boolean friendsRow() {
        return ApplicationLoader.applicationContext == null || prefs().getBoolean("kx_friends_row", true);
    }

    public static void setFriendsRow(boolean value) {
        prefs().edit().putBoolean("kx_friends_row", value).apply();
    }

    public static boolean userPanel() {
        return ApplicationLoader.applicationContext == null || prefs().getBoolean("kx_user_panel", true);
    }

    public static void setUserPanel(boolean value) {
        prefs().edit().putBoolean("kx_user_panel", value).apply();
    }

    /** Profile info rows order: p phone, a bio, u username, b birthday ("" = Telegram's order). */
    public static final String[] PROFILE_ORDERS = {"", "paub", "aupb", "uabp", "abup", "baup", "ubap"};

    public static String profileOrder() {
        final String o = ApplicationLoader.applicationContext == null ? "" : prefs().getString("kx_profile_order", "");
        return o.length() == 4 ? o : "paub";
    }

    public static String profileOrderSetting() {
        return prefs().getString("kx_profile_order", "");
    }

    public static void setProfileOrder(String value) {
        prefs().edit().putString("kx_profile_order", value).apply();
    }

    public static String profileOrderName(String order) {
        if (order.isEmpty()) {
            return MusicProText.t("As in Telegram", "Как в Telegram");
        }
        final StringBuilder sb = new StringBuilder();
        for (char c : order.toCharArray()) {
            if (sb.length() > 0) {
                sb.append(" → ");
            }
            sb.append(c == 'p' ? MusicProText.t("Phone", "Телефон") : c == 'a' ? MusicProText.t("Bio", "О себе")
                    : c == 'u' ? MusicProText.t("Username", "Имя пользователя") : MusicProText.t("Birthday", "День рождения"));
        }
        return sb.toString();
    }

    /** Copies the bundled theme to a file Telegram's theme code can read. */
    public static File themeFile() throws Exception {
        final File file = new File(ApplicationLoader.applicationContext.getCacheDir(), THEME_NAME + ".attheme");
        try (InputStream in = ApplicationLoader.applicationContext.getAssets().open("kx7_discord.attheme");
             FileOutputStream out = new FileOutputStream(file)) {
            final byte[] buffer = new byte[8192];
            int n;
            while ((n = in.read(buffer)) > 0) {
                out.write(buffer, 0, n);
            }
        }
        return file;
    }

    /**
     * First start of this version: the Discord theme becomes the day and the night theme, and messages lose their
     * bubbles. Runs once, so a theme the user picks later stays.
     */
    public static void applyDefaultsOnce() {
        try {
            if (prefs().getBoolean(KEY_DEFAULTS_APPLIED, false)) {
                return;
            }
            prefs().edit().putBoolean(KEY_DEFAULTS_APPLIED, true).apply();
            // Discord is always dark: Telegram's day/night switching would put the light theme back in the daytime
            Theme.selectedAutoNightType = Theme.AUTO_NIGHT_TYPE_NONE;
            final Theme.ThemeInfo info = Theme.applyThemeFile(themeFile(), THEME_NAME, null, false);
            if (info != null) {
                Theme.setCurrentNightTheme(info);
            }
            Theme.saveAutoNightThemeConfig();
            if (!SharedConfig.compactMode) {
                SharedConfig.toggleCompactMode();
            }
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    /** The home list without groups and channels (they are in the column). The archive entry stays. */
    public static ArrayList<TLRPC.Dialog> personalOnly(ArrayList<TLRPC.Dialog> dialogs) {
        final ArrayList<TLRPC.Dialog> result = new ArrayList<>(dialogs.size());
        for (int i = 0; i < dialogs.size(); i++) {
            final TLRPC.Dialog d = dialogs.get(i);
            // the archive is a button in the column (it would otherwise take the pull meant for the stories)
            if (!(d instanceof TLRPC.TL_dialogFolder) && !DialogObject.isChatDialog(d.id)) {
                result.add(d);
            }
        }
        return result;
    }
}
