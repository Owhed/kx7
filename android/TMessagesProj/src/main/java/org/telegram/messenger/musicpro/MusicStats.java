package org.telegram.messenger.musicpro;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.os.SystemClock;
import android.text.TextUtils;

import org.json.JSONArray;
import org.json.JSONObject;
import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.ApplicationLoader;
import org.telegram.messenger.DispatchQueue;
import org.telegram.messenger.FileLog;
import org.telegram.messenger.MessageObject;
import org.telegram.messenger.UserConfig;
import org.telegram.messenger.Utilities;
import org.telegram.tgnet.TLRPC;

import java.util.ArrayList;
import java.util.Calendar;
import java.util.Locale;

/**
 * Local listening statistics ("Music Wrapped"), kept separately for every Telegram account.
 *
 * {@link org.telegram.messenger.MediaController} (and the internet player) report the player state;
 * {@link ListeningClock} turns that into heard time, written about once a second, per account, day and
 * track, into music_stats.db. Statistics can be exported to a file and imported on another phone.
 */
public final class MusicStats {

    public static final int PERIOD_TODAY = 0;
    public static final int PERIOD_MONTH = 1;
    public static final int PERIOD_YEAR = 2;
    public static final int PERIOD_ALL = 3;

    public static final class TopTrack {
        public String key;
        public String title;
        public String artist;
        public long listenedMs;
        public int plays;
        /** When it last played (System.currentTimeMillis), for the recently played list. */
        public long lastPlayed;
    }

    public static final class TopArtist {
        public String name;
        public long listenedMs;
        public int tracks;
    }

    public static final class Snapshot {
        public final long[] listenedMs = new long[4];
        public final int[] trackCount = new int[4];
        public final int[] plays = new int[4];
        public final ArrayList<TopTrack> top = new ArrayList<>();
        public final ArrayList<TopArtist> topArtists = new ArrayList<>();
        /** Listened time of the last 7 days, oldest first; the last one is today. */
        public final long[] lastWeekMs = new long[7];
        /** Day of week labels for {@link #lastWeekMs} (Calendar.DAY_OF_WEEK). */
        public final int[] lastWeekDays = new int[7];
        /** Days in a row with listening, ending today (or yesterday when nothing was played today yet). */
        public int streakDays;
        public int topPeriod;
        public long owner;
        /** Time spent in the app (on screen), per period like {@link #listenedMs}. */
        public final long[] appMs = new long[4];
        /** Time in the app for the last 7 days, oldest first. */
        public final long[] appLastWeekMs = new long[7];
        /** Listened time of the last 35 days (5 weeks), oldest first; the last one is today. */
        public final long[] last35Ms = new long[35];
        /** Day of week of the first of {@link #last35Ms} (Calendar.DAY_OF_WEEK). */
        public int last35FirstDay;
        /** Listened time of the last 182 days (26 weeks), oldest first; the last one is today. */
        public final long[] last182Ms = new long[182];
        /** Day of week of the first of {@link #last182Ms} (Calendar.DAY_OF_WEEK). */
        public int last182FirstDay;
        public int longestStreak;
        public int activeDays;
        /** Days with listening in this calendar year. */
        public int activeDaysThisYear;
        public long bestDayMs;
        /** The track turned on most often of all time (by plays), or null. */
        public TopTrack mostPlayed;
        public int artistCount;
        /** Listened time of every day with listening. */
        public long[] dayTotals = new long[0];
        /** Listened time per hour of the day (0..23), counted since kx7 1.3. */
        public final long[] hourMs = new long[24];

        /** Listened time from 0:00 to 5:59, in ms. */
        public long nightMs() {
            long sum = 0;
            for (int h = 0; h < 6; h++) {
                sum += hourMs[h];
            }
            return sum;
        }

        /** Listened time of the previous calendar month, to compare with this one. */
        public long lastMonthMs;
        /** Listened time per day of week, all time (index Calendar.DAY_OF_WEEK, 1..7). */
        public final long[] weekdayMs = new long[8];

        /** The day of week with the most listening, or 0 when nothing yet. */
        public int topWeekday() {
            int best = 0;
            for (int i = 1; i <= 7; i++) {
                if (weekdayMs[i] > 0 && (best == 0 || weekdayMs[i] > weekdayMs[best])) {
                    best = i;
                }
            }
            return best;
        }

        /** The last tracks this account played, newest first. */
        public final ArrayList<TopTrack> recent = new ArrayList<>();
        /** "Forgotten favorites": tracks you listened to a lot that have not played for 30 days. */
        public final ArrayList<TopTrack> forgotten = new ArrayList<>();
        /** Tracks first heard in the last 7 days, most listened first. */
        public final ArrayList<TopTrack> discoveries = new ArrayList<>();
        /** Listening time of each month of this year, [1] January ... [12] December. */
        public final long[] monthMs = new long[13];

