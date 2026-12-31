package org.peerlink.core.transport;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.util.Arrays;
import javax.crypto.AEADBadTagException;
import javax.crypto.Cipher;
import javax.crypto.Mac;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/**
 * Per-session AES-256-GCM encryption/decryption and HKDF-SHA256 key derivation helper
 * for the {@code PLHB/1} HyperBeam binary wire protocol.
 */
public final class HyperBeamCrypto {

    public static final int KEY_SIZE_BYTES = 32;
    public static final int NONCE_SIZE_BYTES = 12;
    public static final int TAG_SIZE_BITS = 128;
    public static final int TAG_SIZE_BYTES = TAG_SIZE_BITS / 8;

    private static final String CIPHER_TRANSFORMATION = "AES/GCM/NoPadding";
    private static final String KEY_ALGORITHM = "AES";
    private static final String HMAC_ALGORITHM = "HmacSHA256";
    private static final int HMAC_HASH_LEN = 32;
    private static final long MAX_UINT32 = 0xFFFFFFFFL;

    private static final SecureRandom SECURE_RANDOM = new SecureRandom();

    private HyperBeamCrypto() {
    }

    /**
     * Generates a fresh 256-bit (32-byte) session key using {@link SecureRandom}.
     */
    public static byte[] generateSessionKey() {
        byte[] key = new byte[KEY_SIZE_BYTES];
        SECURE_RANDOM.nextBytes(key);
        return key;
    }

    /**
     * Derives a deterministic 12-byte AES-GCM IV formatted as big-endian
     * {@code [uint32 streamId][uint64 frameCounter]} to prevent nonce reuse across
     * parallel streams.
     *
     * @param streamId     unsigned 32-bit stream identifier ({@code 0 <= streamId <= 0xFFFFFFFFL})
     * @param frameCounter 64-bit monotonic frame counter within the stream
     * @return 12-byte nonce
     */
    public static byte[] deriveNonce(long streamId, long frameCounter) {
        if (streamId < 0 || streamId > MAX_UINT32) {
            throw new IllegalArgumentException(
                    "streamId must fit in unsigned 32-bit integer [0, 0xFFFFFFFF]: " + streamId);
        }
        if (frameCounter < 0) {
            throw new IllegalArgumentException(
                    "frameCounter must be non-negative: " + frameCounter);
        }
        ByteBuffer buffer = ByteBuffer.allocate(NONCE_SIZE_BYTES);
        buffer.order(ByteOrder.BIG_ENDIAN);
        buffer.putInt((int) streamId);
        buffer.putLong(frameCounter);
        return buffer.array();
    }

    /**
     * Encrypts {@code plaintext} using AES-256-GCM with optional associated authenticated data.
     *
     * @param key       32-byte AES-256 key
     * @param nonce     12-byte unique IV for this key
     * @param plaintext plaintext bytes (must not be null)
     * @param aad       optional associated authenticated data (may be null or empty)
     * @return {@code ciphertext || 16-byte GCM authentication tag}
     */
    public static byte[] encrypt(byte[] key, byte[] nonce, byte[] plaintext, byte[] aad)
            throws GeneralSecurityException {
        validateKey(key);
        validateNonce(nonce);
        if (plaintext == null) {
            throw new IllegalArgumentException("plaintext must not be null");
        }

        Cipher cipher = Cipher.getInstance(CIPHER_TRANSFORMATION);
        SecretKeySpec keySpec = new SecretKeySpec(key, KEY_ALGORITHM);
        GCMParameterSpec gcmSpec = new GCMParameterSpec(TAG_SIZE_BITS, nonce);
        cipher.init(Cipher.ENCRYPT_MODE, keySpec, gcmSpec);
        if (aad != null && aad.length > 0) {
            cipher.updateAAD(aad);
        }
        return cipher.doFinal(plaintext);
    }

