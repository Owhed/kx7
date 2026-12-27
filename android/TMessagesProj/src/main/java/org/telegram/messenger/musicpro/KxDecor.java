package org.telegram.messenger.musicpro;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.SweepGradient;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.UserConfig;
import org.telegram.tgnet.TLRPC;

import java.util.HashMap;

/**
 * kx7's Discord-like profile decorations that other kx7 users see: an avatar frame (like Discord's avatar decorations)
 * and a profile background (like Discord's profile themes). Both travel in the bio's hidden part with the name style
 * ({@link KxPublicStyle}): byte 2 is the frame, byte 3 the background, 0 meaning none. The same presets, in the same
 * order, are in the iPhone app (KxPublicStyle.swift), so the ids must never be reordered, only appended.
 */
public final class KxDecor {

    private KxDecor() {
    }

    // ---- presets ----

    /** Avatar frames: colors swept around the ring. Index 0 is "none". */
    public static final int[][] FRAMES = {
            null,
            {0xFF5865F2, 0xFF00D4FF, 0xFFB45CFF, 0xFF5865F2},          // 1 neon
            {0xFFFF4D4D, 0xFFFFB84D, 0xFFFFF04D, 0xFF4DFF88, 0xFF4DB8FF, 0xFFB84DFF, 0xFFFF4D4D}, // 2 rainbow
            {0xFFFF3D00, 0xFFFFB300, 0xFFFF6D00, 0xFFFFEA00, 0xFFFF3D00}, // 3 fire
            {0xFF80F0FF, 0xFFFFFFFF, 0xFF4FC3F7, 0xFFE1F5FE, 0xFF80F0FF}, // 4 ice
            {0xFFFFD54F, 0xFFFFF8E1, 0xFFC9A227, 0xFFFFE082, 0xFFFFD54F}, // 5 gold
            {0xFFFF5FA2, 0xFFFFB3D1, 0xFFC86BFA, 0xFFFF5FA2},          // 6 sakura
            {0xFF39FF14, 0xFFB2FF59, 0xFF00E676, 0xFF39FF14},          // 7 toxic
            {0xFF7C4DFF, 0xFF1A1A2E, 0xFFE040FB, 0xFF1A1A2E, 0xFF7C4DFF}, // 8 void
            {0xFFFFFFFF, 0xFFB0B0B0, 0xFFFFFFFF, 0xFF707070, 0xFFFFFFFF}, // 9 silver
            {0xFFF23F43, 0xFF2B0A0B, 0xFFF23F43, 0xFF2B0A0B, 0xFFF23F43}, // 10 blood
            // decorations: a ring with a shape that reaches past the avatar (ORNAMENTS)
            {0xFFFFD54F, 0xFFFFF3C4, 0xFFC9A227, 0xFFFFD54F},          // 11 crown
            {0xFFFF9EC7, 0xFFFFFFFF, 0xFFFF9EC7},                      // 12 cat ears
            {0xFFFFF59D, 0xFFFFFFFF, 0xFFFFF59D},                      // 13 halo
            {0xFFB71C1C, 0xFFFF5252, 0xFF3E0000, 0xFFB71C1C},          // 14 horns
            {0xFF7C4DFF, 0xFF40C4FF, 0xFF7C4DFF},                      // 15 stars
            {0xFFFF3D00, 0xFFFFC400, 0xFFFF6D00, 0xFFFF3D00},          // 16 flames
            {0xFFFF4081, 0xFFFF80AB, 0xFFF50057, 0xFFFF4081},          // 17 hearts
            // kx7 1.3
            {0xFF00F5A0, 0xFF00D9F5, 0xFF7B61FF, 0xFF00F5A0},          // 18 aurora
            {0xFFFF2A6D, 0xFF05D9E8, 0xFFFF2A6D},                      // 19 cyberpunk
            {0xFF0077B6, 0xFF90E0EF, 0xFF00B4D8, 0xFF0077B6},          // 20 ocean
            {0xFFFF0000, 0xFFFF7300, 0xFF7A0000, 0xFFFF0000},          // 21 lava
            {0xFFFFB5E8, 0xFFB5DEFF, 0xFFC5FFB5, 0xFFFFF5B5, 0xFFFFB5E8}, // 22 pastel
            {0xFF000000, 0xFF434343, 0xFF000000, 0xFF8E8E8E, 0xFF000000}, // 23 shadow
            // kx7 1.5: the shapes above in other colors, then plain rings
            {0xFF80D8FF, 0xFFFFFFFF, 0xFF4FC3F7, 0xFF80D8FF},
            {0xFF2B2D31, 0xFF5C5F66, 0xFF111214, 0xFF2B2D31},
            {0xFFFF80AB, 0xFFFFD1E6, 0xFFFF80AB},
            {0xFF4A148C, 0xFFE040FB, 0xFF12005E, 0xFF4A148C},
            {0xFFFFC107, 0xFFFFF8E1, 0xFFFFC107},
            {0xFF2979FF, 0xFF80F0FF, 0xFF00B0FF, 0xFF2979FF},
            {0xFFAA00FF, 0xFFEA80FC, 0xFF7C4DFF, 0xFFAA00FF},
            {0xFF43E97B, 0xFFE0FFF4, 0xFF38F9D7, 0xFF43E97B},
            {0xFFFF5F6D, 0xFFFFC371, 0xFFD9488B, 0xFFFF5F6D},
            {0xFF3A1C71, 0xFFD76D77, 0xFF4CC9F0, 0xFF3A1C71},
    };

