package org.telegram.ui.MusicPro;

import static org.telegram.messenger.AndroidUtilities.dp;
import static org.telegram.messenger.musicpro.MusicProText.t;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.net.Uri;
import android.text.TextPaint;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import androidx.core.content.FileProvider;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.LocaleController;
import org.telegram.messenger.R;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.UserObject;
import org.telegram.messenger.musicpro.KxCloudSync;
import org.telegram.messenger.musicpro.KxGoals;
import org.telegram.messenger.musicpro.MusicProText;
import org.telegram.messenger.musicpro.MusicStats;
import org.telegram.tgnet.TLRPC;
import org.telegram.ui.ActionBar.AlertDialog;
import org.telegram.ui.ActionBar.Theme;
import org.telegram.ui.Components.BulletinFactory;
import org.telegram.ui.Components.LayoutHelper;
import org.telegram.ui.Components.RecyclerListView;
import org.telegram.ui.Components.UItem;
import org.telegram.ui.Components.UniversalAdapter;
import org.telegram.ui.Components.UniversalFragment;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Calendar;
import java.util.Date;
import java.util.Locale;

/**
 * "Music stats" of the current account: listening time for today, this month, this year and all time,
 * the streak, the last 7 days, top artists and the top 10 tracks; sharing as a picture; backup and restore.
 */
public class MusicStatsActivity extends UniversalFragment {

    private static final int ID_HERO = 1;
    private static final int ID_CARDS = 2;
    private static final int ID_EMPTY = 3;
    private static final int ID_RESET = 4;
    private static final int ID_WEEK = 5;
    private static final int ID_SHARE = 6;
    private static final int ID_EXPORT = 7;
    private static final int ID_IMPORT = 8;
    private static final int ID_ARTIST = 50;
    private static final int ID_TRACK = 100;
    private static final int ID_APP_CARDS = 9;
    private static final int ID_APP_WEEK = 10;
    private static final int ID_SYNC = 11;
    private static final int ID_SYNC_TOGGLE = 12;
    private static final int ID_GOAL_VIEW = 13;
    private static final int ID_GOAL = 14;
    private static final int ID_MONTH = 15;
    private static final int ID_ACHIEVEMENTS = 16;
    private static final int ID_RECORDS = 17;
    private static final int ID_RECENT = 300;
    private static final int ID_FORGOTTEN = 400;
    private static final int ID_DISCOVERY = 500;
    private static final int ID_YEAR = 18;
    private static final int ID_HOURS = 19;
    private static final int ID_QUIZ = 20;
    private static final int ID_MONTHS = 21;
    private static final int ID_CARD_STYLE = 22;
    private static final int ID_WIDGET_STYLE = 23;
    private static final int ID_GOAL_NOTIFY = 24;
    private static final int ID_WEEKLY = 25;
    private static final int ID_CSV = 26;
    private static final int ID_SHARE_TEXT = 27;
    private static final int ID_STREAK_REMINDER = 28;
    private static final int ID_HALF_YEAR = 29;
    private static final int ID_WEEKDAYS = 30;
    private static final int ID_APP_LIMIT = 31;
    private static final int ID_RECORD_NOTIFY = 32;

    private static final String[][] CARD_STYLE_NAMES = {
            {"Classic", "Классика"}, {"My accent", "Мой акцент"}, {"Sunset", "Закат"},
            {"Ocean", "Океан"}, {"Neon", "Неон"}, {"Black", "Чёрный"},
    };

