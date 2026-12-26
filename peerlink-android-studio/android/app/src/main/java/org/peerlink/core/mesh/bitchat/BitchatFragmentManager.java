package org.peerlink.core.mesh.bitchat;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.security.SecureRandom;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.function.LongSupplier;

/**
 * Bitchat-compatible fragmentation & bounded reassembly manager.
 *
 * Fragment payload layout (13-byte header + chunk bytes):
 * - fragmentID: 8 bytes
 * - index: 2 bytes (big-endian unsigned)
 * - total: 2 bytes (big-endian unsigned)
 * - originalType: 1 byte
 * - data: remaining bytes
 */
public final class BitchatFragmentManager {
    private static final SecureRandom RNG = new SecureRandom();

    private static final class FragmentSet {
        final int originalType;
        final int totalFragments;
        final long startedAtMs;
        long lastFragmentAtMs;
        int bufferedBytes;
        final Map<Integer, byte[]> chunks = new HashMap<>();

        FragmentSet(int originalType, int totalFragments, long nowMs) {
            this.originalType = originalType;
            this.totalFragments = totalFragments;
            this.startedAtMs = nowMs;
            this.lastFragmentAtMs = nowMs;
        }
    }

    private final LongSupplier clockMs;
    private final Object lock = new Object();
    private final Map<String, FragmentSet> activeSets = new ConcurrentHashMap<>();
    private long globalBufferedBytes = 0L;

    public BitchatFragmentManager() {
        this(() -> System.nanoTime() / 1_000_000L);
    }

    public BitchatFragmentManager(LongSupplier clockMs) {
        this.clockMs = clockMs;
    }

    public List<BitchatBinaryProtocol.Packet> createFragments(BitchatBinaryProtocol.Packet packet) {
        return createFragments(packet, 0xFFFF, null);
    }

    public List<BitchatBinaryProtocol.Packet> createFragments(
        BitchatBinaryProtocol.Packet packet,
        int maxFragments,
        Integer maxFrameBytes
    ) {
        if (packet == null || maxFragments < 1 || maxFragments > 0xFFFF) return List.of();
        if (maxFrameBytes != null && maxFrameBytes <= 0) return List.of();

        byte[] fullData = BitchatBinaryProtocol.encode(packet, false);
        if (fullData == null) return List.of();
        if (maxFrameBytes != null && fullData.length > maxFrameBytes) return List.of();

        if (fullData.length <= BitchatConstants.FRAGMENT_SIZE_THRESHOLD) {
            return List.of(packet);
        }

        boolean hasRoute = packet.route != null && !packet.route.isEmpty();
        int version = hasRoute ? 2 : 1;
        int headerSize = version == 2 ? 15 : 13;
        int recipientSize = packet.recipientId != null ? BitchatConstants.RECIPIENT_ID_SIZE : 0;
        int routeSize = hasRoute ? (1 + packet.route.size() * BitchatConstants.SENDER_ID_SIZE) : 0;
        int overhead = headerSize + BitchatConstants.SENDER_ID_SIZE + recipientSize
            + routeSize + BitchatConstants.FRAGMENT_HEADER_SIZE + 16;
        int maxDataSize = Math.min(512 - overhead, BitchatConstants.MAX_FRAGMENT_SIZE);
        if (maxDataSize <= 0) return List.of();

        int totalFragments = (int) ((fullData.length + (long) maxDataSize - 1L) / maxDataSize);
        if (totalFragments > maxFragments) return List.of();

        byte[] fragmentId = new byte[8];
        RNG.nextBytes(fragmentId);

        List<BitchatBinaryProtocol.Packet> out = new ArrayList<>(totalFragments);
        for (int i = 0; i < totalFragments; i++) {
            int start = i * maxDataSize;
            int end = Math.min(start + maxDataSize, fullData.length);
            byte[] slice = Arrays.copyOfRange(fullData, start, end);

            ByteBuffer fragPayload = ByteBuffer
                .allocate(BitchatConstants.FRAGMENT_HEADER_SIZE + slice.length)
                .order(ByteOrder.BIG_ENDIAN);
            fragPayload.put(fragmentId);
            fragPayload.putShort((short) i);
            fragPayload.putShort((short) totalFragments);
            fragPayload.put((byte) packet.type);
            fragPayload.put(slice);

            out.add(new BitchatBinaryProtocol.Packet(
                version,
                BitchatConstants.TYPE_FRAGMENT,
                packet.senderId,
                packet.recipientId,
                packet.timestampMs,
                fragPayload.array(),
                null,
                packet.ttl,
                packet.route,
                null,
                packet.isSyncReply
            ));
        }
        return out;
    }

