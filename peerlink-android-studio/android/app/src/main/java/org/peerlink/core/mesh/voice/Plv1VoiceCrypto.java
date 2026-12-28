package org.peerlink.core.mesh.voice;

import java.nio.ByteBuffer;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;
import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/**
 * Authenticated encryption helper for PLV1 voice payloads over shared LAN/Wi-Fi.
 * Uses built-in AES-256-GCM (zero external dependencies) with a fresh 12-byte
 * random nonce and 128-bit authentication tag per frame.
 */
public final class Plv1VoiceCrypto {
    private static final String TRANSFORM = "AES/GCM/NoPadding";
    public static final int KEY_BYTES = 32;
    public static final int NONCE_BYTES = 12;
    public static final int TAG_BITS = 128;

    private static final SecureRandom RNG = new SecureRandom();

    private Plv1VoiceCrypto() {}

    public static byte[] encryptPayload(byte[] key32, byte[] plaintext) throws GeneralSecurityException {
        validateKey(key32);
        if (plaintext == null) {
            throw new IllegalArgumentException("plaintext must not be null");
        }
        byte[] nonce = new byte[NONCE_BYTES];
        RNG.nextBytes(nonce);

        Cipher cipher = Cipher.getInstance(TRANSFORM);
        cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key32, "AES"), new GCMParameterSpec(TAG_BITS, nonce));
        byte[] ciphertext = cipher.doFinal(plaintext);

        return ByteBuffer.allocate(NONCE_BYTES + ciphertext.length)
                .put(nonce)
                .put(ciphertext)
                .array();
    }

    public static byte[] decryptPayload(byte[] key32, byte[] nonceAndCiphertext) throws GeneralSecurityException {
        validateKey(key32);
        if (nonceAndCiphertext == null || nonceAndCiphertext.length < NONCE_BYTES + 16) {
            throw new IllegalArgumentException("Truncated encrypted PLV1 payload");
        }
        byte[] nonce = Arrays.copyOfRange(nonceAndCiphertext, 0, NONCE_BYTES);
        byte[] ciphertext = Arrays.copyOfRange(nonceAndCiphertext, NONCE_BYTES, nonceAndCiphertext.length);

        Cipher cipher = Cipher.getInstance(TRANSFORM);
        cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key32, "AES"), new GCMParameterSpec(TAG_BITS, nonce));
        return cipher.doFinal(ciphertext);
    }

    private static void validateKey(byte[] key32) {
        if (key32 == null || key32.length != KEY_BYTES) {
            throw new IllegalArgumentException("AES-256-GCM requires a 32-byte key");
        }
    }
}
