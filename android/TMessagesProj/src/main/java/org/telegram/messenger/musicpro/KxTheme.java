package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.SystemClock;

import androidx.core.graphics.ColorUtils;

import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.UserConfig;
import org.telegram.ui.ActionBar.Theme;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;

/**
 * kx7 interface colors: the Discord theme recolored with your accent (Discord blue, your profile color or any color),
 * a background (Discord grey, black, or tinted with the accent) and the Saved Messages icon color.
 * Also the music level that makes gradients move with the song.
 */
public final class KxTheme {
    private static final String PREFS = "kx_theme";

    public static final int ACCENT_DISCORD = 0;
    public static final int ACCENT_PROFILE = 1;
    public static final int ACCENT_CUSTOM = 2;

    public static final int BG_DISCORD = 0;
    public static final int BG_BLACK = 1;
    public static final int BG_TINTED = 2;
    public static final int BG_FULL = 3;

    public static final int SAVED_ACCENT = 0;
    public static final int SAVED_BLACK = 1;
    public static final int SAVED_TELEGRAM = 2;

    private static final int DISCORD_BLUE = 0xFF5865F2;
    private static final int DISCORD_PAGE = 0xFF1A1A1E;

    /** Colors offered for "your own color". */
    public static final int[] PALETTE = {
            0xFF5865F2, 0xFF3B82F6, 0xFF0EA5E9, 0xFF06B6D4, 0xFF14B8A6, 0xFF10B981,
            0xFF22C55E, 0xFF84CC16, 0xFFEAB308, 0xFFF59E0B, 0xFFF97316, 0xFFEF4444,
            0xFFE11D48, 0xFFEC4899, 0xFFD946EF, 0xFFA855F7, 0xFF8B5CF6, 0xFF6366F1,
            0xFF78716C, 0xFF64748B, 0xFF9CA3AF, 0xFFFFFFFF, 0xFF7F1D1D, 0xFF1E3A8A,
    };

    /** The Discord theme's blue and its lighter and darker shades: these follow the accent. */
    private static final int[] ACCENT_VALUES = {
            0xFF6470EF, 0xFF7984FC, 0xFF949CF6, 0xFF717BEF, 0xFF5865F2,
    };

    private KxTheme() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static int accentMode() {
        return prefs().getInt("accent_mode", ACCENT_DISCORD);
    }

    public static int customColor() {
        return prefs().getInt("accent_color", DISCORD_BLUE);
    }

    public static int background() {
        // until chosen, an accent of another color tints the background too
        return prefs().getInt("background", accentMode() == ACCENT_DISCORD ? BG_DISCORD : BG_TINTED);
    }

    public static int savedIcon() {
        return prefs().getInt("saved_icon", SAVED_ACCENT);
    }

