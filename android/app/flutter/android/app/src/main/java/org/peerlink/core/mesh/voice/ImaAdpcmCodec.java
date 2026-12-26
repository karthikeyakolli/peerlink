package org.peerlink.core.mesh.voice;

/**
 * Self-contained IMA-ADPCM 4-bit voice codec (zero external dependencies).
 *
 * Compresses 20 ms of 16 kHz 16-bit mono PCM (640 bytes) by:
 *   1. Downsampling 2:1 with simple box averaging (16 kHz -> 8 kHz = 160 samples)
 *   2. Encoding 160 samples at 4 bits/sample (80 bytes) + 3-byte frame header
 *      (initial predictor int16 + step index uint8) = 83 bytes total (~7.7x smaller!).
 *
 * Because each frame carries its own initial predictor and step index, any single
 * dropped frame never corrupts subsequent frames.
 */
public final class ImaAdpcmCodec {
    private static final int[] STEP_TABLE = {
            7, 8, 9, 10, 11, 12, 13, 14, 16, 17,
            19, 21, 23, 25, 28, 31, 34, 37, 41, 45,
            50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
            130, 143, 157, 173, 190, 209, 230, 253, 279, 307,
            337, 371, 408, 449, 494, 544, 598, 658, 724, 796,
            876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066,
            2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358,
            5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899,
            15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767
    };

    private static final int[] INDEX_TABLE = {
            -1, -1, -1, -1, 2, 4, 6, 8,
            -1, -1, -1, -1, 2, 4, 6, 8
    };

    public static final int FRAME_HEADER_BYTES = 3;

    private int encPredictor = 0;
    private int encIndex = 0;

    public void resetEncoder() {
        encPredictor = 0;
        encIndex = 0;
    }

    /**
     * Encodes 16 kHz 16-bit little-endian mono PCM into an independently decodable
     * 8 kHz IMA-ADPCM frame (3-byte state header + 4 bits/sample).
     */
    public byte[] encodePcm16kToAdpcm8k(byte[] pcm16k, int length) {
        int samples16k = length / 2;
        int samples8k = samples16k / 2;
        if (samples8k <= 0) {
            return new byte[0];
        }
        int payloadBytes = (samples8k + 1) / 2;
        byte[] out = new byte[FRAME_HEADER_BYTES + payloadBytes];

        // Store starting state so receiver can decode independently after packet loss
        out[0] = (byte) (encPredictor & 0xFF);
        out[1] = (byte) ((encPredictor >>> 8) & 0xFF);
        out[2] = (byte) (encIndex & 0x7F);

        int outPos = FRAME_HEADER_BYTES;
        boolean lowNibble = true;
        int packed = 0;

        for (int i = 0; i < samples8k; i++) {
            int o0 = i * 4;
            int s0 = readLe16(pcm16k, o0);
            int s1 = readLe16(pcm16k, o0 + 2);
            int sample = (s0 + s1) >> 1; // 2:1 box-filter downsample

            int nibble = encodeSample(sample);
            if (lowNibble) {
                packed = nibble & 0x0F;
                lowNibble = false;
            } else {
                packed |= (nibble & 0x0F) << 4;
                out[outPos++] = (byte) packed;
                lowNibble = true;
            }
        }
        if (!lowNibble) {
            out[outPos] = (byte) packed;
        }
        return out;
    }

    /**
     * Decodes an 8 kHz IMA-ADPCM frame back into 16 kHz 16-bit little-endian mono PCM
     * using linear interpolation upsampling (2x).
     */
    public static byte[] decodeAdpcm8kToPcm16k(byte[] adpcm) {
        if (adpcm == null || adpcm.length <= FRAME_HEADER_BYTES) {
            return new byte[0];
        }
        int predictor = (short) ((adpcm[0] & 0xFF) | ((adpcm[1] & 0xFF) << 8));
        int index = clampIndex(adpcm[2] & 0x7F);

        int dataBytes = adpcm.length - FRAME_HEADER_BYTES;
        int samples8k = dataBytes * 2;
        byte[] out = new byte[samples8k * 4]; // 2x upsample * 2 bytes/sample

        int prevSample = predictor;
        int outPos = 0;
        for (int i = FRAME_HEADER_BYTES; i < adpcm.length; i++) {
            int b = adpcm[i] & 0xFF;
            for (int n = 0; n < 2; n++) {
                int nibble = (n == 0) ? (b & 0x0F) : ((b >>> 4) & 0x0F);
                int step = STEP_TABLE[index];
                int diff = step >> 3;
                if ((nibble & 4) != 0) diff += step;
                if ((nibble & 2) != 0) diff += step >> 1;
                if ((nibble & 1) != 0) diff += step >> 2;
                if ((nibble & 8) != 0) predictor -= diff; else predictor += diff;
                if (predictor > 32767) predictor = 32767;
                else if (predictor < -32768) predictor = -32768;
                index = clampIndex(index + INDEX_TABLE[nibble]);

                int mid = (prevSample + predictor) >> 1;
                writeLe16(out, outPos, mid);
                outPos += 2;
                writeLe16(out, outPos, predictor);
                outPos += 2;
                prevSample = predictor;
            }
        }
        return out;
    }

    private int encodeSample(int sample) {
        int step = STEP_TABLE[encIndex];
        int diff = sample - encPredictor;
        int nibble = 0;
        if (diff < 0) {
            nibble = 8;
            diff = -diff;
        }
        int delta = step >> 3;
        if (diff >= step) {
            nibble |= 4;
            diff -= step;
            delta += step;
        }
        step >>= 1;
        if (diff >= step) {
            nibble |= 2;
            diff -= step;
            delta += step;
        }
        step >>= 1;
        if (diff >= step) {
            nibble |= 1;
            delta += step;
        }
        if ((nibble & 8) != 0) encPredictor -= delta;
        else encPredictor += delta;
        if (encPredictor > 32767) encPredictor = 32767;
        else if (encPredictor < -32768) encPredictor = -32768;
        encIndex = clampIndex(encIndex + INDEX_TABLE[nibble]);
        return nibble;
    }

    private static int clampIndex(int idx) {
        if (idx < 0) return 0;
        if (idx >= STEP_TABLE.length) return STEP_TABLE.length - 1;
        return idx;
    }

    private static int readLe16(byte[] buf, int offset) {
        return (short) ((buf[offset] & 0xFF) | ((buf[offset + 1] & 0xFF) << 8));
    }

    private static void writeLe16(byte[] buf, int offset, int value) {
        buf[offset] = (byte) (value & 0xFF);
        buf[offset + 1] = (byte) ((value >>> 8) & 0xFF);
    }
}
