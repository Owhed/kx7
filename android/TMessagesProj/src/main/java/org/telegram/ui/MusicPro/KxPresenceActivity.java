package org.telegram.ui.MusicPro;

import static org.telegram.messenger.musicpro.MusicProText.t;

import android.content.Context;
import android.view.View;

import org.telegram.messenger.LocaleController;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.R;
import org.telegram.messenger.UserObject;
import org.telegram.messenger.musicpro.KxPresenceLog;
import org.telegram.messenger.musicpro.MusicProText;
import org.telegram.tgnet.TLRPC;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

/** "When they were here": a chat partner's online sessions and the moments they read your messages, by day. */
public class KxPresenceActivity extends UniversalFragment {

    private final long peerId;
    private ArrayList<KxPresenceLog.Event> events;

    public KxPresenceActivity(long peerId) {
        this.peerId = peerId;
    }

    @Override
    protected boolean useSimpleActionBar() {
        return true;
    }

    @Override
    public View createView(Context context) {
        setHasOwnBackground(true);
        fragmentView = super.createView(context);
        listView.setSections();
        listView.setSectionsDrawBackground(true);
        return fragmentView;
    }

    @Override
    public void onResume() {
        super.onResume();
        KxPresenceLog.load(currentAccount, peerId, loaded -> {
            events = loaded;
            if (listView != null) {
                listView.adapter.update(true);
            }
        });
    }

    @Override
    protected RecyclerListView getListViewForSimpleGlass() {
        return listView;
    }

    @Override
    public boolean isSupportEdgeToEdge() {
        return true;
    }

    @Override
    protected CharSequence getTitle() {
        final TLRPC.User user = MessagesController.getInstance(currentAccount).getUser(peerId);
        final String name = user != null ? UserObject.getFirstName(user) : "";
        return t("When they were here", "Когда заходил(а)") + (name.isEmpty() ? "" : " · " + name);
    }

    private static String dayName(long time) {
        final Calendar today = Calendar.getInstance();
        final Calendar day = Calendar.getInstance();
        day.setTimeInMillis(time);
        if (today.get(Calendar.YEAR) == day.get(Calendar.YEAR) && today.get(Calendar.DAY_OF_YEAR) == day.get(Calendar.DAY_OF_YEAR)) {
            return t("Today", "Сегодня");
        }
        today.add(Calendar.DAY_OF_YEAR, -1);
        if (today.get(Calendar.YEAR) == day.get(Calendar.YEAR) && today.get(Calendar.DAY_OF_YEAR) == day.get(Calendar.DAY_OF_YEAR)) {
            return t("Yesterday", "Вчера");
        }
        return new SimpleDateFormat("d MMMM", MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).format(new Date(time));
    }

    private static String clock(long time) {
        return new SimpleDateFormat("HH:mm", Locale.US).format(new Date(time));
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        if (events == null) {
            return;
        }
        if (events.isEmpty()) {
            items.add(UItem.asShadow(t(
                    "Nothing yet. kx7 writes down when this person comes online and when they read your messages, from now on.",
                    "Пока пусто. kx7 начнёт записывать, когда этот человек заходит в сеть и когда читает ваши сообщения.")));
        }
        String lastDay = null;
        int id = 1;
        for (KxPresenceLog.Event e : events) {
            final String day = dayName(e.start);
            if (!day.equals(lastDay)) {
                if (lastDay != null) {
                    items.add(UItem.asShadow(null));
                }
                items.add(UItem.asHeader(day));
                lastDay = day;
            }
            if (e.type == KxPresenceLog.TYPE_READ) {
                items.add(UItem.asButton(id++, R.drawable.msg_seen, t("Opened the chat and read your messages", "Заходил(а) в чат и прочитал(а) ваши сообщения"), clock(e.start)));
            } else if (e.end == 0) {
                items.add(UItem.asButton(id++, R.drawable.msg_online, t("Online now", "Сейчас в сети"), t("since ", "с ") + clock(e.start)));
            } else {
                final long minutes = Math.max(1, (e.end - e.start) / 60000);
                items.add(UItem.asButton(id++, R.drawable.msg_online, t("Was online", "Был(а) в сети"),
                        clock(e.start) + " – " + clock(e.end) + " · " + minutes + t(" min", " мин")));
            }
        }
        items.add(UItem.asShadow(t(
                "Kept on this phone for 30 days. Online times are known only if this person lets you see their last seen; reading is noticed when kx7 is connected (the background work keeps it connected).",
                "Хранится на этом телефоне 30 дней. Время в сети известно, только если человек не скрыл от вас «последний визит». Прочтение отмечается, пока kx7 на связи (фоновая работа держит его на связи).")));
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        return false;
    }
}