    public static boolean musicReactive() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("music_reactive", false);
    }

    public static void setAccent(int mode, int color) {
        prefs().edit().putInt("accent_mode", mode).putInt("accent_color", color | 0xFF000000).apply();
        apply();
    }

    public static void setBackground(int value) {
        prefs().edit().putInt("background", value).putInt("night_saved_bg", -1).apply();
        apply();
    }

    /** "Black at night": from 22:00 to 7:00 the background is black, then yours comes back (checked when kx7 opens). */
    public static boolean nightBlack() {
        return prefs().getBoolean("night_black", false);
    }

    public static void setNightBlack(boolean value) {
        prefs().edit().putBoolean("night_black", value).apply();
        if (!value) {
            final int saved = prefs().getInt("night_saved_bg", -1);
            if (saved >= 0) {
                prefs().edit().putInt("background", saved).putInt("night_saved_bg", -1).apply();
                apply();
            }
        } else if (nightBlackChange()) {
            apply();
        }
    }

    /** Switches the stored background for the time of day; true when it changed. */
    private static boolean nightBlackChange() {
        final int saved = prefs().getInt("night_saved_bg", -1);
        final int hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY);
        final boolean night = nightBlack() && (hour >= 22 || hour < 7);
        if (night && saved < 0 && background() != BG_BLACK) {
            prefs().edit().putInt("night_saved_bg", background()).putInt("background", BG_BLACK).apply();
            return true;
        }
        if (!night && saved >= 0) {
            prefs().edit().putInt("background", saved).putInt("night_saved_bg", -1).apply();
            return true;
        }
        return false;
    }

    public static void setSavedIcon(int value) {
        prefs().edit().putInt("saved_icon", value).apply();
        apply();
    }

    /** Ready-made looks: English and Russian name, accent (0 means Discord's), background. */
    public static final String[][] LOOK_NAMES = {
            {"Discord", "Discord"}, {"Midnight", "Полночь"}, {"Crimson", "Багровый"}, {"Ocean", "Океан"},
            {"Forest", "Лес"}, {"Sunset", "Закат"}, {"Sakura", "Сакура"}, {"Amethyst", "Аметист"},
            {"Gold", "Золото"}, {"Mono", "Моно"}, {"Mint", "Мята"}, {"Navy", "Тёмно-синий"},
            {"Cyberpunk", "Киберпанк"}, {"Coffee", "Кофе"}, {"Lavender", "Лаванда"}, {"Lime", "Лайм"},
            {"Arctic", "Арктика"}, {"Ruby", "Рубин"}, {"Peach", "Персик"}, {"Deep teal", "Морская глубина"},
            {"Emerald", "Изумруд"},
            {"Grape", "Виноград"},
            {"Rose gold", "Розовое золото"},
            {"Blood moon", "Кровавая луна"},
            {"Bubblegum", "Жвачка"},
            {"Electric", "Электрик"},
            {"Honey", "Мёд"},
            {"Steel", "Сталь"},
            {"Toxic", "Токсик"},
            {"Cherry", "Вишня"},
            {"Turquoise", "Бирюза"},
            {"Snow", "Снег"},
    };
    public static final int[] LOOK_ACCENTS = {
            0, 0xFF6366F1, 0xFFEF4444, 0xFF0EA5E9, 0xFF22C55E, 0xFFF97316,
            0xFFEC4899, 0xFFA855F7, 0xFFEAB308, 0xFF9CA3AF, 0xFF14B8A6, 0xFF1E3A8A,
            0xFFFF2A6D, 0xFF8B5E3C, 0xFFB794F4, 0xFF84CC16,
            0xFF7DD3FC, 0xFFBE123C, 0xFFFB923C, 0xFF0F766E,
            0xFF10B981, 0xFF7E22CE, 0xFFB76E79, 0xFF991B1B, 0xFFF472B6, 0xFF2563EB, 0xFFF59E0B, 0xFF64748B, 0xFF39FF14, 0xFFE11D48, 0xFF06B6D4, 0xFFFFFFFF,
    };
    public static final int[] LOOK_BACKGROUNDS = {
            BG_DISCORD, BG_BLACK, BG_FULL, BG_TINTED, BG_TINTED, BG_FULL,
            BG_TINTED, BG_FULL, BG_BLACK, BG_BLACK, BG_TINTED, BG_FULL,
            BG_FULL, BG_TINTED, BG_TINTED, BG_BLACK,
            BG_TINTED, BG_BLACK, BG_TINTED, BG_FULL,
            BG_FULL, BG_BLACK, BG_TINTED, BG_BLACK, BG_FULL, BG_BLACK, BG_TINTED, BG_TINTED, BG_BLACK, BG_FULL, BG_FULL, BG_BLACK,
    };

    /** Accent, background and Saved Messages icon at once, applied once. */
    public static void setLook(int mode, int color, int background, int saved) {
        prefs().edit()
                .putInt("accent_mode", mode)
                .putInt("accent_color", color | 0xFF000000)
                .putInt("background", background).putInt("night_saved_bg", -1)
                .putInt("saved_icon", saved)
                .apply();
        apply();
    }

    public static void applyLook(int index) {
        final int color = LOOK_ACCENTS[index];
        setLook(color == 0 ? ACCENT_DISCORD : ACCENT_CUSTOM, color == 0 ? DISCORD_BLUE : color, LOOK_BACKGROUNDS[index], savedIcon());
    }

    /** A random color from the palette and a random background. */
    public static void surprise() {
        final java.util.Random random = new java.util.Random();
        setLook(ACCENT_CUSTOM, PALETTE[random.nextInt(PALETTE.length)], 1 + random.nextInt(3), savedIcon());
    }

    /**
     * The current look as a short code that kx7 on Android and iPhone understands:
     * "KX7:" + accent mode + RRGGBB + background + Saved Messages icon, for example KX7:2EF444430.
     */
    public static String lookCode() {
        return String.format(java.util.Locale.US, "KX7:%d%06X%d%d", accentMode(), customColor() & 0xFFFFFF, background(), savedIcon());
    }

    /** Applies a code made by {@link #lookCode()}; false if the text holds none. */
    public static boolean applyLookCode(String text) {
        if (text == null) {
            return false;
        }
        final java.util.regex.Matcher m = java.util.regex.Pattern.compile("KX7:([0-2])([0-9A-Fa-f]{6})([0-3])([0-2])").matcher(text.replaceAll("\\s", "").toUpperCase(java.util.Locale.US));
        if (!m.find()) {
            return false;
        }
        setLook(Integer.parseInt(m.group(1)), (int) Long.parseLong(m.group(2), 16), Integer.parseInt(m.group(3)), Integer.parseInt(m.group(4)));
        return true;
    }

    /** "My looks": up to 6 saved look codes, newest last. */
    public static java.util.ArrayList<String> myLooks() {
        final java.util.ArrayList<String> result = new java.util.ArrayList<>();
        final String stored = prefs().getString("my_looks", "");
        for (String code : stored.split(",")) {
            if (code.matches("KX7:[0-2][0-9A-F]{6}[0-3][0-2]")) {
                result.add(code);
            }
        }
        return result;
    }

    /** Saves the current look; false when it is saved already. The oldest goes when there are 6. */
    public static boolean saveMyLook() {
        final java.util.ArrayList<String> looks = myLooks();
        final String code = lookCode();
        if (looks.contains(code)) {
            return false;
        }
        looks.add(code);
        while (looks.size() > 6) {
            looks.remove(0);
        }
        prefs().edit().putString("my_looks", android.text.TextUtils.join(",", looks)).apply();
        return true;
    }

    public static void removeMyLook(String code) {
        final java.util.ArrayList<String> looks = myLooks();
        looks.remove(code);
        prefs().edit().putString("my_looks", android.text.TextUtils.join(",", looks)).apply();
    }

    /** The accent a look code shows, for its swatch. */
    public static int lookCodeColor(String code) {
        try {
            return code.charAt(4) == '0' ? DISCORD_BLUE : 0xFF000000 | Integer.parseInt(code.substring(5, 11), 16);
        } catch (Exception e) {
            return DISCORD_BLUE;
        }
    }

    public static void setMusicReactive(boolean value) {
        prefs().edit().putBoolean("music_reactive", value).apply();
    }

    /** Anything chosen differs from the plain Discord theme. */
    public static boolean isCustomized() {
        return accentMode() != ACCENT_DISCORD || background() != BG_DISCORD || savedIcon() != SAVED_ACCENT;
    }

    /** The accent in use now. */
    public static int accent() {
        switch (accentMode()) {
            case ACCENT_CUSTOM:
                return customColor();
            case ACCENT_PROFILE: {
                final int id = KxPublicStyle.ownColor();
                try {
                    final MessagesController.PeerColors colors = MessagesController.getInstance(UserConfig.selectedAccount).peerColors;
                    final MessagesController.PeerColor color = colors != null && id >= 0 ? colors.getColor(id) : null;
                    if (color != null) {
                        return color.getColor1() | 0xFF000000;
                    }
                } catch (Throwable ignore) {
                }
                return DISCORD_BLUE;
            }
            default:
                return DISCORD_BLUE;
        }
    }

    private static float lightness(int c) {
        return (((c >> 16) & 0xFF) + ((c >> 8) & 0xFF) + (c & 0xFF)) / 765f;
    }

    /** The accent made as much lighter or darker as the original value was than Discord blue. */
    private static int shade(int accent, int original) {
        final float d = lightness(original) - lightness(DISCORD_BLUE);
        final int c = d >= 0 ? ColorUtils.blendARGB(accent, 0xFFFFFFFF, Math.min(1f, d * 1.6f))
                : ColorUtils.blendARGB(accent, 0xFF000000, Math.min(1f, -d * 1.6f));
        return (original & 0xFF000000) | (c & 0x00FFFFFF);
    }

    /** The page color: the accent's tint on near-black, or the accent itself, dark enough for white text. */
    private static int page(int accent, int mode) {
        if (mode != BG_FULL) {
            return ColorUtils.blendARGB(0xFF141414, accent | 0xFF000000, 0.16f);
        }
        final float r = (accent >> 16) & 0xFF, g = (accent >> 8) & 0xFF, b = accent & 0xFF;
        final float luma = Math.max(0.01f, (0.2126f * r + 0.7152f * g + 0.0722f * b) / 255f);
        final float k = Math.min(0.6f, 0.2f / luma);
        return 0xFF000000 | ((int) (r * k) << 16) | ((int) (g * k) << 8) | (int) (b * k);
    }

    /** Version 1.1 tinted the background only when asked: the accent chosen there now colors the interface too. */
    /** "Color of the day": a new accent from the palette every day. */
    public static boolean dailyColor() {
        return ApplicationLoader.applicationContext != null && prefs().getBoolean("daily_color", false);
    }

    public static void setDailyColor(boolean value) {
        prefs().edit().putBoolean("daily_color", value).putInt("daily_day", 0).apply();
        if (value) {
            applyDailyColorIfNeeded();
        }
    }

    /** Today's color: the same for everybody on a given day, one of the first 18 (bright) colors of the palette. */
    public static int colorOfTheDay() {
        final java.util.Calendar c = java.util.Calendar.getInstance();
        final int day = c.get(java.util.Calendar.YEAR) * 400 + c.get(java.util.Calendar.DAY_OF_YEAR);
        return PALETTE[(day * 7) % 18];
    }

    /** At start: "Color of the day" and "Black at night". */
    public static void applyDailyColorIfNeeded() {
        final boolean nightChanged = nightBlackChange();
        if (!dailyColor()) {
            if (nightChanged) {
                applyIfKxTheme();
            }
            return;
        }
        final java.util.Calendar c = java.util.Calendar.getInstance();
        final int today = c.get(java.util.Calendar.YEAR) * 1000 + c.get(java.util.Calendar.DAY_OF_YEAR);
        if (prefs().getInt("daily_day", 0) == today) {
            if (nightChanged) {
                applyIfKxTheme();
            }
            return;
        }
        prefs().edit().putInt("daily_day", today).putInt("accent_mode", ACCENT_CUSTOM).putInt("accent_color", colorOfTheDay()).apply();
        applyIfKxTheme();
    }

    /** Rebuilds the kx7 theme only while it is in use: a theme picked in Appearance stays. */
    private static void applyIfKxTheme() {
        final Theme.ThemeInfo active = Theme.getActiveTheme();
        if (active != null && KxDiscord.THEME_NAME.equals(active.name)) {
            apply();
        }
    }

    public static void refreshAfterUpdate() {
        applyDailyColorIfNeeded();
        if (prefs().getInt("theme_version", 1) >= 2) {
            return;
        }
        prefs().edit().putInt("theme_version", 2).apply();
        final Theme.ThemeInfo active = Theme.getActiveTheme();
        if (isCustomized() && active != null && KxDiscord.THEME_NAME.equals(active.name)) {
            apply();
        }
    }

    /** A dark grey of the theme (backgrounds, panels), recolored for the chosen background. */
    private static int background(int value, int accent, int mode) {
        final int a = value >>> 24;
        final int r = (value >> 16) & 0xFF, g = (value >> 8) & 0xFF, b = value & 0xFF;
        if (a < 0xF0 || Math.max(r, Math.max(g, b)) - Math.min(r, Math.min(g, b)) > 24 || lightness(value) > 0.25f) {
            return value;
        }
        if (mode == BG_BLACK) {
            final float k = 0.45f;
            return 0xFF000000 | ((int) (r * k) << 16) | ((int) (g * k) << 8) | (int) (b * k);
        }
        // the page in the accent's color; the other greys stay as much lighter or darker than it as they were
        final int page = page(accent, mode);
        final float d = lightness(value) - lightness(DISCORD_PAGE);
        return (d >= 0 ? ColorUtils.blendARGB(page, 0xFFFFFFFF, Math.min(1f, d))
                : ColorUtils.blendARGB(page, 0xFF000000, Math.min(1f, -d * 4f))) | 0xFF000000;
    }

    /** An opaque middle grey: secondary text and icons. */
    private static boolean isGreyText(int value) {
        final int r = (value >> 16) & 0xFF, g = (value >> 8) & 0xFF, b = value & 0xFF;
        final float l = lightness(value);
        return value >>> 24 == 0xFF && Math.max(r, Math.max(g, b)) - Math.min(r, Math.min(g, b)) <= 24 && l > 0.25f && l < 0.65f;
    }

    /** Builds the recolored theme and makes it the current day and night theme. */
    public static void apply() {
        try {
            final int accent = accent();
            final int bg = background();
            final int saved = savedIcon();
            // buttons, links and names: lighter on a page of the accent's own color, where they would not be seen
            final int control = bg == BG_FULL ? ColorUtils.blendARGB(accent, 0xFFFFFFFF, 0.45f) : accent;
            // grey text would fade on such a page
            final int page = page(accent, bg);
            final File file = new File(ApplicationLoader.applicationContext.getCacheDir(), KxDiscord.THEME_NAME + ".attheme");
            final StringBuilder out = new StringBuilder();
            try (BufferedReader in = new BufferedReader(new InputStreamReader(
                    ApplicationLoader.applicationContext.getAssets().open("kx7_discord.attheme"), StandardCharsets.UTF_8))) {
                String line;
                while ((line = in.readLine()) != null) {
                    final int eq = line.indexOf('=');
                    if (eq <= 0) {
                        out.append(line).append('\n');
                        continue;
                    }
                    final String key = line.substring(0, eq);
                    int value;
                    try {
                        value = Integer.parseInt(line.substring(eq + 1).trim());
                    } catch (NumberFormatException e) {
                        out.append(line).append('\n');
                        continue;
                    }
                    if (key.equals("avatar_backgroundSaved") || key.equals("avatar_background2Saved")) {
                        if (saved == SAVED_BLACK) {
                            value = key.equals("avatar_backgroundSaved") ? 0xFF2B2B2B : 0xFF000000;
                        } else if (saved == SAVED_ACCENT) {
                            value = key.equals("avatar_backgroundSaved") ? shade(accent, 0xFF7984FC) : shade(accent, 0xFF3F4BD0);
                        }
                    } else {
                        boolean isAccent = false;
                        for (int v : ACCENT_VALUES) {
                            if ((value | 0xFF000000) == v) {
                                isAccent = true;
                                break;
                            }
                        }
                        if (isAccent) {
                            value = shade(control, value);
                        } else if (bg != BG_DISCORD) {
                            final int before = value;
                            value = background(value, accent, bg);
                            if (bg == BG_FULL && value == before && isGreyText(value)) {
                                value = ColorUtils.blendARGB(page, 0xFFFFFFFF, 0.65f);
                            }
                        }
                    }
                    out.append(key).append('=').append(value).append('\n');
                }
            }
            try (FileOutputStream os = new FileOutputStream(file)) {
                os.write(out.toString().getBytes(StandardCharsets.UTF_8));
            }
            final Theme.ThemeInfo info = Theme.applyThemeFile(file, KxDiscord.THEME_NAME, null, false);
            if (info != null) {
                Theme.setCurrentNightTheme(info);
                Theme.saveAutoNightThemeConfig();
            }
        } catch (Throwable e) {
            FileLog.e(e);
        }
    }

    // ---- gradients that move with the music ----

    private static volatile float level;
    private static volatile long levelTime;
    private static float phase;
    private static long phaseTime;

    /** Telegram's music visualizer data (0..1 values): kept as one smoothed loudness. */
    public static void onAudio(boolean playing, float[] values) {
        float sum = 0;
        if (playing && values != null) {
            for (float v : values) {
                sum += v;
            }
            sum /= Math.max(1, values.length);
        }
        level = level * 0.6f + Math.min(1f, sum * 1.5f) * 0.4f;
        levelTime = SystemClock.elapsedRealtime();
    }

    /** Music is playing loud enough to move gradients now. */
    public static boolean isPulsing() {
        return musicReactive() && SystemClock.elapsedRealtime() - levelTime < 500 && level > 0.02f;
    }

    /** How far gradients are shifted (0..1, wraps): it runs faster when the music is louder. */
    public static float phase() {
        final long now = SystemClock.elapsedRealtime();
        if (phaseTime != 0 && isPulsing()) {
            phase = (phase + (now - phaseTime) / 1000f * (0.15f + level * 1.6f)) % 1f;
        }
        phaseTime = now;
        return phase;
    }

    /** The loudness now, 0..1 (0 when the music stops or the option is off). */
    public static float level() {
        return isPulsing() ? level : 0f;
    }
}
