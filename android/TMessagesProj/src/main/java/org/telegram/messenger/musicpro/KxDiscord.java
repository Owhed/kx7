package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.DialogObject;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.SharedConfig;
import org.telegram.tlgen.*;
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

    /** Your own phone number shows only its last two digits (for screenshots and screen sharing). */
    public static boolean hidePhone() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_hide_phone", false);
    }

    public static void setHidePhone(boolean value) {
        prefs().edit().putBoolean("kx_hide_phone", value).apply();
    }

    /** "+7 999 123-45-67" becomes "+• ••• •••-••-67". */
    public static String maskPhone(String formatted) {
        if (formatted == null) {
            return null;
        }
        int digits = 0;
        for (int i = 0; i < formatted.length(); i++) {
            if (Character.isDigit(formatted.charAt(i))) {
                digits++;
            }
        }
        final StringBuilder b = new StringBuilder(formatted.length());
        int seen = 0;
        for (int i = 0; i < formatted.length(); i++) {
            final char ch = formatted.charAt(i);
            if (Character.isDigit(ch)) {
                seen++;
                b.append(seen > digits - 2 ? ch : '\u2022');
            } else {
                b.append(ch);
            }
        }
        return b.toString();
    }

    /** Ask before starting a voice or video call, against calls by accident. */
    public static boolean confirmCalls() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_confirm_calls", false);
    }

    public static void setConfirmCalls(boolean value) {
        prefs().edit().putBoolean("kx_confirm_calls", value).apply();
    }

    /** No stories row at the top of the chat list (when the people row is off). */
    public static boolean hideStories() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_hide_stories", false);
    }

    public static void setHideStories(boolean value) {
        prefs().edit().putBoolean("kx_hide_stories", value).apply();
    }

    /** The column leaves out muted groups and channels (unless they mention you). */
    public static boolean railHideMuted() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_rail_hide_muted", false);
    }

    public static void setRailHideMuted(boolean value) {
        prefs().edit().putBoolean("kx_rail_hide_muted", value).apply();
    }

    /** The column shows groups and channels with unread messages first. */
    public static boolean railUnreadFirst() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_rail_unread_first", false);
    }

    public static void setRailUnreadFirst(boolean value) {
        prefs().edit().putBoolean("kx_rail_unread_first", value).apply();
    }

    /** Numbers of unread messages on the column icons (Discord shows only mentions). */
    public static boolean railCounts() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_rail_counts", false);
    }

    public static void setRailCounts(boolean value) {
        prefs().edit().putBoolean("kx_rail_counts", value).apply();
    }

    /** "Do not disturb": until this time (ms since 1970) kx7 shows no message notifications; 0 when off. */
    public static long dndUntil() {
        return ApplicationLoader.applicationContext == null ? 0 : prefs().getLong("kx_dnd_until", 0);
    }

    public static boolean dnd() {
        return dndUntil() > System.currentTimeMillis() || inQuietHours();
    }

    /** "Quiet hours": «Do not disturb» by itself every night, from one hour to another (may cross midnight). */
    public static boolean quietHours() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_quiet", false);
    }

    public static int quietFrom() {
        return prefs().getInt("kx_quiet_from", 23);
    }

    public static int quietTo() {
        return prefs().getInt("kx_quiet_to", 8);
    }

    public static void setQuietHours(boolean on, int from, int to) {
        prefs().edit().putBoolean("kx_quiet", on).putInt("kx_quiet_from", from).putInt("kx_quiet_to", to).apply();
    }

    public static boolean inQuietHours() {
        if (!quietHours()) {
            return false;
        }
        final int hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY);
        final int from = quietFrom();
        final int to = quietTo();
        if (from == to) {
            return false;
        }
        return from < to ? hour >= from && hour < to : hour >= from || hour < to;
    }

    /** Turns "Do not disturb" on for the given minutes (Integer.MAX_VALUE: until turned off), or off with 0. */
    public static void setDnd(int minutes) {
        final long until = minutes <= 0 ? 0 : minutes == Integer.MAX_VALUE ? Long.MAX_VALUE : System.currentTimeMillis() + minutes * 60_000L;
        prefs().edit().putLong("kx_dnd_until", until).apply();
    }

    /** "Don't show that I'm typing": typing, recording and choosing a sticker are not sent to the chat. */
    public static boolean hideTyping() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_hide_typing", false);
    }

    public static void setHideTyping(boolean value) {
        prefs().edit().putBoolean("kx_hide_typing", value).apply();
    }

    /** "Playing track in the user panel": the panel's status line shows the song while music plays. */
    public static boolean panelTrack() {
        return ApplicationLoader.applicationContext == null || prefs().getBoolean("kx_panel_track", true);
    }

    public static void setPanelTrack(boolean value) {
        prefs().edit().putBoolean("kx_panel_track", value).apply();
    }

    /** Group and channel icons in the column: 0 round, 1 rounded square, 2 square. */
    public static int railShape() {
        return ApplicationLoader.applicationContext == null ? 0 : prefs().getInt("kx_rail_shape", 0);
    }

    public static void setRailShape(int value) {
        prefs().edit().putInt("kx_rail_shape", value).apply();
    }

    /** Corner radius in dp of a column icon for {@link #railShape()} and {@link #railSize()}. */
    public static int railRadius() {
        final int size = railIconDp();
        switch (railShape()) {
            case 1:
                return size / 3;
            case 2:
                return size / 8;
            default:
                return size / 2;
        }
    }

    /** Size of the column's icons: 0 normal (48 dp), 1 small, 2 large. The column is as wide as they need. */
    public static int railSize() {
        return ApplicationLoader.applicationContext == null ? 0 : prefs().getInt("kx_rail_size", 0);
    }

    public static void setRailSize(int value) {
        prefs().edit().putInt("kx_rail_size", value).apply();
    }

    /** Side of a column icon in dp. */
    public static int railIconDp() {
        switch (railSize()) {
            case 1:
                return 38;
            case 2:
                return 58;
            default:
                return 48;
        }
    }

    public static String railSizeName(int value) {
        switch (value) {
            case 1:
                return MusicProText.t("Small", "Маленькие");
            case 2:
                return MusicProText.t("Large", "Крупные");
            default:
                return MusicProText.t("Normal", "Обычные");
        }
    }

    /** Avatars in the chat list and next to messages: 0 round, 1 rounded square, 2 square. */
    public static int avatarShape() {
        return ApplicationLoader.applicationContext == null ? 0 : prefs().getInt("kx_avatar_shape", 0);
    }

    public static void setAvatarShape(int value) {
        prefs().edit().putInt("kx_avatar_shape", value).apply();
    }

    /**
     * Whether an avatar takes the shape of {@link #avatarShape()}. People with a kx7 avatar frame stay round: the
     * frame is a ring.
     */
    public static boolean shapedAvatar(int account, long dialogId) {
        return avatarShape() != 0 && (dialogId <= 0 || KxDecor.frameOf(account, dialogId) == 0);
    }

    /** Corner radius in pixels of a shaped avatar of the given size. */
    public static int shapedAvatarRadius(float size) {
        return (int) (size * (avatarShape() == 2 ? 0.1f : 0.28f));
    }

    /** Seconds in the time of messages: 14:05:31. */
    public static boolean messageSeconds() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("kx_message_seconds", false);
    }

    public static void setMessageSeconds(boolean value) {
        prefs().edit().putBoolean("kx_message_seconds", value).apply();
    }

    public static String railShapeName(int value) {
        switch (value) {
            case 1:
                return MusicProText.t("Rounded square", "Скруглённый квадрат");
            case 2:
                return MusicProText.t("Square", "Квадрат");
            default:
                return MusicProText.t("Round", "Круг");
        }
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
                KxTheme.refreshAfterUpdate();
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
    public static ArrayList<TLGen_Dialog> personalOnly(ArrayList<TLGen_Dialog> dialogs) {
        final ArrayList<TLGen_Dialog> result = new ArrayList<>(dialogs.size());
        for (int i = 0; i < dialogs.size(); i++) {
            final TLGen_Dialog d = dialogs.get(i);
            // the archive is a button in the column (it would otherwise take the pull meant for the stories)
            if (!(d instanceof TLGen_Dialog_dialogFolder) && !DialogObject.isChatDialog(d.id)) {
                result.add(d);
            }
        }
        return result;
    }

    /** Discord's custom status: a short text of your own under your name in the bottom panel. Only on this phone. */
    public static final int MAX_CUSTOM_STATUS = 40;

    public static String customStatus() {
        final String value = prefs().getString("kx_custom_status", "");
        return value == null ? "" : value;
    }

    public static void setCustomStatus(String value) {
        String text = value == null ? "" : value.trim().replace('\n', ' ');
        if (text.length() > MAX_CUSTOM_STATUS) {
            text = text.substring(0, MAX_CUSTOM_STATUS);
        }
        prefs().edit().putString("kx_custom_status", text).apply();
    }
}
