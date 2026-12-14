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

/**
 * Local "Nitro"-style looks: what the chat list title shows (kx7 logo, Telegram's logo or your own text) and the
 * gradient its text is drawn with. Everything here is stored on this phone only; nobody else sees it.
 */
public final class KxStyle {

    public static final int TITLE_LOGO_KX7 = 0;
    public static final int TITLE_TEXT = 1;
    public static final int TITLE_LOGO_TELEGRAM = 2;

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
    };
    private static final int[][] GRADIENTS = {
            null,
            {0xFFFF5F6D, 0xFFFFC371},
            {0xFF00C9A7, 0xFF845EC2},
            {0xFF2193B0, 0xFF6DD5ED},
            {0xFFF72585, 0xFF4CC9F0},
            {0xFFF7971E, 0xFFFFD200},
            {0xFFFF4D4D, 0xFFFFB84D, 0xFF4DFF88, 0xFF4DA6FF, 0xFFB84DFF},
    };

    /** Four-color chat wallpapers, opened in Telegram's own preview where they are applied. */
    public static final String[][] WALLPAPER_NAMES = {
            {"Sunset", "Закат"},
            {"Aurora", "Аврора"},
            {"Ocean", "Океан"},
            {"Neon", "Неон"},
            {"Midnight", "Полночь"},
            {"Mint", "Мята"},
    };
    public static final int[][] WALLPAPERS = {
            {0xFFFF5F6D, 0xFFFFC371, 0xFFFF8A65, 0xFFD9488B},
            {0xFF00C9A7, 0xFF845EC2, 0xFF4FFBDF, 0xFF2C73D2},
            {0xFF0F2027, 0xFF2C5364, 0xFF2193B0, 0xFF6DD5ED},
            {0xFFF72585, 0xFF7209B7, 0xFF3A0CA3, 0xFF4CC9F0},
            {0xFF141E30, 0xFF243B55, 0xFF3A1C71, 0xFF0F0C29},
            {0xFFA8E6CF, 0xFFDCEDC1, 0xFF88D8B0, 0xFFC1F0DC},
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
        return mode >= TITLE_LOGO_KX7 && mode <= TITLE_LOGO_TELEGRAM ? mode : TITLE_LOGO_KX7;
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

    /** Colors of a gradient preset, or null for the plain style or an unknown index. */
    public static int[] gradientColors(int index) {
        return index > 0 && index < GRADIENTS.length ? GRADIENTS[index] : null;
    }

    public static String gradientName(int index) {
        return MusicProText.t(GRADIENT_NAMES[index][0], GRADIENT_NAMES[index][1]);
    }

    /** The chat list title: a logo, or the user's text drawn as one picture so both title spots can show it. */
    public static Drawable createTitleDrawable(Context context) {
        final int mode = titleMode();
        if (mode == TITLE_TEXT) {
            return new TitleTextDrawable(titleText(), GRADIENTS[titleGradient()]);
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
            this.text = text;
            this.gradient = gradient;
            paint.setTypeface(AndroidUtilities.bold());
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
