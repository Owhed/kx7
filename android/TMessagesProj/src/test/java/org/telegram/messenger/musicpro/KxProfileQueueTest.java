package org.telegram.messenger.musicpro;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import org.junit.Test;

public class KxProfileQueueTest {

    @Test
    public void newestSendersComeFirst() {
        final KxProfileQueue queue = new KxProfileQueue(10, 100);
        assertTrue(queue.add(0, 1));
        assertTrue(queue.add(1, 2));
        final KxProfileQueue.Item first = queue.poll();
        assertEquals(2, first.userId);
        assertEquals(1, first.account);
        assertEquals(1, queue.poll().userId);
        assertNull(queue.poll());
    }

    @Test
    public void nobodyIsAskedForTwice() {
        final KxProfileQueue queue = new KxProfileQueue(10, 100);
        assertTrue(queue.add(0, 1));
        assertFalse(queue.add(0, 1));
        queue.poll();
        assertFalse(queue.add(0, 1));
        assertNull(queue.poll());
    }

    @Test
    public void scrollingThroughAHugeGroupKeepsTheQueueShort() {
        final KxProfileQueue queue = new KxProfileQueue(30, 1000);
        for (long id = 1; id <= 50_000; id++) {
            queue.add(0, id);
        }
        assertEquals(30, queue.size());
        assertEquals(50_000, queue.poll().userId);
        // someone who was scrolled past may be asked for when seen again
        assertTrue(queue.add(0, 1));
    }

    @Test
    public void stopsAtTheLimitForOneRun() {
        final KxProfileQueue queue = new KxProfileQueue(30, 5);
        for (long id = 1; id <= 20; id++) {
            queue.add(0, id);
        }
        for (int i = 0; i < 5; i++) {
            queue.poll();
        }
        assertNull(queue.poll());
        assertFalse(queue.add(0, 100));
        assertEquals(0, queue.size());
    }

    @Test
    public void readsTheFloodWait() {
        assertEquals(37, KxProfileQueue.floodWaitSeconds("FLOOD_WAIT_37"));
        assertEquals(60, KxProfileQueue.floodWaitSeconds("FLOOD_WAIT_X"));
        assertEquals(0, KxProfileQueue.floodWaitSeconds("USER_ID_INVALID"));
        assertEquals(0, KxProfileQueue.floodWaitSeconds(null));
    }
}
