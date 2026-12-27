package org.telegram.messenger.musicpro;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.LinearGradient;
import android.graphics.Shader;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.TextPaint;
import android.text.TextUtils;
import android.text.style.CharacterStyle;
import android.text.style.UpdateAppearance;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tgnet.TLRPC;
import org.telegram.tgnet.tl.TL_account;

/**
 * Looks that other kx7 users see, like Nitro's display name styles. There is no kx7 server, so the style travels in
 * the profile's bio as a short run of invisible characters: {@link #PREFIX} and then 8 characters carrying 2 bytes
 * (4 values per character). Telegram and other apps show nothing; kx7 reads it and draws the name with the gradient
 * in the chat header and the profile.
 *
 * Byte 0: name gradient (KxStyle preset index, 0 = none). Byte 1: profile color + 1 (Telegram's color id, 0 = none).
 * Byte 2: avatar frame, byte 3: profile background, byte 4: profile effect, byte 5: nameplate ({@link KxDecor},
 * 0 = none). Older kx7 wrote only bytes 0 and 1
 * (8 characters); readers take bytes 2 and 3 only when they are there.
 */
public final class KxPublicStyle {

    private static final char[] DIGITS = {'​', '‌', '‍', '⁠'};
    private static final String PREFIX = "‍‌‍‌";
    private static final int PAYLOAD_CHARS = 8;
    private static final int PAYLOAD_CHARS_MAX = 24;

    private static final String PREFS = "musicpro";
    private static final String KEY_SHARE = "kx_public_share";
    private static final String KEY_GRADIENT = "kx_public_gradient";
    private static final String KEY_COLOR = "kx_public_color";
    private static final String KEY_FRAME = "kx_public_frame";
    private static final String KEY_BANNER = "kx_public_banner";
    private static final String KEY_EFFECT = "kx_public_effect";
    private static final String KEY_NAMEPLATE = "kx_public_nameplate";

    private static boolean checkedThisSession;

    private KxPublicStyle() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public static boolean isSharing() {
        return prefs().getBoolean(KEY_SHARE, false);
    }

    public static int ownGradient() {
        final int g = prefs().getInt(KEY_GRADIENT, 1);
        return KxStyle.gradientColors(g) != null ? g : 1;
    }

    // ---- encoding ----

    static String encode(int gradient, int color, int frame, int banner, int effect, int nameplate) {
        final StringBuilder sb = new StringBuilder(PREFIX);
        final int[] bytes = effect > 0 || nameplate > 0
                ? new int[]{gradient & 0xFF, (color + 1) & 0xFF, frame & 0xFF, banner & 0xFF, effect & 0xFF, nameplate & 0xFF}
                : frame > 0 || banner > 0
                ? new int[]{gradient & 0xFF, (color + 1) & 0xFF, frame & 0xFF, banner & 0xFF}
                : new int[]{gradient & 0xFF, (color + 1) & 0xFF};
        for (int b : bytes) {
            for (int shift = 6; shift >= 0; shift -= 2) {
                sb.append(DIGITS[(b >> shift) & 3]);
            }
        }
        return sb.toString();
    }

    private static int digit(char c) {
        for (int i = 0; i < DIGITS.length; i++) {
            if (DIGITS[i] == c) {
                return i;
            }
        }
        return -1;
    }

    /** One byte of the hidden part (0 or 1), or -1 when there is none. */
    private static int decodeByte(String about, int index) {
        if (about == null) {
            return -1;
        }
        final int at = about.lastIndexOf(PREFIX);
        if (at < 0 || about.length() < at + PREFIX.length() + PAYLOAD_CHARS) {
            return -1;
        }
        int value = 0;
        for (int i = 0; i < 4; i++) {
            final int d = digit(about.charAt(at + PREFIX.length() + index * 4 + i));
            if (d < 0) {
                return -1;
            }
            value = (value << 2) | d;
        }
        return value;
    }

    /** Byte {@code index} of the hidden part, or 0 when the bio has none or a shorter one (older kx7). */
    public static int decodeByteAt(String about, int index) {
        if (about == null) {
            return 0;
        }
        final int at = about.lastIndexOf(PREFIX);
        final int start = at + PREFIX.length() + index * 4;
        if (at < 0 || about.length() < start + 4) {
            return 0;
        }
        int value = 0;
        for (int i = 0; i < 4; i++) {
            final int d = digit(about.charAt(start + i));
            if (d < 0) {
                return 0;
            }
            value = (value << 2) | d;
        }
        return value;
    }

