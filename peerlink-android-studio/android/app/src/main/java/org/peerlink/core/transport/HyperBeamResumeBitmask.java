package org.peerlink.core.transport;

import java.util.ArrayList;
import java.util.List;

/**
 * Compact 1-bit-per-chunk resume bitmask for crash-safe HyperBeam transfers.
 *
 * <p>Uses little-endian bit ordering within each byte to match the Dart codec:
 * {@code byteIndex = idx / 8}, {@code bitMask = 1 << (idx % 8)}.
 */
public final class HyperBeamResumeBitmask {

    private final int totalChunks;
    private final byte[] bits;

    public HyperBeamResumeBitmask(int totalChunks) {
        if (totalChunks < 0) {
            throw new IllegalArgumentException("totalChunks must be >= 0, got " + totalChunks);
        }
        this.totalChunks = totalChunks;
        this.bits = new byte[requiredByteLength(totalChunks)];
    }

    private HyperBeamResumeBitmask(int totalChunks, byte[] bits) {
        this.totalChunks = totalChunks;
        this.bits = bits;
    }

    private static int requiredByteLength(int totalChunks) {
        return (int) (((long) totalChunks + 7L) / 8L);
    }

    private void checkBounds(int chunkIndex) {
        if (chunkIndex < 0 || chunkIndex >= totalChunks) {
            throw new IndexOutOfBoundsException(
                    "chunkIndex " + chunkIndex + " out of range [0, " + totalChunks + ")");
        }
    }

    public int getTotalChunks() {
        return totalChunks;
    }

    public void markComplete(int chunkIndex) {
        checkBounds(chunkIndex);
        int byteIndex = chunkIndex / 8;
        int bitMask = 1 << (chunkIndex % 8);
        bits[byteIndex] |= (byte) bitMask;
    }

    public boolean isComplete(int chunkIndex) {
        checkBounds(chunkIndex);
        int byteIndex = chunkIndex / 8;
        int bitMask = 1 << (chunkIndex % 8);
        return (bits[byteIndex] & bitMask) != 0;
    }

    public int completedCount() {
        int count = 0;
        for (int i = 0; i < totalChunks; i++) {
            int byteIndex = i / 8;
            int bitMask = 1 << (i % 8);
            if ((bits[byteIndex] & bitMask) != 0) {
                count++;
            }
        }
        return count;
    }

    public List<Integer> missingChunks() {
        List<Integer> missing = new ArrayList<>();
        for (int i = 0; i < totalChunks; i++) {
            if (!isComplete(i)) {
                missing.add(i);
            }
        }
        return missing;
    }

    public double completionRatio() {
        if (totalChunks == 0) {
            return 1.0;
        }
        return (double) completedCount() / totalChunks;
    }

    public boolean isAllComplete() {
        return completedCount() == totalChunks;
    }

    public byte[] toBytes() {
        return bits.clone();
    }

    public static HyperBeamResumeBitmask fromBytes(int totalChunks, byte[] data) {
        if (totalChunks < 0) {
            throw new IllegalArgumentException("totalChunks must be >= 0, got " + totalChunks);
        }
        if (data == null) {
            throw new IllegalArgumentException("data must not be null");
        }
        int required = requiredByteLength(totalChunks);
        if (data.length < required) {
            throw new IllegalArgumentException(
                    "Bitmask byte array too short: need " + required + " bytes for "
                            + totalChunks + " chunks, got " + data.length);
        }
        byte[] copy = new byte[required];
        System.arraycopy(data, 0, copy, 0, required);

        int remainder = totalChunks % 8;
        if (remainder != 0 && required > 0) {
            int trailingMask = (1 << remainder) - 1;
            copy[required - 1] &= (byte) trailingMask;
        }
        return new HyperBeamResumeBitmask(totalChunks, copy);
    }
}
