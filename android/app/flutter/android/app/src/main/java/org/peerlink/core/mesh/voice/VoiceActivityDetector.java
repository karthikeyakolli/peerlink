package org.peerlink.core.mesh.voice;

/**
 * Adaptive Voice Activity Detector (VAD) with Discontinuous Transmission (DTX).
 * Suppresses silence frames to cut radio airtime and battery use by ~50-65%,
 * while keeping a 200 ms hangover tail and periodic 500 ms keepalive frames.
 */
public final class VoiceActivityDetector {
    public enum Decision {
        TRANSMIT_SPEECH,
        TRANSMIT_KEEPALIVE,
        SUPPRESS_SILENCE
    }

    private static final int HANGOVER_MAX_FRAMES = 10; // 10 * 20 ms = 200 ms
    private static final int KEEPALIVE_INTERVAL = 25;  // 25 * 20 ms = 500 ms

    private double noiseFloorRms = 0.012;
    private int hangoverRemaining = 0;
    private int frameCounter = 0;

    public Decision classify(double rms) {
        frameCounter++;
        double threshold = Math.max(0.022, noiseFloorRms * 2.5);
        if (rms >= threshold) {
            hangoverRemaining = HANGOVER_MAX_FRAMES;
            return Decision.TRANSMIT_SPEECH;
        }
        // Gently track ambient noise floor during silence
        noiseFloorRms = Math.max(0.004, Math.min(0.08, 0.96 * noiseFloorRms + 0.04 * rms));
        if (hangoverRemaining > 0) {
            hangoverRemaining--;
            return Decision.TRANSMIT_SPEECH;
        }
        if (frameCounter % KEEPALIVE_INTERVAL == 0) {
            return Decision.TRANSMIT_KEEPALIVE;
        }
        return Decision.SUPPRESS_SILENCE;
    }

    public double getNoiseFloorRms() {
        return noiseFloorRms;
    }

    public void reset() {
        noiseFloorRms = 0.012;
        hangoverRemaining = 0;
        frameCounter = 0;
    }
}
