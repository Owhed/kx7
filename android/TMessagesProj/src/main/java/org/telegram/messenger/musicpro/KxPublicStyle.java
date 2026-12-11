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
 * Byte 0: name gradient (KxStyle preset index). Byte 1: reserved (0).
 */
public final class KxPublicStyle {

    private static final char[] DIGITS = {'​', '‌', '‍', '⁠'};
    private static final String PREFIX = "‍‌‍‌";
    private static final int PAYLOAD_CHARS = 8;

    private static final String PREFS = "musicpro";
    private static final String KEY_SHARE = "kx_public_share";
    private static final String KEY_GRADIENT = "kx_public_gradient";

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

    static String encode(int gradient) {
        final StringBuilder sb = new StringBuilder(PREFIX);
        final int[] bytes = {gradient & 0xFF, 0};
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
            while (end < about.length() && end < at + PREFIX.length() + PAYLOAD_CHARS && digit(about.charAt(end)) >= 0) {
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
        return isSharing() ? visible + encode(ownGradient()) : visible;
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
                shader = new LinearGradient(0, 0, width, 0, colors, null, Shader.TileMode.CLAMP);
            }
            tp.setShader(shader);
        }
    }

    // ---- writing your own bio ----

    /** Turns sharing on or off and writes the bio. onDone gets null on success or an error text. */
    public static void setSharing(int account, boolean share, int gradient, Utilities.Callback<String> onDone) {
        prefs().edit().putBoolean(KEY_SHARE, share).putInt(KEY_GRADIENT, gradient).apply();
        KxStyle.version++;
        writeBio(account, onDone);
    }

    /** Once per app start: puts the hidden style back if the bio was edited elsewhere (another app or device). */
    public static void ensureOnStart(int account) {
        if (checkedThisSession || !isSharing() || !UserConfig.getInstance(account).isClientActivated()) {
            return;
        }
        checkedThisSession = true;
        writeBio(account, null);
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