        public int daysOver(long ms) {
            int n = 0;
            for (long v : dayTotals) {
                if (v >= ms) {
                    n++;
                }
            }
            return n;
        }
    }

    private static volatile MusicStats instance;

    public static MusicStats getInstance() {
        MusicStats local = instance;
        if (local == null) {
            synchronized (MusicStats.class) {
                local = instance;
                if (local == null) {
                    instance = local = new MusicStats();
                }
            }
        }
        return local;
    }

    private final DispatchQueue queue = new DispatchQueue("musicStatsQueue");
    private final ListeningClock clock = new ListeningClock(this::record);
    private Helper helper;

    private MessageObject lastMessageObject;
    private ListeningClock.Track lastTrack;

    private MusicStats() {
    }

    public static long ownerOf(int account) {
        try {
            return UserConfig.getInstance(account).getClientUserId();
        } catch (Exception e) {
            return 0;
        }
    }

    public static long currentOwner() {
        return ownerOf(UserConfig.selectedAccount);
    }

    // ---- player side (any thread) ----

    public synchronized void onPlayerTick(MessageObject messageObject, boolean playing, long positionMs) {
        if (messageObject == null || !playing || !messageObject.isMusic()) {
            clock.pause();
            return;
        }
        clock.tick(SystemClock.elapsedRealtime(), trackFor(messageObject), positionMs, true);
    }

    public synchronized void onPlayerStopped() {
        clock.stop();
    }

    /** For players outside Telegram's MediaController (the internet music player). */
    public synchronized void onExternalTick(ListeningClock.Track track, boolean playing, long positionMs) {
        clock.tick(SystemClock.elapsedRealtime(), playing ? track : null, positionMs, playing);
    }

    private ListeningClock.Track trackFor(MessageObject messageObject) {
        if (messageObject == lastMessageObject && lastTrack != null) {
            return lastTrack;
        }
        String title = messageObject.getMusicTitle(false);
        String artist = messageObject.getMusicAuthor(false);
        final TLRPC.Document document = messageObject.getDocument();
        final String key;
        if (!TextUtils.isEmpty(title) && !TextUtils.isEmpty(artist)) {
            key = trackKey(artist, title);
        } else if (document != null) {
            key = "d:" + document.id;
        } else {
            key = "m:" + messageObject.getDialogId() + "_" + messageObject.getId();
        }
        if (TextUtils.isEmpty(title)) {
            title = messageObject.getMusicTitle(true);
        }
        if (artist == null) {
            artist = "";
        }
        lastMessageObject = messageObject;
        lastTrack = new ListeningClock.Track(ownerOf(messageObject.currentAccount), key, title, artist, (long) (messageObject.getDuration() * 1000));
        return lastTrack;
    }

    /** One key per song, wherever it is played from. */
    public static String trackKey(String artist, String title) {
        return "t:" + normalize(artist) + "\u0001" + normalize(title);
    }

    static String normalize(String s) {
        return s.trim().replaceAll("\\s+", " ").toLowerCase(Locale.ROOT);
    }

    static int dayKey(Calendar c) {
        return c.get(Calendar.YEAR) * 10000 + (c.get(Calendar.MONTH) + 1) * 100 + c.get(Calendar.DAY_OF_MONTH);
    }

    /** Inclusive [from, to] day keys of a period, relative to today. */
    static int[] range(int period, Calendar now) {
        final int today = dayKey(now);
        switch (period) {
            case PERIOD_TODAY:
                return new int[]{today, today};
            case PERIOD_MONTH:
                return new int[]{today / 100 * 100, today / 100 * 100 + 99};
            case PERIOD_YEAR:
                return new int[]{today / 10000 * 10000, today / 10000 * 10000 + 9999};
            default:
                return new int[]{0, Integer.MAX_VALUE};
        }
    }

    // ---- storage (musicStatsQueue) ----