    /**
     * Ingests a fragment packet. Returns the reassembled Bitchat packet when all
     * fragments arrive, or null while incomplete / rejected.
     */
    public BitchatBinaryProtocol.Packet handleFragment(BitchatBinaryProtocol.Packet fragmentPacket) {
        if (fragmentPacket == null || fragmentPacket.type != BitchatConstants.TYPE_FRAGMENT) return null;
        byte[] payload = fragmentPacket.payload;
        if (payload.length <= BitchatConstants.FRAGMENT_HEADER_SIZE) return null;

        ByteBuffer buf = ByteBuffer.wrap(payload).order(ByteOrder.BIG_ENDIAN);
        byte[] fragmentId = new byte[8];
        buf.get(fragmentId);
        int index = buf.getShort() & 0xFFFF;
        int total = buf.getShort() & 0xFFFF;
        int originalType = buf.get() & 0xFF;

        if (total <= 0 || total > BitchatConstants.MAX_REASSEMBLY_FRAGMENTS || index >= total) {
            return null;
        }
        byte[] chunkData = new byte[payload.length - BitchatConstants.FRAGMENT_HEADER_SIZE];
        buf.get(chunkData);

        String key = fragmentPacket.senderIdHex() + ":" + BitchatBinaryProtocol.bytesToHex(fragmentId);
        long now = clockMs.getAsLong();

        synchronized (lock) {
            pruneExpiredLocked(now);

            FragmentSet set = activeSets.get(key);
            if (set == null) {
                if (activeSets.size() >= BitchatConstants.MAX_ACTIVE_FRAGMENT_SETS) {
                    return null;
                }
                set = new FragmentSet(originalType, total, now);
                activeSets.put(key, set);
            } else {
                if (set.totalFragments != total || set.originalType != originalType) {
                    return null;
                }
                if (now - set.startedAtMs > BitchatConstants.MAX_ASSEMBLY_LIFETIME_MS) {
                    removeSetLocked(key);
                    return null;
                }
            }

            if (set.chunks.containsKey(index)) {
                return null; // duplicate fragment
            }

            int delta = chunkData.length + BitchatConstants.FRAGMENT_MAP_ENTRY_OVERHEAD_BYTES;
            if ((long) set.bufferedBytes + chunkData.length > BitchatConstants.MAX_FRAGMENT_TOTAL_BYTES) {
                removeSetLocked(key);
                return null;
            }
            if (globalBufferedBytes + delta > BitchatConstants.MAX_GLOBAL_FRAGMENT_TOTAL_BYTES) {
                return null;
            }

            set.chunks.put(index, chunkData);
            set.bufferedBytes += chunkData.length;
            set.lastFragmentAtMs = now;
            globalBufferedBytes += delta;

            if (set.chunks.size() < set.totalFragments) {
                return null;
            }

            byte[] reassembled = new byte[set.bufferedBytes];
            int pos = 0;
            for (int i = 0; i < set.totalFragments; i++) {
                byte[] part = set.chunks.get(i);
                if (part == null) {
                    removeSetLocked(key);
                    return null;
                }
                System.arraycopy(part, 0, reassembled, pos, part.length);
                pos += part.length;
            }
            removeSetLocked(key);
            return BitchatBinaryProtocol.decode(reassembled);
        }
    }

    public int activeSetCount() {
        synchronized (lock) {
            return activeSets.size();
        }
    }

    public void cleanupExpired() {
        synchronized (lock) {
            pruneExpiredLocked(clockMs.getAsLong());
        }
    }

    private void pruneExpiredLocked(long nowMs) {
        Iterator<Map.Entry<String, FragmentSet>> it = activeSets.entrySet().iterator();
        while (it.hasNext()) {
            Map.Entry<String, FragmentSet> entry = it.next();
            FragmentSet set = entry.getValue();
            boolean idle = (nowMs - set.lastFragmentAtMs) > BitchatConstants.FRAGMENT_TIMEOUT_MS;
            boolean tooOld = (nowMs - set.startedAtMs) > BitchatConstants.MAX_ASSEMBLY_LIFETIME_MS;
            if (idle || tooOld) {
                long accounted = set.bufferedBytes
                    + ((long) set.chunks.size() * BitchatConstants.FRAGMENT_MAP_ENTRY_OVERHEAD_BYTES);
                globalBufferedBytes = Math.max(0L, globalBufferedBytes - accounted);
                it.remove();
            }
        }
    }

    private void removeSetLocked(String key) {
        FragmentSet removed = activeSets.remove(key);
        if (removed != null) {
            long accounted = removed.bufferedBytes
                + ((long) removed.chunks.size() * BitchatConstants.FRAGMENT_MAP_ENTRY_OVERHEAD_BYTES);
            globalBufferedBytes = Math.max(0L, globalBufferedBytes - accounted);
        }
    }
}