    /**
     * Decrypts and strictly authenticates {@code ciphertextWithTag} using AES-256-GCM.
     *
     * @param key               32-byte AES-256 key
     * @param nonce             12-byte IV used during encryption
     * @param ciphertextWithTag {@code ciphertext || 16-byte GCM authentication tag}
     * @param aad               optional associated authenticated data (may be null or empty)
     * @return authenticated plaintext bytes
     * @throws AEADBadTagException if the ciphertext, tag, nonce, key, or AAD was tampered with
     */
    public static byte[] decrypt(byte[] key, byte[] nonce, byte[] ciphertextWithTag, byte[] aad)
            throws GeneralSecurityException {
        validateKey(key);
        validateNonce(nonce);
        if (ciphertextWithTag == null || ciphertextWithTag.length < TAG_SIZE_BYTES) {
            throw new IllegalArgumentException(
                    "ciphertextWithTag must be non-null and at least " + TAG_SIZE_BYTES + " bytes");
        }

        Cipher cipher = Cipher.getInstance(CIPHER_TRANSFORMATION);
        SecretKeySpec keySpec = new SecretKeySpec(key, KEY_ALGORITHM);
        GCMParameterSpec gcmSpec = new GCMParameterSpec(TAG_SIZE_BITS, nonce);
        cipher.init(Cipher.DECRYPT_MODE, keySpec, gcmSpec);
        if (aad != null && aad.length > 0) {
            cipher.updateAAD(aad);
        }
        return cipher.doFinal(ciphertextWithTag);
    }

    /**
     * Derives a 32-byte subkey using HKDF-SHA256 (RFC 5869, extract-and-expand).
     *
     * @param masterSecret input keying material (IKM); must be non-null and non-empty
     * @param salt         optional salt (if null or empty, 32 zero bytes are used per RFC 5869)
     * @param info         optional context and application specific information (may be null or empty)
     * @return 32-byte derived subkey
     */
    public static byte[] deriveSubkey(byte[] masterSecret, byte[] salt, byte[] info)
            throws GeneralSecurityException {
        if (masterSecret == null || masterSecret.length == 0) {
            throw new IllegalArgumentException("masterSecret must be non-null and non-empty");
        }
        byte[] effectiveSalt = (salt == null || salt.length == 0)
                ? new byte[HMAC_HASH_LEN]
                : salt;

        // HKDF-Extract: PRK = HMAC-SHA256(salt, IKM)
        byte[] prk = hmacSha256(effectiveSalt, masterSecret);
        byte[] expandInput = null;
        byte[] okm = null;
        try {
            // HKDF-Expand for L = 32 bytes (N = ceil(32 / 32) = 1):
            // T(1) = HMAC-SHA256(PRK, info || 0x01)
            byte[] effectiveInfo = (info == null) ? new byte[0] : info;
            expandInput = Arrays.copyOf(effectiveInfo, effectiveInfo.length + 1);
            expandInput[effectiveInfo.length] = 0x01;
            okm = hmacSha256(prk, expandInput);
            return Arrays.copyOf(okm, KEY_SIZE_BYTES);
        } finally {
            Arrays.fill(prk, (byte) 0);
            if (expandInput != null) {
                Arrays.fill(expandInput, (byte) 0);
            }
            if (okm != null) {
                Arrays.fill(okm, (byte) 0);
            }
        }
    }

    private static byte[] hmacSha256(byte[] key, byte[] data) throws GeneralSecurityException {
        Mac mac = Mac.getInstance(HMAC_ALGORITHM);
        mac.init(new SecretKeySpec(key, HMAC_ALGORITHM));
        return mac.doFinal(data);
    }

    private static void validateKey(byte[] key) {
        if (key == null || key.length != KEY_SIZE_BYTES) {
            throw new IllegalArgumentException(
                    "AES-256 key must be exactly " + KEY_SIZE_BYTES + " bytes");
        }
    }

    private static void validateNonce(byte[] nonce) {
        if (nonce == null || nonce.length != NONCE_SIZE_BYTES) {
            throw new IllegalArgumentException(
                    "AES-GCM nonce must be exactly " + NONCE_SIZE_BYTES + " bytes");
        }
    }
}
