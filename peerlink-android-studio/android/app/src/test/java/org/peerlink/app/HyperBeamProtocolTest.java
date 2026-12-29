package org.peerlink.app;

import org.junit.Test;
import org.peerlink.core.transport.HyperBeamFrameCodec;
import org.peerlink.core.transport.HyperBeamFrameCodec.Frame;
import org.peerlink.core.transport.HyperBeamFrameCodec.FrameType;
import org.peerlink.core.transport.HyperBeamResumeBitmask;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.List;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

public class HyperBeamProtocolTest {

    @Test
    public void frameRoundTripForAllFrameTypes() {
        byte[] samplePayload = "peerlink-hyperbeam".getBytes(StandardCharsets.UTF_8);
        long nonce = 0x0102030405060708L;

        for (FrameType type : FrameType.values()) {
            Frame original = new Frame(type, nonce, samplePayload);
            byte[] encoded = original.encode();
            Frame decoded = Frame.decode(encoded);

            assertEquals(original, decoded);
            assertEquals(type, decoded.getType());
            assertEquals(nonce, decoded.getNonce());
            assertArrayEquals(samplePayload, decoded.getPayload());
            assertEquals(HyperBeamFrameCodec.HEADER_SIZE + samplePayload.length, encoded.length);
            nonce++;
        }
    }

    @Test
    public void frameExactHeaderByteLayout() {
        byte[] payload = new byte[]{(byte) 0xAA, (byte) 0xBB, (byte) 0xCC};
        long nonce = 0x8123456789ABCDEFL;
        Frame frame = new Frame(FrameType.CHUNK_DATA, nonce, payload);
        byte[] encoded = frame.encode();

        byte[] expected = new byte[]{
                0x50, 0x4C,                         // Magic "PL"
                0x01,                               // Version 1
                0x04,                               // FrameType CHUNK_DATA
                0x00, 0x00, 0x00, 0x03,             // uint32 PayloadLength = 3
                (byte) 0x81, 0x23, 0x45, 0x67,      // uint64 Nonce (high 32 bits)
                (byte) 0x89, (byte) 0xAB, (byte) 0xCD, (byte) 0xEF, // (low 32 bits)
                (byte) 0xAA, (byte) 0xBB, (byte) 0xCC  // Payload
        };
        assertArrayEquals(expected, encoded);

        Frame decoded = Frame.decode(expected);
        assertEquals(FrameType.CHUNK_DATA, decoded.getType());
        assertEquals(nonce, decoded.getNonce());
        assertArrayEquals(payload, decoded.getPayload());
    }

