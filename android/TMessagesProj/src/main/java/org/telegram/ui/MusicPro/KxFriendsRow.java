package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;

import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import org.telegram.messenger.DialogObject;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.UserObject;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tlgen.*;
import org.telegram.ui.ActionBar.BaseFragment;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.ChatActivity;
import org.telegram.ui.Components.AvatarDrawable;
import org.telegram.ui.Components.BackupImageView;
import org.telegram.ui.Components.LayoutHelper;

import java.util.ArrayList;

/**
 * Discord's row of friends under "Messages": the people you chat with (no bots, groups or channels) as cards, the
 * ones online now first, each with Discord's status dot. Tapping a card opens the chat.
 */
@SuppressLint("ViewConstructor")
public class KxFriendsRow extends FrameLayout implements NotificationCenter.NotificationCenterDelegate {

    private static final int MAX_PEOPLE = 30;

    private final BaseFragment fragment;
    private final int account;
    private final RecyclerView listView;
    private final ArrayList<TLGen_User> people = new ArrayList<>();
    private final ArrayList<Boolean> online = new ArrayList<>();
    private final RecyclerView.Adapter<RecyclerView.ViewHolder> adapter;

    public KxFriendsRow(Context context, BaseFragment fragment) {
        super(context);
        this.fragment = fragment;
        this.account = UserConfig.selectedAccount;

        listView = new RecyclerView(context);
        listView.setLayoutManager(new LinearLayoutManager(context, LinearLayoutManager.HORIZONTAL, false));
        listView.setClipToPadding(false);
        listView.setPadding(dp(12), 0, dp(12), 0);
        listView.setHorizontalScrollBarEnabled(false);
        listView.setItemAnimator(null);
        adapter = new RecyclerView.Adapter<RecyclerView.ViewHolder>() {
            @Override
            public int getItemCount() {
                return people.size();
            }

            @Override
            public RecyclerView.ViewHolder onCreateViewHolder(ViewGroup parent, int viewType) {
                final Card card = new Card(parent.getContext());
                card.setLayoutParams(new RecyclerView.LayoutParams(dp(84), dp(72)));
                return new RecyclerView.ViewHolder(card) {
                };
            }

            @Override
            public void onBindViewHolder(RecyclerView.ViewHolder holder, int position) {
                ((Card) holder.itemView).set(people.get(position), online.get(position));
            }
        };
        listView.setAdapter(adapter);
        addView(listView, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, 72, Gravity.CENTER_VERTICAL));
        reload();
    }

    @Override
    protected void onAttachedToWindow() {
        super.onAttachedToWindow();
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.dialogsNeedReload);
        NotificationCenter.getInstance(account).addObserver(this, NotificationCenter.updateInterfaces);
        reload();
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        reloadLater.cancel();
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.dialogsNeedReload);
        NotificationCenter.getInstance(account).removeObserver(this, NotificationCenter.updateInterfaces);
    }

    @Override
    public void didReceivedNotification(int id, int account, Object... args) {
        final int mask = id == NotificationCenter.updateInterfaces && args.length > 0 && args[0] instanceof Integer ? (Integer) args[0] : 0;
        if (mask != 0 && (mask & RELEVANT) == 0) {
            return;
        }
        reloadLater.request();
    }

    /** What the cards show: names, photos and online statuses. */
    private static final int RELEVANT = MessagesController.UPDATE_MASK_NAME | MessagesController.UPDATE_MASK_AVATAR | MessagesController.UPDATE_MASK_STATUS;
    private final org.telegram.messenger.musicpro.KxThrottle reloadLater = new org.telegram.messenger.musicpro.KxThrottle(this::reload, 500);

    @SuppressLint("NotifyDataSetChanged")
    private void reload() {
        final MessagesController controller = MessagesController.getInstance(account);
        final long self = UserConfig.getInstance(account).getClientUserId();
        final int now = ConnectionsManager.getInstance(account).getCurrentTime();
        final ArrayList<TLGen_User> onlineNow = new ArrayList<>();
        final ArrayList<TLGen_User> others = new ArrayList<>();
        final ArrayList<TLGen_Dialog> dialogs = controller.getDialogs(0);
        for (int i = 0; i < dialogs.size() && onlineNow.size() + others.size() < MAX_PEOPLE; i++) {
            final TLGen_Dialog d = dialogs.get(i);
            if (d instanceof TLGen_Dialog_dialogFolder || !DialogObject.isUserDialog(d.id) || d.id == self) {
                continue;
            }
            final TLGen_User user = controller.getUser(d.id);
            if (user == null || user.bot || user.self || user.deleted || UserObject.isReplyUser(user) || MessagesController.isSupportUser(user) || user.id == 777000) {
                continue;
            }
            final boolean isOnline = user.status instanceof TLGen_UserStatus_userStatusOnline && user.status.expires > now;
            (isOnline ? onlineNow : others).add(user);
        }
        people.clear();
        online.clear();
        for (TLGen_User u : onlineNow) {
            people.add(u);
            online.add(true);
        }
        for (TLGen_User u : others) {
            people.add(u);
            online.add(false);
        }
        adapter.notifyDataSetChanged();
    }

    private void open(TLGen_User user) {
        final Bundle args = new Bundle();
        args.putLong("user_id", user.id);
        if (MessagesController.getInstance(account).checkCanOpenChat(args, fragment)) {
            fragment.presentFragment(new ChatActivity(args));
        }
    }

    /** One person: a rounded card with the photo and the status dot. */
    private class Card extends FrameLayout {
        private final BackupImageView imageView;
        private final AvatarDrawable avatarDrawable = new AvatarDrawable();
        private final Paint cardPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dotPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint dotRing = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private TLGen_User user;
        private boolean isOnline;

        Card(Context context) {
            super(context);
            setWillNotDraw(false);
            imageView = new BackupImageView(context);
            imageView.setRoundRadius(dp(26));
            addView(imageView, LayoutHelper.createFrame(52, 52, Gravity.CENTER));
            setOnClickListener(v -> {
                if (user != null) {
                    open(user);
                }
            });
        }

        void set(TLGen_User u, boolean online) {
            user = u;
            isOnline = online;
            avatarDrawable.setInfo(account, u);
            imageView.setForUserOrChat(u, avatarDrawable);
            setContentDescription(UserObject.getUserName(u));
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            cardPaint.setColor(Theme.getColor(Theme.key_chat_messagePanelBackground));
            rect.set(dp(4), dp(2), getWidth() - dp(4), getHeight() - dp(2));
            canvas.drawRoundRect(rect, dp(16), dp(16), cardPaint);
            super.onDraw(canvas);
        }

        @Override
        protected void dispatchDraw(Canvas canvas) {
            super.dispatchDraw(canvas);
            if (user != null) {
                // kx7: their avatar frame, for kx7 users
                org.telegram.messenger.musicpro.KxDecor.drawFrameFor(canvas, account, user.id, (imageView.getLeft() + imageView.getRight()) / 2f, (imageView.getTop() + imageView.getBottom()) / 2f, imageView.getWidth() / 2f, 1f);
            }
            final float cx = imageView.getRight() - dp(7);
            final float cy = imageView.getBottom() - dp(7);
            dotRing.setColor(Theme.getColor(Theme.key_chat_messagePanelBackground));
            canvas.drawCircle(cx, cy, dp(8), dotRing);
            if (isOnline) {
                dotPaint.setStyle(Paint.Style.FILL);
                dotPaint.setColor(0xFF23A55A);
                canvas.drawCircle(cx, cy, dp(5.5f), dotPaint);
            } else {
                // Discord's offline mark: a gray ring
                dotPaint.setStyle(Paint.Style.STROKE);
                dotPaint.setStrokeWidth(dp(2.5f));
                dotPaint.setColor(0xFF80848E);
                canvas.drawCircle(cx, cy, dp(4.25f), dotPaint);
            }
        }
    }
}
