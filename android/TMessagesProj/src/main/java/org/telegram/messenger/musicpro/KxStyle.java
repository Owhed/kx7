package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffColorFilter;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;
import android.text.TextUtils;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.R;
import org.telegram.tlgen.*;

/**
 * Local "Nitro"-style looks: what the chat list title shows (kx7 logo, Telegram's logo or your own text) and the
 * gradient its text is drawn with. Everything here is stored on this phone only; nobody else sees it.
 */
public final class KxStyle {

    public static final int TITLE_LOGO_KX7 = 0;
    public static final int TITLE_TEXT = 1;
    public static final int TITLE_LOGO_TELEGRAM = 2;
    /** "Good morning, Name": the greeting changes with the time of day, in the title's gradient and font. */
    public static final int TITLE_GREETING = 3;

    public static final int MAX_TITLE_LENGTH = 24;

    /** Gradient presets for the title text; 0 is the plain theme color. */
    public static final String[][] GRADIENT_NAMES = {
            {"Plain", "Обычный"},
            {"Sunset", "Закат"},
            {"Aurora", "Аврора"},
            {"Ocean", "Океан"},
            {"Neon", "Неон"},
            {"Gold", "Золото"},
            {"Rainbow", "Радуга"},
            {"Cyberpunk", "Киберпанк"},
            {"Fire", "Огонь"},
            {"Ice", "Лёд"},
            {"Sakura", "Сакура"},
            {"Toxic", "Токсик"},
            {"Royal", "Королевский"},
            {"Lavender", "Лаванда"},
            {"Mint", "Мята"},
            {"Galaxy", "Галактика"},
            {"Cotton candy", "Сладкая вата"},
            {"Blood moon", "Кровавая луна"},
            {"Electric", "Электрик"},
            {"Chrome", "Хром"},
            {"Peach", "Персик"},
    };
    private static final int[][] GRADIENTS = {
            null,
            {0xFFFF5F6D, 0xFFFFC371},
            {0xFF00C9A7, 0xFF845EC2},
            {0xFF2193B0, 0xFF6DD5ED},
            {0xFFF72585, 0xFF4CC9F0},
            {0xFFF7971E, 0xFFFFD200},
            {0xFFFF4D4D, 0xFFFFB84D, 0xFF4DFF88, 0xFF4DA6FF, 0xFFB84DFF},
            {0xFFFF2A6D, 0xFF05D9E8},
            {0xFFFF0000, 0xFFFFA500, 0xFFFFE000},
            {0xFFA1C4FD, 0xFFE0F7FF, 0xFF6DD5ED},
            {0xFFFFB7C5, 0xFFFF6F91},
            {0xFF39FF14, 0xFFB8FF00},
            {0xFF7F00FF, 0xFFE100FF, 0xFFFFD700},
            {0xFFC471F5, 0xFFFA71CD},
            {0xFF43E97B, 0xFF38F9D7},
            {0xFF3A1C71, 0xFFD76D77, 0xFFFFAF7B},
            {0xFFFF9FF3, 0xFF74B9FF},
            {0xFF8E0E00, 0xFFFF4B2B},
            {0xFF0072FF, 0xFF00F2FE},
            {0xFF8E9EAB, 0xFFFFFFFF, 0xFF8E9EAB},
            {0xFFFFECD2, 0xFFFC8F6A},
    };