    /** The shape a frame adds outside the ring (0 = ring only). */
    private static final int ORN_NONE = 0, ORN_CROWN = 1, ORN_EARS = 2, ORN_HALO = 3, ORN_HORNS = 4, ORN_STARS = 5, ORN_FLAMES = 6, ORN_HEARTS = 7;
    private static final int[] ORNAMENTS = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ORN_CROWN, ORN_EARS, ORN_HALO, ORN_HORNS, ORN_STARS, ORN_FLAMES, ORN_HEARTS,
            0, 0, 0, 0, 0, 0, ORN_CROWN, ORN_EARS, ORN_HALO, ORN_HORNS, ORN_STARS, ORN_FLAMES, ORN_HEARTS};

    public static final String[][] FRAME_NAMES = {
            {"None", "Без рамки"},
            {"Neon", "Неон"},
            {"Rainbow", "Радуга"},
            {"Fire", "Огонь"},
            {"Ice", "Лёд"},
            {"Gold", "Золото"},
            {"Sakura", "Сакура"},
            {"Toxic", "Токсик"},
            {"Void", "Бездна"},
            {"Silver", "Серебро"},
            {"Blood", "Кровь"},
            {"Crown", "Корона"},
            {"Cat ears", "Кошачьи ушки"},
            {"Halo", "Нимб"},
            {"Horns", "Рожки"},
            {"Stars", "Звёзды"},
            {"Flames", "Пламя"},
            {"Hearts", "Сердечки"},
            {"Aurora", "Северное сияние"},
            {"Cyberpunk", "Киберпанк"},
            {"Ocean", "Океан"},
            {"Lava", "Лава"},
            {"Pastel", "Пастель"},
            {"Shadow", "Тень"},
            {"Ice crown", "Ледяная корона"},
            {"Black cat", "Чёрный кот"},
            {"Pink halo", "Розовый нимб"},
            {"Violet horns", "Фиолетовые рожки"},
            {"Golden stars", "Золотые звёзды"},
            {"Blue flames", "Синее пламя"},
            {"Violet hearts", "Фиолетовые сердечки"},
            {"Mint", "Мята"},
            {"Sunset", "Закат"},
            {"Galaxy", "Галактика"},
    };

    /** Profile backgrounds: {edge, center, pattern} of the profile header. Index 0 is "none". */
    public static final int[][] BANNERS = {
            null,
            {0xFF3B3FA8, 0xFF5865F2, 0xFF8C93FF},   // 1 blurple
            {0xFF0F2027, 0xFF2C5364, 0xFF6DD5FA},   // 2 deep sea
            {0xFF41295A, 0xFF8E2DE2, 0xFFE0B3FF},   // 3 purple night
            {0xFF7A1F1F, 0xFFE52D27, 0xFFFFB199},   // 4 crimson
            {0xFF134E2A, 0xFF1DB954, 0xFFB7F5C9},   // 5 emerald
            {0xFF8A2D52, 0xFFFF6FA9, 0xFFFFD1E6},   // 6 pink
            {0xFF7F4A00, 0xFFF7B733, 0xFFFFE6A8},   // 7 sunset gold
            {0xFF0B0B0F, 0xFF2B2D31, 0xFF80848E},   // 8 midnight
            {0xFF0E3A5B, 0xFF00B4DB, 0xFFB3F0FF},   // 9 ocean
            {0xFF3A1C71, 0xFFD76D77, 0xFFFFAF7B},   // 10 dusk
            {0xFF061A2B, 0xFF00A389, 0xFF7BFFD9},   // 11 aurora
            {0xFF1A0033, 0xFFFF2A6D, 0xFF05D9E8},   // 12 cyberpunk
            {0xFF0B2614, 0xFF2D6A4F, 0xFF95D5B2},   // 13 forest
            {0xFF5C2E2E, 0xFFB76E79, 0xFFF7D1CD},   // 14 rose gold
            {0xFF1B3A4B, 0xFF8ECAE6, 0xFFF1FAFF},   // 15 arctic
            {0xFF4A1942, 0xFFC3447A, 0xFFFFC2D9},   // 16 berry
            {0xFF3E2723, 0xFF8B5E3C, 0xFFE8CBA8},   // 17 coffee
            {0xFF2E1065, 0xFF7C3AED, 0xFFC4B5FD},   // 18 amethyst
            {0xFF1A2E05, 0xFF65A30D, 0xFFD9F99D},   // 19 lime
            {0xFF4A0010, 0xFFE11D48, 0xFFFFB3C6},
            {0xFF083344, 0xFF06B6D4, 0xFFA5F3FC},
            {0xFF7C3A1D, 0xFFFB923C, 0xFFFFE4CC},
            {0xFF0B1B4D, 0xFF2563EB, 0xFFBFDBFE},
            {0xFF1E293B, 0xFF64748B, 0xFFCBD5E1},
            {0xFF064E3B, 0xFF34D399, 0xFFD1FAE5},
            {0xFF2E0249, 0xFF9333EA, 0xFFE9D5FF},
            {0xFF1A0000, 0xFF991B1B, 0xFFFCA5A5},
            {0xFF4C3D78, 0xFFB794F4, 0xFFEDE4FF},
            {0xFF001A08, 0xFF0B7A2A, 0xFF39FF14},
    };

    public static final String[][] BANNER_NAMES = {
            {"None", "Без фона"},
            {"Blurple", "Блёрпл"},
            {"Deep sea", "Глубина"},
            {"Purple night", "Фиолетовая ночь"},
            {"Crimson", "Багровый"},
            {"Emerald", "Изумруд"},
            {"Pink", "Розовый"},
            {"Golden sunset", "Золотой закат"},
            {"Midnight", "Полночь"},
            {"Ocean", "Океан"},
            {"Dusk", "Сумерки"},
            {"Aurora", "Северное сияние"},
            {"Cyberpunk", "Киберпанк"},
            {"Forest", "Лес"},
            {"Rose gold", "Розовое золото"},
            {"Arctic", "Арктика"},
            {"Berry", "Ягоды"},
            {"Coffee", "Кофе"},
            {"Amethyst", "Аметист"},
            {"Lime", "Лайм"},
            {"Cherry", "Вишня"},
            {"Turquoise", "Бирюза"},
            {"Peach", "Персик"},
            {"Electric", "Электрик"},
            {"Steel", "Сталь"},
            {"Mint", "Мята"},
            {"Grape", "Виноград"},
            {"Blood moon", "Кровавая луна"},
            {"Lavender", "Лаванда"},
            {"Matrix", "Матрица"},
    };

    /** Profile effects: an animation over the profile header. Index 0 is "none". */
    public static final String[][] EFFECT_NAMES = {
            {"None", "Без эффекта"},
            {"Snow", "Снег"},
            {"Sparkles", "Искры"},
            {"Hearts", "Сердечки"},
            {"Confetti", "Конфетти"},
            {"Embers", "Угольки"},
            {"Petals", "Лепестки"},
            {"Bubbles", "Пузыри"},
            {"Music notes", "Ноты"},
            {"Fireflies", "Светлячки"},
            {"Rain", "Дождь"},
            {"Starry sky", "Звёздное небо"},
            {"Autumn leaves", "Осенние листья"},
            {"Coins", "Монеты"},
            {"Matrix", "Матрица"},
            {"Meteors", "Метеоры"},
    };

    /** Nameplates: a gradient behind your name in chat lists. Index 0 is "none". */
    public static final int[][] NAMEPLATES = {
            null,
            {0xFF5865F2, 0xFFB45CFF},
            {0xFFFF5F6D, 0xFFFFC371},
            {0xFF11998E, 0xFF38EF7D},
            {0xFF2193B0, 0xFF6DD5ED},
            {0xFFEE0979, 0xFFFF6A00},
            {0xFF8E2DE2, 0xFF4A00E0},
            {0xFFF7971E, 0xFFFFD200},
            {0xFFFF9A9E, 0xFFFAD0C4},
            {0xFF00F5A0, 0xFF00D9F5},
            {0xFFFF2A6D, 0xFF05D9E8},
            {0xFFB76E79, 0xFFF7D1CD},
            {0xFF232526, 0xFF414345},
            {0xFFFC466B, 0xFF3F5EFB},
            {0xFFF953C6, 0xFFB91D73},
            {0xFF56AB2F, 0xFFA8E063},
            {0xFFDA4453, 0xFF89216B},
            {0xFF0077B6, 0xFF90E0EF},
            {0xFFE11D48, 0xFFFDA4AF},
            {0xFF003B12, 0xFF39FF14},
            {0xFFB45309, 0xFFFCD34D},
            {0xFF7C3AED, 0xFFDDD6FE},
            {0xFF0072FF, 0xFF00F2FE},
            {0xFF3A1C71, 0xFFD76D77},
            {0xFF8E9EAB, 0xFFEEF2F3},
    };

    public static final String[][] NAMEPLATE_NAMES = {
            {"None", "Без плашки"},
            {"Blurple", "Блёрпл"},
            {"Sunset", "Закат"},
            {"Mint", "Мята"},
            {"Sky", "Небо"},
            {"Lava", "Лава"},
            {"Galaxy", "Галактика"},
            {"Gold", "Золото"},
            {"Peach", "Персик"},
            {"Aurora", "Северное сияние"},
            {"Cyberpunk", "Киберпанк"},
            {"Rose", "Роза"},
            {"Midnight", "Полночь"},
            {"Neon", "Неон"},
            {"Candy", "Конфета"},
            {"Lime", "Лайм"},
            {"Wine", "Вино"},
            {"Ocean", "Океан"},
            {"Cherry", "Вишня"},
            {"Matrix", "Матрица"},
            {"Honey", "Мёд"},
            {"Lavender", "Лаванда"},
            {"Electric", "Электрик"},
            {"Dusk", "Сумерки"},
            {"Silver", "Серебро"},
    };

    /** The profile background "your public photo": the photo Telegram shows as the public profile photo. */
    public static final int BANNER_PHOTO = 255;

    public static boolean validEffect(int id) {
        return id > 0 && id < EFFECT_NAMES.length;
    }

    public static boolean validNameplate(int id) {
        return id > 0 && id < NAMEPLATES.length;
    }

    public static String effectName(int id) {
        final String[] n = id >= 0 && id < EFFECT_NAMES.length ? EFFECT_NAMES[id] : EFFECT_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    public static String nameplateName(int id) {
        final String[] n = id >= 0 && id < NAMEPLATE_NAMES.length ? NAMEPLATE_NAMES[id] : NAMEPLATE_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    public static boolean validFrame(int id) {
        return id > 0 && id < FRAMES.length;
    }

    public static boolean validBanner(int id) {
        return id > 0 && id < BANNERS.length || id == BANNER_PHOTO;
    }

    public static String frameName(int id) {
        final String[] n = id >= 0 && id < FRAME_NAMES.length ? FRAME_NAMES[id] : FRAME_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    public static String bannerName(int id) {
        if (id == BANNER_PHOTO) {
            return MusicProText.t("Your photo", "Своё фото");
        }
        final String[] n = id >= 0 && id < BANNER_NAMES.length ? BANNER_NAMES[id] : BANNER_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    // ---- who has what ----

    private static final android.util.LruCache<Long, Object[]> cache = new android.util.LruCache<>(2000);

    /** The avatar frame kx7 shows for a user (0 = none): yours for any of your accounts, else from their bio. */
    public static int frameOf(int account, long userId) {
        final int[] d = decorOf(account, userId);
        return d[0];
    }

    /** The profile background kx7 shows for a user (0 = none, {@link #BANNER_PHOTO} = their public photo). */
    public static int bannerOf(int account, long userId) {
        final int[] d = decorOf(account, userId);
        return d[1];
    }

    /** The profile effect kx7 shows for a user (0 = none). */
    public static int effectOf(int account, long userId) {
        return decorOf(account, userId)[2];
    }

    /** The nameplate kx7 shows for a user (0 = none). */
    public static int nameplateOf(int account, long userId) {
        return decorOf(account, userId)[3];
    }

    private static final int[] NONE = {0, 0, 0, 0};

    private static int[] decorOf(int account, long userId) {
        if (userId <= 0) {
            return NONE;
        }
        try {
            for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
                final UserConfig config = UserConfig.getInstance(a);
                if (config.isClientActivated() && config.getClientUserId() == userId) {
                    return new int[]{KxPublicStyle.ownFrame(), KxPublicStyle.ownBanner(), KxPublicStyle.ownEffect(), KxPublicStyle.ownNameplate()};
                }
            }
            final TLRPC.UserFull full = MessagesController.getInstance(account).getUserFull(userId);
            final String about = full != null ? full.about : KxProfileLoader.about(userId);
            if (about == null) {
                if (full == null) {
                    KxProfileLoader.request(account, userId);
                }
                return NONE;
            }
            if (about.isEmpty()) {
                return NONE;
            }
            synchronized (cache) {
                final Object[] cached = cache.get(userId);
                if (cached != null && cached[0] == about) {
                    return (int[]) cached[1];
                }
                final int frame = KxPublicStyle.decodeByteAt(about, 2);
                final int banner = KxPublicStyle.decodeByteAt(about, 3);
                final int effect = KxPublicStyle.decodeByteAt(about, 4);
                final int nameplate = KxPublicStyle.decodeByteAt(about, 5);
                final int[] d = {validFrame(frame) ? frame : 0, validBanner(banner) ? banner : 0, validEffect(effect) ? effect : 0, validNameplate(nameplate) ? nameplate : 0};
                cache.put(userId, new Object[]{about, d});
                return d;
            }
        } catch (Exception e) {
            return NONE;
        }
    }

    // ---- drawing ----

    private static final Paint ringPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final Paint glowPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final Paint gapPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final Matrix matrix = new Matrix();
    private static final HashMap<Integer, SweepGradient> shaders = new HashMap<>();

    static {
        ringPaint.setStyle(Paint.Style.STROKE);
        glowPaint.setStyle(Paint.Style.STROKE);
        gapPaint.setStyle(Paint.Style.STROKE);
    }

    /** Draws a user's frame around an avatar of the given center and radius (nothing when they have none). */
    public static void drawFrameFor(Canvas canvas, int account, long userId, float cx, float cy, float radius, float alpha) {
        if (userId <= 0) {
            return;
        }
        final int frame = frameOf(account, userId);
        if (frame != 0 && !drawCachedFrame(canvas, frame, cx, cy, radius, alpha)) {
            drawFrame(canvas, frame, cx, cy, radius, false, alpha, false);
        }
    }

    // ---- still frames as pictures ----

    /** Decorations reach at most this many avatar radiuses from its center (the flames and the tips of the ears: 1.8). */
    private static final float FRAME_REACH = 2f;
    /** Pictures of the frames in lists, by frame and avatar size (about 230 KB for a chat's avatar on a dense screen). */
    private static final android.util.LruCache<Long, android.graphics.Bitmap> framePictures = new android.util.LruCache<Long, android.graphics.Bitmap>(4 * 1024 * 1024) {
        @Override
        protected int sizeOf(Long key, android.graphics.Bitmap value) {
            return value.getByteCount();
        }
    };
    /** How many times a frame was drawn at a size: a picture is made only for sizes that stay, not for an animation's. */
    private static final android.util.LruCache<Long, Integer> frameUses = new android.util.LruCache<>(64);
    private static final Paint picturePaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);

    /**
     * A still frame is up to a dozen gradients and paths; in a chat it is drawn for every sender on every frame of a
     * scroll. So it is drawn once into a picture. Returns false when the caller has to draw it itself.
     */
    private static boolean drawCachedFrame(Canvas canvas, int frame, float cx, float cy, float radius, float alpha) {
        if (!validFrame(frame) || radius <= 0 || alpha < 1f || Thread.currentThread() != android.os.Looper.getMainLooper().getThread()) {
            return false;
        }
        final long key = ((long) frame << 32) | (Float.floatToIntBits(radius) & 0xFFFFFFFFL);
        android.graphics.Bitmap picture = framePictures.get(key);
        if (picture == null) {
            final Integer uses = frameUses.get(key);
            if (uses == null || uses < 3) {
                frameUses.put(key, uses == null ? 1 : uses + 1);
                return false;
            }
            final int half = (int) Math.ceil(radius * FRAME_REACH);
            try {
                picture = android.graphics.Bitmap.createBitmap(half * 2, half * 2, android.graphics.Bitmap.Config.ARGB_8888);
            } catch (OutOfMemoryError e) {
                return false;
            }
            drawFrame(new Canvas(picture), frame, half, half, radius, false, 1f, false);
            picture.prepareToDraw();
            framePictures.put(key, picture);
        }
        canvas.drawBitmap(picture, cx - picture.getWidth() / 2f, cy - picture.getHeight() / 2f, picturePaint);
        return true;
    }

    /**
     * The frame: a ring of the preset's colors swept around the avatar, with a soft glow, sitting just outside the
     * avatar (inside = true keeps it within the radius, for views that clip to the avatar's bounds).
     */
    public static void drawFrame(Canvas canvas, int frame, float cx, float cy, float radius, boolean inside, float alpha, boolean spin) {
        if (!validFrame(frame) || radius <= 0 || alpha <= 0) {
            return;
        }
        final float stroke = Math.max(AndroidUtilities.dp(2), radius * 0.13f);
        final float ringRadius = inside ? radius - stroke / 2f : radius + stroke / 2f + Math.max(1, radius * 0.03f);
        SweepGradient shader = shaders.get(frame);
        if (shader == null) {
            shader = new SweepGradient(0, 0, FRAMES[frame], null);
            shaders.put(frame, shader);
        }
        // spin: slowly turning (the caller redraws every frame), as Discord's decorations move in the profile
        final float angle = spin ? (System.currentTimeMillis() % 6000L) / 6000f * 360f : -90f;
        matrix.reset();
        matrix.postRotate(angle);
        matrix.postTranslate(cx, cy);
        shader.setLocalMatrix(matrix);

        final int a = (int) (255 * Math.min(1f, alpha));
        glowPaint.setShader(shader);
        glowPaint.setStrokeWidth(stroke * 2.2f);
        glowPaint.setAlpha((int) (a * 0.28f));
        canvas.drawCircle(cx, cy, ringRadius, glowPaint);

        ringPaint.setShader(shader);
        ringPaint.setStrokeWidth(stroke);
        ringPaint.setAlpha(a);
        canvas.drawCircle(cx, cy, ringRadius, ringPaint);

        // a thin bright inner line, as decorations have
        gapPaint.setColor(Color.argb((int) (a * 0.55f), 255, 255, 255));
        gapPaint.setStrokeWidth(Math.max(1, stroke * 0.18f));
        canvas.drawCircle(cx, cy, ringRadius - stroke / 2f + gapPaint.getStrokeWidth() / 2f, gapPaint);

        final int ornament = frame < ORNAMENTS.length ? ORNAMENTS[frame] : ORN_NONE;
        if (ornament != ORN_NONE) {
            drawOrnament(canvas, ornament, FRAMES[frame], cx, cy, ringRadius, stroke, a, spin);
        }
    }

    private static final Paint ornFill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final Paint ornStroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final android.graphics.Path path = new android.graphics.Path();

    /** The decoration's shape, drawn around the ring of radius R (the avatar's edge plus the ring). */
    private static void drawOrnament(Canvas canvas, int ornament, int[] colors, float cx, float cy, float R, float stroke, int alpha, boolean spin) {
        final int c0 = colors[0], c1 = colors[Math.min(1, colors.length - 1)], c2 = colors[Math.min(2, colors.length - 1)];
        ornFill.setStyle(Paint.Style.FILL);
        ornFill.setShader(null);
        ornStroke.setStyle(Paint.Style.STROKE);
        ornStroke.setShader(null);
        ornStroke.setStrokeJoin(Paint.Join.ROUND);
        ornStroke.setStrokeCap(Paint.Cap.ROUND);
        final float t = spin ? (System.currentTimeMillis() % 4000L) / 4000f : 0f;
        switch (ornament) {
            case ORN_CROWN: {
                // a three-pointed crown sitting on top, a little tilted, with gems
                canvas.save();
                canvas.rotate(-12, cx, cy);
                final float w = R * 1.05f, h = R * 0.62f, base = cy - R * 0.86f;
                path.reset();
                path.moveTo(cx - w / 2, base);
                path.lineTo(cx - w / 2 - w * 0.06f, base - h);
                path.lineTo(cx - w / 4, base - h * 0.55f);
                path.lineTo(cx, base - h * 1.18f);
                path.lineTo(cx + w / 4, base - h * 0.55f);
                path.lineTo(cx + w / 2 + w * 0.06f, base - h);
                path.lineTo(cx + w / 2, base);
                path.close();
                ornFill.setShader(new android.graphics.LinearGradient(cx, base - h, cx, base, c1, c0, android.graphics.Shader.TileMode.CLAMP));
                ornFill.setAlpha(alpha);
                canvas.drawPath(path, ornFill);
                ornStroke.setColor(c2);
                ornStroke.setAlpha(alpha);
                ornStroke.setStrokeWidth(Math.max(1, stroke * 0.35f));
                canvas.drawPath(path, ornStroke);
                ornFill.setShader(null);
                final int[] gems = {0xFFE53935, 0xFF1E88E5, 0xFF43A047};
                for (int i = 0; i < 3; i++) {
                    ornFill.setColor(gems[i]);
                    ornFill.setAlpha(alpha);
                    canvas.drawCircle(cx + (i - 1) * w * 0.3f, base - h * 0.22f, Math.max(2, R * 0.07f), ornFill);
                }
                canvas.restore();
                break;
            }
            case ORN_EARS: {
                for (int side = -1; side <= 1; side += 2) {
                    final double ang = Math.toRadians(-90 + side * 42);
                    final float bx = cx + (float) Math.cos(ang) * R * 0.92f, by = cy + (float) Math.sin(ang) * R * 0.92f;
                    final double tip = Math.toRadians(-90 + side * 30);
                    final float tx = cx + (float) Math.cos(tip) * R * 1.62f, ty = cy + (float) Math.sin(tip) * R * 1.62f;
                    final double a1 = ang - Math.toRadians(24), a2 = ang + Math.toRadians(24);
                    path.reset();
                    path.moveTo(cx + (float) Math.cos(a1) * R * 0.9f, cy + (float) Math.sin(a1) * R * 0.9f);
                    path.lineTo(tx, ty);
                    path.lineTo(cx + (float) Math.cos(a2) * R * 0.9f, cy + (float) Math.sin(a2) * R * 0.9f);
                    path.close();
                    ornFill.setColor(c0);
                    ornFill.setAlpha(alpha);
                    canvas.drawPath(path, ornFill);
                    // the pink inside of the ear
                    path.reset();
                    path.moveTo(bx + (tx - bx) * 0.15f - side * R * 0.08f, by + (ty - by) * 0.15f);
                    path.lineTo(bx + (tx - bx) * 0.75f, by + (ty - by) * 0.75f);
                    path.lineTo(bx + (tx - bx) * 0.15f + side * R * 0.12f, by + (ty - by) * 0.15f + R * 0.06f);
                    path.close();
                    ornFill.setColor(0xFFFF6FA9);
                    ornFill.setAlpha(alpha);
                    canvas.drawPath(path, ornFill);
                }
                break;
            }
            case ORN_HALO: {
                final float hy = cy - R * 1.32f + (float) Math.sin(t * Math.PI * 2) * R * 0.04f;
                final android.graphics.RectF oval = new android.graphics.RectF(cx - R * 0.62f, hy - R * 0.16f, cx + R * 0.62f, hy + R * 0.16f);
                ornStroke.setColor(c0);
                ornStroke.setAlpha((int) (alpha * 0.35f));
                ornStroke.setStrokeWidth(stroke * 2.4f);
                canvas.drawOval(oval, ornStroke);
                ornStroke.setColor(c1);
                ornStroke.setAlpha(alpha);
                ornStroke.setStrokeWidth(stroke * 0.9f);
                canvas.drawOval(oval, ornStroke);
                break;
            }
            case ORN_HORNS: {
                for (int side = -1; side <= 1; side += 2) {
                    final double ang = Math.toRadians(-90 + side * 38);
                    final float bx = cx + (float) Math.cos(ang) * R * 0.86f, by = cy + (float) Math.sin(ang) * R * 0.86f;
                    path.reset();
                    path.moveTo(bx - R * 0.2f, by + R * 0.04f);
                    path.quadTo(bx + side * R * 0.05f, by - R * 0.55f, bx + side * R * 0.42f, by - R * 0.72f);
                    path.quadTo(bx + side * R * 0.08f, by - R * 0.3f, bx + R * 0.2f, by + R * 0.04f);
                    path.close();
                    ornFill.setShader(new android.graphics.LinearGradient(bx, by, bx + side * R * 0.42f, by - R * 0.72f, c0, c1, android.graphics.Shader.TileMode.CLAMP));
                    ornFill.setAlpha(alpha);
                    canvas.drawPath(path, ornFill);
                    ornFill.setShader(null);
                }
                break;
            }
            case ORN_STARS: {
                for (int i = 0; i < 6; i++) {
                    final double ang = Math.toRadians(-150 + i * 26 + t * 360) ;
                    final float d = R * (1.18f + 0.1f * (i % 2));
                    final float sx = cx + (float) Math.cos(ang) * d, sy = cy + (float) Math.sin(ang) * d;
                    final float size = R * (i % 2 == 0 ? 0.2f : 0.13f);
                    star(canvas, sx, sy, size, i % 2 == 0 ? c1 : c0, alpha);
                }
                break;
            }
            case ORN_FLAMES: {
                for (int i = 0; i < 9; i++) {
                    final double ang = Math.toRadians(-90 + (i - 4) * 22);
                    final float flick = 1f + 0.15f * (float) Math.sin((t * 2 + i * 0.37f) * Math.PI * 2);
                    final float len = R * (0.42f + 0.18f * (4 - Math.abs(i - 4)) / 4f) * flick;
                    final float bx = cx + (float) Math.cos(ang) * R * 0.95f, by = cy + (float) Math.sin(ang) * R * 0.95f;
                    final float tx = cx + (float) Math.cos(ang) * (R * 0.95f + len), ty = cy + (float) Math.sin(ang) * (R * 0.95f + len);
                    final float nx = (float) -Math.sin(ang) * R * 0.13f, ny = (float) Math.cos(ang) * R * 0.13f;
                    path.reset();
                    path.moveTo(bx + nx, by + ny);
                    path.quadTo((bx + tx) / 2 + nx * 1.2f, (by + ty) / 2 + ny * 1.2f, tx, ty);
                    path.quadTo((bx + tx) / 2 - nx * 1.2f, (by + ty) / 2 - ny * 1.2f, bx - nx, by - ny);
                    path.close();
                    ornFill.setShader(new android.graphics.LinearGradient(bx, by, tx, ty, c1, c0, android.graphics.Shader.TileMode.CLAMP));
                    ornFill.setAlpha(alpha);
                    canvas.drawPath(path, ornFill);
                    ornFill.setShader(null);
                }
                break;
            }
            case ORN_HEARTS: {
                for (int i = 0; i < 5; i++) {
                    final double ang = Math.toRadians(-140 + i * 25);
                    final float bob = (float) Math.sin((t + i * 0.2f) * Math.PI * 2) * R * 0.05f;
                    final float hx = cx + (float) Math.cos(ang) * R * 1.2f, hy = cy + (float) Math.sin(ang) * R * 1.2f + bob;
                    heart(canvas, hx, hy, R * (i == 2 ? 0.26f : 0.18f), i % 2 == 0 ? c0 : c1, alpha);
                }
                break;
            }
        }
    }

    private static void star(Canvas canvas, float x, float y, float size, int color, int alpha) {
        path.reset();
        for (int k = 0; k < 8; k++) {
            final double ang = Math.toRadians(-90 + k * 45);
            final float d = k % 2 == 0 ? size : size * 0.38f;
            final float px = x + (float) Math.cos(ang) * d, py = y + (float) Math.sin(ang) * d;
            if (k == 0) {
                path.moveTo(px, py);
            } else {
                path.lineTo(px, py);
            }
        }
        path.close();
        ornFill.setShader(null);
        ornFill.setColor(color);
        ornFill.setAlpha(alpha);
        canvas.drawPath(path, ornFill);
    }

    private static void heart(Canvas canvas, float x, float y, float size, int color, int alpha) {
        path.reset();
        path.moveTo(x, y + size * 0.9f);
        path.cubicTo(x - size * 1.4f, y - size * 0.1f, x - size * 0.7f, y - size * 1.1f, x, y - size * 0.35f);
        path.cubicTo(x + size * 0.7f, y - size * 1.1f, x + size * 1.4f, y - size * 0.1f, x, y + size * 0.9f);
        path.close();
        ornFill.setShader(null);
        ornFill.setColor(color);
        ornFill.setAlpha(alpha);
        canvas.drawPath(path, ornFill);
    }

    // ---- profile effects ----

    private static final int PARTICLES = 26;

    /** One frame of a profile effect over a w x h area; the caller redraws every frame. */
    public static void drawEffect(Canvas canvas, int effect, float w, float h) {
        if (!validEffect(effect) || w <= 0 || h <= 0) {
            return;
        }
        final float time = (System.currentTimeMillis() % 600000L) / 1000f;
        final float unit = AndroidUtilities.dp(1);
        for (int i = 0; i < PARTICLES; i++) {
            // fixed pseudo-random traits per particle
            final float r1 = frac(i * 0.6180339f + 0.13f), r2 = frac(i * 0.4142135f + 0.71f), r3 = frac(i * 0.7320508f + 0.37f);
            final float speed = 0.05f + r2 * 0.08f; // screen heights per second
            float phase = frac(r1 + time * speed);
            final boolean rising = effect == 5 || effect == 7 || effect == 8; // embers, bubbles and notes go up
            final float y = (rising ? 1f - phase : phase) * (h + 20 * unit) - 10 * unit;
            final float x = r3 * w + (float) Math.sin(time * (0.6f + r1) + i) * 14 * unit;
            final float fade = Math.min(1f, Math.min(phase, 1f - phase) * 6f);
            switch (effect) {
                case 1: // snow
                    ornFill.setShader(null);
                    ornFill.setColor(0xFFFFFFFF);
                    ornFill.setAlpha((int) (200 * fade));
                    canvas.drawCircle(x, y, (1.5f + r2 * 2.5f) * unit, ornFill);
                    break;
                case 2: { // sparkles
                    final float tw = 0.5f + 0.5f * (float) Math.sin(time * 4 + i * 1.7f);
                    star(canvas, x, y, (3 + r2 * 4) * unit * (0.6f + 0.4f * tw), i % 3 == 0 ? 0xFFFFF59D : 0xFFFFFFFF, (int) (230 * fade * tw));
                    break;
                }
                case 3: // hearts
                    heart(canvas, x, y, (4 + r2 * 4) * unit, i % 2 == 0 ? 0xFFFF4081 : 0xFFFF80AB, (int) (220 * fade));
                    break;
                case 4: { // confetti
                    final int[] cs = {0xFF5865F2, 0xFFFFD54F, 0xFFFF4081, 0xFF23A55A, 0xFF40C4FF};
                    ornFill.setShader(null);
                    ornFill.setColor(cs[i % cs.length]);
                    ornFill.setAlpha((int) (235 * fade));
                    canvas.save();
                    canvas.rotate(time * 180 * (r1 - 0.5f) * 2 + i * 40, x, y);
                    canvas.drawRect(x - 3 * unit, y - 1.5f * unit, x + 3 * unit, y + 1.5f * unit, ornFill);
                    canvas.restore();
                    break;
                }
                case 5: // embers
                    ornFill.setShader(null);
                    ornFill.setColor(i % 2 == 0 ? 0xFFFF6D00 : 0xFFFFC400);
                    ornFill.setAlpha((int) (220 * fade));
                    canvas.drawCircle(x, y, (1.2f + r2 * 2f) * unit, ornFill);
                    break;
                case 6: { // petals
                    ornFill.setShader(null);
                    ornFill.setColor(i % 2 == 0 ? 0xFFFFB7C5 : 0xFFFF8FAB);
                    ornFill.setAlpha((int) (220 * fade));
                    canvas.save();
                    canvas.rotate(time * 90 + i * 33, x, y);
                    canvas.drawOval(x - 4 * unit, y - 2 * unit, x + 4 * unit, y + 2 * unit, ornFill);
                    canvas.restore();
                    break;
                }
                case 7: { // bubbles
                    final float radius = (3f + r2 * 5f) * unit;
                    ornStroke.setShader(null);
                    ornStroke.setStyle(Paint.Style.STROKE);
                    ornStroke.setStrokeWidth(1.2f * unit);
                    ornStroke.setColor(i % 2 == 0 ? 0xFF80D8FF : 0xFFFFFFFF);
                    ornStroke.setAlpha((int) (200 * fade));
                    canvas.drawCircle(x, y, radius, ornStroke);
                    ornFill.setShader(null);
                    ornFill.setColor(0xFFFFFFFF);
                    ornFill.setAlpha((int) (150 * fade));
                    canvas.drawCircle(x - radius * 0.35f, y - radius * 0.35f, radius * 0.22f, ornFill);
                    break;
                }
                case 8: { // music notes
                    notePaint.setTextSize((11 + r2 * 8) * unit);
                    notePaint.setColor(i % 3 == 0 ? 0xFFB45CFF : i % 3 == 1 ? 0xFF5865F2 : 0xFFFFFFFF);
                    notePaint.setAlpha((int) (230 * fade));
                    canvas.save();
                    canvas.rotate((float) Math.sin(time * 2 + i) * 15, x, y);
                    canvas.drawText(i % 2 == 0 ? "♪" : "♫", x, y, notePaint);
                    canvas.restore();
                    break;
                }
                case 9: { // fireflies: slow glowing dots that wander and blink
                    final float fx = r3 * w + (float) Math.sin(time * (0.3f + r1 * 0.4f) + i * 2.1f) * 30 * unit;
                    final float fy = r1 * h + (float) Math.cos(time * (0.25f + r2 * 0.4f) + i * 1.3f) * 24 * unit;
                    final float blink = 0.35f + 0.65f * (0.5f + 0.5f * (float) Math.sin(time * (1.5f + r2 * 2f) + i * 2.7f));
                    ornFill.setShader(null);
                    ornFill.setColor(0xFFE6FF5C);
                    ornFill.setAlpha((int) (60 * blink));
                    canvas.drawCircle(fx, fy, (5 + r2 * 3) * unit, ornFill);
                    ornFill.setColor(0xFFFFFFB0);
                    ornFill.setAlpha((int) (235 * blink));
                    canvas.drawCircle(fx, fy, (1.4f + r2 * 1.2f) * unit, ornFill);
                    break;
                }
                case 10: { // rain: fast slanted streaks
                    final float rp = frac(r1 + time * (0.5f + r2 * 0.4f));
                    final float ry = rp * (h + 30 * unit) - 15 * unit;
                    final float rx = r3 * w - rp * 12 * unit;
                    ornStroke.setShader(null);
                    ornStroke.setStyle(Paint.Style.STROKE);
                    ornStroke.setStrokeWidth(1.3f * unit);
                    ornStroke.setColor(0xFFB3E5FC);
                    ornStroke.setAlpha((int) (170 * Math.min(1f, Math.min(rp, 1f - rp) * 8f)));
                    canvas.drawLine(rx, ry, rx - 3 * unit, ry + (9 + r2 * 6) * unit, ornStroke);
                    break;
                }
                case 11: { // starry sky: stars that stay in place and twinkle slowly
                    final float tw = 0.5f + 0.5f * (float) Math.sin(time * (0.8f + r2 * 1.6f) + i * 2.3f);
                    final float sx = r3 * w;
                    final float sy = r1 * h;
                    if (i % 4 == 0) {
                        star(canvas, sx, sy, (3 + r2 * 3) * unit * (0.7f + 0.3f * tw), i % 8 == 0 ? 0xFFBBDEFB : 0xFFFFFFFF, (int) (60 + 190 * tw));
                    } else {
                        ornFill.setShader(null);
                        ornFill.setColor(0xFFFFFFFF);
                        ornFill.setAlpha((int) (40 + 180 * tw));
                        canvas.drawCircle(sx, sy, (0.8f + r2 * 1.1f) * unit, ornFill);
                    }
                    break;
                }
                case 12: { // autumn leaves: pointed leaves that sway and turn as they fall
                    final int[] cs = {0xFFE65100, 0xFFFFB300, 0xFFBF360C, 0xFF8D6E63};
                    final float s = (4 + r2 * 3) * unit;
                    canvas.save();
                    canvas.rotate((float) Math.sin(time * (0.8f + r1) + i) * 60 + i * 47, x, y);
                    path.reset();
                    path.moveTo(x - s, y);
                    path.quadTo(x, y - s * 0.9f, x + s, y);
                    path.quadTo(x, y + s * 0.9f, x - s, y);
                    path.close();
                    ornFill.setShader(null);
                    ornFill.setColor(cs[i % cs.length]);
                    ornFill.setAlpha((int) (225 * fade));
                    canvas.drawPath(path, ornFill);
                    canvas.restore();
                    break;
                }
                case 13: { // coins: gold discs that flip as they fall
                    final float r = (3.5f + r2 * 2.5f) * unit;
                    final float flip = Math.max(0.15f, Math.abs((float) Math.cos(time * (2f + r1 * 2f) + i)));
                    ornFill.setShader(null);
                    ornFill.setColor(0xFFC9A227);
                    ornFill.setAlpha((int) (235 * fade));
                    canvas.drawOval(x - r * flip, y - r, x + r * flip, y + r, ornFill);
                    ornFill.setColor(0xFFFFE082);
                    ornFill.setAlpha((int) (235 * fade));
                    canvas.drawOval(x - r * flip * 0.68f, y - r * 0.68f, x + r * flip * 0.68f, y + r * 0.68f, ornFill);
                    break;
                }
                case 14: { // matrix: short green columns of digits falling straight down
                    final float mp = frac(r1 + time * (0.12f + r2 * 0.14f));
                    final float my = mp * (h + 60 * unit) - 10 * unit;
                    notePaint.setTextSize(11 * unit);
                    for (int k = 0; k < 4; k++) {
                        final int digit = (int) (time * 3 + i * 7 + k * 5) & 1;
                        notePaint.setColor(k == 0 ? 0xFFD9FFD0 : 0xFF39FF14);
                        notePaint.setAlpha(210 - k * 52);
                        canvas.drawText(digit == 0 ? "0" : "1", r3 * w, my - k * 12 * unit, notePaint);
                    }
                    break;
                }
                case 15: { // meteors: a few bright streaks crossing the sky, with pauses between them
                    if (i >= 9) {
                        break;
                    }
                    final float mp = frac(r1 + time * (0.18f + r2 * 0.12f)) * 2.2f;
                    if (mp > 1f) {
                        break;
                    }
                    final float mx = r3 * w * 1.3f - mp * w * 0.5f;
                    final float my = mp * h * 1.1f - 10 * unit;
                    final float len = (16 + r2 * 14) * unit;
                    ornStroke.setShader(null);
                    ornStroke.setStyle(Paint.Style.STROKE);
                    ornStroke.setStrokeWidth(1.4f * unit);
                    ornStroke.setColor(0xFFBBDEFB);
                    ornStroke.setAlpha((int) (150 * (1f - mp)));
                    canvas.drawLine(mx, my, mx + len * 0.6f, my - len, ornStroke);
                    ornFill.setShader(null);
                    ornFill.setColor(0xFFFFFFFF);
                    ornFill.setAlpha((int) (240 * (1f - mp)));
                    canvas.drawCircle(mx, my, 1.6f * unit, ornFill);
                    break;
                }
            }
        }
    }

    private static final android.text.TextPaint notePaint = new android.text.TextPaint(Paint.ANTI_ALIAS_FLAG);

    private static float frac(float v) {
        return v - (float) Math.floor(v);
    }

    // ---- nameplates ----

    private static final Paint plateFill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private static final android.graphics.LinearGradient[] plateShaders = new android.graphics.LinearGradient[NAMEPLATES.length];
    private static final float[] plateLefts = new float[NAMEPLATES.length];
    private static final float[] plateRights = new float[NAMEPLATES.length];

    /** A user's nameplate across a row (a chat list cell): their gradient, fading out to the right. */
    public static void drawNameplateFor(Canvas canvas, int account, long userId, float left, float top, float right, float bottom) {
        if (userId <= 0) {
            return;
        }
        final int plate = nameplateOf(account, userId);
        if (!validNameplate(plate)) {
            return;
        }
        // the rows are equally wide, so one gradient per nameplate serves the whole list
        if (plateShaders[plate] == null || plateLefts[plate] != left || plateRights[plate] != right) {
            final int[] c = NAMEPLATES[plate];
            plateShaders[plate] = new android.graphics.LinearGradient(left, 0, right, 0,
                    new int[]{(c[0] & 0x00FFFFFF) | 0x66000000, (c[1] & 0x00FFFFFF) | 0x33000000, c[1] & 0x00FFFFFF},
                    new float[]{0f, 0.55f, 1f}, android.graphics.Shader.TileMode.CLAMP);
            plateLefts[plate] = left;
            plateRights[plate] = right;
        }
        plateFill.setShader(plateShaders[plate]);
        canvas.drawRect(left, top, right, bottom, plateFill);
    }

    /** The profile background preset as Telegram's profile color, so the whole profile header follows it. */
    public static MessagesController.PeerColor bannerPeerColor(int banner) {
        if (banner == BANNER_PHOTO) {
            banner = 8; // under a photo: the dark "midnight" colors, so the names stay white
        }
        if (!validBanner(banner)) {
            return null;
        }
        // one object per preset: the profile compares colors by identity to decide whether to redraw
        if (bannerColors[banner] == null) {
            final int[] c = BANNERS[banner];
            bannerColors[banner] = MessagesController.PeerColor.fromKx(c[0], c[1], c[2]);
        }
        return bannerColors[banner];
    }

    private static final MessagesController.PeerColor[] bannerColors = new MessagesController.PeerColor[BANNERS.length];
}