    private void record(ListeningClock.Track track, long ms, int plays) {
        final Calendar nowCalendar = Calendar.getInstance();
        final int day = dayKey(nowCalendar);
        final int hour = nowCalendar.get(Calendar.HOUR_OF_DAY);
        final long now = System.currentTimeMillis();
        queue.postRunnable(() -> {
            try {
                final SQLiteDatabase db = db();
                db.beginTransaction();
                try {
                    final ContentValues tv = new ContentValues();
                    tv.put("key", track.key);
                    tv.put("title", track.title);
                    tv.put("artist", track.artist);
                    tv.put("duration_ms", track.durationMs);
                    tv.put("last_played", now);
                    db.insertWithOnConflict("tracks", null, tv, SQLiteDatabase.CONFLICT_REPLACE);
                    db.execSQL("INSERT OR IGNORE INTO daily(owner, day, key, ms, plays) VALUES(?, ?, ?, 0, 0)", new Object[]{track.owner, day, track.key});
                    db.execSQL("UPDATE daily SET ms = ms + ?, plays = plays + ? WHERE owner = ? AND day = ? AND key = ?", new Object[]{ms, plays, track.owner, day, track.key});
                    db.execSQL("INSERT OR IGNORE INTO hourly(owner, hour, ms) VALUES(?, ?, 0)", new Object[]{track.owner, hour});
                    db.execSQL("UPDATE hourly SET ms = ms + ? WHERE owner = ? AND hour = ?", new Object[]{ms, track.owner, hour});
                    db.setTransactionSuccessful();
                    changeStamp++;
                } finally {
                    db.endTransaction();
                }
                KxMusicWidget.requestUpdate();
                final long kxToday = sumForDay(db, String.valueOf(track.owner), day);
                KxGoals.checkGoal(day, kxToday);
                if (KxGoals.shouldCheckRecord(day, kxToday)) {
                    try (Cursor c = db.rawQuery("SELECT IFNULL(MAX(total), 0) FROM (SELECT SUM(ms) AS total FROM daily WHERE owner = ? AND day != ? GROUP BY day)",
                            new String[]{String.valueOf(track.owner), String.valueOf(day)})) {
                        KxGoals.checkRecord(day, kxToday, c.moveToFirst() ? c.getLong(0) : 0);
                    }
                }
                final Calendar yesterday = Calendar.getInstance();
                yesterday.add(Calendar.DAY_OF_MONTH, -1);
                KxGoals.scheduleStreakReminder(day, dayKey(yesterday));
                weeklyRecapIfDue(db, track.owner);
                monthlyRecapIfDue(db, track.owner);
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    public void load(long owner, int topPeriod, Utilities.Callback<Snapshot> onLoaded) {
        queue.postRunnable(() -> {
            final Snapshot s = new Snapshot();
            s.topPeriod = topPeriod;
            s.owner = owner;
            try {
                final SQLiteDatabase db = db();
                final String o = String.valueOf(owner);
                final Calendar now = Calendar.getInstance();
                for (int period = PERIOD_TODAY; period <= PERIOD_ALL; period++) {
                    final int[] r = range(period, now);
                    try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0), COUNT(DISTINCT key), IFNULL(SUM(plays), 0) FROM daily WHERE owner = ? AND day BETWEEN ? AND ?",
                            new String[]{o, String.valueOf(r[0]), String.valueOf(r[1])})) {
                        if (c.moveToFirst()) {
                            s.listenedMs[period] = c.getLong(0);
                            s.trackCount[period] = c.getInt(1);
                            s.plays[period] = c.getInt(2);
                        }
                    }
                }
                final int[] r = range(topPeriod, now);
                final String[] args = {o, String.valueOf(r[0]), String.valueOf(r[1])};
                try (Cursor c = db.rawQuery(
                        "SELECT d.key, t.title, t.artist, SUM(d.ms) AS total, SUM(d.plays) FROM daily d " +
                        "LEFT JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND d.day BETWEEN ? AND ? " +
                        "GROUP BY d.key ORDER BY total DESC LIMIT 10", args)) {
                    while (c.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.listenedMs = c.getLong(3);
                        t.plays = c.getInt(4);
                        s.top.add(t);
                    }
                }
                try (Cursor c = db.rawQuery(
                        "SELECT t.artist, SUM(d.ms) AS total, COUNT(DISTINCT d.key) FROM daily d " +
                        "JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND d.day BETWEEN ? AND ? AND IFNULL(t.artist, '') != '' " +
                        "GROUP BY lower(t.artist) ORDER BY total DESC LIMIT 5", args)) {
                    while (c.moveToNext()) {
                        final TopArtist a = new TopArtist();
                        a.name = c.getString(0);
                        a.listenedMs = c.getLong(1);
                        a.tracks = c.getInt(2);
                        s.topArtists.add(a);
                    }
                }
                final Calendar day = Calendar.getInstance();
                day.add(Calendar.DAY_OF_MONTH, -6);
                for (int i = 0; i < 7; i++) {
                    s.lastWeekDays[i] = day.get(Calendar.DAY_OF_WEEK);
                    s.lastWeekMs[i] = sumForDay(db, o, dayKey(day));
                    day.add(Calendar.DAY_OF_MONTH, 1);
                }
                final Calendar walk = Calendar.getInstance();
                if (sumForDay(db, o, dayKey(walk)) <= 0) {
                    walk.add(Calendar.DAY_OF_MONTH, -1);
                }
                int streak = 0;
                while (streak < 3660 && sumForDay(db, o, dayKey(walk)) > 0) {
                    streak++;
                    walk.add(Calendar.DAY_OF_MONTH, -1);
                }
                s.streakDays = streak;
                try (Cursor c = db.rawQuery("SELECT hour, ms FROM hourly WHERE owner = ?", new String[]{o})) {
                    while (c.moveToNext()) {
                        final int h = c.getInt(0);
                        if (h >= 0 && h < 24) {
                            s.hourMs[h] = c.getLong(1);
                        }
                    }
                }
                final Calendar previous = Calendar.getInstance();
                previous.set(Calendar.DAY_OF_MONTH, 1);
                previous.add(Calendar.MONTH, -1);
                final int previousMonth = dayKey(previous) / 100 * 100;
                try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM daily WHERE owner = ? AND day BETWEEN ? AND ?",
                        new String[]{o, String.valueOf(previousMonth), String.valueOf(previousMonth + 99)})) {
                    if (c.moveToFirst()) {
                        s.lastMonthMs = c.getLong(0);
                    }
                }
                final Calendar month = Calendar.getInstance();
                month.add(Calendar.DAY_OF_MONTH, -34);
                s.last35FirstDay = month.get(Calendar.DAY_OF_WEEK);
                for (int i = 0; i < 35; i++) {
                    s.last35Ms[i] = sumForDay(db, o, dayKey(month));
                    month.add(Calendar.DAY_OF_MONTH, 1);
                }
                final Calendar half = Calendar.getInstance();
                half.add(Calendar.DAY_OF_MONTH, -181);
                s.last182FirstDay = half.get(Calendar.DAY_OF_WEEK);
                final java.util.HashMap<Integer, Long> halfDays = new java.util.HashMap<>();
                try (Cursor c = db.rawQuery("SELECT day, SUM(ms) FROM daily WHERE owner = ? AND day >= ? GROUP BY day", new String[]{o, String.valueOf(dayKey(half))})) {
                    while (c.moveToNext()) {
                        halfDays.put(c.getInt(0), c.getLong(1));
                    }
                }
                for (int i = 0; i < 182; i++) {
                    final Long v = halfDays.get(dayKey(half));
                    s.last182Ms[i] = v == null ? 0 : v;
                    half.add(Calendar.DAY_OF_MONTH, 1);
                }
                try (Cursor c = db.rawQuery("SELECT day, SUM(ms) AS total FROM daily WHERE owner = ? GROUP BY day HAVING total > 0 ORDER BY day", new String[]{o})) {
                    s.dayTotals = new long[c.getCount()];
                    long prevDay = Long.MIN_VALUE;
                    int run = 0;
                    int i = 0;
                    final Calendar cal = Calendar.getInstance();
                    while (c.moveToNext()) {
                        final int dayValue = c.getInt(0);
                        final long total = c.getLong(1);
                        s.dayTotals[i++] = total;
                        if (dayValue / 10000 == now.get(Calendar.YEAR)) {
                            s.activeDaysThisYear++;
                        }
                        s.bestDayMs = Math.max(s.bestDayMs, total);
                        cal.clear();
                        cal.set(dayValue / 10000, dayValue / 100 % 100 - 1, dayValue % 100, 12, 0, 0);
                        final long epochDay = cal.getTimeInMillis() / 86_400_000L;
                        s.weekdayMs[cal.get(Calendar.DAY_OF_WEEK)] += total;
                        run = epochDay == prevDay + 1 ? run + 1 : 1;
                        prevDay = epochDay;
                        s.longestStreak = Math.max(s.longestStreak, run);
                    }
                    s.activeDays = i;
                }
                try (Cursor c = db.rawQuery("SELECT t.key, t.title, t.artist, t.last_played FROM tracks t WHERE t.key IN (SELECT DISTINCT key FROM daily WHERE owner = ?) ORDER BY t.last_played DESC LIMIT 10", new String[]{o})) {
                    while (c.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.lastPlayed = c.getLong(3);
                        s.recent.add(t);
                    }
                }
                final int thisYear = Calendar.getInstance().get(Calendar.YEAR);
                try (Cursor c = db.rawQuery("SELECT (day / 100) % 100, SUM(ms) FROM daily WHERE owner = ? AND day BETWEEN ? AND ? GROUP BY day / 100",
                        new String[]{o, String.valueOf(thisYear * 10000), String.valueOf(thisYear * 10000 + 9999)})) {
                    while (c.moveToNext()) {
                        final int monthIndex = c.getInt(0);
                        if (monthIndex >= 1 && monthIndex <= 12) {
                            s.monthMs[monthIndex] = c.getLong(1);
                        }
                    }
                }
                final long monthAgo = System.currentTimeMillis() - 30L * 24 * 60 * 60_000L;
                try (Cursor c = db.rawQuery("SELECT t.key, t.title, t.artist, t.last_played, SUM(d.ms) AS total, SUM(d.plays) FROM daily d JOIN tracks t ON t.key = d.key " +
                        "WHERE d.owner = ? AND t.last_played > 0 AND t.last_played < ? GROUP BY d.key HAVING total >= ? ORDER BY total DESC LIMIT 5",
                        new String[]{o, String.valueOf(monthAgo), String.valueOf(15 * 60_000L)})) {
                    while (c.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.lastPlayed = c.getLong(3);
                        t.listenedMs = c.getLong(4);
                        t.plays = c.getInt(5);
                        s.forgotten.add(t);
                    }
                }
                try (Cursor c = db.rawQuery("SELECT t.key, t.title, t.artist, SUM(d.plays) AS p, SUM(d.ms) FROM daily d JOIN tracks t ON t.key = d.key " +
                        "WHERE d.owner = ? GROUP BY d.key HAVING p >= 3 ORDER BY p DESC LIMIT 1", new String[]{o})) {
                    if (c.moveToFirst()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.plays = c.getInt(3);
                        t.listenedMs = c.getLong(4);
                        s.mostPlayed = t;
                    }
                }
                final Calendar weekStart = Calendar.getInstance();
                weekStart.add(Calendar.DAY_OF_MONTH, -6);
                try (Cursor c = db.rawQuery("SELECT t.key, t.title, t.artist, t.last_played, SUM(d.ms) AS total, SUM(d.plays), MIN(d.day) AS first FROM daily d JOIN tracks t ON t.key = d.key " +
                        "WHERE d.owner = ? GROUP BY d.key HAVING first >= ? AND total >= ? ORDER BY total DESC LIMIT 5",
                        new String[]{o, String.valueOf(dayKey(weekStart)), String.valueOf(60_000L)})) {
                    while (c.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.lastPlayed = c.getLong(3);
                        t.listenedMs = c.getLong(4);
                        t.plays = c.getInt(5);
                        s.discoveries.add(t);
                    }
                }
                try (Cursor c = db.rawQuery("SELECT COUNT(DISTINCT lower(t.artist)) FROM daily d JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND IFNULL(t.artist, '') != ''", new String[]{o})) {
                    if (c.moveToFirst()) {
                        s.artistCount = c.getInt(0);
                    }
                }
                for (int period = PERIOD_TODAY; period <= PERIOD_ALL; period++) {
                    final int[] ar = range(period, now);
                    try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM app_time WHERE owner = ? AND day BETWEEN ? AND ?",
                            new String[]{o, String.valueOf(ar[0]), String.valueOf(ar[1])})) {
                        if (c.moveToFirst()) {
                            s.appMs[period] = c.getLong(0);
                        }
                    }
                }
                final Calendar appDay = Calendar.getInstance();
                appDay.add(Calendar.DAY_OF_MONTH, -6);
                for (int i = 0; i < 7; i++) {
                    s.appLastWeekMs[i] = appTimeForDay(db, o, dayKey(appDay));
                    appDay.add(Calendar.DAY_OF_MONTH, 1);
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(() -> onLoaded.run(s));
        });
    }

    /** Every day and track as a table (CSV): date, artist, title, minutes, plays. Null on failure. */
    public void exportCsv(long owner, Utilities.Callback<String> onDone) {
        queue.postRunnable(() -> {
            String result = null;
            try {
                final StringBuilder sb = new StringBuilder("\uFEFFdate,artist,title,minutes,plays\n");
                try (Cursor c = db().rawQuery("SELECT d.day, t.artist, t.title, d.ms, d.plays FROM daily d LEFT JOIN tracks t ON t.key = d.key WHERE d.owner = ? ORDER BY d.day, d.ms DESC",
                        new String[]{String.valueOf(owner)})) {
                    while (c.moveToNext()) {
                        final int day = c.getInt(0);
                        sb.append(String.format(Locale.US, "%04d-%02d-%02d", day / 10000, day / 100 % 100, day % 100)).append(',')
                                .append(csv(c.getString(1))).append(',')
                                .append(csv(c.getString(2))).append(',')
                                .append(String.format(Locale.US, "%.1f", c.getLong(3) / 60000.0)).append(',')
                                .append(c.getInt(4)).append('\n');
                    }
                }
                result = sb.toString();
            } catch (Exception e) {
                FileLog.e(e);
            }
            final String done = result;
            AndroidUtilities.runOnUIThread(() -> onDone.run(done));
        });
    }

    private static String csv(String value) {
        if (value == null) {
            return "";
        }
        String text = value.replace('\n', ' ').replace('\r', ' ');
        // a title from a file's tags must not run as a spreadsheet formula
        if (!text.isEmpty() && "=+-@\t".indexOf(text.charAt(0)) >= 0) {
            text = "'" + text;
        }
        return "\"" + text.replace("\"", "\"\"") + "\"";
    }

    /** The tracks of one day (0 = today, 1 = yesterday...), most listened first. */
    public void dayTracks(long owner, int daysAgo, Utilities.Callback<ArrayList<TopTrack>> onLoaded) {
        queue.postRunnable(() -> {
            final ArrayList<TopTrack> result = new ArrayList<>();
            try {
                final Calendar c = Calendar.getInstance();
                c.add(Calendar.DAY_OF_MONTH, -daysAgo);
                try (Cursor cursor = db().rawQuery(
                        "SELECT d.key, t.title, t.artist, d.ms, d.plays FROM daily d LEFT JOIN tracks t ON t.key = d.key " +
                        "WHERE d.owner = ? AND d.day = ? ORDER BY d.ms DESC LIMIT 50",
                        new String[]{String.valueOf(owner), String.valueOf(dayKey(c))})) {
                    while (cursor.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = cursor.getString(0);
                        t.title = cursor.getString(1);
                        t.artist = cursor.getString(2);
                        t.listenedMs = cursor.getLong(3);
                        t.plays = cursor.getInt(4);
                        result.add(t);
                    }
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(() -> onLoaded.run(result));
        });
    }

    /** The tracks of one artist for a period, most listened first. */
    public void artistTracks(long owner, String artist, int period, Utilities.Callback<ArrayList<TopTrack>> onLoaded) {
        queue.postRunnable(() -> {
            final ArrayList<TopTrack> result = new ArrayList<>();
            try {
                final int[] r = range(period, Calendar.getInstance());
                try (Cursor c = db().rawQuery(
                        "SELECT d.key, t.title, t.artist, SUM(d.ms) AS total, SUM(d.plays) FROM daily d " +
                        "JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND d.day BETWEEN ? AND ? AND lower(t.artist) = lower(?) " +
                        "GROUP BY d.key ORDER BY total DESC LIMIT 50",
                        new String[]{String.valueOf(owner), String.valueOf(r[0]), String.valueOf(r[1]), artist})) {
                    while (c.moveToNext()) {
                        final TopTrack t = new TopTrack();
                        t.key = c.getString(0);
                        t.title = c.getString(1);
                        t.artist = c.getString(2);
                        t.listenedMs = c.getLong(3);
                        t.plays = c.getInt(4);
                        result.add(t);
                    }
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(() -> onLoaded.run(result));
        });
    }

    /** On the first listening of a new week: a notification with last week's time and top artist, once a week. */
    private static void weeklyRecapIfDue(SQLiteDatabase db, long owner) {
        try {
            if (!KxGoals.weeklyRecap()) {
                return;
            }
            final Calendar monday = Calendar.getInstance();
            monday.add(Calendar.DAY_OF_MONTH, -((monday.get(Calendar.DAY_OF_WEEK) + 5) % 7)); // back to this week's Monday
            final int week = dayKey(monday);
            final android.content.SharedPreferences prefs = ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE);
            final int last = prefs.getInt("kx_recap_week", 0);
            if (last == week) {
                return;
            }
            prefs.edit().putInt("kx_recap_week", week).apply();
            if (last == 0) {
                return; // the first week kx7 sees: nothing to sum up yet
            }
            final Calendar from = (Calendar) monday.clone();
            from.add(Calendar.DAY_OF_MONTH, -7);
            final Calendar to = (Calendar) monday.clone();
            to.add(Calendar.DAY_OF_MONTH, -1);
            final String o = String.valueOf(owner);
            long total = 0;
            try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM daily WHERE owner = ? AND day BETWEEN ? AND ?",
                    new String[]{o, String.valueOf(dayKey(from)), String.valueOf(dayKey(to))})) {
                if (c.moveToFirst()) {
                    total = c.getLong(0);
                }
            }
            if (total < 60_000L) {
                return;
            }
            String artist = null;
            try (Cursor c = db.rawQuery("SELECT t.artist, SUM(d.ms) AS s FROM daily d JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND d.day BETWEEN ? AND ? AND IFNULL(t.artist, '') != '' GROUP BY lower(t.artist) ORDER BY s DESC LIMIT 1",
                    new String[]{o, String.valueOf(dayKey(from)), String.valueOf(dayKey(to))})) {
                if (c.moveToFirst()) {
                    artist = c.getString(0);
                }
            }
            KxGoals.notifyWeekly(total, artist);
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    /** "Month in music": on the first listening of a new month, last month's time and top artist, once a month. */
    private static void monthlyRecapIfDue(SQLiteDatabase db, long owner) {
        try {
            if (!KxGoals.weeklyRecap()) {
                return;
            }
            final Calendar first = Calendar.getInstance();
            first.set(Calendar.DAY_OF_MONTH, 1);
            final int month = first.get(Calendar.YEAR) * 100 + first.get(Calendar.MONTH) + 1;
            final android.content.SharedPreferences prefs = ApplicationLoader.applicationContext.getSharedPreferences("musicpro", Context.MODE_PRIVATE);
            final int last = prefs.getInt("kx_recap_month", 0);
            if (last == month) {
                return;
            }
            prefs.edit().putInt("kx_recap_month", month).apply();
            if (last == 0) {
                return; // the first month kx7 sees: nothing to sum up yet
            }
            final Calendar to = (Calendar) first.clone();
            to.add(Calendar.DAY_OF_MONTH, -1);
            final Calendar from = (Calendar) to.clone();
            from.set(Calendar.DAY_OF_MONTH, 1);
            final String o = String.valueOf(owner);
            long total = 0;
            try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM daily WHERE owner = ? AND day BETWEEN ? AND ?",
                    new String[]{o, String.valueOf(dayKey(from)), String.valueOf(dayKey(to))})) {
                if (c.moveToFirst()) {
                    total = c.getLong(0);
                }
            }
            if (total < 60_000L) {
                return;
            }
            String artist = null;
            try (Cursor c = db.rawQuery("SELECT t.artist, SUM(d.ms) AS s FROM daily d JOIN tracks t ON t.key = d.key WHERE d.owner = ? AND d.day BETWEEN ? AND ? AND IFNULL(t.artist, '') != '' GROUP BY lower(t.artist) ORDER BY s DESC LIMIT 1",
                    new String[]{o, String.valueOf(dayKey(from)), String.valueOf(dayKey(to))})) {
                if (c.moveToFirst()) {
                    artist = c.getString(0);
                }
            }
            final String name = new java.text.SimpleDateFormat("LLLL", MusicProText.isRussian() ? new Locale("ru") : Locale.ENGLISH).format(from.getTime());
            KxGoals.notifyMonthly(name, total, artist);
        } catch (Exception e) {
            FileLog.e(e);
        }
    }

    private static long sumForDay(SQLiteDatabase db, String owner, int day) {
        try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM daily WHERE owner = ? AND day = ?", new String[]{owner, String.valueOf(day)})) {
            return c.moveToFirst() ? c.getLong(0) : 0;
        }
    }

    /** Removes one track from the account's statistics (a song played by accident). */
    public void forgetTrack(long owner, String key, Runnable onDone) {
        queue.postRunnable(() -> {
            try {
                db().delete("daily", "owner = ? AND key = ?", new String[]{String.valueOf(owner), key});
                changeStamp++;
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(onDone);
        });
    }

    public void reset(long owner, Runnable onDone) {
        queue.postRunnable(() -> {
            try {
                db().delete("daily", "owner = ?", new String[]{String.valueOf(owner)});
                db().delete("app_time", "owner = ?", new String[]{String.valueOf(owner)});
                db().delete("hourly", "owner = ?", new String[]{String.valueOf(owner)});
                changeStamp++;
            } catch (Exception e) {
                FileLog.e(e);
            }
            AndroidUtilities.runOnUIThread(onDone);
        });
    }

    /** The account's statistics as JSON, for a backup file. */
    public void export(long owner, Utilities.Callback<String> onDone) {
        queue.postRunnable(() -> {
            String result = null;
            try {
                final JSONObject root = new JSONObject();
                root.put("format", "kx7-music-stats");
                root.put("version", 1);
                root.put("owner", owner);
                final JSONArray rows = new JSONArray();
                try (Cursor c = db().rawQuery("SELECT d.day, d.key, d.ms, d.plays, t.title, t.artist, t.duration_ms FROM daily d LEFT JOIN tracks t ON t.key = d.key WHERE d.owner = ?",
                        new String[]{String.valueOf(owner)})) {
                    while (c.moveToNext()) {
                        final JSONObject row = new JSONObject();
                        row.put("day", c.getInt(0));
                        row.put("key", c.getString(1));
                        row.put("ms", c.getLong(2));
                        row.put("plays", c.getInt(3));
                        row.put("title", c.getString(4));
                        row.put("artist", c.getString(5));
                        row.put("duration", c.getLong(6));
                        rows.put(row);
                    }
                }
                root.put("rows", rows);
                final JSONArray app = new JSONArray();
                try (Cursor c = db().rawQuery("SELECT day, ms FROM app_time WHERE owner = ?", new String[]{String.valueOf(owner)})) {
                    while (c.moveToNext()) {
                        final JSONObject row = new JSONObject();
                        row.put("day", c.getInt(0));
                        row.put("ms", c.getLong(1));
                        app.put(row);
                    }
                }
                root.put("app", app);
                result = root.toString();
            } catch (Exception e) {
                FileLog.e(e);
            }
            final String finalResult = result;
            AndroidUtilities.runOnUIThread(() -> onDone.run(finalResult));
        });
    }

    /**
     * Merges a backup into the account's statistics. A day already present keeps the larger value,
     * so importing the same file twice does not double anything. Returns the number of rows, or -1.
     */
    public void importBackup(long owner, String json, Utilities.Callback<Integer> onDone) {
        queue.postRunnable(() -> {
            int count = -1;
            try {
                final JSONObject root = new JSONObject(json);
                String musicProFormat = root.optString("format");
                if (!"kx7-music-stats".equals(musicProFormat) && !"telegram-pro-music-stats".equals(musicProFormat)) {
                    throw new IllegalArgumentException("not a stats backup");
                }
                final JSONArray rows = root.getJSONArray("rows");
                final SQLiteDatabase db = db();
                db.beginTransaction();
                try {
                    for (int i = 0; i < rows.length(); i++) {
                        final JSONObject row = rows.getJSONObject(i);
                        final String key = row.getString("key");
                        final ContentValues tv = new ContentValues();
                        tv.put("key", key);
                        tv.put("title", row.optString("title"));
                        tv.put("artist", row.optString("artist"));
                        tv.put("duration_ms", row.optLong("duration"));
                        tv.put("last_played", 0);
                        db.insertWithOnConflict("tracks", null, tv, SQLiteDatabase.CONFLICT_IGNORE);
                        db.execSQL("INSERT OR IGNORE INTO daily(owner, day, key, ms, plays) VALUES(?, ?, ?, 0, 0)", new Object[]{owner, row.getInt("day"), key});
                        db.execSQL("UPDATE daily SET ms = MAX(ms, ?), plays = MAX(plays, ?) WHERE owner = ? AND day = ? AND key = ?",
                                new Object[]{row.getLong("ms"), row.optInt("plays"), owner, row.getInt("day"), key});
                    }
                    final JSONArray app = root.optJSONArray("app");
                    if (app != null) {
                        for (int i = 0; i < app.length(); i++) {
                            final JSONObject row = app.getJSONObject(i);
                            db.execSQL("INSERT OR IGNORE INTO app_time(owner, day, ms) VALUES(?, ?, 0)", new Object[]{owner, row.getInt("day")});
                            db.execSQL("UPDATE app_time SET ms = MAX(ms, ?) WHERE owner = ? AND day = ?", new Object[]{row.getLong("ms"), owner, row.getInt("day")});
                        }
                    }
                    db.setTransactionSuccessful();
                    count = rows.length() + (app != null ? app.length() : 0);
                    changeStamp++;
                } finally {
                    db.endTransaction();
                }
            } catch (Exception e) {
                FileLog.e(e);
            }
            final int finalCount = count;
            AndroidUtilities.runOnUIThread(() -> onDone.run(finalCount));
        });
    }

    /** Bumped whenever stored statistics change, so the cloud copy knows when to update. */
    public static volatile long changeStamp;

    /** Time spent in the app, reported by {@link KxAppTime} about every 10 seconds while it is on screen. */
    public void recordAppTime(long owner, long ms) {
        if (owner == 0 || ms <= 0) {
            return;
        }
        final int day = dayKey(Calendar.getInstance());
        queue.postRunnable(() -> {
            try {
                final SQLiteDatabase db = db();
                db.execSQL("INSERT OR IGNORE INTO app_time(owner, day, ms) VALUES(?, ?, 0)", new Object[]{owner, day});
                db.execSQL("UPDATE app_time SET ms = ms + ? WHERE owner = ? AND day = ?", new Object[]{ms, owner, day});
                changeStamp++;
                KxGoals.checkAppLimit(day, appTimeForDay(db, String.valueOf(owner), day));
            } catch (Exception e) {
                FileLog.e(e);
            }
        });
    }

    private static long appTimeForDay(SQLiteDatabase db, String owner, int day) {
        try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM app_time WHERE owner = ? AND day = ?", new String[]{owner, String.valueOf(day)})) {
            return c.moveToFirst() ? c.getLong(0) : 0;
        }
    }

    private SQLiteDatabase db() {
        if (helper == null) {
            helper = new Helper(ApplicationLoader.applicationContext);
        }
        return helper.getWritableDatabase();
    }

    private static final class Helper extends SQLiteOpenHelper {
        Helper(Context context) {
            super(context, "music_stats.db", null, 4);
            setWriteAheadLoggingEnabled(true);
        }

        @Override
        public void onCreate(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE tracks(key TEXT PRIMARY KEY, title TEXT, artist TEXT, duration_ms INTEGER, last_played INTEGER)");
            createDaily(db);
            createAppTime(db);
            createHourly(db);
        }

        private static void createHourly(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE IF NOT EXISTS hourly(owner INTEGER NOT NULL, hour INTEGER NOT NULL, ms INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(owner, hour))");
        }

        private static void createAppTime(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE IF NOT EXISTS app_time(owner INTEGER NOT NULL, day INTEGER NOT NULL, ms INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(owner, day))");
        }

        private static void createDaily(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE daily(owner INTEGER NOT NULL, day INTEGER NOT NULL, key TEXT NOT NULL, ms INTEGER NOT NULL DEFAULT 0, plays INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(owner, day, key))");
            db.execSQL("CREATE INDEX daily_owner_key ON daily(owner, key)");
        }

        @Override
        public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
            if (oldVersion < 2) {
                // v1 kept one set of statistics per phone: it becomes the current account's.
                final long owner = currentOwner();
                db.execSQL("ALTER TABLE daily RENAME TO daily_v1");
                db.execSQL("DROP INDEX IF EXISTS daily_key");
                createDaily(db);
                db.execSQL("INSERT INTO daily(owner, day, key, ms, plays) SELECT ?, day, key, ms, plays FROM daily_v1", new Object[]{owner});
                db.execSQL("DROP TABLE daily_v1");
            }
            if (oldVersion < 3) {
                createAppTime(db);
            }
            if (oldVersion < 4) {
                createHourly(db);
            }
        }
    }
}
