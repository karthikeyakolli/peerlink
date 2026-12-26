package org.peerlink.core.mesh.router;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;
import org.peerlink.core.mesh.bitchat.BitchatConstants;
import org.peerlink.core.mesh.voice.VoiceFramePacket;
import org.peerlink.core.mesh.voice.VoiceMeshRelay;

/**
 * Protocol-aware unified multi-hop mesh router with:
 * - Bounded duplicate suppression cache (10,000 packet IDs, LRU eviction)
 * - TTL decrement & loop prevention
 * - Opaque relay forwarding (never inspects or decrypts private payloads)
 * - Bounded store-and-forward outbox with exponential backoff & expiry
 *
 * Pure Java 17 (shared contract for Android & Windows).
 */
public final class MeshRouter {
    public enum ProtocolFamily {
        PEERLINK_NATIVE,
        BITCHAT_COMPAT
    }

    public static final class OutboxEntry {
        public final String messageId;
        public final String destinationPeerId;
        public final ProtocolFamily protocol;
        public final byte[] wireFrame;
        public final long createdAtMs;
        public final long expiresAtMs;
        public int attempts;
        public long nextRetryAtMs;

        public OutboxEntry(
            String messageId,
            String destinationPeerId,
            ProtocolFamily protocol,
            byte[] wireFrame,
            long createdAtMs,
            long expiresAtMs
        ) {
            this.messageId = messageId;
            this.destinationPeerId = destinationPeerId;
            this.protocol = protocol;
            this.wireFrame = wireFrame.clone();
            this.createdAtMs = createdAtMs;
            this.expiresAtMs = expiresAtMs;
            this.attempts = 0;
            this.nextRetryAtMs = createdAtMs;
        }
    }

    public enum RelayDecision {
        DROP_DUPLICATE,
        DROP_TTL_EXHAUSTED,
        DELIVER_LOCAL,
        DELIVER_LOCAL_AND_RELAY,
        RELAY_ONLY
    }

    private static final long[] RETRY_BACKOFF_MS = new long[] {
        10_000L, 30_000L, 60_000L, 120_000L, 300_000L, 600_000L, 1_800_000L
    };

    private final String localPeerId;
    private final LongSupplier clockMs;
    private final Object dedupLock = new Object();
    private final Map<String, Long> seenPacketIds;
    private final Set<String> directlyConnectedPeers = ConcurrentHashMap.newKeySet();
    private final Map<String, Deque<OutboxEntry>> outboxByPeer = new ConcurrentHashMap<>();
    private final VoiceMeshRelay voiceRelay = new VoiceMeshRelay();
    private int totalOutboxCount = 0;
    private volatile boolean relayEnabled = true;

    public MeshRouter(String localPeerId) {
        this(localPeerId, System::currentTimeMillis);
    }

    public MeshRouter(String localPeerId, LongSupplier clockMs) {
        this.localPeerId = localPeerId;
        this.clockMs = clockMs;
        this.seenPacketIds = new LinkedHashMap<>(256, 0.75f, true) {
            @Override
            protected boolean removeEldestEntry(Map.Entry<String, Long> eldest) {
                return size() > BitchatConstants.MAX_PROCESSED_MESSAGES;
            }
        };
    }

    public void setRelayEnabled(boolean enabled) {
        this.relayEnabled = enabled;
    }

    public boolean isRelayEnabled() {
        return relayEnabled;
    }

    public void markPeerConnected(String peerId) {
        if (peerId != null && !peerId.isEmpty()) directlyConnectedPeers.add(peerId);
    }

    public void markPeerDisconnected(String peerId) {
        if (peerId != null) directlyConnectedPeers.remove(peerId);
    }

    public boolean isPeerDirectlyConnected(String peerId) {
        return peerId != null && directlyConnectedPeers.contains(peerId);
    }

    public Set<String> getConnectedPeers() {
        return Collections.unmodifiableSet(directlyConnectedPeers);
    }

