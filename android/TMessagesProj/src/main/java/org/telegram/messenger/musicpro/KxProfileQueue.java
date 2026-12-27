package org.telegram.messenger.musicpro;

import java.util.ArrayDeque;
import java.util.HashSet;

/**
 * Whose bio to ask Telegram for next. In a group of thousands every sender on screen is a candidate, so the queue is
 * short and the newest come first: the ones scrolled past fall out, and may be asked for again when they are seen again.
 * No Android classes here, so it is covered by a plain unit test.
 */
final class KxProfileQueue {

    static final class Item {
        final int account;
        final long userId;

        Item(int account, long userId) {
            this.account = account;
            this.userId = userId;
        }
    }

    private final int maxPending;
    private final int maxTotal;
    private final ArrayDeque<Item> pending = new ArrayDeque<>();
    /** Waiting or already asked for: nobody is asked for twice in one run of the app. */
    private final HashSet<Long> known = new HashSet<>();
    private int asked;

    KxProfileQueue(int maxPending, int maxTotal) {
        this.maxPending = maxPending;
        this.maxTotal = maxTotal;
    }

    /** Returns true when the user was added (not known yet, and the limit for this run is not reached). */
    synchronized boolean add(int account, long userId) {
        if (asked >= maxTotal || !known.add(userId)) {
            return false;
        }
        pending.addFirst(new Item(account, userId));
        if (pending.size() > maxPending) {
            known.remove(pending.removeLast().userId);
        }
        return true;
    }

    /** The next user to ask for, or null. */
    synchronized Item poll() {
        if (asked >= maxTotal) {
            pending.clear();
            return null;
        }
        final Item next = pending.pollFirst();
        if (next != null) {
            asked++;
        }
        return next;
    }

    synchronized int size() {
        return pending.size();
    }

    /** Seconds to wait from Telegram's "FLOOD_WAIT_X" error, or 0 when the error is another one. */
    static int floodWaitSeconds(String error) {
        if (error == null || !error.startsWith("FLOOD_WAIT_")) {
            return 0;
        }
        try {
            return Math.max(1, Integer.parseInt(error.substring("FLOOD_WAIT_".length()).trim()));
        } catch (NumberFormatException e) {
            return 60;
        }
    }
}