    /** Four-color chat wallpapers, opened in Telegram's own preview where they are applied. */
    public static final String[][] WALLPAPER_NAMES = {
            {"Sunset", "Закат"},
            {"Aurora", "Аврора"},
            {"Ocean", "Океан"},
            {"Neon", "Неон"},
            {"Midnight", "Полночь"},
            {"Mint", "Мята"},
            {"Lava", "Лава"},
            {"Sakura", "Сакура"},
            {"Forest", "Лес"},
            {"Cyberpunk", "Киберпанк"},
            {"Peach", "Персик"},
            {"Deep space", "Космос"},
            {"Lavender", "Лаванда"},
            {"Cherry", "Вишня"},
            {"Coffee", "Кофе"},
            {"Turquoise", "Бирюза"},
            {"Graphite", "Графит"},
            {"Cotton candy", "Сладкая вата"},
            {"Autumn", "Осень"},
            {"Northern night", "Северная ночь"},
    };
    public static final int[][] WALLPAPERS = {
            {0xFFFF5F6D, 0xFFFFC371, 0xFFFF8A65, 0xFFD9488B},
            {0xFF00C9A7, 0xFF845EC2, 0xFF4FFBDF, 0xFF2C73D2},
            {0xFF0F2027, 0xFF2C5364, 0xFF2193B0, 0xFF6DD5ED},
            {0xFFF72585, 0xFF7209B7, 0xFF3A0CA3, 0xFF4CC9F0},
            {0xFF141E30, 0xFF243B55, 0xFF3A1C71, 0xFF0F0C29},
            {0xFFA8E6CF, 0xFFDCEDC1, 0xFF88D8B0, 0xFFC1F0DC},
            {0xFF7A0000, 0xFFFF4500, 0xFFB31217, 0xFFFF8C00},
            {0xFFFFD1DC, 0xFFFFB7C5, 0xFFF8C8DC, 0xFFFFE4E1},
            {0xFF0B3D20, 0xFF2D6A4F, 0xFF1B4332, 0xFF52B788},
            {0xFF1A0033, 0xFFFF2A6D, 0xFF05D9E8, 0xFF7B2CBF},
            {0xFFFFDAB9, 0xFFFFB38A, 0xFFFFCBA4, 0xFFFF9A76},
            {0xFF000814, 0xFF001D3D, 0xFF3C096C, 0xFF10002B},
            {0xFFE0C3FC, 0xFF8EC5FC, 0xFFC2B2F0, 0xFFF3D9FA},
            {0xFF4A0010, 0xFFE11D48, 0xFF7F1D3A, 0xFFFB7185},
            {0xFF3E2723, 0xFF6D4C41, 0xFF8B5E3C, 0xFF4E342E},
            {0xFF083344, 0xFF06B6D4, 0xFF0E7490, 0xFF67E8F9},
            {0xFF1A1A1E, 0xFF2B2D31, 0xFF232428, 0xFF3A3C42},
            {0xFFFF9FF3, 0xFF74B9FF, 0xFFFDCBF1, 0xFFA1C4FD},
            {0xFF7C2D12, 0xFFEA580C, 0xFFB45309, 0xFFFBBF24},
            {0xFF021B2B, 0xFF065F46, 0xFF134E4A, 0xFF1E3A8A},
    };

    private static final String PREFS = "musicpro";
    private static final String KEY_TITLE_MODE = "kx_title_mode";
    private static final String KEY_TITLE_TEXT = "kx_title_text";
    private static final String KEY_TITLE_GRADIENT = "kx_title_gradient";

    /** Bumped on every change, so open screens know to rebuild their title. */
    public static int version;

    private KxStyle() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static int titleMode() {
        final int mode = prefs().getInt(KEY_TITLE_MODE, TITLE_LOGO_KX7);
        return mode >= TITLE_LOGO_KX7 && mode <= TITLE_GREETING ? mode : TITLE_LOGO_KX7;
    }

    public static void setTitleMode(int mode) {
        prefs().edit().putInt(KEY_TITLE_MODE, mode).apply();
        version++;
    }

    public static String titleText() {
        final String text = prefs().getString(KEY_TITLE_TEXT, null);
        return TextUtils.isEmpty(text) ? "kx7" : text;
    }

    public static void setTitleText(String text) {
        String value = text == null ? "" : text.replace('\n', ' ').trim();
        if (value.length() > MAX_TITLE_LENGTH) {
            value = value.substring(0, MAX_TITLE_LENGTH);
        }
        prefs().edit().putString(KEY_TITLE_TEXT, value).apply();
        version++;
    }

