package org.peerlink.core.mesh.voice;

import java.util.ArrayDeque;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Multi-hop relay policy for PLV1 voice packets.
 *
 * Enforces:
 *   - LRU loop suppression keyed by (streamId, seq)
 *   - Live frame expiry (drops live audio older than MAX_LIVE_AGE_MS)
 *   - TTL decrement & hopCount increment
 *   - Bounded drop-oldest relay queue so stale audio never builds lag
 */
public final class VoiceMeshRelay {
    public static final int DEFAULT_MAX_TTL = 5;
    public static final int SEEN_CACHE_SIZE = 512;
    public static final int RELAY_QUEUE_CAP = 16;
    public static final long MAX_LIVE_AGE_MS = 800L;

    private final Map<Long, Boolean> seenCache = new LinkedHashMap<>(SEEN_CACHE_SIZE, 0.75f, true) {
        @Override
        protected boolean removeEldestEntry(Map.Entry<Long, Boolean> eldest) {
            return size() > SEEN_CACHE_SIZE;
        }
    };

    private final Deque<VoiceFramePacket> priorityQueue = new ArrayDeque<>(RELAY_QUEUE_CAP);

    /**
     * Evaluates an incoming PLV1 frame for forwarding. Returns the decremented-TTL
     * packet ready to enqueue, or null if it should be dropped (duplicate, expired,
     * or TTL exhausted).
     */
    public synchronized VoiceFramePacket evaluateForForward(VoiceFramePacket pkt, long nowMs) {
        if (pkt == null) return null;
        long key = (((long) pkt.streamId) << 16) | (pkt.seq & 0xFFFFL);
        if (seenCache.containsKey(key)) {
            return null; // loop suppression
        }
        seenCache.put(key, Boolean.TRUE);

        if (!pkt.isPttBurst()) {
            long ageMs = (nowMs & 0xFFFFFFFFL) - pkt.timestampMs;
            if (ageMs > MAX_LIVE_AGE_MS && ageMs < 0x80000000L) {
                return null; // stale live voice frame
            }
        }
        if (pkt.ttl <= 1) {
            return null;
        }
        VoiceFramePacket fwd = pkt.copyForForward();
        while (priorityQueue.size() >= RELAY_QUEUE_CAP) {
            priorityQueue.pollFirst(); // drop oldest frame to stay real-time
        }
        priorityQueue.addLast(fwd);
        return fwd;
    }

    public synchronized VoiceFramePacket pollNextToForward() {
        return priorityQueue.pollFirst();
    }

    public synchronized int pendingCount() {
        return priorityQueue.size();
    }

    public synchronized void clear() {
        seenCache.clear();
        priorityQueue.clear();
    }
}
