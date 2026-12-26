package org.peerlink.core.transfer;

import java.util.ArrayList;
import java.util.BitSet;
import java.util.List;

/**
 * Thread-safe compact chunk completion bitmap for fast parallel downloads
 * and resumable transfers without re-sending already-verified chunks.
 */
public final class ChunkBitmapTracker {
    private final int totalChunks;
    private final BitSet completed;

    public ChunkBitmapTracker(int totalChunks) {
        if (totalChunks < 0) {
            throw new IllegalArgumentException("totalChunks cannot be negative");
        }
        this.totalChunks = totalChunks;
        this.completed = new BitSet(totalChunks);
    }

    public synchronized void markCompleted(int chunkIndex) {
        if (chunkIndex >= 0 && chunkIndex < totalChunks) {
            completed.set(chunkIndex);
        }
    }

    public synchronized boolean isCompleted(int chunkIndex) {
        return chunkIndex >= 0 && chunkIndex < totalChunks && completed.get(chunkIndex);
    }

    public synchronized int getCompletedCount() {
        return completed.cardinality();
    }

    public synchronized boolean isAllCompleted() {
        return completed.cardinality() == totalChunks;
    }

    public synchronized int getTotalChunks() {
        return totalChunks;
    }

    public synchronized List<Integer> getMissingChunks() {
        List<Integer> missing = new ArrayList<>();
        for (int i = completed.nextClearBit(0); i < totalChunks; i = completed.nextClearBit(i + 1)) {
            missing.add(i);
        }
        return missing;
    }

    public synchronized byte[] toBytes() {
        int byteLen = (totalChunks + 7) / 8;
        byte[] raw = completed.toByteArray();
        byte[] out = new byte[byteLen];
        System.arraycopy(raw, 0, out, 0, Math.min(raw.length, byteLen));
        return out;
    }

    public static ChunkBitmapTracker fromBytes(int totalChunks, byte[] data) {
        ChunkBitmapTracker tracker = new ChunkBitmapTracker(totalChunks);
        if (data != null && data.length > 0) {
            BitSet loaded = BitSet.valueOf(data);
            for (int i = loaded.nextSetBit(0); i >= 0 && i < totalChunks; i = loaded.nextSetBit(i + 1)) {
                tracker.completed.set(i);
            }
        }
        return tracker;
    }
}