    public static int titleGradient() {
        final int g = prefs().getInt(KEY_TITLE_GRADIENT, 0);
        return g >= 0 && g < GRADIENTS.length ? g : 0;
    }

    public static void setTitleGradient(int index) {
        prefs().edit().putInt(KEY_TITLE_GRADIENT, index).apply();
        version++;
    }

    public static final String[][] FONT_NAMES = {
            {"Bold", "Жирный"}, {"Serif", "С засечками"}, {"Monospace", "Моноширинный"},
            {"Condensed", "Узкий"}, {"Italic", "Курсив"}, {"Thin", "Тонкий"},
            {"Extra bold", "Очень жирный"}, {"Handwritten", "Рукописный"}, {"Playful", "Игривый"}, {"Small caps", "Капитель"},
    };

    public static int titleFont() {
        final int f = prefs().getInt("title_font", 0);
        return f >= 0 && f < FONT_NAMES.length ? f : 0;
    }

    public static void setTitleFont(int index) {
        prefs().edit().putInt("title_font", index).apply();
        version++;
    }

    public static String fontName(int index) {
        return MusicProText.t(FONT_NAMES[index][0], FONT_NAMES[index][1]);
    }

    public static android.graphics.Typeface fontTypeface(int index) {
        switch (index) {
            case 1:
                return android.graphics.Typeface.create("serif", android.graphics.Typeface.BOLD);
            case 2:
                return android.graphics.Typeface.create("monospace", android.graphics.Typeface.BOLD);
            case 3:
                return android.graphics.Typeface.create("sans-serif-condensed", android.graphics.Typeface.BOLD);
            case 4:
                return android.graphics.Typeface.create("sans-serif", android.graphics.Typeface.BOLD_ITALIC);
            case 5:
                return android.graphics.Typeface.create("sans-serif-light", android.graphics.Typeface.NORMAL);
            case 6:
                return android.graphics.Typeface.create("sans-serif-black", android.graphics.Typeface.NORMAL);
            case 7:
                return android.graphics.Typeface.create("cursive", android.graphics.Typeface.BOLD);
            case 8:
                return android.graphics.Typeface.create("casual", android.graphics.Typeface.BOLD);
            case 9:
                return android.graphics.Typeface.create("sans-serif-smallcaps", android.graphics.Typeface.BOLD);
            default:
                return AndroidUtilities.bold();
        }
    }

    /** Colors of a gradient preset, or null for the plain style or an unknown index. */
    public static int[] gradientColors(int index) {
        return index > 0 && index < GRADIENTS.length ? GRADIENTS[index] : null;
    }

    public static String gradientName(int index) {
        return MusicProText.t(GRADIENT_NAMES[index][0], GRADIENT_NAMES[index][1]);
    }

    private static int greetingBucket = -1;