    public static boolean hasMarker(String about) {
        return about != null && about.contains(PREFIX);
    }

    /** The profile color id hidden in a bio, or -1. */
    public static int decodeColor(String about) {
        final int value = decodeByte(about, 1);
        return value > 0 ? value - 1 : -1;
    }

    /** The gradient index hidden in a bio, or 0. */
    public static int decodeGradient(String about) {
        if (about == null) {
            return 0;
        }
        final int at = about.lastIndexOf(PREFIX);
        if (at < 0 || about.length() < at + PREFIX.length() + PAYLOAD_CHARS) {
            return 0;
        }
        int value = 0;
        for (int i = 0; i < 4; i++) {
            final int d = digit(about.charAt(at + PREFIX.length() + i));
            if (d < 0) {
                return 0;
            }
            value = (value << 2) | d;
        }
        return KxStyle.gradientColors(value) != null ? value : 0;
    }

    /** The bio without kx7's hidden part. */
    public static String strip(String about) {
        if (about == null) {
            return "";
        }
        int at = about.indexOf(PREFIX);
        while (at >= 0) {
            int end = at + PREFIX.length();
            while (end < about.length() && end < at + PREFIX.length() + PAYLOAD_CHARS_MAX && digit(about.charAt(end)) >= 0) {
                end++;
            }
            about = about.substring(0, at) + about.substring(end);
            at = about.indexOf(PREFIX);
        }
        return about;
    }

    /** The bio to save: the visible text plus the hidden style when sharing is on. */
    public static String withMarker(String visibleAbout) {
        final String visible = strip(visibleAbout);
        final int color = ownColor();
        final int frame = ownFrame();
        final int banner = ownBanner();
        final int effect = ownEffect();
        final int nameplate = ownNameplate();
        return isSharing() || color >= 0 || frame > 0 || banner > 0 || effect > 0 || nameplate > 0
                ? visible + encode(isSharing() ? ownGradient() : 0, color, frame, banner, effect, nameplate) : visible;
    }

    // ---- display ----

    /** The gradient a user shows to kx7 users: from their bio, or your own setting for yourself. */
    public static int gradientOf(int account, long userId) {
        try {
            if (userId == UserConfig.getInstance(account).getClientUserId()) {
                return isSharing() ? ownGradient() : 0;
            }
            final TLRPC.UserFull full = MessagesController.getInstance(account).getUserFull(userId);
            return full != null ? decodeGradient(full.about) : 0;
        } catch (Exception e) {
            return 0;
        }
    }

