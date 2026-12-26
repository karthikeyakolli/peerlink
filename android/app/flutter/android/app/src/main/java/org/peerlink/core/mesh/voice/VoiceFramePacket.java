package org.peerlink.core.mesh.voice;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.Arrays;

/**
 * Compact 16-byte fixed header ("PLV1") for PeerLink low-latency live voice
 * and multi-hop mesh voice bursts.
 *
 * Layout (16 bytes big-endian):
 *   [0]      'P' (0x50)
 *   [1]      'V' (0x56)
 *   [2]      version (high 4 bits = 1) | flags (low 4 bits)
 *   [3]      codec (0x01=IMA_ADPCM_8K, 0x02=OPUS_16K, 0x03=CODEC2_3200)
 *   [4..5]   streamId (uint16)
 *   [6]      ttl (uint8)
 *   [7]      hopCount (uint8)
 *   [8..9]   seq (uint16)
 *   [10..13] timestampMs (uint32, lower 32 bits of monotonic/epoch ms)
 *   [14..15] payloadLen (uint16)
 *   [16..]   payload bytes
 */
public final class VoiceFramePacket {
    public static final byte MAGIC_0 = (byte) 'P';
    public static final byte MAGIC_1 = (byte) 'V';
    public static final int VERSION = 1;
    public static final int HEADER_SIZE = 16;
    public static final int MAX_PAYLOAD_SIZE = 480; // fits inside BLE MTU 512

    public static final byte FLAG_KEYFRAME = 0x01;
    public static final byte FLAG_SILENCE_KEEPALIVE = 0x02;
    public static final byte FLAG_PTT_BURST = 0x04;
    public static final byte FLAG_ENCRYPTED = 0x08;

    public static final byte CODEC_IMA_ADPCM_8K = 0x01;
    public static final byte CODEC_OPUS_16K = 0x02;
    public static final byte CODEC_CODEC2_3200 = 0x03;

    public final int version;
    public final int flags;
    public final byte codec;
    public final int streamId;
    public final int ttl;
    public final int hopCount;
    public final int seq;
    public final long timestampMs;
    public final byte[] payload;

    public VoiceFramePacket(
            int version,
            int flags,
            byte codec,
            int streamId,
            int ttl,
            int hopCount,
            int seq,
            long timestampMs,
            byte[] payload
    ) {
        if (payload == null) {
            throw new IllegalArgumentException("payload must not be null");
        }
        if (payload.length > MAX_PAYLOAD_SIZE) {
            throw new IllegalArgumentException("payload exceeds MAX_PAYLOAD_SIZE: " + payload.length);
        }
        this.version = version & 0x0F;
        this.flags = flags & 0x0F;
        this.codec = codec;
        this.streamId = streamId & 0xFFFF;
        this.ttl = Math.max(0, Math.min(255, ttl));
        this.hopCount = Math.max(0, Math.min(255, hopCount));
        this.seq = seq & 0xFFFF;
        this.timestampMs = timestampMs & 0xFFFFFFFFL;
        this.payload = payload;
    }

    public boolean isPttBurst() {
        return (flags & FLAG_PTT_BURST) != 0;
    }

    public boolean isKeepalive() {
        return (flags & FLAG_SILENCE_KEEPALIVE) != 0;
    }

    public boolean isEncrypted() {
        return (flags & FLAG_ENCRYPTED) != 0;
    }

    public VoiceFramePacket copyForForward() {
        return new VoiceFramePacket(
                version,
                flags,
                codec,
                streamId,
                Math.max(0, ttl - 1),
                Math.min(255, hopCount + 1),
                seq,
                timestampMs,
                payload
        );
    }

    public byte[] encode() {
        ByteBuffer buf = ByteBuffer.allocate(HEADER_SIZE + payload.length).order(ByteOrder.BIG_ENDIAN);
        buf.put(MAGIC_0);
        buf.put(MAGIC_1);
        buf.put((byte) (((version & 0x0F) << 4) | (flags & 0x0F)));
        buf.put(codec);
        buf.putShort((short) streamId);
        buf.put((byte) ttl);
        buf.put((byte) hopCount);
        buf.putShort((short) seq);
        buf.putInt((int) timestampMs);
        buf.putShort((short) payload.length);
        buf.put(payload);
        return buf.array();
    }

    public static VoiceFramePacket decode(byte[] raw) {
        if (raw == null || raw.length < HEADER_SIZE) {
            throw new IllegalArgumentException("Truncated PLV1 header");
        }
        ByteBuffer buf = ByteBuffer.wrap(raw).order(ByteOrder.BIG_ENDIAN);
        if (buf.get() != MAGIC_0 || buf.get() != MAGIC_1) {
            throw new IllegalArgumentException("Invalid PLV1 magic");
        }
        int verFlags = buf.get() & 0xFF;
        int version = (verFlags >>> 4) & 0x0F;
        if (version != VERSION) {
            throw new IllegalArgumentException("Unsupported PLV1 version: " + version);
        }
        int flags = verFlags & 0x0F;
        byte codec = buf.get();
        if (codec != CODEC_IMA_ADPCM_8K && codec != CODEC_OPUS_16K && codec != CODEC_CODEC2_3200) {
            throw new IllegalArgumentException("Unknown PLV1 codec: " + codec);
        }
        int streamId = buf.getShort() & 0xFFFF;
        int ttl = buf.get() & 0xFF;
        int hopCount = buf.get() & 0xFF;
        int seq = buf.getShort() & 0xFFFF;
        long timestampMs = buf.getInt() & 0xFFFFFFFFL;
        int payloadLen = buf.getShort() & 0xFFFF;
        if (payloadLen > MAX_PAYLOAD_SIZE || HEADER_SIZE + payloadLen != raw.length) {
            throw new IllegalArgumentException("Invalid PLV1 payload length: " + payloadLen);
        }
        byte[] payload = Arrays.copyOfRange(raw, HEADER_SIZE, HEADER_SIZE + payloadLen);
        return new VoiceFramePacket(version, flags, codec, streamId, ttl, hopCount, seq, timestampMs, payload);
    }

    /** Wrap-around safe signed difference (a - b) for 16-bit sequence numbers. */
    public static int seqDiff(int a, int b) {
        int diff = (a - b) & 0xFFFF;
        return diff >= 0x8000 ? diff - 0x10000 : diff;
    }
}
