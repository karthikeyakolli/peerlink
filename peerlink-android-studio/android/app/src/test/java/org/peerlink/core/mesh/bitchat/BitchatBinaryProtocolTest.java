package org.peerlink.core.mesh.bitchat;

import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.Test;
import static org.junit.Assert.*;

public class BitchatBinaryProtocolTest {

    @Test
    public void roundTripV1BroadcastUncompressed() {
        byte[] sender = new byte[] { 1, 2, 3, 4, 5, 6, 7, 8 };
        byte[] payload = "hello bitchat mesh".getBytes(StandardCharsets.UTF_8);
        BitchatBinaryProtocol.Packet pkt = new BitchatBinaryProtocol.Packet(
            1, BitchatConstants.TYPE_MESSAGE, sender, null,
            1_700_000_000_000L, payload, null, 7, null, null, false
        );

        byte[] encoded = BitchatBinaryProtocol.encode(pkt, true);
        assertNotNull(encoded);
        assertEquals(256, encoded.length); // PKCS#7 padded to 256 block

        BitchatBinaryProtocol.Packet decoded = BitchatBinaryProtocol.decode(encoded);
        assertNotNull(decoded);
        assertEquals(1, decoded.version);
        assertEquals(BitchatConstants.TYPE_MESSAGE, decoded.type);
        assertEquals(7, decoded.ttl);
        assertArrayEquals(sender, decoded.senderId);
        assertArrayEquals(payload, decoded.payload);
        assertTrue(decoded.isBroadcast());
    }

    @Test
    public void roundTripV2WithRouteAndCompression() {
        byte[] sender = new byte[] { 0x10, 0x20, 0x30, 0x40, 0x50, 0x60, 0x70, (byte) 0x80 };
        byte[] recipient = new byte[] { 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, (byte) 0x88 };
        byte[] hop = new byte[] { (byte) 0xAA, (byte) 0xBB, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06 };
        byte[] payload = "A".repeat(400).getBytes(StandardCharsets.UTF_8);

        BitchatBinaryProtocol.Packet pkt = new BitchatBinaryProtocol.Packet(
            2, BitchatConstants.TYPE_MESSAGE, sender, recipient,
            1_700_000_123_456L, payload, null, 5, List.of(hop), null, false
        );
        byte[] encoded = BitchatBinaryProtocol.encode(pkt, false);
        assertNotNull(encoded);

        BitchatBinaryProtocol.Packet decoded = BitchatBinaryProtocol.decode(encoded);
        assertNotNull(decoded);
        assertEquals(2, decoded.version);
        assertEquals(5, decoded.ttl);
        assertNotNull(decoded.route);
        assertEquals(1, decoded.route.size());
        assertArrayEquals(hop, decoded.route.get(0));
        assertArrayEquals(recipient, decoded.recipientId);
        assertArrayEquals(payload, decoded.payload);
    }

    @Test
    public void signingPreimageZeroesTtlAndStripsSignature() {
        byte[] sender = new byte[] { 1, 2, 3, 4, 5, 6, 7, 8 };
        byte[] sig = new byte[64];
        sig[0] = 0x5A;
        BitchatBinaryProtocol.Packet pkt = new BitchatBinaryProtocol.Packet(
            1, BitchatConstants.TYPE_ANNOUNCE, sender, null,
            1_700_000_000_001L, "ann".getBytes(StandardCharsets.UTF_8),
            sig, 7, null, null, false
        );

        byte[] preimage = pkt.toBinaryForSigning();
        BitchatBinaryProtocol.Packet decoded = BitchatBinaryProtocol.decode(preimage);
        assertNotNull(decoded);
        assertEquals(0, decoded.ttl);
        assertNull(decoded.signature);
    }

    @Test
    public void rejectsMalformedTruncatedAndUnsupportedVersion() {
        assertNull(BitchatBinaryProtocol.decode(null));
        assertNull(BitchatBinaryProtocol.decode(new byte[] { 1, 2, 3 }));
        byte[] badVer = new byte[40];
        badVer[0] = 9;
        assertNull(BitchatBinaryProtocol.decode(badVer));
    }

    @Test
    public void identityAnnouncementPreservesUnknownTlvsAndDerivesPeerId() {
        byte[][] noiseKp = NoiseXXSession.generateStaticKeyPair();
        byte[] signPub = new byte[32];
        signPub[0] = 7;
        byte[] unknownVal = new byte[] { 0x09, 0x08, 0x07 };

        BitchatIdentityAnnouncement ann = new BitchatIdentityAnnouncement(
            "POCO X7 Pro",
            noiseKp[1],
            signPub,
            new byte[] { 0x01, 0x00 },
            "te7ud2",
            List.of(new BitchatIdentityAnnouncement.UnknownTlv(0x04, unknownVal))
        );

        byte[] encoded = ann.encode();
        assertNotNull(encoded);
        BitchatIdentityAnnouncement decoded = BitchatIdentityAnnouncement.decode(encoded);
        assertNotNull(decoded);
        assertEquals("POCO X7 Pro", decoded.nickname);
        assertArrayEquals(noiseKp[1], decoded.noisePublicKey);
        assertArrayEquals(signPub, decoded.signingPublicKey);
        assertEquals("te7ud2", decoded.bridgeGeohash);
        assertEquals(1, decoded.unknownTlvs.size());
        assertEquals(0x04, decoded.unknownTlvs.get(0).type);
        assertArrayEquals(unknownVal, decoded.unknownTlvs.get(0).value);

        String peerIdHex = BitchatIdentityAnnouncement.derivePeerIdHex(noiseKp[1]);
        assertEquals(16, peerIdHex.length());
    }
}
