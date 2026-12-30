package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.TextView;

import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.DialogObject;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.R;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.musicpro.KxDiscord;
import org.telegram.tlgen.*;
import org.telegram.ui.ActionBar.BaseFragment;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.ChatActivity;
import org.telegram.ui.Components.AvatarDrawable;
import org.telegram.ui.Components.BackupImageView;
import org.telegram.ui.Components.LayoutHelper;

import java.util.ArrayList;

/**
 * Discord's server column on the home screen: groups and channels as round icons, newest first, with Discord's white
 * unread pill on the left edge and a red badge for mentions. The personal chats stay in the list next to it. On top, the
 * blurple "messages" button scrolls the list back up.
 */
@SuppressLint("ViewConstructor")
public class KxServerRail extends FrameLayout implements NotificationCenter.NotificationCenterDelegate {

    /** Width of the column in dp: its icons and 12 dp on each side. */
    public static int widthDp() {
        return KxDiscord.railIconDp() + 24;
    }

    private final int iconDp = KxDiscord.railIconDp();

    public interface TopInset {
        int get();
    }

    private final BaseFragment fragment;
    private final int account;
    private final TopInset topInset;
    private final Runnable onHome;
    private final RecyclerView listView;
    private final Adapter adapter = new Adapter();
    private final ArrayList<TLGen_Dialog> chats = new ArrayList<>();

