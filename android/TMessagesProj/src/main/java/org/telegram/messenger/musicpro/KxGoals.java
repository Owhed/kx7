package org.telegram.messenger.musicpro;

import static org.telegram.messenger.musicpro.MusicProText.t;

import android.content.Context;
import android.content.SharedPreferences;

import org.telegram.messenger.ApplicationLoader;

/**
 * Music goals: a daily listening goal and achievements counted from the local statistics.
 */
public final class KxGoals {

    public static final int[] GOAL_MINUTES = {0, 15, 30, 60, 90, 120, 180};

    private static final String GOAL_CHANNEL_ID = "kx7_goal";

    /** "Tell me when the goal is reached": a notification once a day. On until turned off. */
    public static boolean goalNotify() {
        return goalPrefs().getBoolean("kx_goal_notify", true);
    }

    public static void setGoalNotify(boolean value) {
        goalPrefs().edit().putBoolean("kx_goal_notify", value).apply();
    }

    private static SharedPreferences goalPrefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE);
    }

    /** "Week in music": a notification on Monday with last week's time and top artist. On until turned off. */
    public static boolean weeklyRecap() {
        return goalPrefs().getBoolean("kx_weekly_recap", true);
    }

    public static void setWeeklyRecap(boolean value) {
        goalPrefs().edit().putBoolean("kx_weekly_recap", value).apply();
    }

    /** "New records": a notification the first time a day beats your best day (from 30 minutes on). */
    public static boolean recordNotify() {
        return goalPrefs().getBoolean("kx_record_notify", true);
    }

    public static void setRecordNotify(boolean value) {
        goalPrefs().edit().putBoolean("kx_record_notify", value).apply();
    }

    /** Cheap check before the best day is looked up: on, 30 minutes or more, not told yet today. */
    static boolean shouldCheckRecord(int day, long todayMs) {
        return recordNotify() && todayMs >= 30 * 60_000L && goalPrefs().getInt("kx_record_day", 0) != day;
    }

    static void checkRecord(int day, long todayMs, long bestBeforeMs) {
        if (bestBeforeMs < 30 * 60_000L || todayMs <= bestBeforeMs) {
            return;
        }
        goalPrefs().edit().putInt("kx_record_day", day).apply();
        postNotification(77084, t("🏅 New record!", "🏅 Новый рекорд!"),
                t("Today is your most musical day: " + MusicProText.duration(todayMs) + ". The old record was " + MusicProText.duration(bestBeforeMs) + ".",
                        "Сегодня ваш самый музыкальный день: " + MusicProText.duration(todayMs) + ". Прошлый рекорд — " + MusicProText.duration(bestBeforeMs) + "."));
    }

    /** "Time limit for kx7": minutes a day after which kx7 reminds you to take a break; 0 is off. */
    public static final int[] APP_LIMIT_MINUTES = {0, 30, 60, 120, 180, 240};

    public static int appLimitMinutes() {
        return goalPrefs().getInt("kx_app_limit", 0);
    }

    public static void setAppLimitMinutes(int minutes) {
        goalPrefs().edit().putInt("kx_app_limit", minutes).apply();
    }

    /** Called with today's time in kx7: reminds once a day when it first passes the limit. */
    static void checkAppLimit(int day, long todayMs) {
        try {
            final int limit = appLimitMinutes();
            if (limit <= 0 || todayMs < limit * 60_000L) {
                return;
            }
            final SharedPreferences prefs = goalPrefs();
            if (prefs.getInt("kx_app_limit_day", 0) == day) {
                return;
            }
            prefs.edit().putInt("kx_app_limit_day", day).apply();
            postNotification(77083, t("⏳ Time for a break?", "⏳ Пора отдохнуть?"),
                    t("You have spent " + MusicProText.duration(todayMs) + " in kx7 today, more than your limit.", "Сегодня вы провели в kx7 " + MusicProText.duration(todayMs) + " — больше вашего лимита."));
        } catch (Throwable e) {
            org.telegram.messenger.FileLog.e(e);
        }
    }

    /** "Streak reminder": at 20:00 a notification when music days in a row would end because nothing was played today. */
    public static boolean streakReminder() {
        return goalPrefs().getBoolean("kx_streak_reminder", true);
    }

    public static void setStreakReminder(boolean value) {
        goalPrefs().edit().putBoolean("kx_streak_reminder", value).apply();
        if (!value) {
            try {
                final android.app.AlarmManager alarms = (android.app.AlarmManager) ApplicationLoader.applicationContext.getSystemService(Context.ALARM_SERVICE);
                alarms.cancel(streakIntent());
            } catch (Throwable e) {
                org.telegram.messenger.FileLog.e(e);
            }
        }
    }

    public static final String ACTION_STREAK = "org.musicpro.tg.KX_STREAK_REMINDER";

    private static android.app.PendingIntent streakIntent() {
        final Context context = ApplicationLoader.applicationContext;
        final android.content.Intent intent = new android.content.Intent(context, KxMusicWidget.class).setAction(ACTION_STREAK);
        return android.app.PendingIntent.getBroadcast(context, 77081, intent, android.app.PendingIntent.FLAG_UPDATE_CURRENT | android.app.PendingIntent.FLAG_IMMUTABLE);
    }

    /**
     * Called after listening is recorded: counts the days in a row and, once a day, sets the reminder for tomorrow
     * 20:00. Listening tomorrow sets it again for the day after, so it only goes off on a day without music.
     */
    static void scheduleStreakReminder(int day, int yesterday) {
        try {
            final SharedPreferences prefs = goalPrefs();
            final int last = prefs.getInt("kx_streak_day", 0);
            if (last == day) {
                return;
            }
            final int run = last == yesterday ? prefs.getInt("kx_streak_run", 0) + 1 : 1;
            prefs.edit().putInt("kx_streak_day", day).putInt("kx_streak_run", run).apply();
            if (!streakReminder()) {
                return;
            }
            final java.util.Calendar at = java.util.Calendar.getInstance();
            at.add(java.util.Calendar.DAY_OF_MONTH, 1);
            at.set(java.util.Calendar.HOUR_OF_DAY, 20);
            at.set(java.util.Calendar.MINUTE, 0);
            at.set(java.util.Calendar.SECOND, 0);
            final android.app.AlarmManager alarms = (android.app.AlarmManager) ApplicationLoader.applicationContext.getSystemService(Context.ALARM_SERVICE);
            alarms.set(android.app.AlarmManager.RTC_WAKEUP, at.getTimeInMillis(), streakIntent());
        } catch (Throwable e) {
            org.telegram.messenger.FileLog.e(e);
        }
    }

    /** The alarm of {@link #scheduleStreakReminder}: nothing was played today yet. */
    static void onStreakReminder() {
        final int run = goalPrefs().getInt("kx_streak_run", 0);
        if (!streakReminder() || run < 2) {
            return;
        }
        postNotification(77081, t("🔥 Keep your streak", "🔥 Не прерывайте серию"),
                t("You have listened to music " + run + " days in a row. Play something today to keep it going.",
                        "Вы слушаете музыку " + run + " дн. подряд. Включите что-нибудь сегодня, чтобы не прервать серию."));
    }

    static void notifyMonthly(String month, long totalMs, String artist) {
        final String text = t("You listened to music for " + MusicProText.duration(totalMs), "Вы слушали музыку " + MusicProText.duration(totalMs))
                + (artist == null ? "" : t(". Artist of the month: " + artist, ". Исполнитель месяца: " + artist)) + ".";
        postNotification(77082, t("📅 Your " + month + " in music", "📅 Ваш " + month.toLowerCase(new java.util.Locale("ru")) + " в музыке"), text);
    }

    static void notifyWeekly(long totalMs, String artist) {
        final String text = t("You listened to music for " + MusicProText.duration(totalMs), "Вы слушали музыку " + MusicProText.duration(totalMs))
                + (artist == null ? "" : t(". Top artist: " + artist, ". Топ-исполнитель: " + artist)) + ".";
        postNotification(77080, t("🎧 Your week in music", "🎧 Ваша неделя в музыке"), text);
    }

    private static void postNotification(int id, String title, String text) {
        try {
            final Context context = ApplicationLoader.applicationContext;
            final android.app.NotificationManager manager = (android.app.NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
            if (android.os.Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(GOAL_CHANNEL_ID) == null) {
                manager.createNotificationChannel(new android.app.NotificationChannel(GOAL_CHANNEL_ID, t("Music goal", "Цель по музыке"), android.app.NotificationManager.IMPORTANCE_DEFAULT));
            }
            final android.content.Intent open = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
            final androidx.core.app.NotificationCompat.Builder builder = new androidx.core.app.NotificationCompat.Builder(context, GOAL_CHANNEL_ID)
                    .setSmallIcon(org.telegram.messenger.R.drawable.notification)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setStyle(new androidx.core.app.NotificationCompat.BigTextStyle().bigText(text))
                    .setAutoCancel(true);
            if (open != null) {
                builder.setContentIntent(android.app.PendingIntent.getActivity(context, id, open, android.app.PendingIntent.FLAG_UPDATE_CURRENT | android.app.PendingIntent.FLAG_IMMUTABLE));
            }
            manager.notify(id, builder.build());
        } catch (Throwable e) {
            org.telegram.messenger.FileLog.e(e);
        }
    }

    /** Called after listening is recorded with today's total: notifies once when it first reaches the goal. */
    static void checkGoal(int day, long todayMs) {
        try {
            final int goal = goalMinutes();
            if (goal <= 0 || !goalNotify() || todayMs < goal * 60_000L) {
                return;
            }
            final SharedPreferences prefs = goalPrefs();
            if (prefs.getInt("kx_goal_notified_day", 0) == day) {
                return;
            }
            prefs.edit().putInt("kx_goal_notified_day", day).apply();
            postNotification(77079, t("🎯 Goal reached!", "🎯 Цель взята!"),
                    t("Today you listened to music for " + MusicProText.duration(todayMs) + ". Keep it up!", "Сегодня вы слушали музыку " + MusicProText.duration(todayMs) + ". Так держать!"));
        } catch (Throwable e) {
            org.telegram.messenger.FileLog.e(e);
        }
    }

    private static final long H = 3_600_000L;

    /** id, emoji, English and Russian name, English and Russian description, target. */
    public static final class Achievement {
        public final String id;
        public final String emoji;
        public final String en, ru, descEn, descRu;
        public final long target;

        Achievement(String id, String emoji, String en, String ru, String descEn, String descRu, long target) {
            this.id = id;
            this.emoji = emoji;
            this.en = en;
            this.ru = ru;
            this.descEn = descEn;
            this.descRu = descRu;
            this.target = target;
        }

        public String name() {
            return t(en, ru);
        }

        public String description() {
            return t(descEn, descRu);
        }
    }

    public static final Achievement[] ACHIEVEMENTS = {
            new Achievement("first", "🎧", "First track", "Первый трек", "Play any track", "Включите любой трек", 1),
            new Achievement("hour", "⏱", "First hour", "Первый час", "Listen for 1 hour", "Слушайте 1 час", 1),
            new Achievement("ten", "🔥", "Music lover", "Меломан", "Listen for 10 hours", "Слушайте 10 часов", 10),
            new Achievement("hundred", "💎", "Hundred hours", "Сто часов", "Listen for 100 hours", "Слушайте 100 часов", 100),
            new Achievement("week", "📅", "Week in a row", "Неделя подряд", "Listen 7 days in a row", "Слушайте 7 дней подряд", 7),
            new Achievement("month", "🏆", "Month in a row", "Месяц подряд", "Listen 30 days in a row", "Слушайте 30 дней подряд", 30),
            new Achievement("explorer", "🧭", "Explorer", "Исследователь", "Hear 50 different tracks", "Послушайте 50 разных треков", 50),
            new Achievement("collector", "📀", "Collector", "Коллекционер", "Hear 500 different tracks", "Послушайте 500 разных треков", 500),
            new Achievement("artists", "🎤", "Wide taste", "Широкий вкус", "Hear 25 different artists", "Послушайте 25 исполнителей", 25),
            new Achievement("marathon", "🏃", "Marathon", "Марафон", "Listen 5 hours in one day", "Слушайте 5 часов за день", 5),
            new Achievement("plays", "🔁", "On repeat", "На повторе", "Reach 1000 plays", "Наберите 1000 прослушиваний", 1000),
            new Achievement("goal", "🎯", "Goal keeper", "Цель взята", "Reach the daily goal 10 days", "Выполните цель за день 10 раз", 10),
            new Achievement("owl", "🦉", "Night owl", "Ночная сова", "Listen 3 hours after midnight", "Слушайте 3 часа после полуночи", 3),
            new Achievement("lark", "🐦", "Early bird", "Жаворонок", "Listen 3 hours from 6 to 9 a.m.", "Слушайте 3 часа с 6 до 9 утра", 3),
            new Achievement("globe", "🌍", "Music globe", "Музыкальный глобус", "Hear 100 different artists", "Послушайте 100 исполнителей", 100),
            new Achievement("century", "🌟", "Hundred days", "Сто дней", "Listen 100 days in a row", "Слушайте 100 дней подряд", 100),
            new Achievement("thousand", "👑", "Legend", "Легенда", "Listen for 1000 hours", "Слушайте 1000 часов", 1000),
            new Achievement("weekend", "🎉", "Weekend vibes", "Выходные с музыкой", "Listen 20 hours on Saturdays and Sundays", "Слушайте 20 часов по субботам и воскресеньям", 20),
            new Achievement("pioneer", "🧭", "Pioneer", "Первооткрыватель", "Find 5 new tracks in a week", "Найдите 5 новых треков за неделю", 5),
            new Achievement("quiz", "🧠", "Know-it-all", "Знаток", "Score 10 in the music quiz", "Наберите 10 очков в викторине", 10),
    };

    /** What kind of listener the hours say you are: emoji, English and Russian; null with too little data. */
    public static String[] personality(MusicStats.Snapshot s) {
        long total = 0;
        final long[] parts = new long[4]; // night 0-5, morning 6-11, day 12-17, evening 18-23
        for (int h = 0; h < 24; h++) {
            total += s.hourMs[h];
            parts[h / 6] += s.hourMs[h];
        }
        if (total < 30 * 60_000L) {
            return null;
        }
        int best = 0;
        for (int i = 1; i < 4; i++) {
            if (parts[i] > parts[best]) {
                best = i;
            }
        }
        switch (best) {
            case 0:
                return new String[]{"🦉", "Night owl: you listen most after midnight", "Ночная сова: больше всего слушаете после полуночи"};
            case 1:
                return new String[]{"🐦", "Early bird: you listen most in the morning", "Жаворонок: больше всего слушаете утром"};
            case 2:
                return new String[]{"☀️", "Daytime listener: music goes with your day", "Дневной слушатель: музыка сопровождает ваш день"};
            default:
                return new String[]{"🌆", "Evening listener: you listen most in the evening", "Вечерний слушатель: больше всего слушаете вечером"};
        }
    }

    private KxGoals() {
    }

    private static SharedPreferences prefs() {
        return ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE);
    }

    public static int goalMinutes() {
        return prefs().getInt("kx_goal_minutes", 30);
    }

    public static void setGoalMinutes(int minutes) {
        prefs().edit().putInt("kx_goal_minutes", minutes).apply();
    }

    public static String goalName(int minutes) {
        if (minutes <= 0) {
            return t("Off", "Выключена");
        }
        if (minutes % 60 == 0) {
            return minutes / 60 + t(" h a day", " ч в день");
        }
        return minutes + t(" min a day", " мин в день");
    }

    /** Progress of an achievement now, in its own units. */
    public static long progress(Achievement a, MusicStats.Snapshot s) {
        final long all = s.listenedMs[MusicStats.PERIOD_ALL];
        switch (a.id) {
            case "first":
                return s.plays[MusicStats.PERIOD_ALL] > 0 || all > 0 ? 1 : 0;
            case "hour":
            case "ten":
            case "hundred":
            case "thousand":
                return all / H;
            case "week":
            case "month":
            case "century":
                return Math.max(s.longestStreak, s.streakDays);
            case "explorer":
            case "collector":
                return s.trackCount[MusicStats.PERIOD_ALL];
            case "artists":
            case "globe":
                return s.artistCount;
            case "marathon":
                return s.bestDayMs / H;
            case "plays":
                return s.plays[MusicStats.PERIOD_ALL];
            case "goal":
                return goalMinutes() <= 0 ? 0 : s.daysOver(goalMinutes() * 60_000L);
            case "owl":
                return s.nightMs() / H;
            case "lark":
                return (s.hourMs[6] + s.hourMs[7] + s.hourMs[8]) / H;
            case "weekend":
                return (s.weekdayMs[java.util.Calendar.SATURDAY] + s.weekdayMs[java.util.Calendar.SUNDAY]) / H;
            case "pioneer":
                return s.discoveries.size();
            case "quiz":
                return goalPrefs().getInt("kx_quiz_best", 0);
            default:
                return 0;
        }
    }

    public static boolean unlocked(Achievement a, MusicStats.Snapshot s) {
        return progress(a, s) >= a.target;
    }

    public static int unlockedCount(MusicStats.Snapshot s) {
        int n = 0;
        for (Achievement a : ACHIEVEMENTS) {
            if (unlocked(a, s)) {
                n++;
            }
        }
        return n;
    }

    /** Achievements unlocked since the last call, remembered per account; the first call only remembers. */
    public static Achievement[] newlyUnlocked(MusicStats.Snapshot s) {
        final String key = "kx_ach_seen_" + s.owner;
        final String seen = prefs().getString(key, null);
        final StringBuilder now = new StringBuilder();
        final java.util.ArrayList<Achievement> fresh = new java.util.ArrayList<>();
        for (Achievement a : ACHIEVEMENTS) {
            if (unlocked(a, s)) {
                now.append(',').append(a.id);
                if (seen != null && !("," + seen + ",").contains("," + a.id + ",")) {
                    fresh.add(a);
                }
            }
        }
        final String value = now.length() > 0 ? now.substring(1) : "";
        if (!value.equals(seen)) {
            prefs().edit().putString(key, value).apply();
        }
        return fresh.toArray(new Achievement[0]);
    }
}