    /**
     * Evaluates an incoming packet for deduplication, local delivery, and TTL relay.
     */
    public RelayDecision evaluateInbound(
        String dedupKey,
        String senderPeerId,
        String destinationPeerId,
        boolean isBroadcast,
        int ttl
    ) {
        if (dedupKey == null || dedupKey.isEmpty()) return RelayDecision.DROP_DUPLICATE;
        if (senderPeerId != null && senderPeerId.equalsIgnoreCase(localPeerId)) {
            return RelayDecision.DROP_DUPLICATE; // loop prevention
        }

        synchronized (dedupLock) {
            if (seenPacketIds.containsKey(dedupKey)) {
                return RelayDecision.DROP_DUPLICATE;
            }
            seenPacketIds.put(dedupKey, clockMs.getAsLong());
        }

        boolean forLocal = isBroadcast || (destinationPeerId != null && destinationPeerId.equalsIgnoreCase(localPeerId));
        boolean canRelay = relayEnabled && ttl > 1;

        if (forLocal) {
            return (isBroadcast && canRelay)
                ? RelayDecision.DELIVER_LOCAL_AND_RELAY
                : RelayDecision.DELIVER_LOCAL;
        }
        return canRelay ? RelayDecision.RELAY_ONLY : RelayDecision.DROP_TTL_EXHAUSTED;
    }

    public boolean enqueueOutbox(
        String messageId,
        String destinationPeerId,
        ProtocolFamily protocol,
        byte[] wireFrame,
        long ttlMs
    ) {
        if (messageId == null || destinationPeerId == null || wireFrame == null) return false;
        long now = clockMs.getAsLong();
        synchronized (outboxByPeer) {
            pruneExpiredOutboxLocked(now);
            if (totalOutboxCount >= BitchatConstants.OUTBOX_MAX_TOTAL) return false;
            Deque<OutboxEntry> queue = outboxByPeer.computeIfAbsent(destinationPeerId, k -> new ArrayDeque<>());
            if (queue.size() >= BitchatConstants.OUTBOX_MAX_PER_PEER) return false;
            queue.addLast(new OutboxEntry(
                messageId, destinationPeerId, protocol, wireFrame,
                now, now + (ttlMs > 0 ? ttlMs : BitchatConstants.OUTBOX_TTL_MS)
            ));
            totalOutboxCount++;
            return true;
        }
    }

    public void acknowledgeOutbox(String messageId) {
        if (messageId == null) return;
        synchronized (outboxByPeer) {
            for (Deque<OutboxEntry> q : outboxByPeer.values()) {
                if (q.removeIf(e -> e.messageId.equals(messageId))) {
                    totalOutboxCount = Math.max(0, totalOutboxCount - 1);
                }
            }
        }
    }

    /** Returns due entries for retry without marking them delivered. */
    public List<OutboxEntry> drainDueRetries(boolean onlyConnectedPeers) {
        long now = clockMs.getAsLong();
        List<OutboxEntry> due = new ArrayList<>();
        synchronized (outboxByPeer) {
            pruneExpiredOutboxLocked(now);
            for (Map.Entry<String, Deque<OutboxEntry>> entry : outboxByPeer.entrySet()) {
                if (onlyConnectedPeers && !directlyConnectedPeers.contains(entry.getKey())) {
                    continue;
                }
                for (OutboxEntry e : entry.getValue()) {
                    if (e.attempts < BitchatConstants.OUTBOX_MAX_ATTEMPTS && now >= e.nextRetryAtMs) {
                        int idx = Math.min(e.attempts, RETRY_BACKOFF_MS.length - 1);
                        e.attempts++;
                        e.nextRetryAtMs = now + RETRY_BACKOFF_MS[idx];
                        due.add(e);
                    }
                }
            }
        }
        return due;
    }

    public int getOutboxCount() {
        synchronized (outboxByPeer) {
            return totalOutboxCount;
        }
    }

    /**
     * Phase 4: Evaluates an inbound PLV1 voice frame for multi-hop forwarding.
     * Respects relayEnabled, loop suppression, stale live-frame expiry (>800 ms),
     * TTL decrement, and PTT burst store-and-forward passthrough.
     */
    public VoiceFramePacket evaluateInboundVoice(VoiceFramePacket pkt) {
        if (!relayEnabled || pkt == null) return null;
        return voiceRelay.evaluateForForward(pkt, clockMs.getAsLong());
    }

    public VoiceFramePacket pollNextVoiceRelay() {
        return voiceRelay.pollNextToForward();
    }

    public int getPendingVoiceRelayCount() {
        return voiceRelay.pendingCount();
    }

    private void pruneExpiredOutboxLocked(long nowMs) {
        for (Deque<OutboxEntry> q : outboxByPeer.values()) {
            int before = q.size();
            q.removeIf(e -> nowMs >= e.expiresAtMs || e.attempts >= BitchatConstants.OUTBOX_MAX_ATTEMPTS);
            totalOutboxCount = Math.max(0, totalOutboxCount - (before - q.size()));
        }
    }
}
