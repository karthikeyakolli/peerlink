package org.peerlink.app;

import org.junit.Test;
import org.peerlink.core.transport.HyperBeamCrypto;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import javax.crypto.AEADBadTagException;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;

public class HyperBeamCryptoTest {

    @Test
    public void generateSessionKeyReturns32DistinctRandomBytes() {
        byte[] key1 = HyperBeamCrypto.generateSessionKey();
        byte[] key2 = HyperBeamCrypto.generateSessionKey();

        assertEquals(HyperBeamCrypto.KEY_SIZE_BYTES, key1.length);
        assertEquals(HyperBeamCrypto.KEY_SIZE_BYTES, key2.length);
        assertFalse(Arrays.equals(key1, key2));
    }

    @Test
    public void encryptDecryptRoundTripWithAadMatchesPlaintext() throws Exception {
        byte[] key = HyperBeamCrypto.generateSessionKey();
        byte[] nonce = HyperBeamCrypto.deriveNonce(1L, 42L);
        byte[] plaintext = "PeerLink HyperBeam encrypted frame payload".getBytes(StandardCharsets.UTF_8);
        byte[] aad = "PLHB/1|frame=42|stream=1".getBytes(StandardCharsets.UTF_8);

        byte[] ciphertextWithTag = HyperBeamCrypto.encrypt(key, nonce, plaintext, aad);
        assertEquals(plaintext.length + HyperBeamCrypto.TAG_SIZE_BYTES, ciphertextWithTag.length);
        assertFalse(Arrays.equals(plaintext, Arrays.copyOf(ciphertextWithTag, plaintext.length)));

        byte[] decrypted = HyperBeamCrypto.decrypt(key, nonce, ciphertextWithTag, aad);
        assertArrayEquals(plaintext, decrypted);
    }

    @Test
    public void encryptDecryptEmptyPlaintextWithAad() throws Exception {
        byte[] key = HyperBeamCrypto.generateSessionKey();
        byte[] nonce = HyperBeamCrypto.deriveNonce(0L, 0L);
        byte[] plaintext = new byte[0];
        byte[] aad = "header-only".getBytes(StandardCharsets.UTF_8);

        byte[] ciphertextWithTag = HyperBeamCrypto.encrypt(key, nonce, plaintext, aad);
        assertEquals(HyperBeamCrypto.TAG_SIZE_BYTES, ciphertextWithTag.length);

        byte[] decrypted = HyperBeamCrypto.decrypt(key, nonce, ciphertextWithTag, aad);
        assertArrayEquals(plaintext, decrypted);
    }

    @Test(expected = AEADBadTagException.class)
    public void tamperedCiphertextByteThrowsAeadBadTagException() throws Exception {
        byte[] key = HyperBeamCrypto.generateSessionKey();
        byte[] nonce = HyperBeamCrypto.deriveNonce(7L, 99L);
        byte[] plaintext = "integrity-critical-chunk".getBytes(StandardCharsets.UTF_8);
        byte[] aad = "chunk-7-99".getBytes(StandardCharsets.UTF_8);

        byte[] ciphertextWithTag = HyperBeamCrypto.encrypt(key, nonce, plaintext, aad);
        ciphertextWithTag[0] ^= 0x01;

        HyperBeamCrypto.decrypt(key, nonce, ciphertextWithTag, aad);
    }

    @Test(expected = AEADBadTagException.class)
    public void wrongAadThrowsAeadBadTagException() throws Exception {
        byte[] key = HyperBeamCrypto.generateSessionKey();
        byte[] nonce = HyperBeamCrypto.deriveNonce(3L, 100L);
        byte[] plaintext = "authenticated-payload".getBytes(StandardCharsets.UTF_8);
        byte[] aad = "stream=3".getBytes(StandardCharsets.UTF_8);
        byte[] wrongAad = "stream=4".getBytes(StandardCharsets.UTF_8);

        byte[] ciphertextWithTag = HyperBeamCrypto.encrypt(key, nonce, plaintext, aad);
        HyperBeamCrypto.decrypt(key, nonce, ciphertextWithTag, wrongAad);
    }

    @Test
    public void deriveNonceProducesDistinct12ByteNoncesAndExactBigEndianLayout() {
        byte[] n0 = HyperBeamCrypto.deriveNonce(1L, 10L);
        byte[] n1 = HyperBeamCrypto.deriveNonce(2L, 10L);
        byte[] n2 = HyperBeamCrypto.deriveNonce(1L, 11L);

        assertEquals(HyperBeamCrypto.NONCE_SIZE_BYTES, n0.length);
        assertEquals(HyperBeamCrypto.NONCE_SIZE_BYTES, n1.length);
        assertEquals(HyperBeamCrypto.NONCE_SIZE_BYTES, n2.length);
        assertFalse(Arrays.equals(n0, n1));
        assertFalse(Arrays.equals(n0, n2));
        assertFalse(Arrays.equals(n1, n2));

        byte[] exact = HyperBeamCrypto.deriveNonce(0x01020304L, 0x05060708090A0B0CL);
        byte[] expected = new byte[]{
                0x01, 0x02, 0x03, 0x04,
                0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C
        };
        assertArrayEquals(expected, exact);
    }

    @Test(expected = IllegalArgumentException.class)
    public void deriveNonceRejectsNegativeStreamId() {
        HyperBeamCrypto.deriveNonce(-1L, 0L);
    }

    @Test(expected = IllegalArgumentException.class)
    public void deriveNonceRejectsStreamIdOverflowingUint32() {
        HyperBeamCrypto.deriveNonce(0x1_0000_0000L, 0L);
    }

    @Test
    public void hkdfDeriveSubkeyIsDeterministicAndSeparatesInfo() throws Exception {
        byte[] masterSecret = HyperBeamCrypto.generateSessionKey();
        byte[] salt = "peerlink-salt-v1".getBytes(StandardCharsets.UTF_8);
        byte[] infoEnc = "PLHB/1/stream-0".getBytes(StandardCharsets.UTF_8);
        byte[] infoCtrl = "PLHB/1/control".getBytes(StandardCharsets.UTF_8);

        byte[] subkey1 = HyperBeamCrypto.deriveSubkey(masterSecret, salt, infoEnc);
        byte[] subkey2 = HyperBeamCrypto.deriveSubkey(masterSecret, salt, infoEnc);
        byte[] subkeyCtrl = HyperBeamCrypto.deriveSubkey(masterSecret, salt, infoCtrl);

        assertEquals(HyperBeamCrypto.KEY_SIZE_BYTES, subkey1.length);
        assertEquals(HyperBeamCrypto.KEY_SIZE_BYTES, subkeyCtrl.length);
        assertArrayEquals(subkey1, subkey2);
        assertFalse(Arrays.equals(subkey1, subkeyCtrl));
    }

    @Test
    public void hkdfHandlesNullSaltAndInfoDeterministically() throws Exception {
        byte[] masterSecret = new byte[32];
        Arrays.fill(masterSecret, (byte) 0x42);

        byte[] k1 = HyperBeamCrypto.deriveSubkey(masterSecret, null, null);
        byte[] k2 = HyperBeamCrypto.deriveSubkey(masterSecret, new byte[0], new byte[0]);
        assertEquals(HyperBeamCrypto.KEY_SIZE_BYTES, k1.length);
        assertArrayEquals(k1, k2);
    }
}
