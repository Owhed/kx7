package org.telegram.messenger.musicpro;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.SweepGradient;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.UserConfig;
import org.telegram.tgnet.TLRPC;

import java.util.HashMap;
import java.util.HashSet;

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
    };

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
    };

    public static boolean validFrame(int id) {
        return id > 0 && id < FRAMES.length;
    }

    public static boolean validBanner(int id) {
        return id > 0 && id < BANNERS.length;
    }

    public static String frameName(int id) {
        final String[] n = id >= 0 && id < FRAME_NAMES.length ? FRAME_NAMES[id] : FRAME_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    public static String bannerName(int id) {
        final String[] n = id >= 0 && id < BANNER_NAMES.length ? BANNER_NAMES[id] : BANNER_NAMES[0];
        return MusicProText.t(n[0], n[1]);
    }

    // ---- who has what ----

    private static final HashMap<Long, Object[]> cache = new HashMap<>();

    /** The avatar frame kx7 shows for a user (0 = none): yours for any of your accounts, else from their bio. */
    public static int frameOf(int account, long userId) {
        final int[] d = decorOf(account, userId);
        return d[0];
    }

    /** The profile background kx7 shows for a user (0 = none). */
    public static int bannerOf(int account, long userId) {
        final int[] d = decorOf(account, userId);
        return d[1];
    }

    private static final int[] NONE = {0, 0};

    private static int[] decorOf(int account, long userId) {
        if (userId <= 0) {
            return NONE;
        }
        try {
            for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
                final UserConfig config = UserConfig.getInstance(a);
                if (config.isClientActivated() && config.getClientUserId() == userId) {
                    return new int[]{KxPublicStyle.ownFrame(), KxPublicStyle.ownBanner()};
                }
            }
            final TLRPC.UserFull full = MessagesController.getInstance(account).getUserFull(userId);
            if (full == null) {
                requestFull(account, userId);
                return NONE;
            }
            if (full.about == null) {
                return NONE;
            }
            synchronized (cache) {
                final Object[] cached = cache.get(userId);
                if (cached != null && cached[0] == full.about) {
                    return (int[]) cached[1];
                }
                int frame = KxPublicStyle.decodeByteAt(full.about, 2);
                int banner = KxPublicStyle.decodeByteAt(full.about, 3);
                final int[] d = {validFrame(frame) ? frame : 0, validBanner(banner) ? banner : 0};
                cache.put(userId, new Object[]{full.about, d});
                return d;
            }
        } catch (Exception e) {
            return NONE;
        }
    }

    // ---- loading other people's profiles, a few at a time ----

    private static final HashSet<Long> requested = new HashSet<>();
    private static final java.util.ArrayDeque<long[]> queue = new java.util.ArrayDeque<>();
    private static boolean queueRunning;
    private static boolean refreshPosted;

    /** A user's full profile (with the bio) is not loaded yet: ask for it once per app run, spaced out. */
    private static void requestFull(int account, long userId) {
        synchronized (requested) {
            if (!requested.add(userId) || requested.size() > 2000) {
                return;
            }
            queue.add(new long[]{account, userId});
        }
        AndroidUtilities.runOnUIThread(KxDecor::pump);
    }

    private static void pump() {
        if (queueRunning) {
            return;
        }
        final long[] next;
        synchronized (requested) {
            next = queue.poll();
        }
        if (next == null) {
            return;
        }
        queueRunning = true;
        final int account = (int) next[0];
        final TLRPC.User user = MessagesController.getInstance(account).getUser(next[1]);
        if (user != null && !user.bot && !user.deleted) {
            MessagesController.getInstance(account).loadFullUser(user, 0, false, full -> AndroidUtilities.runOnUIThread(() -> {
                if (full != null && full.about != null && KxPublicStyle.hasMarker(full.about)) {
                    postRefresh(account);
                }
            }));
        }
        AndroidUtilities.runOnUIThread(() -> {
            queueRunning = false;
            pump();
        }, 350);
    }

    private static void postRefresh(int account) {
        if (refreshPosted) {
            return;
        }
        refreshPosted = true;
        AndroidUtilities.runOnUIThread(() -> {
            refreshPosted = false;
            KxStyle.version++;
            NotificationCenter.getInstance(account).postNotificationName(NotificationCenter.updateInterfaces, MessagesController.UPDATE_MASK_AVATAR);
        }, 500);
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
        if (frame != 0) {
            drawFrame(canvas, frame, cx, cy, radius, false, alpha, false);
        }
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
    }

    /** The profile background preset as Telegram's profile color, so the whole profile header follows it. */
    public static MessagesController.PeerColor bannerPeerColor(int banner) {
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
