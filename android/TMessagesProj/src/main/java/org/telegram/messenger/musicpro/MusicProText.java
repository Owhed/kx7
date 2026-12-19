package org.telegram.messenger.musicpro;

import org.telegram.messenger.LocaleController;

import java.util.Locale;

/** Texts of the MusicPro screens, in Russian or English depending on the app language. */
public final class MusicProText {

    private MusicProText() {
    }

    /** kx7's language: 0 as Telegram's, 1 English, 2 Russian. */
    public static int languageChoice() {
        try {
            return org.telegram.messenger.ApplicationLoader.applicationContext.getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE).getInt("kx_language", 0);
        } catch (Throwable ignore) {
            return 0;
        }
    }

    public static void setLanguageChoice(int value) {
        org.telegram.messenger.ApplicationLoader.applicationContext.getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE).edit().putInt("kx_language", value).apply();
    }

    public static String languageName(int value) {
        switch (value) {
            case 1:
                return "English";
            case 2:
                return "Русский";
            default:
                return t("As in Telegram", "Как в Telegram");
        }
    }

    public static boolean isRussian() {
        final int choice = languageChoice();
        if (choice == 1) {
            return false;
        } else if (choice == 2) {
            return true;
        }
        // "As in Telegram": go by the language of the texts Telegram actually shows, so kx7's screens never
        // come out in Russian next to an English Telegram (and the other way round).
        try {
            final String shown = LocaleController.getString(org.telegram.messenger.R.string.LanguageCode);
            if (shown != null && !shown.isEmpty()) {
                return isRussianCode(shown);
            }
        } catch (Exception ignore) {
        }
        Locale locale = null;
        try {
            locale = LocaleController.getInstance().getCurrentLocale();
        } catch (Exception ignore) {
        }
        if (locale == null) {
            locale = Locale.getDefault();
        }
        return isRussianCode(locale.getLanguage());
    }

    private static boolean isRussianCode(String code) {
        String lang = code.toLowerCase(Locale.US);
        final int cut = lang.indexOf('_') >= 0 ? lang.indexOf('_') : lang.indexOf('-');
        if (cut > 0) {
            lang = lang.substring(0, cut);
        }
        return "ru".equals(lang) || "uk".equals(lang) || "be".equals(lang) || "kk".equals(lang);
    }

    public static String t(String en, String ru) {
        return isRussian() ? ru : en;
    }

    /** 2 ч 15 мин / 2 h 15 min; under a minute in seconds. */
    public static String duration(long ms) {
        final boolean ru = isRussian();
        final long totalSeconds = Math.max(0, ms / 1000);
        final long hours = totalSeconds / 3600;
        final long minutes = (totalSeconds % 3600) / 60;
        if (hours == 0 && minutes == 0) {
            return totalSeconds + (ru ? " с" : " s");
        }
        if (hours == 0) {
            return minutes + (ru ? " мин" : " min");
        }
        return hours + (ru ? " ч " : " h ") + minutes + (ru ? " мин" : " min");
    }

    /** Hours with one decimal, for the big all-time number. */
    public static String hoursDecimal(long ms) {
        final double hours = ms / 3_600_000d;
        return String.format(Locale.US, hours >= 100 ? "%.0f" : "%.1f", hours).replace('.', isRussian() ? ',' : '.');
    }

    public static String tracks(int count) {
        if (!isRussian()) {
            return count + (count == 1 ? " track" : " tracks");
        }
        final int mod100 = count % 100;
        final int mod10 = count % 10;
        final String word;
        if (mod100 >= 11 && mod100 <= 14) {
            word = "треков";
        } else if (mod10 == 1) {
            word = "трек";
        } else if (mod10 >= 2 && mod10 <= 4) {
            word = "трека";
        } else {
            word = "треков";
        }
        return count + " " + word;
    }

    public static String plays(int count) {
        if (!isRussian()) {
            return count + (count == 1 ? " play" : " plays");
        }
        final int mod100 = count % 100;
        final int mod10 = count % 10;
        final String word;
        if (mod100 >= 11 && mod100 <= 14) {
            word = "прослушиваний";
        } else if (mod10 == 1) {
            word = "прослушивание";
        } else if (mod10 >= 2 && mod10 <= 4) {
            word = "прослушивания";
        } else {
            word = "прослушиваний";
        }
        return count + " " + word;
    }
}
