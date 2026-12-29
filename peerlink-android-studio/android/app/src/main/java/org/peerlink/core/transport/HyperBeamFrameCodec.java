package org.peerlink.core.transport;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.Arrays;
import java.util.Objects;

/**
 * PLHB/1 binary wire protocol frame codec for PeerLink HyperBeam.
 *
 * <p>16-byte big-endian header layout:
 * <ul>
 *   <li>Offset 0 (2 bytes): Magic {@code 0x50 0x4C} ("PL")</li>
 *   <li>Offset 2 (1 byte): Version {@code 0x01}</li>
 *   <li>Offset 3 (1 byte): {@link FrameType} code</li>
 *   <li>Offset 4 (4 bytes): PayloadLength (uint32 big-endian)</li>
 *   <li>Offset 8 (8 bytes): Nonce/Counter (uint64 big-endian)</li>
 *   <li>Offset 16 (N bytes): Payload</li>
 * </ul>
 */
public final class HyperBeamFrameCodec {

    public static final byte MAGIC_0 = 0x50;
    public static final byte MAGIC_1 = 0x4C;
    public static final byte VERSION = 0x01;
    public static final int HEADER_SIZE = 16;
    public static final int MAX_PAYLOAD_BYTES = 16 * 1024 * 1024;

    public static final int CHUNK_SIZE_SMALL = 256 * 1024;
    public static final int CHUNK_SIZE_MEDIUM = 2 * 1024 * 1024;
    public static final int CHUNK_SIZE_LARGE = 4 * 1024 * 1024;

    private static final long SMALL_THRESHOLD_BYTES = 4L * 1024 * 1024;
    private static final long LARGE_THRESHOLD_BYTES = 500L * 1024 * 1024;

    private HyperBeamFrameCodec() {
    }

    public enum FrameType {
        HELLO((byte) 0x01),
        MANIFEST((byte) 0x02),
        ACCEPT((byte) 0x03),
        CHUNK_DATA((byte) 0x04),
        CHUNK_ACK((byte) 0x05),
        CANCEL_FILE((byte) 0x06),
        CANCEL_ALL((byte) 0x07),
        LINK_PROBE((byte) 0x08),
        COMPLETE((byte) 0x09);

        private final byte code;

        FrameType(byte code) {
            this.code = code;
        }

        public byte getCode() {
            return code;
        }

        public static FrameType fromCode(byte code) {
            for (FrameType type : values()) {
                if (type.code == code) {
                    return type;
                }
            }
            throw new IllegalArgumentException(
                    String.format("Unknown PLHB/1 frame type: 0x%02X", code & 0xFF));
        }
    }

    public static final class Frame {
        private final FrameType type;
        private final long nonce;
        private final byte[] payload;

        public Frame(FrameType type, long nonce, byte[] payload) {
            this.type = Objects.requireNonNull(type, "type must not be null");
            this.nonce = nonce;
            byte[] copy = (payload == null) ? new byte[0] : payload.clone();
            if (copy.length > MAX_PAYLOAD_BYTES) {
                throw new IllegalArgumentException(
                        "Payload exceeds MAX_PAYLOAD_BYTES (" + MAX_PAYLOAD_BYTES + "): " + copy.length);
            }
            this.payload = copy;
        }

        public FrameType getType() {
            return type;
        }

        public long getNonce() {
            return nonce;
        }

        public byte[] getPayload() {
            return payload.clone();
        }

        public int getPayloadLength() {
            return payload.length;
        }

        public byte[] encode() {
            ByteBuffer buffer = ByteBuffer.allocate(HEADER_SIZE + payload.length);
            buffer.order(ByteOrder.BIG_ENDIAN);
            buffer.put(MAGIC_0);
            buffer.put(MAGIC_1);
            buffer.put(VERSION);
            buffer.put(type.getCode());
            buffer.putInt(payload.length);
            buffer.putLong(nonce);
            buffer.put(payload);
            return buffer.array();
        }

        public static Frame decode(byte[] data) {
            if (data == null) {
                throw new IllegalArgumentException("Frame bytes must not be null");
            }
            if (data.length < HEADER_SIZE) {
                throw new IllegalArgumentException(
                        "Frame too short: expected at least " + HEADER_SIZE + " bytes, got " + data.length);
            }

            ByteBuffer buffer = ByteBuffer.wrap(data);
            buffer.order(ByteOrder.BIG_ENDIAN);

            byte m0 = buffer.get();
            byte m1 = buffer.get();
            if (m0 != MAGIC_0 || m1 != MAGIC_1) {
                throw new IllegalArgumentException(
                        String.format("Invalid PLHB/1 magic: 0x%02X 0x%02X", m0 & 0xFF, m1 & 0xFF));
            }

            byte version = buffer.get();
            if (version != VERSION) {
                throw new IllegalArgumentException(
                        String.format("Unsupported PLHB/1 version: 0x%02X", version & 0xFF));
            }

            FrameType type = FrameType.fromCode(buffer.get());
            long payloadLength = Integer.toUnsignedLong(buffer.getInt());
            if (payloadLength > MAX_PAYLOAD_BYTES) {
                throw new IllegalArgumentException(
                        "Payload length exceeds MAX_PAYLOAD_BYTES (" + MAX_PAYLOAD_BYTES + "): " + payloadLength);
            }

            long expectedTotalLength = HEADER_SIZE + payloadLength;
            if (data.length != expectedTotalLength) {
                throw new IllegalArgumentException(
                        "Frame length mismatch: header declares " + expectedTotalLength
                                + " bytes, got " + data.length);
            }

            long nonce = buffer.getLong();
            byte[] payload = new byte[(int) payloadLength];
            buffer.get(payload);
            return new Frame(type, nonce, payload);
        }

        @Override
        public boolean equals(Object o) {
            if (this == o) return true;
            if (!(o instanceof Frame other)) return false;
            return nonce == other.nonce
                    && type == other.type
                    && Arrays.equals(payload, other.payload);
        }

        @Override
        public int hashCode() {
            int result = Objects.hash(type, nonce);
            result = 31 * result + Arrays.hashCode(payload);
            return result;
        }

        @Override
        public String toString() {
            return "Frame{type=" + type
                    + ", nonce=" + Long.toUnsignedString(nonce)
                    + ", payloadLength=" + payload.length + '}';
        }
    }

    /**
     * Selects the adaptive chunk size matching {@code docs/HYPERBEAM_TRANSFER_ARCHITECTURE.md}:
     * 256 KB (&lt; 4 MB), 2 MB (4 MB .. 500 MB), 4 MB (&gt; 500 MB).
     */
    public static int adaptiveChunkSize(long fileSizeBytes) {
        if (fileSizeBytes < 0) {
            throw new IllegalArgumentException("fileSizeBytes must be >= 0, got " + fileSizeBytes);
        }
        if (fileSizeBytes < SMALL_THRESHOLD_BYTES) {
            return CHUNK_SIZE_SMALL;
        }
        if (fileSizeBytes <= LARGE_THRESHOLD_BYTES) {
            return CHUNK_SIZE_MEDIUM;
        }
        return CHUNK_SIZE_LARGE;
    }
}