    @Test
    public void frameEmptyAndNullPayloadRoundTrip() {
        Frame original = new Frame(FrameType.LINK_PROBE, 42L, null);
        byte[] encoded = original.encode();
        assertEquals(HyperBeamFrameCodec.HEADER_SIZE, encoded.length);

        Frame decoded = Frame.decode(encoded);
        assertEquals(FrameType.LINK_PROBE, decoded.getType());
        assertEquals(42L, decoded.getNonce());
        assertEquals(0, decoded.getPayloadLength());
        assertArrayEquals(new byte[0], decoded.getPayload());
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectNullFrame() {
        Frame.decode(null);
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectTruncatedHeader() {
        byte[] shortBytes = new byte[HyperBeamFrameCodec.HEADER_SIZE - 1];
        Frame.decode(shortBytes);
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectInvalidMagic() {
        byte[] encoded = new Frame(FrameType.HELLO, 1L, new byte[0]).encode();
        encoded[0] = 0x51;
        Frame.decode(encoded);
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectInvalidVersion() {
        byte[] encoded = new Frame(FrameType.HELLO, 1L, new byte[0]).encode();
        encoded[2] = 0x02;
        Frame.decode(encoded);
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectUnknownFrameType() {
        byte[] encoded = new Frame(FrameType.HELLO, 1L, new byte[0]).encode();
        encoded[3] = 0x7F;
        Frame.decode(encoded);
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectTruncatedPayload() {
        byte[] encoded = new Frame(FrameType.MANIFEST, 1L, new byte[]{1, 2, 3, 4}).encode();
        Frame.decode(Arrays.copyOf(encoded, encoded.length - 1));
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectTrailingBytes() {
        byte[] encoded = new Frame(FrameType.MANIFEST, 1L, new byte[]{1, 2}).encode();
        Frame.decode(Arrays.copyOf(encoded, encoded.length + 1));
    }

    @Test(expected = IllegalArgumentException.class)
    public void rejectOversizedDeclaredPayload() {
        byte[] header = new byte[]{
                0x50, 0x4C, 0x01, 0x04,
                0x01, 0x00, 0x00, 0x01, // 16 MB + 1
                0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
        };
        Frame.decode(header);
    }

    @Test
    public void adaptiveChunkSizeBoundaries() {
        assertEquals(256 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(0));
        assertEquals(256 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(4L * 1024 * 1024 - 1));
        assertEquals(2 * 1024 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(4L * 1024 * 1024));
        assertEquals(2 * 1024 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(500L * 1024 * 1024));
        assertEquals(4 * 1024 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(500L * 1024 * 1024 + 1));
        assertEquals(4 * 1024 * 1024, HyperBeamFrameCodec.adaptiveChunkSize(2L * 1024 * 1024 * 1024));
    }

    @Test(expected = IllegalArgumentException.class)
    public void adaptiveChunkSizeRejectsNegative() {
        HyperBeamFrameCodec.adaptiveChunkSize(-1L);
    }

    @Test
    public void resumeBitmaskLayoutAndRoundTrip() {
        HyperBeamResumeBitmask mask = new HyperBeamResumeBitmask(10);
        assertEquals(0, mask.completedCount());
        assertEquals(0.0, mask.completionRatio(), 1e-9);
        assertFalse(mask.isAllComplete());

        mask.markComplete(0);
        mask.markComplete(3);
        mask.markComplete(7);
        mask.markComplete(9);
        mask.markComplete(3); // idempotent

        assertTrue(mask.isComplete(0));
        assertFalse(mask.isComplete(1));
        assertTrue(mask.isComplete(3));
        assertTrue(mask.isComplete(7));
        assertFalse(mask.isComplete(8));
        assertTrue(mask.isComplete(9));
        assertEquals(4, mask.completedCount());
        assertEquals(0.4, mask.completionRatio(), 1e-9);
        assertEquals(List.of(1, 2, 4, 5, 6, 8), mask.missingChunks());

        // Byte 0: bits 0, 3, 7 => 1 + 8 + 128 = 137 (0x89)
        // Byte 1: bit 1 (chunk 9) => 2 (0x02)
        byte[] bytes = mask.toBytes();
        assertArrayEquals(new byte[]{(byte) 0x89, 0x02}, bytes);

        HyperBeamResumeBitmask restored = HyperBeamResumeBitmask.fromBytes(10, bytes);
        assertEquals(4, restored.completedCount());
        assertEquals(List.of(1, 2, 4, 5, 6, 8), restored.missingChunks());
        assertArrayEquals(bytes, restored.toBytes());
    }

    @Test
    public void resumeBitmaskMasksUnusedTrailingBits() {
        byte[] dirty = new byte[]{(byte) 0xFF, (byte) 0xFF};
        HyperBeamResumeBitmask restored = HyperBeamResumeBitmask.fromBytes(10, dirty);
        assertEquals(10, restored.completedCount());
        assertTrue(restored.isAllComplete());
        assertEquals(1.0, restored.completionRatio(), 1e-9);
        assertTrue(restored.missingChunks().isEmpty());
        assertArrayEquals(new byte[]{(byte) 0xFF, 0x03}, restored.toBytes());
    }

    @Test
    public void resumeBitmaskZeroChunks() {
        HyperBeamResumeBitmask empty = new HyperBeamResumeBitmask(0);
        assertEquals(0, empty.completedCount());
        assertEquals(1.0, empty.completionRatio(), 1e-9);
        assertTrue(empty.isAllComplete());
        assertTrue(empty.missingChunks().isEmpty());
        assertEquals(0, empty.toBytes().length);
    }

    @Test(expected = IndexOutOfBoundsException.class)
    public void resumeBitmaskRejectsOutOfBounds() {
        HyperBeamResumeBitmask mask = new HyperBeamResumeBitmask(4);
        mask.markComplete(4);
    }

    @Test(expected = IllegalArgumentException.class)
    public void resumeBitmaskFromBytesRejectsTooShort() {
        HyperBeamResumeBitmask.fromBytes(9, new byte[]{0x01});
    }
}