    public static CharSequence styleName(int account, long userId, CharSequence name) {
        if (TextUtils.isEmpty(name)) {
            return name;
        }
        final int[] colors = KxStyle.gradientColors(gradientOf(account, userId));
        if (colors == null) {
            return name;
        }
        final SpannableStringBuilder sb = new SpannableStringBuilder(name);
        sb.setSpan(new GradientSpan(colors, name.toString()), 0, sb.length(), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        return sb;
    }

    /** Draws its text with a horizontal gradient across the whole name. */
    public static final class GradientSpan extends CharacterStyle implements UpdateAppearance {
        private final int[] colors;
        private final String text;
        private LinearGradient shader;
        private float shaderWidth;

        GradientSpan(int[] colors, String text) {
            this.colors = colors;
            this.text = text;
        }

        @Override
        public void updateDrawState(TextPaint tp) {
            final float width = Math.max(1, tp.measureText(text));
            if (shader == null || shaderWidth != width) {
                shaderWidth = width;
                shader = new LinearGradient(0, 0, width, 0, colors, null, Shader.TileMode.MIRROR);
            }
            // with "gradient with the music" on, the colors run along the name while a song plays
            final android.graphics.Matrix m = new android.graphics.Matrix();
            m.setTranslate(KxTheme.isPulsing() ? KxTheme.phase() * width * 2 : 0, 0);
            shader.setLocalMatrix(m);
            tp.setShader(shader);
        }
    }

    // ---- writing your own bio ----

    // ---- profile color ----

    /** Your avatar frame ({@link KxDecor#FRAMES}), 0 for none. */
    public static int ownFrame() {
        final int f = prefs().getInt(KEY_FRAME, 0);
        return KxDecor.validFrame(f) ? f : 0;
    }

    /** Your profile background ({@link KxDecor#BANNERS}), 0 for none. */
    public static int ownBanner() {
        final int b = prefs().getInt(KEY_BANNER, 0);
        return KxDecor.validBanner(b) ? b : 0;
    }

    /** Your profile effect ({@link KxDecor#EFFECT_NAMES}), 0 for none. */
    public static int ownEffect() {
        final int e = prefs().getInt(KEY_EFFECT, 0);
        return KxDecor.validEffect(e) ? e : 0;
    }

    /** Your nameplate ({@link KxDecor#NAMEPLATES}), 0 for none. */
    public static int ownNameplate() {
        final int n = prefs().getInt(KEY_NAMEPLATE, 0);
        return KxDecor.validNameplate(n) ? n : 0;
    }

    /** Sets your effect and nameplate (pass -1 to keep one) and writes them into the bio for other kx7 users. */
    public static void setEffects(int account, int effect, int nameplate, Utilities.Callback<String> onDone) {
        final SharedPreferences.Editor editor = prefs().edit();
        if (effect >= 0) {
            editor.putInt(KEY_EFFECT, effect);
        }
        if (nameplate >= 0) {
            editor.putInt(KEY_NAMEPLATE, nameplate);
        }
        editor.apply();
        KxStyle.version++;
        NotificationCenter.getInstance(account).postNotificationName(NotificationCenter.updateInterfaces, MessagesController.UPDATE_MASK_AVATAR);
        checkedAccounts.clear();
        writeBio(account, onDone);
        checkedAccounts.add(UserConfig.getInstance(account).getClientUserId());
        ensureOnStart(account);
    }

    /** Sets your frame and background (pass -1 to keep one) and writes them into the bio for other kx7 users. */
    public static void setDecor(int account, int frame, int banner, Utilities.Callback<String> onDone) {
        final SharedPreferences.Editor editor = prefs().edit();
        if (frame >= 0) {
            editor.putInt(KEY_FRAME, frame);
        }
        if (banner >= 0) {
            editor.putInt(KEY_BANNER, banner);
        }
        editor.apply();
        KxStyle.version++;
        NotificationCenter.getInstance(account).postNotificationName(NotificationCenter.updateInterfaces, MessagesController.UPDATE_MASK_AVATAR);
        checkedAccounts.clear();
        writeBio(account, onDone);
        checkedAccounts.add(UserConfig.getInstance(account).getClientUserId());
        ensureOnStart(account);
    }

    /** Your profile color (Telegram's color id), or -1 for none. */
    public static int ownColor() {
        return prefs().getInt(KEY_COLOR, -1);
    }

    private static final android.util.LruCache<Long, Object[]> colorCache = new android.util.LruCache<>(2000);

    /**
     * The profile color kx7 shows for a user: your own choice for yourself, the one hidden in a kx7 user's bio for
     * them, or -1 to keep Telegram's. Called whenever a name or a profile is drawn, so it only reads cached data.
     */
    public static int colorOverride(long userId) {
        try {
            for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
                final UserConfig config = UserConfig.getInstance(a);
                if (config.isClientActivated() && config.getClientUserId() == userId) {
                    return ownColor();
                }
            }
            for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
                if (!UserConfig.getInstance(a).isClientActivated()) {
                    continue;
                }
                final TLRPC.UserFull full = MessagesController.getInstance(a).getUserFull(userId);
                if (full == null || full.about == null) {
                    continue;
                }
                return colorIn(userId, full.about);
            }
            final String about = KxProfileLoader.about(userId);
            if (!TextUtils.isEmpty(about)) {
                return colorIn(userId, about);
            }
        } catch (Exception ignore) {
        }
        return -1;
    }

    private static int colorIn(long userId, String about) {
        final Object[] cached = colorCache.get(userId);
        if (cached != null && cached[0] == about) {
            return (Integer) cached[1];
        }
        final int color = decodeColor(about);
        colorCache.put(userId, new Object[]{about, color});
        return color;
    }

    /**
     * Sets your profile color. Everybody with kx7 sees it (it goes into the bio, like the name style); with Telegram
     * Premium it is also set as your real name and profile color, which every Telegram app shows.
     */
    public static void setProfileColor(int account, int colorId, Utilities.Callback<String> onDone) {
        prefs().edit().putInt(KEY_COLOR, colorId).apply();
        KxStyle.version++;
        if (UserConfig.getInstance(account).isPremium()) {
            for (int i = 0; i < 2; i++) {
                final TL_account.updateColor req = new TL_account.updateColor();
                req.for_profile = i == 1;
                if (colorId >= 0) {
                    final TLRPC.TL_peerColor color = new TLRPC.TL_peerColor();
                    color.flags |= 1;
                    color.color = colorId;
                    req.color = color;
                    req.flags |= 4;
                }
                ConnectionsManager.getInstance(account).sendRequest(req, null);
            }
        }
        checkedAccounts.clear();
        writeBio(account, onDone);
        checkedAccounts.add(UserConfig.getInstance(account).getClientUserId());
        ensureOnStart(account);
    }

    /** Turns sharing on or off and writes the bio. onDone gets null on success or an error text. */
    public static void setSharing(int account, boolean share, int gradient, Utilities.Callback<String> onDone) {
        prefs().edit().putBoolean(KEY_SHARE, share).putInt(KEY_GRADIENT, gradient).apply();
        KxStyle.version++;
        checkedAccounts.clear();
        writeBio(account, onDone);
        checkedAccounts.add(UserConfig.getInstance(account).getClientUserId());
        ensureOnStart(account);
    }

    /** Once per app start: puts the hidden style back if the bio was edited elsewhere (another app or device). */
    private static final java.util.HashSet<Long> checkedAccounts = new java.util.HashSet<>();

    /** Every signed-in account carries the same kx7 style, so each one's bio gets the marker. */
    public static void ensureOnStart(int ignored) {
        if (!isSharing() && ownColor() < 0 && ownFrame() == 0 && ownBanner() == 0 && ownEffect() == 0 && ownNameplate() == 0) {
            return;
        }
        for (int a = 0; a < UserConfig.MAX_ACCOUNT_COUNT; a++) {
            UserConfig config = UserConfig.getInstance(a);
            if (!config.isClientActivated()) {
                continue;
            }
            long id = config.getClientUserId();
            if (checkedAccounts.contains(id)) {
                continue;
            }
            checkedAccounts.add(id);
            writeBio(a, null);
        }
    }

    private static void writeBio(int account, Utilities.Callback<String> onDone) {
        final TLRPC.TL_users_getFullUser get = new TLRPC.TL_users_getFullUser();
        get.id = new TLRPC.TL_inputUserSelf();
        ConnectionsManager.getInstance(account).sendRequest(get, (response, error) -> AndroidUtilities.runOnUIThread(() -> {
            if (!(response instanceof TLRPC.TL_users_userFull) || ((TLRPC.TL_users_userFull) response).full_user == null) {
                finish(onDone, MusicProText.t("Could not load your profile", "Не удалось загрузить профиль"));
                return;
            }
            final TLRPC.UserFull full = ((TLRPC.TL_users_userFull) response).full_user;
            final String current = full.about == null ? "" : full.about;
            final String wanted = withMarker(current);
            if (wanted.equals(current)) {
                finish(onDone, null);
                return;
            }
            final int limit = MessagesController.getInstance(account).getAboutLimit();
            if (wanted.length() > limit) {
                finish(onDone, MusicProText.t(
                        "Your bio is too long: shorten it by " + (wanted.length() - limit) + " characters.",
                        "Описание профиля слишком длинное: сократите его на " + (wanted.length() - limit) + " симв."));
                return;
            }
            final TL_account.updateProfile req = new TL_account.updateProfile();
            req.about = wanted;
            req.flags |= 4;
            ConnectionsManager.getInstance(account).sendRequest(req, (r2, e2) -> AndroidUtilities.runOnUIThread(() -> {
                if (e2 != null) {
                    finish(onDone, MusicProText.t("Telegram did not accept the change: ", "Telegram не принял изменение: ") + e2.text);
                    return;
                }
                final long selfId = UserConfig.getInstance(account).getClientUserId();
                final TLRPC.UserFull cached = MessagesController.getInstance(account).getUserFull(selfId);
                if (cached != null) {
                    cached.about = wanted;
                    NotificationCenter.getInstance(account).postNotificationName(NotificationCenter.userInfoDidLoad, selfId, cached);
                }
                finish(onDone, null);
            }), ConnectionsManager.RequestFlagFailOnServerErrors);
        }));
    }

    private static void finish(Utilities.Callback<String> onDone, String error) {
        if (error != null) {
            FileLog.d("kx7 public style: " + error);
        }
        if (onDone != null) {
            onDone.run(error);
        }
    }
}
