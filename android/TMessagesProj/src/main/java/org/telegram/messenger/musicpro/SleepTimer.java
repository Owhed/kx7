package org.telegram.messenger.musicpro;

import android.os.SystemClock;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.MediaController;
import org.telegram.messenger.MessageObject;

/** Pauses all music (Telegram's player and the internet player) after the chosen time. */
public final class SleepTimer {

    private static long endsAt;

    private static final Runnable fire = () -> {
        endsAt = 0;
        final MediaController mc = MediaController.getInstance();
        final MessageObject playing = mc.getPlayingMessageObject();
        if (playing != null && !mc.isMessagePaused()) {
            mc.pauseMessage(playing);
        }
        InternetPlayer.getInstance().pause();
    };

    /** The id of the track "until the end of this track" waits for; 0 when that mode is off. */
    private static int endOfTrackId;

    /** Checks how much of the track is left and pauses at its end, or as soon as another track starts. */
    private static final Runnable endOfTrackCheck = new Runnable() {
        @Override
        public void run() {
            if (endOfTrackId == 0) {
                return;
            }
            final MediaController mc = MediaController.getInstance();
            final MessageObject playing = mc.getPlayingMessageObject();
            if (playing == null) {
                endOfTrackId = 0;
                return;
            }
            final long left = (long) (playing.getDuration() * (1.0 - playing.audioProgress) * 1000.0);
            if (playing.getId() != endOfTrackId || left <= 350) {
                endOfTrackId = 0;
                if (!mc.isMessagePaused()) {
                    mc.pauseMessage(playing);
                }
                return;
            }
            AndroidUtilities.runOnUIThread(this, Math.max(100, Math.min(5000, left - 300)));
        }
    };

    private SleepTimer() {
    }

    /** Pauses when the playing track ends; false when nothing plays in Telegram's player. */
    public static boolean startEndOfTrack() {
        cancel();
        final MessageObject playing = MediaController.getInstance().getPlayingMessageObject();
        if (playing == null || playing.getId() == 0) {
            return false;
        }
        endOfTrackId = playing.getId();
        AndroidUtilities.runOnUIThread(endOfTrackCheck, 500);
        return true;
    }

    public static boolean isEndOfTrack() {
        return endOfTrackId != 0;
    }

    public static void start(int minutes) {
        cancel();
        endsAt = SystemClock.elapsedRealtime() + minutes * 60_000L;
        AndroidUtilities.runOnUIThread(fire, minutes * 60_000L);
    }

    public static void cancel() {
        AndroidUtilities.cancelRunOnUIThread(fire);
        AndroidUtilities.cancelRunOnUIThread(endOfTrackCheck);
        endsAt = 0;
        endOfTrackId = 0;
    }

    public static boolean isActive() {
        return endsAt > SystemClock.elapsedRealtime();
    }

    /** Minutes left, rounded up; 0 when off. */
    public static int minutesLeft() {
        if (!isActive()) {
            return 0;
        }
        return (int) ((endsAt - SystemClock.elapsedRealtime() + 59_999) / 60_000);
    }
}
