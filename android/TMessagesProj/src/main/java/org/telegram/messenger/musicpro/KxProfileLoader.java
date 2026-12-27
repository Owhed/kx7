package org.telegram.messenger.musicpro;

import android.os.SystemClock;
import android.util.LruCache;

import org.telegram.messenger.AndroidUtilities;
import org.telegram.messenger.MessagesController;
import org.telegram.messenger.NotificationCenter;
import org.telegram.tgnet.ConnectionsManager;
import org.telegram.tgnet.TLRPC;

/**
 * Finds the kx7 users among the people on screen: their decorations are hidden in the bio, which comes only with the
 * full profile. {@link MessagesController#loadFullUser} is too heavy for this in a big group: for every sender it writes
 * the profile to the database, keeps it in memory, asks for the read state of a private chat that does not exist and
 * wakes every open screen. This asks only for the profile, keeps the hidden part of the bio and drops the rest.
 */
final class KxProfileLoader {

    private static final long INTERVAL_MS = 1000;
    private static final int MAX_PENDING = 30;
    private static final int MAX_PER_RUN = 1000;

    private static final KxProfileQueue queue = new KxProfileQueue(MAX_PENDING, MAX_PER_RUN);
    /** user id -> the bio when it has kx7's hidden part, "" when it has none */
    private static final LruCache<Long, String> abouts = new LruCache<>(2000);

    // main thread only
    private static boolean running;
    private static boolean refreshPosted;
    private static long pausedUntil;

    private KxProfileLoader() {
    }

    /** The bio of a user whose full profile the app itself has not loaded: "" without kx7's part, null when not known. */
    static String about(long userId) {
        return abouts.get(userId);
    }

    /** Asks for the user's bio once, spaced out. Cheap to call on every draw. */
    static void request(int account, long userId) {
        if (queue.add(account, userId)) {
            AndroidUtilities.runOnUIThread(KxProfileLoader::pump);
        }
    }

    private static void pump() {
        if (running) {
            return;
        }
        final long wait = pausedUntil - SystemClock.elapsedRealtime();
        if (wait > 0) {
            schedule(wait);
            return;
        }
        KxProfileQueue.Item next;
        TLRPC.User user;
        do {
            next = queue.poll();
            if (next == null) {
                return;
            }
            user = MessagesController.getInstance(next.account).getUser(next.userId);
        } while (user == null || user.bot || user.deleted);
        load(next.account, user);
        schedule(INTERVAL_MS);
    }

    private static void schedule(long delay) {
        running = true;
        AndroidUtilities.runOnUIThread(() -> {
            running = false;
            pump();
        }, delay);
    }

    private static void load(int account, TLRPC.User user) {
        final long userId = user.id;
        final TLRPC.TL_users_getFullUser req = new TLRPC.TL_users_getFullUser();
        req.id = MessagesController.getInstance(account).getInputUser(user);
        ConnectionsManager.getInstance(account).sendRequest(req, (response, error) -> {
            if (error != null) {
                final int seconds = KxProfileQueue.floodWaitSeconds(error.text);
                if (seconds > 0) {
                    // the decorations can wait: the person's own requests must not hit the limit
                    AndroidUtilities.runOnUIThread(() -> pausedUntil = SystemClock.elapsedRealtime() + seconds * 1000L);
                }
                return;
            }
            if (!(response instanceof TLRPC.TL_users_userFull) || ((TLRPC.TL_users_userFull) response).full_user == null) {
                return;
            }
            final String about = ((TLRPC.TL_users_userFull) response).full_user.about;
            final boolean kx = KxPublicStyle.hasMarker(about);
            abouts.put(userId, kx ? about : "");
            if (kx) {
                AndroidUtilities.runOnUIThread(() -> postRefresh(account));
            }
        }, ConnectionsManager.RequestFlagFailOnServerErrors | ConnectionsManager.RequestFlagDoNotWaitFloodWait);
    }

    /** Redraws the avatars and names once for all the kx7 users found in the last moments. */
    private static void postRefresh(int account) {
        if (refreshPosted) {
            return;
        }
        refreshPosted = true;
        AndroidUtilities.runOnUIThread(() -> {
            refreshPosted = false;
            NotificationCenter.getInstance(account).postNotificationName(NotificationCenter.updateInterfaces, MessagesController.UPDATE_MASK_AVATAR);
        }, 1500);
    }
}
