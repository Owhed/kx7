package org.telegram.messenger.musicpro;

import org.telegram.messenger.AndroidUtilities;

/**
 * Runs an action once for a burst of notifications: a busy group sends many a second. The first request starts the
 * wait and the ones during it are covered by the same run, so the action always sees the latest state. Main thread only.
 */
public final class KxThrottle {

    private final Runnable action;
    private final long delayMs;
    private boolean posted;
    private final Runnable run = new Runnable() {
        @Override
        public void run() {
            posted = false;
            action.run();
        }
    };

    public KxThrottle(Runnable action, long delayMs) {
        this.action = action;
        this.delayMs = delayMs;
    }

    public void request() {
        if (!posted) {
            posted = true;
            AndroidUtilities.runOnUIThread(run, delayMs);
        }
    }

    public void cancel() {
        posted = false;
        AndroidUtilities.cancelRunOnUIThread(run);
    }
}
