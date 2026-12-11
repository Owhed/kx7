package org.telegram.messenger.musicpro;

/**
 * Counts how long a track is actually heard.
 *
 * The player calls {@link #tick} many times a second. Only wall-clock time between two ticks
 * that both saw the track playing is counted, so pauses, buffering and a stopped player add
 * nothing. Counted time is handed to the {@link Sink} in chunks of about a second.
 *
 * Plain Java on purpose: it has no Android dependencies and is unit-tested on the JVM.
 */
public final class ListeningClock {

    /** A longer gap between ticks means the timer was not running, so it is not counted. */
    public static final long MAX_TICK_GAP_MS = 5_000;
    /** Counted time is handed to the sink once at least this much has built up. */
    public static final long FLUSH_EVERY_MS = 1_000;
    /** A track counts as played once heard this long (or half of it, for short tracks). */
    public static final long PLAY_THRESHOLD_MS = 30_000;
    /** A jump back to the first seconds of the same track starts a new play. */
    private static final long RESTART_WINDOW_MS = 5_000;

    public static final class Track {
        /** Telegram user id of the account the track is heard on (stats are kept per account). */
        public final long owner;
        public final String key;
        public final String title;
        public final String artist;
        public final long durationMs;

        public Track(String key, String title, String artist, long durationMs) {
            this(0, key, title, artist, durationMs);
        }

        public Track(long owner, String key, String title, String artist, long durationMs) {
            this.owner = owner;
            this.key = key;
            this.title = title;
            this.artist = artist;
            this.durationMs = durationMs;
        }
    }

    public interface Sink {
        void onListened(Track track, long listenedMs, int plays);
    }

    private final Sink sink;

    private Track track;
    private long lastTickAt = -1;
    private long lastPositionMs = -1;
    private long pendingMs;
    private int pendingPlays;
    private long sessionMs;
    private boolean sessionCounted;

    public ListeningClock(Sink sink) {
        this.sink = sink;
    }

    /**
     * @param nowMs      monotonic time, e.g. SystemClock.elapsedRealtime()
     * @param current    the track in the player, or null
     * @param positionMs playback position, or a negative value when unknown
     * @param playing    true only when sound is actually coming out (not paused, not buffering)
     */
    public void tick(long nowMs, Track current, long positionMs, boolean playing) {
        if (current == null || !playing) {
            pause();
            return;
        }
        if (track == null || !track.key.equals(current.key) || track.owner != current.owner) {
            flush();
            track = current;
            startSession();
            lastTickAt = nowMs;
            lastPositionMs = positionMs;
            return;
        }
        track = current;
        if (lastPositionMs >= 0 && positionMs >= 0 && positionMs < RESTART_WINDOW_MS && positionMs + RESTART_WINDOW_MS < lastPositionMs) {
            flush();
            startSession();
        }
        if (positionMs >= 0) {
            lastPositionMs = positionMs;
        }
        if (lastTickAt >= 0) {
            final long delta = nowMs - lastTickAt;
            if (delta > 0 && delta <= MAX_TICK_GAP_MS) {
                pendingMs += delta;
                sessionMs += delta;
            }
        }
        lastTickAt = nowMs;
        if (!sessionCounted && sessionMs >= playThreshold(track.durationMs)) {
            sessionCounted = true;
            pendingPlays++;
        }
        if (pendingMs >= FLUSH_EVERY_MS) {
            flush();
        }
    }

    /** Playback paused: keep the track and its play, stop counting time. */
    public void pause() {
        flush();
        lastTickAt = -1;
    }

    /** Player released: the next start, even of the same track, is a new play. */
    public void stop() {
        flush();
        lastTickAt = -1;
        lastPositionMs = -1;
        track = null;
        startSession();
    }

    static long playThreshold(long durationMs) {
        if (durationMs <= 0) {
            return PLAY_THRESHOLD_MS;
        }
        return Math.max(1_000, Math.min(PLAY_THRESHOLD_MS, durationMs / 2));
    }

    private void startSession() {
        sessionMs = 0;
        sessionCounted = false;
    }

    private void flush() {
        if (track != null && (pendingMs > 0 || pendingPlays > 0)) {
            sink.onListened(track, pendingMs, pendingPlays);
        }
        pendingMs = 0;
        pendingPlays = 0;
    }
}
