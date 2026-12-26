package org.peerlink.core.mesh.voice;

import java.util.Iterator;
import java.util.Map;
import java.util.TreeMap;

/**
 * Adaptive jitter buffer implementing RFC 3550 EWMA jitter estimation,
 * sequence-ordered playout, overflow drop-oldest (anti-lag guard),
 * and smooth fade-out packet loss concealment (PLC).
 */
public final class AdaptiveJitterBuffer {
    public static final int FRAME_MS = 20;
    public static final double MIN_DELAY_MS = 40.0;
    public static final double MAX_DELAY_MS = 240.0;
    private static final double ALPHA = 0.0625; // 1/16 EWMA

    private final TreeMap<Integer, VoiceFramePacket> buffer = new TreeMap<>((a, b) -> VoiceFramePacket.seqDiff(a, b));
    private double jitterMs = 0.0;
    private Long lastTransitMs = null;
    private double targetDelayMs = 60.0;
    private Integer expectedSeq = null;
    private int droppedLate = 0;
    private int droppedOverflow = 0;
    private int concealedCount = 0;

    public synchronized void offer(VoiceFramePacket pkt, long arrivalMs) {
        if (pkt == null) return;
        long transit = arrivalMs - pkt.timestampMs;
        if (lastTransitMs != null && !pkt.isKeepalive()) {
            double d = Math.abs(transit - lastTransitMs);
            // Ignore huge jumps caused by VAD/DTX silence pauses so targetDelayMs
            // never gets artificially inflated to MAX_DELAY_MS after a quiet pause.
            if (d < 150.0) {
                jitterMs += ALPHA * (d - jitterMs);
            }
        }
        if (!pkt.isKeepalive()) {
            lastTransitMs = transit;
        }
        targetDelayMs = Math.max(MIN_DELAY_MS, Math.min(MAX_DELAY_MS, 2.5 * jitterMs + FRAME_MS));

        if (expectedSeq != null && VoiceFramePacket.seqDiff(pkt.seq, expectedSeq) < 0) {
            droppedLate++;
            return;
        }
        int maxFrames = Math.max(3, (int) Math.ceil(targetDelayMs / FRAME_MS) + 2);
        while (buffer.size() >= maxFrames) {
            Map.Entry<Integer, VoiceFramePacket> oldest = buffer.pollFirstEntry();
            if (oldest != null) {
                droppedOverflow++;
                expectedSeq = (oldest.getKey() + 1) & 0xFFFF;
            }
        }
        buffer.put(pkt.seq, pkt);
    }

    /**
     * Pops the next frame due for playout. Returns null if still pre-buffering
     * or if a missing frame should be concealed by the caller.
     */
    public synchronized VoiceFramePacket pollPlayout() {
        if (expectedSeq == null) {
            if (buffer.size() * FRAME_MS < targetDelayMs) {
                return null;
            }
            expectedSeq = buffer.firstKey();
        }
        VoiceFramePacket pkt = buffer.remove(expectedSeq);
        if (pkt == null) {
            concealedCount++;
            // If buffer is empty, wait for fresh audio rather than advancing forever
            if (buffer.isEmpty()) {
                return null;
            }
            // Jump gracefully if a burst gap skipped ahead
            if (buffer.size() >= 2 && VoiceFramePacket.seqDiff(buffer.firstKey(), expectedSeq) > 6) {
                expectedSeq = buffer.firstKey();
                pkt = buffer.remove(expectedSeq);
            }
        }
        expectedSeq = (expectedSeq + 1) & 0xFFFF;
        return pkt;
    }

    /** Generates simple fade-out concealment from the last decoded PCM frame. */
    public static byte[] concealFadeOut(byte[] lastPcm) {
        if (lastPcm == null || lastPcm.length == 0) {
            return new byte[0];
        }
        byte[] out = new byte[lastPcm.length];
        int samples = lastPcm.length / 2;
        for (int i = 0; i < samples; i++) {
            int off = i * 2;
            short s = (short) ((lastPcm[off] & 0xFF) | ((lastPcm[off + 1] & 0xFF) << 8));
            double gain = 0.55 * (1.0 - (double) i / Math.max(1, samples));
            short faded = (short) Math.round(s * gain);
            out[off] = (byte) (faded & 0xFF);
            out[off + 1] = (byte) ((faded >>> 8) & 0xFF);
        }
        return out;
    }

    public synchronized void clear() {
        buffer.clear();
        jitterMs = 0.0;
        lastTransitMs = null;
        targetDelayMs = 60.0;
        expectedSeq = null;
    }

    public synchronized int size() {
        return buffer.size();
    }

    public synchronized double getTargetDelayMs() {
        return targetDelayMs;
    }

    public synchronized double getJitterMs() {
        return jitterMs;
    }

    public synchronized int getDroppedLate() {
        return droppedLate;
    }

    public synchronized int getDroppedOverflow() {
        return droppedOverflow;
    }

    public synchronized int getConcealedCount() {
        return concealedCount;
    }

    /** Utility for tests/diagnostics: checks if sequence is currently queued. */
    public synchronized boolean containsSeq(int seq) {
        Iterator<Integer> it = buffer.keySet().iterator();
        while (it.hasNext()) {
            if (it.next() == (seq & 0xFFFF)) return true;
        }
        return false;
    }
}
