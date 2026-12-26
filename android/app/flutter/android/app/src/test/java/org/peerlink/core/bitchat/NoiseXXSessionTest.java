package org.peerlink.core.mesh.bitchat;

import java.nio.charset.StandardCharsets;
import org.junit.Test;
import static org.junit.Assert.*;

public class NoiseXXSessionTest {

    @Test
    public void fullXXHandshakeAndBidirectionalEncryption() {
        byte[][] aliceKeys = NoiseXXSession.generateStaticKeyPair();
        byte[][] bobKeys = NoiseXXSession.generateStaticKeyPair();

        NoiseXXSession alice = new NoiseXXSession(
            BitchatIdentityAnnouncement.derivePeerIdHex(bobKeys[1]),
            true, aliceKeys[0], aliceKeys[1]
        );
        NoiseXXSession bob = new NoiseXXSession(
            BitchatIdentityAnnouncement.derivePeerIdHex(aliceKeys[1]),
            false, bobKeys[0], bobKeys[1]
        );

        byte[] msg1 = alice.startHandshake();
        assertEquals(BitchatConstants.NOISE_XX_MSG1_SIZE, msg1.length);

        byte[] msg2 = bob.processHandshakeMessage(msg1);
        assertEquals(BitchatConstants.NOISE_XX_MSG2_SIZE, msg2.length);

        byte[] msg3 = alice.processHandshakeMessage(msg2);
        assertEquals(BitchatConstants.NOISE_XX_MSG3_SIZE, msg3.length);
        assertTrue(alice.isEstablished());

        byte[] done = bob.processHandshakeMessage(msg3);
        assertNull(done);
        assertTrue(bob.isEstablished());

        assertArrayEquals(bobKeys[1], alice.getRemoteStaticPublicKey());
        assertArrayEquals(aliceKeys[1], bob.getRemoteStaticPublicKey());

        byte[] secretA = "hello bob over noise xx".getBytes(StandardCharsets.UTF_8);
        byte[] ctA = alice.encrypt(secretA);
        assertArrayEquals(secretA, bob.decrypt(ctA));

        byte[] secretB = "reply from bob".getBytes(StandardCharsets.UTF_8);
        byte[] ctB = bob.encrypt(secretB);
        assertArrayEquals(secretB, alice.decrypt(ctB));
    }

    @Test(expected = SecurityException.class)
    public void rejectsReplayedCiphertext() {
        byte[][] a = NoiseXXSession.generateStaticKeyPair();
        byte[][] b = NoiseXXSession.generateStaticKeyPair();
        NoiseXXSession alice = new NoiseXXSession("bob", true, a[0], a[1]);
        NoiseXXSession bob = new NoiseXXSession("alice", false, b[0], b[1]);

        byte[] m1 = alice.startHandshake();
        byte[] m2 = bob.processHandshakeMessage(m1);
        byte[] m3 = alice.processHandshakeMessage(m2);
        bob.processHandshakeMessage(m3);

        byte[] ct = alice.encrypt("once".getBytes(StandardCharsets.UTF_8));
        assertEquals("once", new String(bob.decrypt(ct), StandardCharsets.UTF_8));
        bob.decrypt(ct); // must throw SecurityException
    }

    @Test(expected = SecurityException.class)
    public void rejectsTamperedCiphertext() {
        byte[][] a = NoiseXXSession.generateStaticKeyPair();
        byte[][] b = NoiseXXSession.generateStaticKeyPair();
        NoiseXXSession alice = new NoiseXXSession("bob", true, a[0], a[1]);
        NoiseXXSession bob = new NoiseXXSession("alice", false, b[0], b[1]);

        byte[] m1 = alice.startHandshake();
        byte[] m2 = bob.processHandshakeMessage(m1);
        byte[] m3 = alice.processHandshakeMessage(m2);
        bob.processHandshakeMessage(m3);

        byte[] ct = alice.encrypt("authentic".getBytes(StandardCharsets.UTF_8));
        ct[ct.length - 1] ^= 0xFF;
        bob.decrypt(ct);
    }
}