    private static int cardStyle() {
        final int v = ApplicationLoader.applicationContext.getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE).getInt("kx_card_style", 0);
        return v >= 0 && v < CARD_STYLE_NAMES.length ? v : 0;
    }

    /** The colors of the shared pictures: the card's own (classic) or the chosen style. */
    private static int[] cardColors(int[] classic) {
        switch (cardStyle()) {
            case 1: {
                final int accent = org.telegram.messenger.musicpro.KxTheme.accent();
                return new int[]{androidx.core.graphics.ColorUtils.blendARGB(accent, 0xFF000000, 0.55f), accent, androidx.core.graphics.ColorUtils.blendARGB(accent, 0xFFFFFFFF, 0.35f)};
            }
            case 2:
                return new int[]{0xFFFF5F6D, 0xFFFF8E53, 0xFFFFC371};
            case 3:
                return new int[]{0xFF0F2027, 0xFF2C5364, 0xFF00B4DB};
            case 4:
                return new int[]{0xFF120136, 0xFF5865F2, 0xFF00F5A0};
            case 5:
                return new int[]{0xFF000000, 0xFF1E1F22, 0xFF3A3C42};
            default:
                return classic;
        }
    }

    private static final int[][] APP_GRADIENTS = {
            {0xFF26A69A, 0xFF4DD0E1},
            {0xFF5C6BC0, 0xFF42A5F5},
            {0xFFAB47BC, 0xFF7E57C2},
            {0xFFEC407A, 0xFFFF7043},
    };

    private static final int REQUEST_IMPORT = 77031;

    private static final int[][] CARD_GRADIENTS = {
            {0xFF3E8BFF, 0xFF27C3E8},
            {0xFFA05CFF, 0xFFF0559B},
            {0xFFFF8A3D, 0xFFF2493D},
            {0xFF20B26B, 0xFF16A3A0},
    };

    private final long owner = MusicStats.currentOwner();
    private int topPeriod = MusicStats.PERIOD_MONTH;
    private MusicStats.Snapshot snapshot;
    private String shownSignature = "";

    private HeroView heroView;
    private CardsView cardsView;
    private WeekView weekView;
    private CardsView appCardsView;
    private WeekView appWeekView;
    private GoalView goalView;
    private MonthView monthView;
    private HalfYearView halfYearView;
    private AchievementsView achievementsView;
    private HoursView hoursView;
    private WeekdaysView weekdaysView;
    private MonthsView monthsView;
    private int shownUnlocked = -1;
    private boolean syncing;
    private TextView emptyView;
    private final Row[] trackRows = new Row[10];
    private final Row[] artistRows = new Row[5];
    private final Row[] recentRows = new Row[10];
    private final Row[] forgottenRows = new Row[5];
    private final Row[] discoveryRows = new Row[5];

    private boolean visible;
    private final Runnable refreshRunnable = this::refresh;

    @Override
    protected boolean useSimpleActionBar() {
        return true;
    }

    @Override
    public View createView(Context context) {
        heroView = new HeroView(context);
        cardsView = new CardsView(context, false);
        weekView = new WeekView(context, false);
        appCardsView = new CardsView(context, true);
        appWeekView = new WeekView(context, true);
        goalView = new GoalView(context);
        monthView = new MonthView(context);
        halfYearView = new HalfYearView(context);
        achievementsView = new AchievementsView(context);
        hoursView = new HoursView(context);
        weekdaysView = new WeekdaysView(context);
        monthsView = new MonthsView(context);
        emptyView = new TextView(context);
        emptyView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 15);
        emptyView.setGravity(Gravity.CENTER);
        emptyView.setPadding(dp(24), dp(28), dp(24), dp(28));
        emptyView.setText(t(
                "Nothing here yet. Play any track in the built-in player and it will show up within a second.",
                "Пока пусто. Включите любой трек во встроенном плеере, и он появится здесь через секунду."));
        for (int i = 0; i < trackRows.length; i++) {
            trackRows[i] = new Row(context);
        }
        for (int i = 0; i < artistRows.length; i++) {
            artistRows[i] = new Row(context);
            final int index = i;
            artistRows[i].setOnClickListener(v -> showArtist(index));
            artistRows[i].setBackground(Theme.getSelectorDrawable(false));
        }
        for (int i = 0; i < forgottenRows.length; i++) {
            forgottenRows[i] = new Row(context);
        }
        for (int i = 0; i < discoveryRows.length; i++) {
            discoveryRows[i] = new Row(context);
        }
        for (int i = 0; i < recentRows.length; i++) {
            recentRows[i] = new Row(context);
        }

        setHasOwnBackground(true);
        fragmentView = super.createView(context);
        listView.setSections();
        listView.setSectionsDrawBackground(true);
        return fragmentView;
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
        return t("Statistics", "Статистика");
    }

    @Override
    public void onResume() {
        super.onResume();
        visible = true;
        refresh();
    }

    @Override
    public void onPause() {
        super.onPause();
        visible = false;
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
    }

    @Override
    public void onFragmentDestroy() {
        visible = false;
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
        super.onFragmentDestroy();
    }

    private String accountName() {
        final TLRPC.User user = UserConfig.getInstance(currentAccount).getCurrentUser();
        return user == null ? "" : UserObject.getUserName(user);
    }

    private void refresh() {
        AndroidUtilities.cancelRunOnUIThread(refreshRunnable);
        MusicStats.getInstance().load(owner, topPeriod, s -> {
            if (fragmentView == null || listView == null) {
                return;
            }
            if (s.topPeriod == topPeriod) {
                applySnapshot(s);
            }
            if (visible) {
                AndroidUtilities.runOnUIThread(refreshRunnable, 1000);
            }
        });
    }

    private void applySnapshot(MusicStats.Snapshot s) {
        snapshot = s;
        heroView.set(s);
        cardsView.set(s, topPeriod);
        weekView.set(s);
        appCardsView.set(s, -1);
        appWeekView.set(s);
        goalView.set(s);
        monthView.set(s);
        halfYearView.set(s);
        achievementsView.set(s);
        hoursView.set(s);
        weekdaysView.set(s);
        monthsView.set(s);
        final int unlocked = KxGoals.unlockedCount(s);
        final KxGoals.Achievement[] fresh = KxGoals.newlyUnlocked(s);
        if (fresh.length > 0) {
            BulletinFactory.of(this).createSimpleBulletin(R.raw.done,
                    t("Achievement unlocked: ", "Новое достижение: ") + fresh[0].emoji + " " + fresh[0].name(), fresh[0].description()).show();
        }
        final StringBuilder signature = new StringBuilder().append(topPeriod).append('|');
        for (int i = 0; i < s.top.size() && i < trackRows.length; i++) {
            final MusicStats.TopTrack track = s.top.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final String artist = TextUtils.isEmpty(track.artist) ? t("Unknown artist", "Неизвестный исполнитель") : track.artist;
            trackRows[i].set(i + 1, title, artist + " · " + MusicProText.plays(track.plays), MusicProText.duration(track.listenedMs), i < s.top.size() - 1);
            signature.append(track.key).append('\n');
        }
        signature.append('|');
        for (int i = 0; i < s.topArtists.size() && i < artistRows.length; i++) {
            final MusicStats.TopArtist a = s.topArtists.get(i);
            artistRows[i].set(i + 1, a.name, MusicProText.tracks(a.tracks), MusicProText.duration(a.listenedMs), i < s.topArtists.size() - 1);
            signature.append(a.name).append('\n');
        }
        signature.append('|');
        for (int i = 0; i < s.recent.size() && i < recentRows.length; i++) {
            final MusicStats.TopTrack track = s.recent.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final String artist = TextUtils.isEmpty(track.artist) ? t("Unknown artist", "Неизвестный исполнитель") : track.artist;
            recentRows[i].set(i + 1, title, artist, ago(track.lastPlayed), i < s.recent.size() - 1);
            signature.append(track.key).append('\n');
        }
        signature.append('|');
        for (int i = 0; i < s.forgotten.size() && i < forgottenRows.length; i++) {
            final MusicStats.TopTrack track = s.forgotten.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final String artist = TextUtils.isEmpty(track.artist) ? t("Unknown artist", "Неизвестный исполнитель") : track.artist;
            forgottenRows[i].set(i + 1, title, artist + " · " + MusicProText.duration(track.listenedMs), ago(track.lastPlayed), i < s.forgotten.size() - 1);
            signature.append(track.key).append('\n');
        }
        signature.append('|');
        for (int i = 0; i < s.discoveries.size() && i < discoveryRows.length; i++) {
            final MusicStats.TopTrack track = s.discoveries.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final String artist = TextUtils.isEmpty(track.artist) ? t("Unknown artist", "Неизвестный исполнитель") : track.artist;
            discoveryRows[i].set(i + 1, title, artist, MusicProText.duration(track.listenedMs), i < s.discoveries.size() - 1);
            signature.append(track.key).append('\n');
        }
        signature.append('|').append(unlocked);
        if (unlocked != shownUnlocked) {
            shownUnlocked = unlocked;
            achievementsView.requestLayout();
        }
        // Rows update in place every second; the list is rebuilt only when what it shows changes.
        if (!signature.toString().equals(shownSignature)) {
            shownSignature = signature.toString();
            listView.adapter.update(true);
        }
    }

    private static String recordsText(MusicStats.Snapshot s) {
        final StringBuilder b = new StringBuilder();
        b.append(t("Days with music: ", "Дней с музыкой: ")).append(s.activeDays)
                .append(t(" · longest streak: ", " · рекорд подряд: ")).append(s.longestStreak)
                .append(t(" · best day: ", " · лучший день: ")).append(MusicProText.duration(s.bestDayMs));
        if (s.activeDays > 0) {
            b.append(t(" · on average: ", " · в среднем: ")).append(MusicProText.duration(s.listenedMs[MusicStats.PERIOD_ALL] / s.activeDays)).append(t(" a day", " в день"));
        }
        if (s.lastMonthMs > 0) {
            final long change = Math.round((s.listenedMs[MusicStats.PERIOD_MONTH] - s.lastMonthMs) * 100.0 / s.lastMonthMs);
            b.append(t(". This month: ", ". В этом месяце: ")).append(change >= 0 ? "+" : "").append(change).append(t("% vs last month", "% к прошлому"));
        }
        long thisWeek = 0, lastWeek = 0;
        for (int i = 0; i < 7; i++) {
            thisWeek += s.last35Ms[34 - i];
            lastWeek += s.last35Ms[27 - i];
        }
        if (lastWeek > 0) {
            final long change = Math.round((thisWeek - lastWeek) * 100.0 / lastWeek);
            b.append(t(". Last 7 days: ", ". За 7 дней: ")).append(change >= 0 ? "+" : "").append(change).append(t("% vs the 7 before", "% к прошлой неделе"));
        }
        if (s.last35Ms[33] > 0 && s.last35Ms[34] > 0) {
            final long dayChange = Math.round((s.last35Ms[34] - s.last35Ms[33]) * 100.0 / s.last35Ms[33]);
            b.append(t(". Today: ", ". Сегодня: ")).append(dayChange >= 0 ? "+" : "").append(dayChange).append(t("% vs yesterday", "% ко вчера"));
        }
        final int goal = KxGoals.goalMinutes();
        if (goal > 0) {
            final long goalMs = goal * 60_000L;
            int run = 0;
            for (int i = s.last35Ms[34] >= goalMs ? 34 : 33; i >= 0 && s.last35Ms[i] >= goalMs; i--) {
                run++;
            }
            if (run > 0) {
                b.append(t(". Goal reached ", ". Цель выполнена ")).append(run).append(t(run == 1 ? " day in a row" : " days in a row", " дн. подряд"));
            }
        }
        final int weekday = s.topWeekday();
        if (weekday > 0) {
            final String[] names = new java.text.DateFormatSymbols(MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).getWeekdays();
            b.append(t(". Your most musical day: ", ". Самый музыкальный день: ")).append(MusicProText.isRussian() ? names[weekday].toLowerCase(new Locale("ru")) : names[weekday]);
        }
        if (s.mostPlayed != null) {
            b.append(t(". Played most often: ", ". Чаще всего включали: ")).append(quizName(s.mostPlayed)).append(" (").append(s.mostPlayed.plays).append(t(" times)", " раз)"));
        }
        return b.toString();
    }

    /** "just now", "5 min ago", "3 h ago", "yesterday" or a date. */
    private static String ago(long time) {
        final long diff = System.currentTimeMillis() - time;
        if (time <= 0) {
            return "";
        } else if (diff < 60_000L) {
            return t("just now", "только что");
        } else if (diff < 3_600_000L) {
            return diff / 60_000L + t(" min ago", " мин назад");
        } else if (diff < 86_400_000L) {
            return diff / 3_600_000L + t(" h ago", " ч назад");
        } else if (diff < 2 * 86_400_000L) {
            return t("yesterday", "вчера");
        }
        return new SimpleDateFormat("dd.MM", Locale.US).format(new Date(time));
    }

    private static String periodName(int period) {
        switch (period) {
            case MusicStats.PERIOD_TODAY:
                return t("Today", "Сегодня");
            case MusicStats.PERIOD_MONTH:
                return t("This month", "За месяц");
            case MusicStats.PERIOD_YEAR:
                return t("This year", "За год");
            default:
                return t("All time", "За всё время");
        }
    }

    @Override
    protected void fillItems(ArrayList<UItem> items, UniversalAdapter adapter) {
        if (heroView == null) {
            return;
        }
        items.add(UItem.asCustom(ID_HERO, heroView));
        items.add(UItem.asCustom(ID_CARDS, cardsView));
        items.add(UItem.asShadow(t(
                "Statistics belong to the account you are signed in with: every account has its own. Only time while a track is actually playing counts; a play counts after 30 seconds. Tap a card to see its top lists.",
                "Статистика привязана к аккаунту, в который вы вошли: у каждого аккаунта своя. Считается только время, когда трек реально играет; прослушивание засчитывается через 30 секунд. Нажмите на карточку, чтобы увидеть её топы.")));

        items.add(UItem.asHeader(t("Daily goal", "Цель на день")));
        if (KxGoals.goalMinutes() > 0) {
            items.add(UItem.asCustom(ID_GOAL_VIEW, goalView));
        }
        items.add(UItem.asButton(ID_GOAL, R.drawable.msg_stats, t("Goal", "Цель"), KxGoals.goalName(KxGoals.goalMinutes())));
        if (KxGoals.goalMinutes() > 0) {
            items.add(UItem.asCheck(ID_GOAL_NOTIFY, t("Tell me when it is reached", "Сообщить, когда цель взята")).setChecked(KxGoals.goalNotify()));
        }
        items.add(UItem.asCheck(ID_WEEKLY, t("Week and month in music", "Итоги недели и месяца")).setChecked(KxGoals.weeklyRecap()));
        items.add(UItem.asCheck(ID_RECORD_NOTIFY, t("Tell me about new records", "Сообщать о новых рекордах")).setChecked(KxGoals.recordNotify()));
        items.add(UItem.asCheck(ID_STREAK_REMINDER, t("Streak reminder at 20:00", "Напоминание о серии в 20:00")).setChecked(KxGoals.streakReminder()));
        items.add(UItem.asShadow(t("How long you want to listen every day. Days you reach it count towards the «Goal keeper» achievement. The streak reminder comes only on a day without music, when you have listened 2 days in a row or more.",
                "Сколько вы хотите слушать в день. Дни, когда цель взята, идут в достижение «Цель взята». Напоминание о серии приходит только в день без музыки, если до этого вы слушали 2 дня подряд или больше.")));

        items.add(UItem.asHeader(t("Last 7 days", "Последние 7 дней")));
        items.add(UItem.asCustom(ID_WEEK, weekView));
        items.add(UItem.asShadow(null));

        final int recent = snapshot == null ? 0 : Math.min(snapshot.recent.size(), recentRows.length);
        if (recent > 0) {
            items.add(UItem.asHeader(t("Recently played", "Недавно играло")));
            for (int i = 0; i < recent; i++) {
                items.add(UItem.asCustom(ID_RECENT + i, recentRows[i]));
            }
            items.add(UItem.asShadow(null));
        }

        final int discoveries = snapshot == null ? 0 : Math.min(snapshot.discoveries.size(), discoveryRows.length);
        if (discoveries > 0) {
            items.add(UItem.asHeader(t("New this week", "Новое за неделю")));
            for (int i = 0; i < discoveries; i++) {
                items.add(UItem.asCustom(ID_DISCOVERY + i, discoveryRows[i]));
            }
            items.add(UItem.asShadow(t("Tracks you heard for the first time in the last 7 days.", "Треки, которые вы впервые услышали за последние 7 дней.")));
        }

        final int forgotten = snapshot == null ? 0 : Math.min(snapshot.forgotten.size(), forgottenRows.length);
        if (forgotten > 0) {
            items.add(UItem.asHeader(t("Forgotten favorites", "Забытые любимые")));
            for (int i = 0; i < forgotten; i++) {
                items.add(UItem.asCustom(ID_FORGOTTEN + i, forgottenRows[i]));
            }
            items.add(UItem.asShadow(t("Tracks you listened to a lot that have not played for a month. Time to bring them back?", "Треки, которые вы много слушали, но не включали больше месяца. Пора вернуть?")));
        }

        items.add(UItem.asHeader(t("Last 5 weeks", "Последние 5 недель")));
        items.add(UItem.asCustom(ID_MONTH, monthView));
        items.add(UItem.asShadow(snapshot == null ? null : recordsText(snapshot)));

        items.add(UItem.asHeader(t("Half a year in music", "Полгода в музыке")));
        items.add(UItem.asCustom(ID_HALF_YEAR, halfYearView));
        items.add(UItem.asShadow(snapshot == null ? null : halfYearText(snapshot)));

        items.add(UItem.asHeader(t("This year by month", "Этот год по месяцам")));
        items.add(UItem.asCustom(ID_MONTHS, monthsView));
        items.add(UItem.asShadow(null));

        items.add(UItem.asHeader(t("When you listen", "Когда вы слушаете")));
        items.add(UItem.asCustom(ID_HOURS, hoursView));
        final String[] personality = snapshot == null ? null : KxGoals.personality(snapshot);
        items.add(UItem.asShadow(personality == null
                ? t("Counted by the hour since kx7 1.3: listen a bit more to see what kind of listener you are.", "Считается по часам с kx7 1.3: послушайте ещё немного, чтобы узнать, какой вы слушатель.")
                : personality[0] + " " + t(personality[1], personality[2])));

        items.add(UItem.asHeader(t("By day of the week", "По дням недели")));
        items.add(UItem.asCustom(ID_WEEKDAYS, weekdaysView));
        items.add(UItem.asShadow(t("Hours of music on each day of the week, all time.", "Часы музыки по дням недели за всё время.")));

        items.add(UItem.asHeader(t("Achievements", "Достижения") + (snapshot == null ? "" : " · " + KxGoals.unlockedCount(snapshot) + "/" + KxGoals.ACHIEVEMENTS.length)));
        items.add(UItem.asCustom(ID_ACHIEVEMENTS, achievementsView));
        items.add(UItem.asShadow(null));

        final int artists = snapshot == null ? 0 : Math.min(snapshot.topArtists.size(), artistRows.length);
        if (artists > 0) {
            items.add(UItem.asHeader(t("Top artists", "Топ исполнителей") + " · " + periodName(topPeriod)));
            for (int i = 0; i < artists; i++) {
                items.add(UItem.asCustom(ID_ARTIST + i, artistRows[i]));
            }
            items.add(UItem.asShadow(null));
        }

        items.add(UItem.asHeader(t("Top 10", "Топ-10") + " · " + periodName(topPeriod)));
        final int count = snapshot == null ? 0 : Math.min(snapshot.top.size(), trackRows.length);
        if (count == 0) {
            items.add(UItem.asCustom(ID_EMPTY, emptyView));
        } else {
            for (int i = 0; i < count; i++) {
                items.add(UItem.asCustom(ID_TRACK + i, trackRows[i]));
            }
        }
        items.add(UItem.asShadow(count == 0 ? null : t("Hold a track to remove it from the statistics.", "Удержите трек, чтобы убрать его из статистики.")));

        items.add(UItem.asHeader(t("Time in kx7", "Время в kx7")));
        items.add(UItem.asCustom(ID_APP_CARDS, appCardsView));
        items.add(UItem.asCustom(ID_APP_WEEK, appWeekView));
        final int limit = KxGoals.appLimitMinutes();
        items.add(UItem.asButton(ID_APP_LIMIT, R.drawable.msg_mute, t("Daily limit", "Лимит в день"), limit <= 0 ? t("Off", "Выкл.") : MusicProText.duration(limit * 60_000L)));
        items.add(UItem.asShadow(t(
                "Counted while kx7 is open on the screen, separately for every account. With a daily limit kx7 reminds you to take a break once you pass it.",
                "Считается, пока kx7 открыт на экране, отдельно для каждого аккаунта. С лимитом kx7 напомнит сделать перерыв, когда вы его превысите.")));

        items.add(UItem.asHeader(t("Account", "Аккаунт")));
        items.add(UItem.asCheck(ID_SYNC_TOGGLE, t("Keep statistics in the account", "Хранить статистику в аккаунте")).setChecked(KxCloudSync.isEnabled()));
        final long last = KxCloudSync.lastUpload(owner);
        items.add(UItem.asButton(ID_SYNC, R.drawable.msg_retry, t("Sync now", "Синхронизировать сейчас"),
                syncing ? t("Syncing…", "Идёт…") : last == 0 ? t("Never", "Ещё не было")
                        : LocaleController.formatDateAudio(last / 1000, true)));
        items.add(UItem.asShadow(t(
                "Statistics are saved as a file in Saved Messages (tagged #kx7sync) and come back automatically on any phone or iPhone with kx7 after you sign in. Do not delete that message.",
                "Статистика сохраняется файлом в «Избранном» (с меткой #kx7sync) и сама возвращается на любом телефоне или iPhone с kx7 после входа в аккаунт. Не удаляйте это сообщение.")));

        items.add(UItem.asButton(ID_SHARE, R.drawable.msg_share, t("Share as a picture", "Поделиться картинкой")));
        items.add(UItem.asButton(ID_SHARE_TEXT, R.drawable.msg_copy, t("Share my top as text", "Поделиться топом текстом")));
        items.add(UItem.asButton(ID_CARD_STYLE, R.drawable.msg_colors, t("Picture colors", "Цвета картинки"), t(CARD_STYLE_NAMES[cardStyle()][0], CARD_STYLE_NAMES[cardStyle()][1])));
        final int widgetStyle = org.telegram.messenger.musicpro.KxMusicWidget.style();
        items.add(UItem.asButton(ID_WIDGET_STYLE, R.drawable.msg_photos, t("Home screen widget", "Виджет на главном экране"),
                t(org.telegram.messenger.musicpro.KxMusicWidget.STYLE_NAMES[widgetStyle][0], org.telegram.messenger.musicpro.KxMusicWidget.STYLE_NAMES[widgetStyle][1])));
        items.add(UItem.asButton(ID_QUIZ, R.drawable.msg_emoji_question, t("Quiz: which did you play more?", "Викторина: что вы слушали больше?")));
        items.add(UItem.asButton(ID_YEAR, R.drawable.msg_stories_caption, t("My ", "Мой ") + Calendar.getInstance().get(Calendar.YEAR) + t(" in music", " год в музыке")));
        items.add(UItem.asButton(ID_EXPORT, R.drawable.msg_saved, t("Save a backup", "Сохранить резервную копию")));
        items.add(UItem.asButton(ID_CSV, R.drawable.msg_shareout, t("Export as a table (CSV)", "Выгрузить таблицей (CSV)")));
        items.add(UItem.asButton(ID_IMPORT, R.drawable.msg_download, t("Restore from a backup", "Восстановить из копии")));
        items.add(UItem.asShadow(t(
                "A backup is a small file. Send it to Saved Messages, and on another phone restore it after signing in to the same account.",
                "Резервная копия — это небольшой файл. Отправьте его в «Избранное», а на другом телефоне после входа в тот же аккаунт восстановите из него.")));
        items.add(UItem.asButton(ID_RESET, R.drawable.msg_delete, t("Reset statistics", "Сбросить статистику")).red());
        items.add(UItem.asShadow(null));
    }

    @Override
    protected void onClick(UItem item, View view, int position, float x, float y) {
        switch (item.id) {
            case ID_RESET:
                confirmReset();
                break;
            case ID_WEEKLY:
                KxGoals.setWeeklyRecap(!KxGoals.weeklyRecap());
                listView.adapter.update(true);
                break;
            case ID_APP_LIMIT: {
                final CharSequence[] labels = new CharSequence[KxGoals.APP_LIMIT_MINUTES.length];
                for (int i = 0; i < labels.length; i++) {
                    labels[i] = KxGoals.APP_LIMIT_MINUTES[i] <= 0 ? t("Off", "Выкл.") : MusicProText.duration(KxGoals.APP_LIMIT_MINUTES[i] * 60_000L);
                }
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(t("Daily limit for kx7", "Лимит kx7 в день"));
                builder.setItems(labels, (d, which) -> {
                    KxGoals.setAppLimitMinutes(KxGoals.APP_LIMIT_MINUTES[which]);
                    listView.adapter.update(true);
                });
                showDialog(builder.create());
                break;
            }
            case ID_RECORD_NOTIFY:
                KxGoals.setRecordNotify(!KxGoals.recordNotify());
                listView.adapter.update(true);
                break;
            case ID_STREAK_REMINDER:
                KxGoals.setStreakReminder(!KxGoals.streakReminder());
                listView.adapter.update(true);
                break;
            case ID_GOAL_NOTIFY:
                KxGoals.setGoalNotify(!KxGoals.goalNotify());
                listView.adapter.update(true);
                break;
            case ID_GOAL: {
                final CharSequence[] names = new CharSequence[KxGoals.GOAL_MINUTES.length];
                for (int i = 0; i < names.length; i++) {
                    names[i] = KxGoals.goalName(KxGoals.GOAL_MINUTES[i]);
                }
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(t("Daily goal", "Цель на день"));
                builder.setItems(names, (d, which) -> {
                    KxGoals.setGoalMinutes(KxGoals.GOAL_MINUTES[which]);
                    shownSignature = "";
                    if (snapshot != null) {
                        goalView.set(snapshot);
                        achievementsView.set(snapshot);
                    }
                    listView.adapter.update(true);
                });
                showDialog(builder.create());
                break;
            }
            case ID_SHARE:
                shareAsPicture();
                break;
            case ID_YEAR:
                MusicStats.getInstance().load(owner, MusicStats.PERIOD_YEAR, this::shareYear);
                break;
            case ID_CARD_STYLE: {
                final CharSequence[] names = new CharSequence[CARD_STYLE_NAMES.length];
                for (int i = 0; i < names.length; i++) {
                    names[i] = t(CARD_STYLE_NAMES[i][0], CARD_STYLE_NAMES[i][1]);
                }
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(t("Picture colors", "Цвета картинки"));
                builder.setItems(names, (d, which) -> {
                    ApplicationLoader.applicationContext.getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE).edit().putInt("kx_card_style", which).apply();
                    listView.adapter.update(true);
                });
                showDialog(builder.create());
                break;
            }
            case ID_WIDGET_STYLE: {
                final String[][] styles = org.telegram.messenger.musicpro.KxMusicWidget.STYLE_NAMES;
                final CharSequence[] names = new CharSequence[styles.length];
                for (int i = 0; i < names.length; i++) {
                    names[i] = t(styles[i][0], styles[i][1]);
                }
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(t("Widget style", "Стиль виджета"));
                builder.setMessage(t("Add the widget from the home screen: hold an empty spot, then Widgets → kx7.", "Добавьте виджет с главного экрана: удерживайте пустое место, затем «Виджеты» → kx7."));
                builder.setItems(names, (d, which) -> {
                    org.telegram.messenger.musicpro.KxMusicWidget.setStyle(which);
                    listView.adapter.update(true);
                });
                showDialog(builder.create());
                break;
            }
            case ID_QUIZ:
                MusicStats.getInstance().load(owner, MusicStats.PERIOD_ALL, s -> quizRound(s, 0));
                break;
            case ID_SYNC_TOGGLE:
                KxCloudSync.setEnabled(!KxCloudSync.isEnabled());
                listView.adapter.update(true);
                break;
            case ID_SYNC:
                if (syncing) {
                    break;
                }
                syncing = true;
                listView.adapter.update(true);
                KxCloudSync.syncNow(result -> {
                    syncing = false;
                    if (fragmentView == null) {
                        return;
                    }
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, result).show();
                    shownSignature = "";
                    listView.adapter.update(true);
                    refresh();
                });
                break;
            case ID_EXPORT:
                exportBackup();
                break;
            case ID_SHARE_TEXT:
                shareAsText();
                break;
            case ID_CSV:
                MusicStats.getInstance().exportCsv(owner, csv -> {
                    if (csv == null) {
                        BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not create the table.", "Не удалось создать таблицу.")).show();
                        return;
                    }
                    try {
                        final String date = new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());
                        final File file = new File(shareDir(), "kx7-music-" + date + ".csv");
                        try (FileOutputStream out = new FileOutputStream(file)) {
                            out.write(csv.getBytes("UTF-8"));
                        }
                        shareFile(file, "text/csv");
                    } catch (Exception e) {
                        FileLog.e(e);
                    }
                });
                break;
            case ID_IMPORT:
                try {
                    final Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                    intent.addCategory(Intent.CATEGORY_OPENABLE);
                    intent.setType("*/*");
                    startActivityForResult(intent, REQUEST_IMPORT);
                } catch (Exception e) {
                    FileLog.e(e);
                }
                break;
        }
    }

    @Override
    protected boolean onLongClick(UItem item, View view, int position, float x, float y) {
        if (item.id >= ID_TRACK && item.id < ID_TRACK + trackRows.length && snapshot != null && item.id - ID_TRACK < snapshot.top.size()) {
            final MusicStats.TopTrack track = snapshot.top.get(item.id - ID_TRACK);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            final AlertDialog dialog = new AlertDialog.Builder(getContext(), getResourceProvider())
                    .setTitle(t("Remove from statistics?", "Убрать из статистики?"))
                    .setMessage(title + t(" will disappear from your statistics for all time. This cannot be undone.", " исчезнет из статистики за всё время. Это нельзя отменить."))
                    .setPositiveButton(t("Remove", "Убрать"), (d, w) -> MusicStats.getInstance().forgetTrack(owner, track.key, () -> {
                        shownSignature = "";
                        refresh();
                    }))
                    .setNegativeButton(t("Cancel", "Отмена"), null)
                    .create();
            showDialog(dialog);
            final View button = dialog.getButton(DialogInterface.BUTTON_POSITIVE);
            if (button instanceof TextView) {
                ((TextView) button).setTextColor(getThemedColor(Theme.key_text_RedRegular));
            }
            return true;
        }
        return false;
    }

    private void confirmReset() {
        final AlertDialog dialog = new AlertDialog.Builder(getContext(), getResourceProvider())
                .setTitle(t("Reset statistics?", "Сбросить статистику?"))
                .setMessage(t("All listening time and the top lists of this account will be deleted. This cannot be undone.",
                        "Всё время прослушивания и топы этого аккаунта будут удалены. Отменить это нельзя."))
                .setPositiveButton(t("Reset", "Сбросить"), (d, w) -> MusicStats.getInstance().reset(owner, () -> {
                    shownSignature = "";
                    refresh();
                }))
                .setNegativeButton(LocaleController.getString(R.string.Cancel), null)
                .create();
        showDialog(dialog);
        final View button = dialog.getButton(DialogInterface.BUTTON_POSITIVE);
        if (button instanceof TextView) {
            ((TextView) button).setTextColor(getThemedColor(Theme.key_text_RedRegular));
        }
    }

    private File shareDir() {
        // files/cache is exposed by the app's FileProvider (xml/provider_paths)
        final File dir = new File(ApplicationLoader.applicationContext.getFilesDir(), "cache");
        dir.mkdirs();
        return dir;
    }

    /** The top tracks and artists of the period as plain text, to send to a chat. */
    private void shareAsText() {
        final Activity activity = getParentActivity();
        if (activity == null || snapshot == null || snapshot.top.isEmpty()) {
            BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Listen to some music first.", "Сначала послушайте музыку.")).show();
            return;
        }
        final StringBuilder b = new StringBuilder();
        b.append("\uD83C\uDFA7 ").append(t("My music", "Моя музыка")).append(" · ").append(periodName(topPeriod)).append('\n');
        b.append(MusicProText.duration(snapshot.listenedMs[topPeriod])).append(" · ").append(MusicProText.plays(snapshot.plays[topPeriod])).append("\n\n");
        b.append(t("Top tracks:", "Топ треков:")).append('\n');
        for (int i = 0; i < Math.min(10, snapshot.top.size()); i++) {
            final MusicStats.TopTrack track = snapshot.top.get(i);
            final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
            b.append(i + 1).append(". ").append(TextUtils.isEmpty(track.artist) ? "" : track.artist + " — ").append(title).append('\n');
        }
        if (!snapshot.topArtists.isEmpty()) {
            b.append('\n').append(t("Top artists:", "Топ исполнителей:")).append('\n');
            for (int i = 0; i < Math.min(5, snapshot.topArtists.size()); i++) {
                b.append(i + 1).append(". ").append(snapshot.topArtists.get(i).name).append('\n');
            }
        }
        b.append('\n').append(t("Counted by kx7", "Посчитано в kx7"));
        final Intent intent = new Intent(Intent.ACTION_SEND);
        intent.setType("text/plain");
        intent.putExtra(Intent.EXTRA_TEXT, b.toString());
        activity.startActivity(Intent.createChooser(intent, null));
    }

    private void shareFile(File file, String mime) {
        final Activity activity = getParentActivity();
        if (activity == null) {
            return;
        }
        final Uri uri = FileProvider.getUriForFile(activity, ApplicationLoader.getApplicationId() + ".provider", file);
        final Intent intent = new Intent(Intent.ACTION_SEND);
        intent.setType(mime);
        intent.putExtra(Intent.EXTRA_STREAM, uri);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        activity.startActivity(Intent.createChooser(intent, null));
    }

    private void exportBackup() {
        MusicStats.getInstance().export(owner, json -> {
            if (json == null) {
                BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("Could not create the backup.", "Не удалось создать копию.")).show();
                return;
            }
            try {
                final String date = new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());
                final File file = new File(shareDir(), "kx7-music-stats-" + date + ".json");
                try (FileOutputStream out = new FileOutputStream(file)) {
                    out.write(json.getBytes("UTF-8"));
                }
                shareFile(file, "application/json");
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    @Override
    public void onActivityResultFragment(int requestCode, int resultCode, Intent data) {
        if (requestCode != REQUEST_IMPORT || resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            return;
        }
        try (InputStream in = ApplicationLoader.applicationContext.getContentResolver().openInputStream(data.getData())) {
            final ByteArrayOutputStream out = new ByteArrayOutputStream();
            final byte[] buf = new byte[16384];
            int n;
            while (in != null && (n = in.read(buf)) > 0 && out.size() < 32 * 1024 * 1024) {
                out.write(buf, 0, n);
            }
            MusicStats.getInstance().importBackup(owner, out.toString("UTF-8"), rows -> {
                if (rows < 0) {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.error, t("This is not a statistics backup.", "Это не резервная копия статистики.")).show();
                } else {
                    BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Statistics restored", "Статистика восстановлена")).show();
                    shownSignature = "";
                    refresh();
                }
            });
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    /** A 1080x1350 card: total, streak and the top 3, ready to post anywhere. */
    private void shareAsPicture() {
        if (snapshot == null) {
            return;
        }
        try {
            final int w = 1080, h = 1350;
            final Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            final Canvas c = new Canvas(bitmap);
            final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
            bg.setShader(new LinearGradient(0, 0, w, h, cardColors(new int[]{0xFF4B3FE8, 0xFFD2449A}), null, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, h, bg);

            final TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
            p.setColor(0xFFFFFFFF);
            p.setTypeface(AndroidUtilities.bold());
            p.setTextSize(54);
            c.drawText(t("My music · ", "Моя музыка · ") + periodName(topPeriod), 80, 150, p);
            p.setTextSize(170);
            c.drawText(MusicProText.hoursDecimal(snapshot.listenedMs[topPeriod]) + t(" h", " ч"), 80, 360, p);
            p.setTypeface(null);
            p.setTextSize(46);
            p.setColor(0xDDFFFFFF);
            c.drawText(MusicProText.tracks(snapshot.trackCount[topPeriod]) + " · " + MusicProText.plays(snapshot.plays[topPeriod]), 80, 440, p);
            c.drawText(t("Streak: ", "Дней подряд: ") + snapshot.streakDays + "  ·  🏆 " + KxGoals.unlockedCount(snapshot) + "/" + KxGoals.ACHIEVEMENTS.length, 80, 510, p);

            float y = 650;
            p.setTypeface(AndroidUtilities.bold());
            p.setColor(0xFFFFFFFF);
            p.setTextSize(52);
            c.drawText(t("Top tracks", "Топ треков"), 80, y, p);
            y += 30;
            final Paint card = new Paint(Paint.ANTI_ALIAS_FLAG);
            card.setColor(0x26FFFFFF);
            for (int i = 0; i < Math.min(3, snapshot.top.size()); i++) {
                final MusicStats.TopTrack track = snapshot.top.get(i);
                final RectF r = new RectF(60, y + 20, w - 60, y + 180);
                c.drawRoundRect(r, 36, 36, card);
                p.setTypeface(AndroidUtilities.bold());
                p.setTextSize(48);
                p.setColor(0xFFFFFFFF);
                c.drawText(String.valueOf(i + 1), 100, y + 120, p);
                final String title = TextUtils.isEmpty(track.title) ? "?" : track.title;
                c.drawText(TextUtils.ellipsize(title, p, w - 420, TextUtils.TruncateAt.END).toString(), 170, y + 90, p);
                p.setTypeface(null);
                p.setTextSize(38);
                p.setColor(0xCCFFFFFF);
                final String artist = TextUtils.isEmpty(track.artist) ? "" : track.artist;
                c.drawText(TextUtils.ellipsize(artist, p, w - 420, TextUtils.TruncateAt.END).toString(), 170, y + 145, p);
                final String time = MusicProText.duration(track.listenedMs);
                c.drawText(time, w - 100 - p.measureText(time), y + 120, p);
                y += 190;
            }
            p.setTextSize(36);
            p.setColor(0xAAFFFFFF);
            c.drawText("kx7", 80, h - 70, p);

            final File file = new File(shareDir(), "music-stats.png");
            try (FileOutputStream out = new FileOutputStream(file)) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
            }
            bitmap.recycle();
            shareFile(file, "image/png");
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    /** An unlocked achievement as a square picture: the emoji, its name and what it took. */
    private void shareAchievement(KxGoals.Achievement a) {
        try {
            final int w = 1080, h = 1080;
            final Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            final Canvas c = new Canvas(bitmap);
            final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
            bg.setShader(new LinearGradient(0, 0, w, h, cardColors(new int[]{0xFF1E1B4B, 0xFF4B3FE8, 0xFFF59E0B}), null, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, h, bg);
            final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
            glow.setColor(0x22FFFFFF);
            c.drawCircle(w / 2f, 400, 250, glow);
            c.drawCircle(w / 2f, 400, 190, glow);

            final TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
            p.setTextAlign(Paint.Align.CENTER);
            p.setTextSize(220);
            c.drawText(a.emoji, w / 2f, 480, p);
            p.setColor(0xCCFFFFFF);
            p.setTextSize(44);
            c.drawText(t("ACHIEVEMENT UNLOCKED", "ДОСТИЖЕНИЕ ПОЛУЧЕНО"), w / 2f, 760, p);
            p.setColor(0xFFFFFFFF);
            p.setTypeface(AndroidUtilities.bold());
            p.setTextSize(96);
            c.drawText(TextUtils.ellipsize(a.name(), p, w - 120, TextUtils.TruncateAt.END).toString(), w / 2f, 870, p);
            p.setTypeface(null);
            p.setTextSize(46);
            p.setColor(0xDDFFFFFF);
            c.drawText(TextUtils.ellipsize(a.description(), p, w - 120, TextUtils.TruncateAt.END).toString(), w / 2f, 950, p);
            p.setTextSize(34);
            p.setColor(0xAAFFFFFF);
            c.drawText("kx7", w / 2f, h - 40, p);

            final File file = new File(shareDir(), "achievement.png");
            try (FileOutputStream out = new FileOutputStream(file)) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
            }
            bitmap.recycle();
            shareFile(file, "image/png");
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    private final java.util.Random quizRandom = new java.util.Random();

    /** One question of the quiz: two of your top tracks of all time, which one played longer. Wrong answer ends it. */
    private void quizRound(MusicStats.Snapshot s, int score) {
        if (getParentActivity() == null) {
            return;
        }
        final android.content.SharedPreferences prefs = ApplicationLoader.applicationContext.getSharedPreferences("musicpro", android.content.Context.MODE_PRIVATE);
        final int best = prefs.getInt("kx_quiz_best", 0);
        if (s.top.size() < 3) {
            BulletinFactory.of(this).createSimpleBulletin(R.raw.info, t("Listen to a few more tracks first: the quiz needs at least 3.", "Сначала послушайте ещё треков: для викторины нужно хотя бы 3.")).show();
            return;
        }
        if (score % 3 == 2 && quizArtistRound(s, score, best, prefs)) {
            return;
        }
        int a = quizRandom.nextInt(s.top.size());
        int b = quizRandom.nextInt(s.top.size() - 1);
        if (b >= a) {
            b++;
        }
        final MusicStats.TopTrack first = s.top.get(a);
        final MusicStats.TopTrack second = s.top.get(b);
        if (first.listenedMs == second.listenedMs) {
            quizRound(s, score);
            return;
        }
        final CharSequence[] answers = {quizName(first), quizName(second)};
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Which did you play more?", "Что вы слушали больше?"));
        builder.setMessage(t("Score: ", "Счёт: ") + score + "   ·   " + t("Best: ", "Рекорд: ") + best);
        builder.setItems(answers, (d, which) -> {
            final MusicStats.TopTrack picked = which == 0 ? first : second;
            final MusicStats.TopTrack other = which == 0 ? second : first;
            final String detail = quizName(first) + ": " + MusicProText.duration(first.listenedMs) + "\n" + quizName(second) + ": " + MusicProText.duration(second.listenedMs);
            if (picked.listenedMs > other.listenedMs) {
                final int next = score + 1;
                if (next > best) {
                    prefs.edit().putInt("kx_quiz_best", next).apply();
                }
                BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Right! ", "Верно! ") + "+1", detail).show();
                quizRound(s, next);
            } else {
                final AlertDialog.Builder end = new AlertDialog.Builder(getContext(), getResourceProvider());
                end.setTitle(t("Not quite", "Не угадали"));
                end.setMessage(detail + "\n\n" + t("Your score: ", "Ваш счёт: ") + score + (score > best ? t(" — a new record!", " — новый рекорд!") : ""));
                end.setPositiveButton(t("Play again", "Ещё раз"), (d2, w2) -> quizRound(s, 0));
                end.setNegativeButton(t("Close", "Закрыть"), null);
                showDialog(end.create());
            }
        });
        builder.setNegativeButton(t("Stop", "Хватит"), null);
        showDialog(builder.create());
    }

    /** Every third question: "Who performs this track?" with three artists; false when the top has too few artists. */
    private boolean quizArtistRound(MusicStats.Snapshot s, int score, int best, android.content.SharedPreferences prefs) {
        final ArrayList<String> artists = new ArrayList<>();
        final ArrayList<MusicStats.TopTrack> withArtist = new ArrayList<>();
        for (MusicStats.TopTrack track : s.top) {
            if (TextUtils.isEmpty(track.artist) || TextUtils.isEmpty(track.title)) {
                continue;
            }
            withArtist.add(track);
            boolean known = false;
            for (String artist : artists) {
                known |= artist.equalsIgnoreCase(track.artist);
            }
            if (!known) {
                artists.add(track.artist);
            }
        }
        if (artists.size() < 3) {
            return false;
        }
        final MusicStats.TopTrack track = withArtist.get(quizRandom.nextInt(withArtist.size()));
        final ArrayList<String> options = new ArrayList<>();
        options.add(track.artist);
        while (options.size() < 3) {
            final String candidate = artists.get(quizRandom.nextInt(artists.size()));
            boolean taken = false;
            for (String option : options) {
                taken |= option.equalsIgnoreCase(candidate);
            }
            if (!taken) {
                options.add(candidate);
            }
        }
        java.util.Collections.shuffle(options, quizRandom);
        final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
        builder.setTitle(t("Who performs «", "Кто исполняет «") + track.title + "»?");
        builder.setMessage(t("Score: ", "Счёт: ") + score + "   ·   " + t("Best: ", "Рекорд: ") + best);
        builder.setItems(options.toArray(new CharSequence[0]), (d, which) -> {
            if (options.get(which).equalsIgnoreCase(track.artist)) {
                final int next = score + 1;
                if (next > best) {
                    prefs.edit().putInt("kx_quiz_best", next).apply();
                }
                BulletinFactory.of(this).createSimpleBulletin(R.raw.done, t("Right! ", "Верно! ") + "+1", quizName(track)).show();
                quizRound(s, next);
            } else {
                final AlertDialog.Builder end = new AlertDialog.Builder(getContext(), getResourceProvider());
                end.setTitle(t("Not quite", "Не угадали"));
                end.setMessage(quizName(track) + "\n\n" + t("Your score: ", "Ваш счёт: ") + score + (score > best ? t(" — a new record!", " — новый рекорд!") : ""));
                end.setPositiveButton(t("Play again", "Ещё раз"), (d2, w2) -> quizRound(s, 0));
                end.setNegativeButton(t("Close", "Закрыть"), null);
                showDialog(end.create());
            }
        });
        builder.setNegativeButton(t("Stop", "Хватит"), null);
        showDialog(builder.create());
        return true;
    }

    private static String quizName(MusicStats.TopTrack track) {
        final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
        return TextUtils.isEmpty(track.artist) ? title : track.artist + " — " + title;
    }

    /** What played on one day of the 5-week calendar. */
    private void showDay(int daysAgo, long totalMs) {
        final Calendar day = Calendar.getInstance();
        day.add(Calendar.DAY_OF_MONTH, -daysAgo);
        final String title = daysAgo == 0 ? t("Today", "Сегодня") : daysAgo == 1 ? t("Yesterday", "Вчера")
                : LocaleController.getInstance().getFormatterDayMonth().format(day.getTime());
        MusicStats.getInstance().dayTracks(owner, daysAgo, tracks -> {
            if (getParentActivity() == null) {
                return;
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(title + " · " + MusicProText.duration(totalMs));
            if (tracks.isEmpty()) {
                builder.setMessage(t("No music this day.", "В этот день музыки не было."));
            } else {
                final CharSequence[] lines = new CharSequence[tracks.size()];
                for (int i = 0; i < tracks.size(); i++) {
                    lines[i] = quizName(tracks.get(i)) + "  ·  " + MusicProText.duration(tracks.get(i).listenedMs);
                }
                builder.setItems(lines, (d, w) -> {
                });
            }
            builder.setPositiveButton(t("Close", "Закрыть"), null);
            showDialog(builder.create());
        });
    }

    /** The tracks of the artist in the top list, for the selected period. */
    private void showArtist(int index) {
        if (snapshot == null || index >= snapshot.topArtists.size()) {
            return;
        }
        final String artist = snapshot.topArtists.get(index).name;
        MusicStats.getInstance().artistTracks(owner, artist, topPeriod, tracks -> {
            if (getParentActivity() == null) {
                return;
            }
            final CharSequence[] lines = new CharSequence[tracks.size()];
            for (int i = 0; i < tracks.size(); i++) {
                final MusicStats.TopTrack track = tracks.get(i);
                final String title = TextUtils.isEmpty(track.title) ? t("Unknown track", "Неизвестный трек") : track.title;
                lines[i] = (i + 1) + ". " + title + "  ·  " + MusicProText.duration(track.listenedMs) + "  ·  " + MusicProText.plays(track.plays);
            }
            final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
            builder.setTitle(artist + " · " + periodName(topPeriod));
            if (lines.length == 0) {
                builder.setMessage(t("No tracks for this period.", "За этот период треков нет."));
            } else {
                builder.setItems(lines, (d, w) -> {
                });
            }
            builder.setPositiveButton(t("Close", "Закрыть"), null);
            showDialog(builder.create());
        });
    }

    /** "My year in music": a 1080x1920 story card with the year's hours, top artist and track and the records. */
    private void shareYear(MusicStats.Snapshot s) {
        if (getParentActivity() == null) {
            return;
        }
        try {
            final int w = 1080, h = 1920;
            final int year = Calendar.getInstance().get(Calendar.YEAR);
            final Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            final Canvas c = new Canvas(bitmap);
            final Paint bg = new Paint(Paint.ANTI_ALIAS_FLAG);
            bg.setShader(new LinearGradient(0, 0, w * 0.4f, h, cardColors(new int[]{0xFF0F0C29, 0xFF302B63, 0xFFB03A8C}), new float[]{0f, 0.55f, 1f}, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, h, bg);
            final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
            glow.setColor(0x22FFFFFF);
            c.drawCircle(w * 0.85f, h * 0.12f, 260, glow);
            c.drawCircle(w * 0.1f, h * 0.7f, 200, glow);

            final TextPaint p = new TextPaint(Paint.ANTI_ALIAS_FLAG);
            p.setColor(0xFFFFFFFF);
            p.setTypeface(AndroidUtilities.bold());
            p.setTextSize(64);
            c.drawText(t("My ", "Мой ") + year + t(" in music", " год в музыке"), 90, 200, p);
            p.setTextSize(220);
            c.drawText(MusicProText.hoursDecimal(s.listenedMs[MusicStats.PERIOD_YEAR]), 90, 470, p);
            p.setTypeface(null);
            p.setTextSize(52);
            p.setColor(0xDDFFFFFF);
            c.drawText(t("hours of music this year", "часов музыки за год"), 90, 550, p);

            float y = 700;
            final float maxW = w - 180;
            if (!s.topArtists.isEmpty()) {
                p.setTextSize(40);
                p.setColor(0xAAFFFFFF);
                c.drawText(t("ARTIST OF THE YEAR", "ИСПОЛНИТЕЛЬ ГОДА"), 90, y, p);
                p.setTypeface(AndroidUtilities.bold());
                p.setColor(0xFFFFFFFF);
                p.setTextSize(84);
                c.drawText(TextUtils.ellipsize(s.topArtists.get(0).name, p, maxW, TextUtils.TruncateAt.END).toString(), 90, y + 100, p);
                p.setTypeface(null);
                p.setTextSize(42);
                p.setColor(0xCCFFFFFF);
                c.drawText(MusicProText.duration(s.topArtists.get(0).listenedMs), 90, y + 160, p);
                y += 260;
            }
            if (!s.top.isEmpty()) {
                final MusicStats.TopTrack track = s.top.get(0);
                p.setTextSize(40);
                p.setColor(0xAAFFFFFF);
                c.drawText(t("TRACK OF THE YEAR", "ТРЕК ГОДА"), 90, y, p);
                p.setTypeface(AndroidUtilities.bold());
                p.setColor(0xFFFFFFFF);
                p.setTextSize(72);
                c.drawText(TextUtils.ellipsize(TextUtils.isEmpty(track.title) ? "?" : track.title, p, maxW, TextUtils.TruncateAt.END).toString(), 90, y + 90, p);
                p.setTypeface(null);
                p.setTextSize(42);
                p.setColor(0xCCFFFFFF);
                c.drawText(TextUtils.ellipsize((TextUtils.isEmpty(track.artist) ? "" : track.artist + " · ") + MusicProText.plays(track.plays), p, maxW, TextUtils.TruncateAt.END).toString(), 90, y + 150, p);
                y += 250;
            }
            final Paint card = new Paint(Paint.ANTI_ALIAS_FLAG);
            card.setColor(0x26FFFFFF);
            final String[][] facts = {
                    {String.valueOf(s.trackCount[MusicStats.PERIOD_YEAR]), t("different tracks", "разных треков")},
                    {String.valueOf(s.longestStreak), t("days in a row, record", "дней подряд, рекорд")},
                    {String.valueOf(s.activeDaysThisYear), t("days with music", "дней с музыкой")},
                    {KxGoals.unlockedCount(s) + "/" + KxGoals.ACHIEVEMENTS.length, t("achievements", "достижений")},
            };
            final float cardW = (w - 180 - 30) / 2f;
            for (int i = 0; i < facts.length; i++) {
                final float left = 90 + (i % 2) * (cardW + 30);
                final float top = y + (i / 2) * 230;
                c.drawRoundRect(new RectF(left, top, left + cardW, top + 200), 40, 40, card);
                p.setTypeface(AndroidUtilities.bold());
                p.setColor(0xFFFFFFFF);
                p.setTextSize(76);
                c.drawText(facts[i][0], left + 40, top + 105, p);
                p.setTypeface(null);
                p.setTextSize(36);
                p.setColor(0xCCFFFFFF);
                c.drawText(TextUtils.ellipsize(facts[i][1], p, cardW - 80, TextUtils.TruncateAt.END).toString(), left + 40, top + 160, p);
            }
            p.setTextSize(38);
            p.setColor(0xAAFFFFFF);
            c.drawText(t("Counted by kx7", "Посчитано в kx7"), 90, h - 90, p);

            final File file = new File(shareDir(), "music-year.png");
            try (FileOutputStream out = new FileOutputStream(file)) {
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out);
            }
            bitmap.recycle();
            shareFile(file, "image/png");
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    private void selectPeriod(int period) {
        if (period == topPeriod) {
            return;
        }
        topPeriod = period;
        shownSignature = "";
        if (snapshot != null) {
            cardsView.set(snapshot, topPeriod);
        }
        refresh();
    }

    /** Big all-time number on top, with the account, streak and plays. */
    private class HeroView extends FrameLayout {
        private final TextView labelView;
        private final TextView valueView;
        private final TextView captionView;
        private final Paint bgPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();

        HeroView(Context context) {
            super(context);
            setWillNotDraw(false);
            final LinearLayout column = new LinearLayout(context);
            column.setOrientation(LinearLayout.VERTICAL);

            labelView = new TextView(context);
            labelView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            labelView.setTextColor(0xD9FFFFFF);
            labelView.setSingleLine();
            labelView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(labelView);

            valueView = new TextView(context);
            valueView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 40);
            valueView.setTypeface(AndroidUtilities.bold());
            valueView.setTextColor(0xFFFFFFFF);
            column.addView(valueView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));

            captionView = new TextView(context);
            captionView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            captionView.setTextColor(0xD9FFFFFF);
            column.addView(captionView);

            addView(column, LayoutHelper.createFrame(LayoutHelper.MATCH_PARENT, LayoutHelper.WRAP_CONTENT, Gravity.CENTER_VERTICAL, 34, 22, 34, 22));
        }

        void set(MusicStats.Snapshot s) {
            final String name = accountName();
            labelView.setText(TextUtils.isEmpty(name) ? t("Listened in total", "Всего прослушано") : t("Listened in total · ", "Всего прослушано · ") + name);
            valueView.setText(MusicProText.hoursDecimal(s.listenedMs[MusicStats.PERIOD_ALL]) + t(" h", " ч"));
            captionView.setText(MusicProText.duration(s.listenedMs[MusicStats.PERIOD_ALL]) + " · " + MusicProText.tracks(s.trackCount[MusicStats.PERIOD_ALL])
                    + "\n🔥 " + t("Streak: ", "Дней подряд: ") + s.streakDays + " · " + MusicProText.plays(s.plays[MusicStats.PERIOD_ALL]));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            bgPaint.setShader(new LinearGradient(0, 0, w, h, 0xFF5B5BF0, 0xFFB44CE8, Shader.TileMode.CLAMP));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            rect.set(dp(14), dp(10), getWidth() - dp(14), getHeight() - dp(10));
            canvas.drawRoundRect(rect, dp(18), dp(18), bgPaint);
            super.onDraw(canvas);
        }
    }

    /** 2x2 cards: today, month, year, all time. Tapping one picks the period of the top lists. */
    private class CardsView extends View {
        private final Paint cardPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint valuePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint subPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final RectF[] rects = {new RectF(), new RectF(), new RectF(), new RectF()};
        private final LinearGradient[] gradients = new LinearGradient[4];
        private final long[] ms = new long[4];
        private final int[] tracks = new int[4];
        private int selected = MusicStats.PERIOD_MONTH;
        private final boolean appTime;

        CardsView(Context context, boolean appTime) {
            super(context);
            this.appTime = appTime;
            labelPaint.setTextSize(dp(13));
            labelPaint.setColor(0xE6FFFFFF);
            valuePaint.setTextSize(dp(22));
            valuePaint.setTypeface(AndroidUtilities.bold());
            valuePaint.setColor(0xFFFFFFFF);
            subPaint.setTextSize(dp(12));
            subPaint.setColor(0xCCFFFFFF);
            strokePaint.setStyle(Paint.Style.STROKE);
            strokePaint.setStrokeWidth(dp(2.5f));
            strokePaint.setColor(0xFFFFFFFF);
        }

        void set(MusicStats.Snapshot s, int selectedPeriod) {
            System.arraycopy(appTime ? s.appMs : s.listenedMs, 0, ms, 0, 4);
            System.arraycopy(s.trackCount, 0, tracks, 0, 4);
            selected = selectedPeriod;
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(10 + 92 + 10 + 92 + 10));
        }

        @Override
        protected void onSizeChanged(int w, int h, int oldw, int oldh) {
            super.onSizeChanged(w, h, oldw, oldh);
            final float gap = dp(10);
            final float side = dp(14);
            final float cardW = (w - side * 2 - gap) / 2f;
            final float cardH = dp(92);
            for (int i = 0; i < 4; i++) {
                final float left = side + (i % 2) * (cardW + gap);
                final float top = gap + (i / 2) * (cardH + gap);
                rects[i].set(left, top, left + cardW, top + cardH);
                gradients[i] = new LinearGradient(rects[i].left, rects[i].top, rects[i].right, rects[i].bottom,
                        (appTime ? APP_GRADIENTS : CARD_GRADIENTS)[i][0], (appTime ? APP_GRADIENTS : CARD_GRADIENTS)[i][1], Shader.TileMode.CLAMP);
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            for (int i = 0; i < 4; i++) {
                final RectF r = rects[i];
                if (gradients[i] == null) {
                    continue;
                }
                cardPaint.setShader(gradients[i]);
                canvas.drawRoundRect(r, dp(16), dp(16), cardPaint);
                if (i == selected) {
                    final float inset = strokePaint.getStrokeWidth() / 2f + dp(2);
                    canvas.drawRoundRect(r.left + inset, r.top + inset, r.right - inset, r.bottom - inset, dp(14), dp(14), strokePaint);
                }
                final float x = r.left + dp(14);
                final float maxW = r.width() - dp(28);
                canvas.drawText(ellipsize(periodName(i), labelPaint, maxW), x, r.top + dp(26), labelPaint);
                canvas.drawText(ellipsize(MusicProText.duration(ms[i]), valuePaint, maxW), x, r.top + dp(56), valuePaint);
                canvas.drawText(ellipsize(appTime ? MusicProText.hoursDecimal(ms[i]) + t(" h in the app", " ч в приложении") : MusicProText.tracks(tracks[i]), subPaint, maxW), x, r.top + dp(78), subPaint);
            }
        }

        private String ellipsize(String s, TextPaint paint, float width) {
            return TextUtils.ellipsize(s, paint, width, TextUtils.TruncateAt.END).toString();
        }

        @SuppressLint("ClickableViewAccessibility")
        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (appTime) {
                return super.onTouchEvent(event);
            }
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_UP) {
                for (int i = 0; i < 4; i++) {
                    if (rects[i].contains(event.getX(), event.getY())) {
                        selectPeriod(i);
                        return true;
                    }
                }
            }
            return super.onTouchEvent(event);
        }
    }

    /** Bars for the last 7 days, today on the right. */
    private class WeekView extends View {
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint valuePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[7];
        private final int[] days = new int[7];
        private final RectF r = new RectF();
        private final boolean appTime;

        WeekView(Context context, boolean appTime) {
            super(context);
            this.appTime = appTime;
            labelPaint.setTextSize(dp(12));
            labelPaint.setTextAlign(Paint.Align.CENTER);
            valuePaint.setTextSize(dp(11));
            valuePaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(appTime ? s.appLastWeekMs : s.lastWeekMs, 0, ms, 0, 7);
            System.arraycopy(s.lastWeekDays, 0, days, 0, 7);
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(150));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (long v : ms) {
                max = Math.max(max, v);
            }
            labelPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            valuePaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 7f;
            final float barW = Math.min(dp(26), slot * 0.6f);
            final float bottom = getHeight() - dp(26);
            final float maxH = bottom - dp(24);
            final String[] names = new java.text.DateFormatSymbols(MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).getShortWeekdays();
            for (int i = 0; i < 7; i++) {
                final float cx = side + slot * i + slot / 2f;
                final float hgt = ms[i] <= 0 ? dp(3) : Math.max(dp(6), maxH * ms[i] / (float) max);
                r.set(cx - barW / 2f, bottom - hgt, cx + barW / 2f, bottom);
                final int[][] palette = appTime ? APP_GRADIENTS : CARD_GRADIENTS;
                barPaint.setColor(i == 6 ? palette[1][0] : palette[0][0]);
                barPaint.setAlpha(ms[i] <= 0 ? 60 : 255);
                canvas.drawRoundRect(r, dp(6), dp(6), barPaint);
                if (ms[i] > 0) {
                    final long minutes = Math.max(1, ms[i] / 60000);
                    canvas.drawText(minutes >= 60 ? (minutes / 60) + t("h", "ч") : minutes + t("m", "м"), cx, bottom - hgt - dp(5), valuePaint);
                }
                final String dayName = days[i] > 0 && days[i] < names.length ? names[days[i]] : "";
                canvas.drawText(i == 6 ? t("today", "сег.") : dayName, cx, getHeight() - dp(8), labelPaint);
            }
        }
    }

    /** Today's listening against the daily goal: a gradient bar and the minutes left. */
    private class GoalView extends View {
        private final Paint trackPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint titlePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint subPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final RectF r = new RectF();
        private long todayMs;

        GoalView(Context context) {
            super(context);
            titlePaint.setTextSize(dp(17));
            titlePaint.setTypeface(AndroidUtilities.bold());
            subPaint.setTextSize(dp(13));
        }

        void set(MusicStats.Snapshot s) {
            todayMs = s.listenedMs[MusicStats.PERIOD_TODAY];
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(86));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            final long goalMs = Math.max(1, KxGoals.goalMinutes()) * 60_000L;
            final float progress = Math.min(1f, todayMs / (float) goalMs);
            final float side = dp(20);
            titlePaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
            subPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            final long minutes = todayMs / 60_000L;
            final String title = progress >= 1f
                    ? t("Goal reached! ", "Цель взята! ") + "🎯"
                    : minutes + t(" of ", " из ") + KxGoals.goalMinutes() + t(" min today", " мин сегодня");
            canvas.drawText(title, side, dp(30), titlePaint);
            final String percent = Math.round(progress * 100) + "%";
            canvas.drawText(percent, getWidth() - side - subPaint.measureText(percent), dp(30), subPaint);
            r.set(side, dp(46), getWidth() - side, dp(60));
            trackPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            trackPaint.setAlpha(40);
            canvas.drawRoundRect(r, dp(7), dp(7), trackPaint);
            if (progress > 0) {
                final float right = r.left + Math.max(r.height(), r.width() * progress);
                fillPaint.setShader(new LinearGradient(r.left, 0, r.right, 0, CARD_GRADIENTS[1][0], CARD_GRADIENTS[1][1], Shader.TileMode.CLAMP));
                canvas.drawRoundRect(r.left, r.top, right, r.bottom, dp(7), dp(7), fillPaint);
            }
            final String left = progress >= 1f
                    ? t("Every day you reach it counts.", "Каждый такой день засчитывается.")
                    : t("Left: ", "Осталось: ") + Math.max(1, (goalMs - todayMs + 59_999) / 60_000L) + t(" min", " мин");
            canvas.drawText(left, side, dp(78), subPaint);
        }
    }

    /** A 7x5 calendar of the last 35 days: the more you listened, the brighter the square. */
    private static String halfYearText(MusicStats.Snapshot s) {
        int days = 0;
        for (long v : s.last182Ms) {
            if (v > 0) {
                days++;
            }
        }
        return t("Every square is a day, darker means more music. Days with music in 26 weeks: ", "Каждый квадрат — день, чем ярче, тем больше музыки. Дней с музыкой за 26 недель: ") + days + t(". Tap a day to see what played.", ". Нажмите на день, чтобы увидеть, что играло.");
    }

    /** 26 weeks as a grid like a contributions calendar: a column per week, Monday on top, today last. */
    private class HalfYearView extends View {
        private final Paint cellPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[182];
        private int shift;
        private final RectF r = new RectF();
        private int downCell = -1;

        HalfYearView(Context context) {
            super(context);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(s.last182Ms, 0, ms, 0, 182);
            shift = (s.last182FirstDay + 5) % 7;
            invalidate();
        }

        private float slot() {
            return (getWidth() - dp(16) * 2) / 27f;
        }

        private int cellAt(float x, float y) {
            final float slot = slot();
            final int col = (int) ((x - dp(16)) / slot);
            final int row = (int) ((y - dp(6)) / slot);
            if (x < dp(16) || col < 0 || col >= 27 || row < 0 || row >= 7) {
                return -1;
            }
            final int i = col * 7 + row - shift;
            return i >= 0 && i < 182 ? i : -1;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                downCell = cellAt(event.getX(), event.getY());
                return downCell >= 0;
            }
            if (event.getAction() == MotionEvent.ACTION_UP && downCell >= 0 && downCell == cellAt(event.getX(), event.getY())) {
                showDay(181 - downCell, ms[downCell]);
                downCell = -1;
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_CANCEL) {
                downCell = -1;
            }
            return downCell >= 0;
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            final int width = MeasureSpec.getSize(widthMeasureSpec);
            setMeasuredDimension(width, (int) ((width - dp(16) * 2) / 27f * 7 + dp(12)));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (long v : ms) {
                max = Math.max(max, v);
            }
            final int accent = CARD_GRADIENTS[1][0];
            final int grey = getThemedColor(Theme.key_windowBackgroundWhiteGrayText);
            final float slot = slot();
            final float cell = slot - dp(2.5f);
            for (int i = 0; i < 182; i++) {
                final int j = i + shift;
                final float left = dp(16) + (j / 7) * slot;
                final float top = dp(6) + (j % 7) * slot;
                r.set(left, top, left + cell, top + cell);
                if (ms[i] <= 0) {
                    cellPaint.setColor(grey);
                    cellPaint.setAlpha(36);
                } else {
                    cellPaint.setColor(accent);
                    cellPaint.setAlpha((int) (70 + 185 * Math.min(1f, ms[i] / (float) max)));
                }
                canvas.drawRoundRect(r, dp(2.5f), dp(2.5f), cellPaint);
            }
        }
    }

    private class MonthView extends View {
        private final Paint cellPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[35];
        private int firstDay = Calendar.MONDAY;
        private final RectF r = new RectF();

        MonthView(Context context) {
            super(context);
            labelPaint.setTextSize(dp(11));
            labelPaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(s.last35Ms, 0, ms, 0, 35);
            firstDay = s.last35FirstDay;
            invalidate();
        }

        private int downCell = -1;

        private int cellAt(float x, float y) {
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 7f;
            if (x < side || x >= getWidth() - side || y < dp(24)) {
                return -1;
            }
            final int col = (int) ((x - side) / slot);
            final int row = (int) ((y - dp(24)) / dp(34));
            final int i = row * 7 + col;
            return row < 5 && col < 7 ? i : -1;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                downCell = cellAt(event.getX(), event.getY());
                return downCell >= 0;
            }
            if (event.getAction() == MotionEvent.ACTION_UP && downCell >= 0 && downCell == cellAt(event.getX(), event.getY())) {
                showDay(34 - downCell, ms[downCell]);
                downCell = -1;
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_CANCEL) {
                downCell = -1;
            }
            return downCell >= 0;
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(24 + 5 * 34 + 8));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (long v : ms) {
                max = Math.max(max, v);
            }
            final int accent = CARD_GRADIENTS[1][0];
            final int grey = getThemedColor(Theme.key_windowBackgroundWhiteGrayText);
            labelPaint.setColor(grey);
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 7f;
            final float cell = Math.min(dp(30), slot - dp(6));
            final String[] names = new java.text.DateFormatSymbols(MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).getShortWeekdays();
            for (int col = 0; col < 7; col++) {
                final int dow = (firstDay - 1 + col) % 7 + 1;
                canvas.drawText(dow < names.length ? names[dow] : "", side + slot * col + slot / 2f, dp(16), labelPaint);
            }
            for (int i = 0; i < 35; i++) {
                final int col = i % 7, row = i / 7;
                final float cx = side + slot * col + slot / 2f;
                final float top = dp(24) + row * dp(34);
                r.set(cx - cell / 2f, top, cx + cell / 2f, top + cell);
                if (ms[i] <= 0) {
                    cellPaint.setColor(grey);
                    cellPaint.setAlpha(36);
                } else {
                    cellPaint.setColor(accent);
                    cellPaint.setAlpha((int) (80 + 175 * Math.min(1f, ms[i] / (float) max)));
                }
                canvas.drawRoundRect(r, dp(7), dp(7), cellPaint);
                if (i == 34) {
                    cellPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
                    cellPaint.setAlpha(255);
                    cellPaint.setStyle(Paint.Style.STROKE);
                    cellPaint.setStrokeWidth(dp(2));
                    canvas.drawRoundRect(r, dp(7), dp(7), cellPaint);
                    cellPaint.setStyle(Paint.Style.FILL);
                }
            }
        }
    }

    /** 12 bars, one per month of this year, with the hours under the longest. */
    private class MonthsView extends View {
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[13];
        private final RectF r = new RectF();

        MonthsView(Context context) {
            super(context);
            labelPaint.setTextSize(dp(11));
            labelPaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(s.monthMs, 0, ms, 0, 13);
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(130));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            int best = 0;
            for (int m = 1; m <= 12; m++) {
                if (ms[m] > max) {
                    max = ms[m];
                    best = m;
                }
            }
            labelPaint.setColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            final String[] letters = MusicProText.isRussian()
                    ? new String[]{"Я", "Ф", "М", "А", "М", "И", "И", "А", "С", "О", "Н", "Д"}
                    : new String[]{"J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"};
            final int current = Calendar.getInstance().get(Calendar.MONTH) + 1;
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 12f;
            final float barW = Math.min(dp(20), slot * 0.6f);
            final float bottom = getHeight() - dp(24);
            final float maxH = bottom - dp(22);
            final int accent = getThemedColor(Theme.key_featuredStickers_addButton);
            for (int m = 1; m <= 12; m++) {
                final float cx = side + slot * (m - 1) + slot / 2f;
                final float height = ms[m] <= 0 ? dp(3) : Math.max(dp(5), maxH * ms[m] / (float) max);
                r.set(cx - barW / 2f, bottom - height, cx + barW / 2f, bottom);
                barPaint.setColor(accent);
                barPaint.setAlpha(m > current ? 40 : m == current ? 255 : 170);
                canvas.drawRoundRect(r, dp(4), dp(4), barPaint);
                canvas.drawText(letters[m - 1], cx, getHeight() - dp(6), labelPaint);
                if (m == best && ms[m] > 0) {
                    canvas.drawText(Math.max(1, Math.round(ms[m] / 3_600_000f)) + t("h", "ч"), cx, bottom - height - dp(5), labelPaint);
                }
            }
        }
    }

    /** 24 bars, one per hour of the day: when you listen. */
    private class HoursView extends View {
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[24];
        private final RectF r = new RectF();

        HoursView(Context context) {
            super(context);
            labelPaint.setTextSize(dp(11));
            labelPaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(s.hourMs, 0, ms, 0, 24);
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(120));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (long v : ms) {
                max = Math.max(max, v);
            }
            final int grey = getThemedColor(Theme.key_windowBackgroundWhiteGrayText);
            labelPaint.setColor(grey);
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 24f;
            final float barW = Math.max(dp(3), slot * 0.62f);
            final float bottom = getHeight() - dp(24);
            final float maxH = bottom - dp(12);
            final int now = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
            for (int h = 0; h < 24; h++) {
                final float cx = side + slot * h + slot / 2f;
                final float height = ms[h] <= 0 ? dp(3) : Math.max(dp(5), maxH * ms[h] / (float) max);
                r.set(cx - barW / 2f, bottom - height, cx + barW / 2f, bottom);
                barPaint.setColor(h < 6 ? CARD_GRADIENTS[1][0] : h < 12 ? CARD_GRADIENTS[2][0] : h < 18 ? CARD_GRADIENTS[0][0] : CARD_GRADIENTS[3][0]);
                barPaint.setAlpha(ms[h] <= 0 ? 60 : h == now ? 255 : 200);
                canvas.drawRoundRect(r, dp(3), dp(3), barPaint);
                if (h % 6 == 0) {
                    canvas.drawText(String.valueOf(h), cx, getHeight() - dp(6), labelPaint);
                }
            }
        }
    }

    /** Seven bars, Monday to Sunday: all-time listening per day of the week, the best one bright. */
    private class WeekdaysView extends View {
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint labelPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final long[] ms = new long[8];
        private final RectF r = new RectF();

        WeekdaysView(Context context) {
            super(context);
            labelPaint.setTextSize(dp(11));
            labelPaint.setTextAlign(Paint.Align.CENTER);
        }

        void set(MusicStats.Snapshot s) {
            System.arraycopy(s.weekdayMs, 0, ms, 0, 8);
            invalidate();
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(130));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            long max = 1;
            for (int d = 1; d <= 7; d++) {
                max = Math.max(max, ms[d]);
            }
            final int grey = getThemedColor(Theme.key_windowBackgroundWhiteGrayText);
            labelPaint.setColor(grey);
            final String[] names = new java.text.DateFormatSymbols(MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).getShortWeekdays();
            final float side = dp(20);
            final float slot = (getWidth() - side * 2) / 7f;
            final float barW = Math.min(dp(28), slot * 0.6f);
            final float bottom = getHeight() - dp(24);
            final float maxH = bottom - dp(24);
            for (int col = 0; col < 7; col++) {
                final int dow = col == 6 ? Calendar.SUNDAY : Calendar.MONDAY + col;
                final float cx = side + slot * col + slot / 2f;
                final float height = ms[dow] <= 0 ? dp(3) : Math.max(dp(5), maxH * ms[dow] / (float) max);
                r.set(cx - barW / 2f, bottom - height, cx + barW / 2f, bottom);
                barPaint.setColor(CARD_GRADIENTS[0][0]);
                barPaint.setAlpha(ms[dow] <= 0 ? 60 : ms[dow] == max ? 255 : 150);
                canvas.drawRoundRect(r, dp(6), dp(6), barPaint);
                if (ms[dow] > 0) {
                    canvas.drawText(MusicProText.hoursDecimal(ms[dow]), cx, bottom - height - dp(6), labelPaint);
                }
                canvas.drawText(dow < names.length ? names[dow] : "", cx, getHeight() - dp(6), labelPaint);
            }
        }
    }

    /** Badges two in a row: the emoji, the name and how far you are. */
    private class AchievementsView extends View {
        private final Paint tilePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint barPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint emojiPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint namePaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final TextPaint subPaint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        private final RectF r = new RectF();
        private MusicStats.Snapshot snapshot;

        AchievementsView(Context context) {
            super(context);
            emojiPaint.setTextSize(dp(24));
            namePaint.setTextSize(dp(14));
            namePaint.setTypeface(AndroidUtilities.bold());
            subPaint.setTextSize(dp(11.5f));
        }

        void set(MusicStats.Snapshot s) {
            snapshot = s;
            invalidate();
        }

        private int downIndex = -1;

        private int tileAt(float x, float y) {
            final float side = dp(14), gap = dp(10);
            final float w = (getWidth() - side * 2 - gap) / 2f;
            final int column = x < side + w + gap / 2f ? 0 : 1;
            final int row = (int) ((y - dp(8)) / dp(86));
            final int index = row * 2 + column;
            return y >= dp(8) && index >= 0 && index < KxGoals.ACHIEVEMENTS.length ? index : -1;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event.getAction() == MotionEvent.ACTION_DOWN) {
                downIndex = tileAt(event.getX(), event.getY());
                return downIndex >= 0;
            }
            if (event.getAction() == MotionEvent.ACTION_UP && downIndex >= 0 && downIndex == tileAt(event.getX(), event.getY()) && snapshot != null) {
                final KxGoals.Achievement a = KxGoals.ACHIEVEMENTS[downIndex];
                final long progress = Math.min(a.target, KxGoals.progress(a, snapshot));
                final AlertDialog.Builder builder = new AlertDialog.Builder(getContext(), getResourceProvider());
                builder.setTitle(a.emoji + " " + t(a.en, a.ru));
                builder.setMessage(t(a.descEn, a.descRu) + "\n\n" + (progress >= a.target
                        ? t("Unlocked ✓", "Получено ✓")
                        : t("Progress: ", "Прогресс: ") + progress + " / " + a.target));
                builder.setPositiveButton(t("OK", "Хорошо"), null);
                if (progress >= a.target) {
                    builder.setNeutralButton(t("Share", "Поделиться"), (d, w) -> shareAchievement(a));
                }
                showDialog(builder.create());
                downIndex = -1;
                return true;
            }
            if (event.getAction() == MotionEvent.ACTION_CANCEL) {
                downIndex = -1;
            }
            return downIndex >= 0;
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            final int rows = (KxGoals.ACHIEVEMENTS.length + 1) / 2;
            setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), dp(8) + rows * dp(86));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            if (snapshot == null) {
                return;
            }
            final float side = dp(14), gap = dp(10);
            final float w = (getWidth() - side * 2 - gap) / 2f;
            final int text = getThemedColor(Theme.key_windowBackgroundWhiteBlackText);
            final int grey = getThemedColor(Theme.key_windowBackgroundWhiteGrayText);
            for (int i = 0; i < KxGoals.ACHIEVEMENTS.length; i++) {
                final KxGoals.Achievement a = KxGoals.ACHIEVEMENTS[i];
                final long progress = Math.min(a.target, KxGoals.progress(a, snapshot));
                final boolean done = progress >= a.target;
                final float left = side + (i % 2) * (w + gap);
                final float top = dp(8) + (i / 2) * dp(86);
                r.set(left, top, left + w, top + dp(76));
                if (done) {
                    tilePaint.setShader(new LinearGradient(r.left, r.top, r.right, r.bottom, CARD_GRADIENTS[i % 4][0], CARD_GRADIENTS[i % 4][1], Shader.TileMode.CLAMP));
                    tilePaint.setAlpha(255);
                } else {
                    tilePaint.setShader(null);
                    tilePaint.setColor(grey);
                    tilePaint.setAlpha(28);
                }
                canvas.drawRoundRect(r, dp(14), dp(14), tilePaint);
                emojiPaint.setAlpha(done ? 255 : 110);
                canvas.drawText(a.emoji, r.left + dp(10), r.top + dp(36), emojiPaint);
                final float tx = r.left + dp(46);
                final float maxW = r.right - tx - dp(8);
                namePaint.setColor(done ? 0xFFFFFFFF : text);
                subPaint.setColor(done ? 0xDDFFFFFF : grey);
                canvas.drawText(TextUtils.ellipsize(a.name(), namePaint, maxW, TextUtils.TruncateAt.END).toString(), tx, r.top + dp(26), namePaint);
                canvas.drawText(TextUtils.ellipsize(a.description(), subPaint, maxW, TextUtils.TruncateAt.END).toString(), tx, r.top + dp(44), subPaint);
                final String count = done ? "✓" : progress + " / " + a.target;
                canvas.drawText(count, tx, r.top + dp(66), subPaint);
                if (!done) {
                    final float barLeft = tx + subPaint.measureText(count) + dp(8);
                    final float barRight = r.right - dp(10);
                    if (barRight > barLeft + dp(10)) {
                        barPaint.setColor(grey);
                        barPaint.setAlpha(50);
                        canvas.drawRoundRect(barLeft, r.top + dp(60), barRight, r.top + dp(66), dp(3), dp(3), barPaint);
                        barPaint.setColor(CARD_GRADIENTS[i % 4][0]);
                        barPaint.setAlpha(255);
                        canvas.drawRoundRect(barLeft, r.top + dp(60), barLeft + (barRight - barLeft) * progress / (float) a.target, r.top + dp(66), dp(3), dp(3), barPaint);
                    }
                }
            }
        }
    }

    /** One line of a top list: rank, title and subtitle, time on the right. */
    private class Row extends LinearLayout {
        private final TextView rankView;
        private final TextView titleView;
        private final TextView subtitleView;
        private final TextView timeView;
        private final Paint dividerPaint = new Paint();
        private boolean divider;

        Row(Context context) {
            super(context);
            setOrientation(HORIZONTAL);
            setGravity(Gravity.CENTER_VERTICAL);
            setWillNotDraw(false);
            setPadding(dp(18), dp(10), dp(18), dp(10));

            rankView = new TextView(context);
            rankView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 17);
            rankView.setTypeface(AndroidUtilities.bold());
            rankView.setGravity(Gravity.CENTER);
            addView(rankView, LayoutHelper.createLinear(34, LayoutHelper.WRAP_CONTENT));

            final LinearLayout column = new LinearLayout(context);
            column.setOrientation(VERTICAL);
            titleView = new TextView(context);
            titleView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 16);
            titleView.setSingleLine();
            titleView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(titleView);
            subtitleView = new TextView(context);
            subtitleView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 13);
            subtitleView.setSingleLine();
            subtitleView.setEllipsize(TextUtils.TruncateAt.END);
            column.addView(subtitleView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT, 0, 2, 0, 0));
            addView(column, LayoutHelper.createLinear(0, LayoutHelper.WRAP_CONTENT, 1f, 8, 0, 8, 0));

            timeView = new TextView(context);
            timeView.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 14);
            timeView.setTypeface(AndroidUtilities.bold());
            addView(timeView, LayoutHelper.createLinear(LayoutHelper.WRAP_CONTENT, LayoutHelper.WRAP_CONTENT));
        }

        void set(int rank, String title, String subtitle, String time, boolean divider) {
            this.divider = divider;
            rankView.setText(String.valueOf(rank));
            rankView.setTextColor(rank <= 3 ? CARD_GRADIENTS[rank - 1][0] : getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            titleView.setText(title);
            titleView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlackText));
            subtitleView.setText(subtitle);
            subtitleView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteGrayText));
            timeView.setText(time);
            timeView.setTextColor(getThemedColor(Theme.key_windowBackgroundWhiteBlueText4));
            dividerPaint.setColor(getThemedColor(Theme.key_divider));
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (divider) {
                canvas.drawRect(dp(60), getHeight() - Math.max(1, dp(0.5f)), getWidth(), getHeight(), dividerPaint);
            }
        }
    }
}