    public KxServerRail(Context context, BaseFragment fragment, TopInset topInset, Runnable onHome) {
        super(context);
        this.fragment = fragment;
        this.account = UserConfig.selectedAccount;
        this.topInset = topInset;
        this.onHome = onHome;
        setWillNotDraw(false);
        setClipChildren(true);

        listView = new RecyclerView(context);
        listView.setLayoutManager(new LinearLayoutManager(context));
        listView.setAdapter(adapter);
        listView.setClipToPadding(false);
        listView.setVerticalScrollBarEnabled(false);
        listView.setItemAnimator(null);
        addView(listView, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.MATCH_PARENT));
        followTop = this::followTopNow;
        reload(true);
    }

    private int currentTop = -1;
    private final Paint backgroundPaint = new Paint();

    /**
     * The column starts under the search field, which moves as the header collapses: follow it before every frame.
     * The icons move with the top; the bottom padding keeps the last ones reachable.
     */
    private android.view.ViewTreeObserver.OnPreDrawListener followTop;

    private boolean followTopNow() {
        final int top = topInset != null ? Math.max(0, topInset.get()) : 0;
        if (top != currentTop) {
            currentTop = top;
            listView.setTranslationY(top);
            listView.setPadding(0, 0, 0, top + dp(88));
            invalidate();
        }
        return true;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        backgroundPaint.setColor(Theme.getColor(Theme.key_windowBackgroundGray));
        canvas.drawRect(0, Math.max(0, currentTop), getWidth(), getHeight(), backgroundPaint);
        super.onDraw(canvas);
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.dialogsNeedReload);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getGlobalInstance().addObserver(this, NotificationCenter.didSetNewTheme);
        getViewTreeObserver().addOnPreDrawListener(followTop);
        reload(true);
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        reloadLater.cancel();
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.dialogsNeedReload);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.updateInterfaces);
        NotificationCenter.getGlobalInstance().removeObserver(this, NotificationCenter.didSetNewTheme);
        getViewTreeObserver().removeOnPreDrawListener(followTop);
    }

    @Override
    public void didReceivedNotification(int id, int account, Object... args) {
        if (id == NotificationCenter.didSetNewTheme) {
            invalidate();
            adapter.notifyDataSetChanged();
            return;
        }
        // mask 0 is an update without details, such as changed notification settings
        final int mask = id == NotificationCenter.updateInterfaces && args.length > 0 && args[0] instanceof Integer ? (Integer) args[0] : 0;
        if (mask != 0 && (mask & ~IRRELEVANT) == 0) {
            return;
        }
        reloadLater.request();
    }

    /** Updates that change nothing in the column; a busy group sends them many times a second. */
    private static final int IRRELEVANT = MessagesController.UPDATE_MASK_STATUS | MessagesController.UPDATE_MASK_USER_PRINT
            | MessagesController.UPDATE_MASK_CHAT_MEMBERS | MessagesController.UPDATE_MASK_SEND_STATE | MessagesController.UPDATE_MASK_MESSAGE_TEXT
            | MessagesController.UPDATE_MASK_USER_PHONE | MessagesController.UPDATE_MASK_NAME | MessagesController.UPDATE_MASK_AVATAR
            | MessagesController.UPDATE_MASK_EMOJI_INTERACTIONS | MessagesController.UPDATE_MASK_EMOJI_STATUS;
    private final org.telegram.messenger.musicpro.KxThrottle reloadLater = new org.telegram.messenger.musicpro.KxThrottle(this::reload, 300);
    /** What the column shows now, to leave the icons alone when an update changed nothing in it. */
    private long shown;
    /** The archive's button, as of the last reload: the list may change only together with a notification to it. */
    private boolean archiveShown;

    /** Everything a row shows, folded into one number. */
    private long contents(MessagesController controller) {
        final boolean counts = KxDiscord.railCounts(); // muted chats have a grey number
        long h = archiveShown ? 7 : 3;
        h = h * 31 + chats.size();
        for (int i = 0; i < chats.size(); i++) {
            final TLGen_Dialog d = chats.get(i);
            final TLGen_Chat chat = controller.getChat(-d.id);
            h = h * 1000003 + d.id;
            h = h * 1000003 + d.unread_count;
            h = h * 1000003 + d.unread_mentions_count;
            h = h * 1000003 + (d.unread_mark ? 1 : 0) + (counts && controller.isDialogMuted(d.id, 0) ? 2 : 0);
            if (chat != null) {
                h = h * 1000003 + (chat.photo != null ? chat.photo.photo_id : 1);
                h = h * 1000003 + (chat.title != null ? chat.title.hashCode() : 0);
            }
        }
        return h;
    }

    private void reload() {
        reload(false);
    }

    @SuppressLint("NotifyDataSetChanged")
    private void reload(boolean force) {
        chats.clear();
        final MessagesController controller = MessagesController.getInstance(account);
        final ArrayList<TLGen_Dialog> all = controller.getDialogs(0);
        final boolean hideMuted = KxDiscord.railHideMuted();
        for (int i = 0; i < all.size(); i++) {
            final TLGen_Dialog d = all.get(i);
            if (!(d instanceof TLGen_Dialog_dialogFolder) && DialogObject.isChatDialog(d.id)) {
                if (hideMuted && controller.isDialogMuted(d.id, 0) && d.unread_mentions_count == 0) {
                    continue;
                }
                chats.add(d);
            }
        }
        if (KxDiscord.railUnreadFirst()) {
            // stable: the order of the chat list stays within the unread and the read ones
            final ArrayList<TLGen_Dialog> unread = new ArrayList<>();
            final ArrayList<TLGen_Dialog> read = new ArrayList<>();
            for (TLGen_Dialog d : chats) {
                (d.unread_count > 0 || d.unread_mentions_count > 0 || d.unread_mark ? unread : read).add(d);
            }
            chats.clear();
            chats.addAll(unread);
            chats.addAll(read);
        }
        archiveShown = !controller.getDialogs(1).isEmpty();
        final long now = contents(controller);
        if (force || now != shown) {
            shown = now;
            adapter.notifyDataSetChanged();
        }
    }

    private void open(TLGen_Dialog dialog) {
        final Bundle args = new Bundle();
        args.putLong("chat_id", -dialog.id);
        if (MessagesController.getInstance(account).checkCanOpenChat(args, fragment)) {
            fragment.presentFragment(new ChatActivity(args));
        }
    }

    /** An archive with chats gets a button under the home button (the chat list no longer shows it). */
    private int firstChatPosition() {
        return archiveShown ? 2 : 1;
    }

    private void openArchive() {
        final Bundle args = new Bundle();
        args.putInt("folderId", 1);
        fragment.presentFragment(new org.telegram.ui.DialogsActivity(args));
    }

    private class Adapter extends RecyclerView.Adapter<RecyclerView.ViewHolder> {
        @Override
        public int getItemViewType(int position) {
            if (position == 0) {
                return 0;
            }
            return position < firstChatPosition() ? 2 : 1;
        }

        @Override
        public int getItemCount() {
            return chats.size() + firstChatPosition();
        }

        @Override
        public RecyclerView.ViewHolder onCreateViewHolder(ViewGroup parent, int viewType) {
            final View view = viewType == 0 ? new HomeCell(parent.getContext()) : viewType == 2 ? new ArchiveCell(parent.getContext()) : new ChatCell(parent.getContext());
            view.setLayoutParams(new RecyclerView.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(iconDp + (viewType == 0 ? 20 : 12))));
            return new RecyclerView.ViewHolder(view) {
            };
        }

        @Override
        public void onBindViewHolder(RecyclerView.ViewHolder holder, int position) {
            if (holder.itemView instanceof ArchiveCell) {
                ((ArchiveCell) holder.itemView).updateColors();
            } else if (holder.itemView instanceof ChatCell) {
                ((ChatCell) holder.itemView).set(chats.get(position - firstChatPosition()));
            } else if (holder.itemView instanceof HomeCell) {
                ((HomeCell) holder.itemView).updateColors();
            }
        }
    }

    /** The blurple button on top, like Discord's direct messages button, with a divider under it. */
    private class HomeCell extends FrameLayout {
        private final ImageView icon;
        private final Paint divider = new Paint(Paint.ANTI_ALIAS_FLAG);

        HomeCell(Context context) {
            super(context);
            setWillNotDraw(false);
            icon = new ImageView(context);
            icon.setScaleType(ImageView.ScaleType.CENTER);
            icon.setImageResource(R.drawable.msg_discussion);
            icon.setColorFilter(0xFFFFFFFF);
            addView(icon, LayoutHelper.createFrame(iconDp, iconDp, Gravity.CENTER_HORIZONTAL | Gravity.TOP, 0, 4, 0, 0));
            setOnClickListener(v -> {
                if (onHome != null) {
                    onHome.run();
                }
            });
            updateColors();
        }

        void updateColors() {
            final GradientDrawable bg = new GradientDrawable();
            bg.setColor(0xFF5865F2);
            bg.setCornerRadius(dp(iconDp / 3));
            icon.setBackground(bg);
            divider.setColor(Theme.getColor(Theme.key_divider));
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            final float w = dp(32);
            canvas.drawRoundRect((getWidth() - w) / 2f, getHeight() - dp(6), (getWidth() + w) / 2f, getHeight() - dp(4), dp(1), dp(1), divider);
        }
    }

    /** The archived chats, as a round button like a server icon. */
    private class ArchiveCell extends FrameLayout {
        private final ImageView icon;

        ArchiveCell(Context context) {
            super(context);
            icon = new ImageView(context);
            icon.setScaleType(ImageView.ScaleType.CENTER);
            icon.setImageResource(R.drawable.msg_archive);
            addView(icon, LayoutHelper.createFrame(iconDp, iconDp, Gravity.CENTER));
            setOnClickListener(v -> openArchive());
            setContentDescription(org.telegram.messenger.LocaleController.getString(R.string.ArchivedChats));
            updateColors();
        }

        void updateColors() {
            final GradientDrawable bg = new GradientDrawable();
            bg.setCornerRadius(dp(KxDiscord.railRadius()));
            bg.setColor(Theme.getColor(Theme.key_windowBackgroundWhite));
            icon.setBackground(bg);
            icon.setColorFilter(Theme.getColor(Theme.key_windowBackgroundWhiteGrayIcon));
        }
    }

    /** One group or channel: its photo, the unread pill and the mention badge. */
    private class ChatCell extends FrameLayout {
        private final BackupImageView imageView;
        private final AvatarDrawable avatarDrawable = new AvatarDrawable();
        private final TextView badge;
        private final GradientDrawable badgeBg = new GradientDrawable();
        private final Paint pill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private TLGen_Dialog dialog;

        ChatCell(Context context) {
            super(context);
            setWillNotDraw(false);
            imageView = new BackupImageView(context);
            imageView.setRoundRadius(dp(KxDiscord.railRadius()));
            addView(imageView, LayoutHelper.createFrame(iconDp, iconDp, Gravity.CENTER));

            badge = new TextView(context);
            badge.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 11);
            badge.setTypeface(AndroidUtilities.bold());
            badge.setTextColor(0xFFFFFFFF);
            badge.setGravity(Gravity.CENTER);
            badge.setPadding(dp(4), 0, dp(4), 0);
            badge.setMinWidth(dp(18));
            badgeBg.setColor(0xFFF23F43);
            badgeBg.setCornerRadius(dp(9));
            badgeBg.setStroke(dp(2), 0xFF111214);
            badge.setBackground(badgeBg);
            addView(badge, LayoutHelper.createFrame(LayoutHelper.WRAP_CONTENT, 18, Gravity.CENTER, iconDp / 2 - 6, iconDp / 2 - 6, 0, 0));

            setOnClickListener(v -> {
                if (dialog != null) {
                    open(dialog);
                }
            });
        }

        void set(TLGen_Dialog d) {
            dialog = d;
            final TLGen_Chat chat = MessagesController.getInstance(account).getChat(-d.id);
            if (chat != null) {
                avatarDrawable.setInfo(account, chat);
                imageView.setForUserOrChat(chat, avatarDrawable);
                setContentDescription(chat.title);
            } else {
                imageView.setImageDrawable(avatarDrawable);
            }
            if (d.unread_mentions_count > 0) {
                badge.setVisibility(VISIBLE);
                badgeBg.setColor(0xFFF23F43);
                badge.setText(d.unread_mentions_count > 99 ? "99+" : String.valueOf(d.unread_mentions_count));
            } else if (KxDiscord.railCounts() && d.unread_count > 0) {
                // muted chats grey, the others in the accent
                badge.setVisibility(VISIBLE);
                badgeBg.setColor(MessagesController.getInstance(account).isDialogMuted(d.id, 0) ? 0xFF80848E : Theme.getColor(Theme.key_featuredStickers_addButton));
                badge.setText(d.unread_count > 999 ? "999+" : String.valueOf(d.unread_count));
            } else {
                badge.setVisibility(GONE);
            }
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (dialog != null && (dialog.unread_count > 0 || dialog.unread_mark)) {
                pill.setColor(Theme.getColor(Theme.key_windowBackgroundWhiteBlackText));
                final float h = dp(8);
                rect.set(-dp(4), (getHeight() - h) / 2f, dp(4), (getHeight() + h) / 2f);
                canvas.drawRoundRect(rect, dp(4), dp(4), pill);
            }
        }
    }
}
