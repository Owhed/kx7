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

    private SleepTimer() {
    }

    public static void start(int minutes) {
        cancel();
        endsAt = SystemClock.elapsedRealtime() + minutes * 60_000L;
        AndroidUtilities.runOnUIThread(fire, minutes * 60_000L);
    }

    public static void cancel() {
        AndroidUtilities.cancelRunOnUIThread(fire);
        endsAt = 0;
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
