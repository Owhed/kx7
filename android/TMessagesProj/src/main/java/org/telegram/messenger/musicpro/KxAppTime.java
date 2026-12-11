package org.telegram.messenger.musicpro;

import android.os.SystemClock;

import org.telegram.messenger.AndroidUtilities;

/**
 * Counts the time kx7 is on screen, per account: LaunchActivity reports resume and pause, and while it is resumed the
 * elapsed time is written every 10 seconds to the account that is selected at that moment.
 */
public final class KxAppTime {

    private static final long FLUSH_MS = 10_000;
    /** A gap longer than this between flushes (the phone slept) is not counted. */
    private static final long MAX_GAP_MS = 60_000;

    private static boolean resumed;
    private static long lastMark;

    private static final Runnable flush = new Runnable() {
        @Override
        public void run() {
            flushNow();
            if (resumed) {
                AndroidUtilities.runOnUIThread(this, FLUSH_MS);
            }
        }
    };

    private KxAppTime() {
    }

    public static void onResume() {
        if (resumed) {
            return;
        }
        resumed = true;
        lastMark = SystemClock.elapsedRealtime();
        AndroidUtilities.cancelRunOnUIThread(flush);
        AndroidUtilities.runOnUIThread(flush, FLUSH_MS);
        KxCloudSync.onAppResumed();
    }

    public static void onPause() {
        if (!resumed) {
            return;
        }
        flushNow();
        resumed = false;
        AndroidUtilities.cancelRunOnUIThread(flush);
        KxCloudSync.onAppPaused();
    }

    private static void flushNow() {
        if (!resumed) {
            return;
        }
        final long now = SystemClock.elapsedRealtime();
        final long delta = now - lastMark;
        lastMark = now;
        if (delta > 0 && delta <= MAX_GAP_MS) {
            MusicStats.getInstance().recordAppTime(MusicStats.currentOwner(), delta);
        }
    }
}