    /** {@link #version}, moved on when the greeting title changes with the time of day (read when the chat list shows). */
    public static int currentVersion() {
        if (titleMode() == TITLE_GREETING) {
            final int hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY);
            final int bucket = hour >= 5 && hour < 12 ? 0 : hour >= 12 && hour < 18 ? 1 : hour >= 18 && hour < 23 ? 2 : 3;
            if (bucket != greetingBucket) {
                if (greetingBucket != -1) {
                    version++;
                }
                greetingBucket = bucket;
            }
        }
        return version;
    }

    /** "Good morning, Name" by the hour, with the first name of the current account (shortened). */
    public static String greeting() {
        final int hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY);
        final String hello = hour >= 5 && hour < 12 ? MusicProText.t("Good morning", "Доброе утро")
                : hour >= 12 && hour < 18 ? MusicProText.t("Good afternoon", "Добрый день")
                : hour >= 18 && hour < 23 ? MusicProText.t("Good evening", "Добрый вечер")
                : MusicProText.t("Good night", "Доброй ночи");
        String name = null;
        try {
            final TLGen_User user = org.telegram.messenger.UserConfig.getInstance(org.telegram.messenger.UserConfig.selectedAccount).getCurrentUser();
            name = user == null ? null : user.first_name;
        } catch (Throwable ignore) {
        }
        if (name == null || name.trim().isEmpty()) {
            return hello;
        }
        name = name.trim();
        if (name.length() > 12) {
            name = name.substring(0, 12);
        }
        return hello + ", " + name;
    }

    /** The chat list title: a logo, or the user's text drawn as one picture so both title spots can show it. */
    public static Drawable createTitleDrawable(Context context) {
        final int mode = titleMode();
        if (mode == TITLE_TEXT) {
            final TitleTextDrawable drawable = new TitleTextDrawable(titleText(), GRADIENTS[titleGradient()], fontTypeface(titleFont()));
            return drawable;
        }
        if (mode == TITLE_GREETING) {
            return new TitleTextDrawable(greeting(), GRADIENTS[titleGradient()], fontTypeface(titleFont()));
        }
        return context.getResources().getDrawable(mode == TITLE_LOGO_TELEGRAM ? R.drawable.telegram_logo_2 : R.drawable.kx7_logo).mutate();
    }

    /** Text with a horizontal gradient. The theme's tint applies only to the plain style, so a gradient keeps its colors. */
    public static final class TitleTextDrawable extends Drawable {
        private final String text;
        private final int[] gradient;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final int width;
        private final int height;
        private final float baselineOffset;

        public TitleTextDrawable(String text, int[] gradient) {
            this(text, gradient, AndroidUtilities.bold());
        }

        public TitleTextDrawable(String text, int[] gradient, android.graphics.Typeface typeface) {
            this.text = text;
            this.gradient = gradient;
            paint.setTypeface(typeface);
            paint.setTextSize(AndroidUtilities.dp(20));
            paint.setColor(0xFFFFFFFF);
            final Paint.FontMetrics fm = paint.getFontMetrics();
            width = (int) Math.ceil(paint.measureText(text)) + AndroidUtilities.dp(1);
            height = AndroidUtilities.dp(22);
            baselineOffset = (height - (fm.descent - fm.ascent)) / 2f - fm.ascent;
            if (gradient != null) {
                paint.setShader(new LinearGradient(0, 0, width, 0, gradient, null, Shader.TileMode.MIRROR));
            }
        }

        private boolean moved;

        public boolean hasGradient() {
            return gradient != null;
        }

        @Override
        public void draw(Canvas canvas) {
            canvas.save();
            canvas.translate(getBounds().left, getBounds().top + (getBounds().height() - height) / 2f);
            final boolean pulsing = gradient != null && KxTheme.isPulsing();
            if (gradient != null && (pulsing || moved)) {
                final android.graphics.Matrix m = new android.graphics.Matrix();
                m.setTranslate(pulsing ? KxTheme.phase() * width * 2 : 0, 0);
                paint.getShader().setLocalMatrix(m);
                moved = pulsing;
            }
            canvas.drawText(text, 0, baselineOffset, paint);
            canvas.restore();
            if (pulsing) {
                invalidateSelf();
            }
        }

        @Override
        public void setColorFilter(int color, PorterDuff.Mode mode) {
            if (gradient == null) {
                paint.setColorFilter(new PorterDuffColorFilter(color, mode));
                invalidateSelf();
            }
        }

        @Override
        public void setColorFilter(ColorFilter colorFilter) {
            if (gradient == null) {
                paint.setColorFilter(colorFilter);
                invalidateSelf();
            }
        }

        @Override
        public void setAlpha(int alpha) {
            paint.setAlpha(alpha);
            invalidateSelf();
        }

        @Override
        public int getOpacity() {
            return PixelFormat.TRANSLUCENT;
        }

        @Override
        public int getIntrinsicWidth() {
            return width;
        }

        @Override
        public int getIntrinsicHeight() {
            return height;
        }
    }
}
