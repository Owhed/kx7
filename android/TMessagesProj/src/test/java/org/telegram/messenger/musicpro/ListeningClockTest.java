package org.telegram.messenger.musicpro;

import static org.junit.Assert.assertEquals;

import org.junit.Before;
import org.junit.Test;

import java.util.ArrayList;
import java.util.List;

public class ListeningClockTest {

    private static final class Event {
        final String key;
        final long ms;
        final int plays;

        Event(String key, long ms, int plays) {
            this.key = key;
            this.ms = ms;
            this.plays = plays;
        }
    }

    private final List<Event> events = new ArrayList<>();
    private ListeningClock clock;
    private final ListeningClock.Track songA = new ListeningClock.Track("a", "Song A", "Artist", 200_000);
    private final ListeningClock.Track songB = new ListeningClock.Track("b", "Song B", "Artist", 200_000);

    @Before
    public void setUp() {
        clock = new ListeningClock((track, ms, plays) -> events.add(new Event(track.key, ms, plays)));
    }

    /** Ticks every 17 ms (like the player timer) from {@code start} for {@code durationMs}. */
    private long play(ListeningClock.Track track, long start, long durationMs, long startPosition) {
        long t = start;
        for (; t <= start + durationMs; t += 17) {
            clock.tick(t, track, startPosition + (t - start), true);
        }
        return t;
    }

    private long total(String key) {
        long sum = 0;
        for (Event e : events) {
            if (e.key.equals(key)) {
                sum += e.ms;
            }
        }
        return sum;
    }

    private int plays(String key) {
        int sum = 0;
        for (Event e : events) {
            if (e.key.equals(key)) {
                sum += e.plays;
            }
        }
        return sum;
    }

    @Test
    public void countsPlayingTimeOnly() {
        long t = play(songA, 0, 10_000, 0);
        clock.tick(t, songA, 10_000, false);
        // ten minutes on pause must add nothing
        for (long p = t; p < t + 600_000; p += 1_000) {
            clock.tick(p, songA, 10_000, false);
        }
        play(songA, t + 600_000, 5_000, 10_000);
        clock.pause();
        long counted = total("a");
        assertEquals(15_000, counted, 40);
    }

    @Test
    public void flushesRoughlyEverySecond() {
        play(songA, 0, 5_000, 0);
        for (Event e : events) {
            assertEquals(1_000, e.ms, 20);
        }
        assertEquals(4, events.size());
    }

    @Test
    public void ignoresTimerGaps() {
        clock.tick(0, songA, 0, true);
        clock.tick(60_000, songA, 1_000, true); // timer was not running for a minute
        clock.pause();
        assertEquals(0, total("a"));
    }

    @Test
    public void countsAPlayAfterThirtySeconds() {
        long t = play(songA, 0, 29_000, 0);
        clock.pause();
        assertEquals(0, plays("a"));
        play(songA, t, 2_000, 29_000);
        clock.pause();
        assertEquals(1, plays("a"));
    }

    @Test
    public void shortTrackCountsAtHalfItsLength() {
        ListeningClock.Track jingle = new ListeningClock.Track("j", "Jingle", "", 10_000);
        play(jingle, 0, 5_100, 0);
        clock.pause();
        assertEquals(1, plays("j"));
    }

    @Test
    public void switchingTracksSplitsTime() {
        long t = play(songA, 0, 3_000, 0);
        play(songB, t, 2_000, 0);
        clock.pause();
        assertEquals(3_000, total("a"), 40);
        assertEquals(2_000, total("b"), 40);
    }

    @Test
    public void restartFromBeginningIsANewPlay() {
        long t = play(songA, 0, 40_000, 0);
        t = play(songA, t, 40_000, 0); // repeat: position jumps back to 0
        clock.pause();
        assertEquals(2, plays("a"));
        assertEquals(80_000, total("a"), 60);
    }

    @Test
    public void stopThenStartIsANewPlay() {
        long t = play(songA, 0, 31_000, 0);
        clock.stop();
        play(songA, t + 1_000, 31_000, 0);
        clock.stop();
        assertEquals(2, plays("a"));
    }

    @Test
    public void switchingAccountSplitsTime() {
        ListeningClock.Track onA = new ListeningClock.Track(1, "a", "Song A", "Artist", 200_000);
        ListeningClock.Track onB = new ListeningClock.Track(2, "a", "Song A", "Artist", 200_000);
        java.util.List<Long> owners = new java.util.ArrayList<>();
        ListeningClock c = new ListeningClock((track, ms, plays) -> owners.add(track.owner));
        long t = 0;
        for (; t <= 2_000; t += 17) c.tick(t, onA, t, true);
        for (long u = t; u <= t + 2_000; u += 17) c.tick(u, onB, u, true);
        c.pause();
        org.junit.Assert.assertTrue(owners.contains(1L));
        org.junit.Assert.assertTrue(owners.contains(2L));
    }

    @Test
    public void pauseAndResumeKeepsOnePlay() {
        long t = play(songA, 0, 20_000, 0);
        clock.tick(t, songA, 20_000, false);
        play(songA, t + 5_000, 20_000, 20_000);
        clock.pause();
        assertEquals(1, plays("a"));
    }
}
