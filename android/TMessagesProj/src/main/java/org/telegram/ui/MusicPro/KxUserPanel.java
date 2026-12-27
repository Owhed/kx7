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
        card.setOnLongClickListener(v -> {
            // kx7: a long press shares the playing song ("Now playing: ...")
            final String track = playingTrack();
            if (track == null) {
                return false;
            }
            final android.content.Intent intent = new android.content.Intent(android.content.Intent.ACTION_SEND);
            intent.setType("text/plain");
            intent.putExtra(android.content.Intent.EXTRA_TEXT, t("Now playing: ", "Сейчас играет: ") + track.substring(track.indexOf(' ') + 1));
            final android.content.Intent chooser = android.content.Intent.createChooser(intent, null);
            chooser.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK);
            v.getContext().startActivity(chooser);
            return true;
        });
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
        avatarView.setOnClickListener(v -> showStatusPicker());
        update();
    }

    /** kx7: a tap on your photo picks the status, like Discord: online or "Do not disturb" (no notifications). */
    private void showStatusPicker() {
        final CharSequence[] labels = {
                "\uD83D\uDFE2 " + t("Online", "В сети"),
                "\u26D4 " + t("Do not disturb for 1 hour", "Не беспокоить 1 час"),
                "\u26D4 " + t("Do not disturb for 8 hours", "Не беспокоить 8 часов"),
                "\u26D4 " + t("Do not disturb until I turn it off", "Не беспокоить, пока не выключу"),
                "\u270F\uFE0F " + t("Set a custom status", "Задать свой статус"),
                "\uD83C\uDF19 " + t("Quiet hours: ", "Тихие часы: ") + quietHoursText(),
        };
        final int[] minutes = {0, 60, 480, Integer.MAX_VALUE};
        final org.telegram.ui.ActionBar.AlertDialog.Builder builder = new org.telegram.ui.ActionBar.AlertDialog.Builder(getContext());
        builder.setTitle(t("Your status", "Ваш статус"));
        builder.setMessage(t("«Do not disturb» hides message notifications on this phone. Others don't see it.", "«Не беспокоить» скрывает уведомления о сообщениях на этом телефоне. Другие этого не видят."));
        builder.setItems(labels, (dialog, which) -> {
            if (which == minutes.length) {
                showCustomStatusEditor();
                return;
            }
            if (which > minutes.length) {
                showQuietHoursPicker();
                return;
            }
            org.telegram.messenger.musicpro.KxDiscord.setDnd(minutes[which]);
            update();
        });
        builder.show();
    }

    private static String quietHoursText() {
        if (!org.telegram.messenger.musicpro.KxDiscord.quietHours()) {
            return t("off", "выкл.");
        }
        return String.format(java.util.Locale.US, "%02d:00–%02d:00", org.telegram.messenger.musicpro.KxDiscord.quietFrom(), org.telegram.messenger.musicpro.KxDiscord.quietTo());
    }

    /** kx7: «Do not disturb» every night by itself. */
    private void showQuietHoursPicker() {
        final int[][] ranges = {{22, 7}, {23, 8}, {0, 9}, {1, 10}};
        final CharSequence[] labels = new CharSequence[ranges.length + 1];
        for (int i = 0; i < ranges.length; i++) {
            labels[i] = String.format(java.util.Locale.US, "%02d:00–%02d:00", ranges[i][0], ranges[i][1]);
        }
        labels[ranges.length] = t("Off", "Выключить");
        final org.telegram.ui.ActionBar.AlertDialog.Builder builder = new org.telegram.ui.ActionBar.AlertDialog.Builder(getContext());
        builder.setTitle(t("Quiet hours", "Тихие часы"));
        builder.setMessage(t("Every night at these hours «Do not disturb» turns on by itself: no message notifications, a red dot.", "Каждую ночь в эти часы сам включается «Не беспокоить»: без уведомлений о сообщениях, точка красная."));
        builder.setItems(labels, (dialog, which) -> {
            if (which < ranges.length) {
                org.telegram.messenger.musicpro.KxDiscord.setQuietHours(true, ranges[which][0], ranges[which][1]);
            } else {
                org.telegram.messenger.musicpro.KxDiscord.setQuietHours(false, org.telegram.messenger.musicpro.KxDiscord.quietFrom(), org.telegram.messenger.musicpro.KxDiscord.quietTo());
            }
            update();
        });
        builder.show();
    }

    /** kx7: your own short status under your name, like Discord's custom status. An empty text clears it. */
    private void showCustomStatusEditor() {
        final Context context = getContext();
        final org.telegram.ui.Components.EditTextBoldCursor editText = new org.telegram.ui.Components.EditTextBoldCursor(context);
        editText.setText(org.telegram.messenger.musicpro.KxDiscord.customStatus());
        editText.setSelection(editText.length());
        editText.setSingleLine(true);
        editText.setHint(t("😎 Listening to music", "😎 Слушаю музыку"));
        editText.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        editText.setFilters(new android.text.InputFilter[]{new android.text.InputFilter.LengthFilter(org.telegram.messenger.musicpro.KxDiscord.MAX_CUSTOM_STATUS)});
        editText.setTextColor(Theme.getColor(Theme.key_dialogTextBlack));
        editText.setHintTextColor(Theme.getColor(Theme.key_dialogTextHint));
        editText.setCursorColor(Theme.getColor(Theme.key_dialogTextBlack));
        editText.setLineColors(Theme.getColor(Theme.key_dialogInputField), Theme.getColor(Theme.key_dialogInputFieldActivated), Theme.getColor(Theme.key_text_RedBold));
        editText.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 18);
        editText.setBackground(null);
        editText.setPadding(0, dp(6), 0, dp(6));
        final FrameLayout container = new FrameLayout(context);
        container.addView(editText, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, 0, 24, 6, 24, 0));
        final org.telegram.ui.ActionBar.AlertDialog.Builder builder = new org.telegram.ui.ActionBar.AlertDialog.Builder(context);
        builder.setTitle(t("Custom status", "Свой статус"));
        builder.setMessage(t("Shown under your name in the bottom panel instead of your bio. Only on this phone.", "Показывается под вашим именем в нижней панели вместо описания. Только на этом телефоне."));
        builder.setView(container);
        builder.setPositiveButton(t("Save", "Сохранить"), (dialog, which) -> {
            org.telegram.messenger.musicpro.KxDiscord.setCustomStatus(editText.getText() == null ? "" : editText.getText().toString());
            update();
        });
        builder.setNeutralButton(t("Clear", "Очистить"), (dialog, which) -> {
            org.telegram.messenger.musicpro.KxDiscord.setCustomStatus("");
            update();
        });
        builder.setNegativeButton(t("Cancel", "Отмена"), null);
        builder.show();
        editText.requestFocus();
        AndroidUtilities.runOnUIThread(() -> AndroidUtilities.showKeyboard(editText), 200);
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.userInfoDidLoad);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.messagePlayingPlayStateChanged);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.messagePlayingDidStart);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.messagePlayingDidReset);
        NotificationCenter.getGlobalInstance().addObserver(this, NotificationCenter.didSetNewTheme);
        update();
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        updateLater.cancel();
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.userInfoDidLoad);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.messagePlayingPlayStateChanged);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.messagePlayingDidStart);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.messagePlayingDidReset);
        NotificationCenter.getGlobalInstance().removeObserver(this, NotificationCenter.didSetNewTheme);
    }

    @Override
    public void didReceivedNotification(int id, int account, Object... args) {
        if (id == NotificationCenter.updateInterfaces) {
            // comes many times a second while a big group is active
            updateLater.request();
            return;
        }
        if (id == NotificationCenter.userInfoDidLoad && args.length > 0 && args[0] instanceof Long
                && (Long) args[0] != UserConfig.getInstance(this.account).getClientUserId()) {
            return; // someone else's profile
        }
        update();
    }

    private final org.telegram.messenger.musicpro.KxThrottle updateLater = new org.telegram.messenger.musicpro.KxThrottle(this::update, 500);

    /** "🎵 Artist — Title" while a song plays (kx7 "Playing track in the bottom panel"), otherwise null. */
    private static String playingTrack() {
        if (!org.telegram.messenger.musicpro.KxDiscord.panelTrack()) {
            return null;
        }
        final org.telegram.messenger.MediaController media = org.telegram.messenger.MediaController.getInstance();
        final org.telegram.messenger.MessageObject playing = media.getPlayingMessageObject();
        if (playing == null || !playing.isMusic() || media.isMessagePaused()) {
            return null;
        }
        final String title = playing.getMusicTitle();
        final String artist = playing.getMusicAuthor();
        final boolean hasArtist = artist != null && !artist.isEmpty() && !artist.equals(org.telegram.messenger.LocaleController.getString(R.string.AudioUnknownArtist));
        return "\uD83C\uDFB5 " + (hasArtist ? artist + " — " : "") + (title == null ? "" : title);
    }

    public void update() {
        final TLRPC.User user = UserConfig.getInstance(account).getCurrentUser();
        if (user != null) {
            avatarDrawable.setInfo(account, user);
            avatarView.setForUserOrChat(user, avatarDrawable);
            nameView.setText(KxPublicStyle.styleName(account, user.id, UserObject.getUserName(user)));
            final TLRPC.UserFull full = MessagesController.getInstance(account).getUserFull(user.id);
            final String bio = full != null ? KxPublicStyle.strip(full.about).trim() : "";
            final String track = playingTrack();
            final String custom = org.telegram.messenger.musicpro.KxDiscord.customStatus();
            statusView.setText(track != null ? track : !custom.isEmpty() ? custom : bio.isEmpty() ? t("Online", "В сети") : bio);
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
        dotPaint.setColor(org.telegram.messenger.musicpro.KxDiscord.dnd() ? 0xFFF23F43 : 0xFF23A55A);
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
