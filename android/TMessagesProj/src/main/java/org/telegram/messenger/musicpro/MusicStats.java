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
        final int day = dayKey(Calendar.getInstance());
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
                    db.setTransactionSuccessful();
                    changeStamp++;
                } finally {
                    db.endTransaction();
                }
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

    private static long sumForDay(SQLiteDatabase db, String owner, int day) {
        try (Cursor c = db.rawQuery("SELECT IFNULL(SUM(ms), 0) FROM daily WHERE owner = ? AND day = ?", new String[]{owner, String.valueOf(day)})) {
            return c.moveToFirst() ? c.getLong(0) : 0;
        }
    }

    public void reset(long owner, Runnable onDone) {
        queue.postRunnable(() -> {
            try {
                db().delete("daily", "owner = ?", new String[]{String.valueOf(owner)});
                db().delete("app_time", "owner = ?", new String[]{String.valueOf(owner)});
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
            super(context, "music_stats.db", null, 3);
            setWriteAheadLoggingEnabled(true);
        }

        @Override
        public void onCreate(SQLiteDatabase db) {
            db.execSQL("CREATE TABLE tracks(key TEXT PRIMARY KEY, title TEXT, artist TEXT, duration_ms INTEGER, last_played INTEGER)");
            createDaily(db);
            createAppTime(db);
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
        }
    }
}
