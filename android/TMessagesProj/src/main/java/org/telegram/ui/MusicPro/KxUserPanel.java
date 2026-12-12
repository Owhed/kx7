package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.R;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.UserObject;
import org.telegram.messenger.musicpro.KxPublicStyle;
import org.telegram.tgnet.TLRPC;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.AvatarDrawable;
import org.telegram.ui.Components.BackupImageView;
import org.telegram.ui.Components.LayoutHelper;

/**
 * Discord's user panel at the bottom of the home screen: your photo with a green dot, your name and your bio as the
 * status line, and a bell for notification settings. Tapping it opens your profile.
 */
@SuppressLint("ViewConstructor")
public class KxUserPanel extends FrameLayout implements NotificationCenter.NotificationCenterDelegate {

    private final int account;
    private final LinearLayout card;
    private final BackupImageView avatarView;
    private final AvatarDrawable avatarDrawable = new AvatarDrawable();
    private final TextView nameView;
    private final TextView statusView;
    private final ImageView bellView;
    private final Paint dotPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dotStroke = new Paint(Paint.ANTI_ALIAS_FLAG);

    public KxUserPanel(Context context, Runnable openProfile, Runnable openNotifications) {
        super(context);
        account = UserConfig.selectedAccount;
        setWillNotDraw(false);

        card = new LinearLayout(context);
        card.setOrientation(LinearLayout.HORIZONTAL);
        card.setGravity(Gravity.CENTER_VERTICAL);
        card.setPadding(dp(10), 0, dp(8), 0);
        card.setOnClickListener(v -> openProfile.run());
        addView(card, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, 64, Gravity.BOTTOM, 12, 0, 12, 8));

        avatarView = new BackupImageView(context);
        avatarView.setRoundRadius(dp(20));
        card.addView(avatarView, LayoutHelper.createLinear(40, 40));

        final LinearLayout texts = new LinearLayout(context);
        texts.setOrientation(LinearLayout.VERTICAL);
        nameView = new TextView(context);
        nameView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 16);
        nameView.setTypeface(AndroidUtilities.bold());
        nameView.setSingleLine();
        nameView.setEllipsize(TextUtils.TruncateAt.END);
        texts.addView(nameView);
        statusView = new TextView(context);
        statusView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
        statusView.setSingleLine();
        statusView.setEllipsize(TextUtils.TruncateAt.END);
        texts.addView(statusView);
        card.addView(texts, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f, 12, 0, 8, 0));

        bellView = new ImageView(context);
        bellView.setScaleType(ImageView.ScaleType.CENTER);
        bellView.setImageResource(R.drawable.msg_notifications);
        bellView.setContentDescription(t("Notifications", "Уведомления"));
        bellView.setOnClickListener(v -> openNotifications.run());
        card.addView(bellView, LayoutHelper.createLinear(44, 44));

        dotPaint.setColor(0xFF23A55A);
        update();
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.userInfoDidLoad);
        NotificationCenter.getGlobalInstance().addObserver(this, NotificationCenter.didSetNewTheme);
        update();
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.userInfoDidLoad);
        NotificationCenter.getGlobalInstance().removeObserver(this, NotificationCenter.didSetNewTheme);
    }

    @Override
    public void didReceivedNotification(int id, int account, Object... args) {
        update();
    }

    public void update() {
        final TLRPC.User user = UserConfig.getInstance(account).getCurrentUser();
        if (user != null) {
            avatarDrawable.setInfo(account, user);
            avatarView.setForUserOrChat(user, avatarDrawable);
            nameView.setText(KxPublicStyle.styleName(account, user.id, UserObject.getUserName(user)));
            final TLRPC.UserFull full = MessagesController.getInstance(account).getUserFull(user.id);
            final String bio = full != null ? KxPublicStyle.strip(full.about).trim() : "";
            statusView.setText(bio.isEmpty() ? t("Online", "В сети") : bio);
        }
        final GradientDrawable bg = new GradientDrawable();
        bg.setColor(Theme.getColor(Theme.key_chat_messagePanelBackground));
        bg.setCornerRadius(dp(18));
        card.setBackground(bg);
        nameView.setTextColor(Theme.getColor(Theme.key_windowBackgroundWhiteBlackText));
        statusView.setTextColor(Theme.getColor(Theme.key_windowBackgroundWhiteGrayText));
        bellView.setColorFilter(Theme.getColor(Theme.key_windowBackgroundWhiteGrayText));
        bellView.setBackground(Theme.createSelectorDrawable(Theme.getColor(Theme.key_listSelector), Theme.RIPPLE_MASK_CIRCLE_20DP));
        dotStroke.setColor(Theme.getColor(Theme.key_chat_messagePanelBackground));
        invalidate();
    }

    @Override
    protected void dispatchDraw(Canvas canvas) {
        super.dispatchDraw(canvas);
        // kx7: your avatar frame
        org.telegram.messenger.musicpro.KxDecor.drawFrameFor(canvas, account, UserConfig.getInstance(account).getClientUserId(),
                card.getLeft() + (avatarView.getLeft() + avatarView.getRight()) / 2f, card.getTop() + (avatarView.getTop() + avatarView.getBottom()) / 2f, avatarView.getWidth() / 2f, 1f);
        // the green "online" dot on the photo, like Discord's status dot
        final float cx = card.getLeft() + avatarView.getRight() - dp(4);
        final float cy = card.getTop() + avatarView.getBottom() - dp(4);
        canvas.drawCircle(cx, cy, dp(7), dotStroke);
        canvas.drawCircle(cx, cy, dp(5), dotPaint);
    }
}
