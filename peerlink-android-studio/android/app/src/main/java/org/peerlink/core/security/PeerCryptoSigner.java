package org.peerlink.core.security;

import org.peerlink.protocol.v1.CryptographicKey;
import org.peerlink.protocol.v1.KeyType;

import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.HexFormat;

/**
 * Standard cryptographic identity signing and verification using Ed25519.
 * Enforces:
 * - Peer identity is anchored in cryptographic keys, never IP/hostname.
 * - Nonce-based replay protection with time bounds.
 */
public class PeerCryptoSigner {

    private static final String ALGORITHM = "Ed25519";
    private final KeyPair keyPair;
    private final String keyId;

    public PeerCryptoSigner(KeyPair keyPair, String keyId) {
        this.keyPair = keyPair;
        this.keyId = keyId;
    }

    public static PeerCryptoSigner generate(String keyId) {
        try {
            KeyPairGenerator kpg;
            try {
                kpg = KeyPairGenerator.getInstance(ALGORITHM);
            } catch (NoSuchAlgorithmException e) {
                // If default JVM provider lacks Ed25519 (e.g. Android Conscrypt/ART), fallback to BouncyCastle
                kpg = KeyPairGenerator.getInstance(ALGORITHM, "BC");
            }
            return new PeerCryptoSigner(kpg.generateKeyPair(), keyId);
        } catch (Exception e) {
            throw new IllegalStateException("JVM environment does not support Ed25519", e);
        }
    }

    /**
     * Restores an Ed25519 signer from durable private and public key bytes.
     */
    public static PeerCryptoSigner fromPrivateKeyBytes(String keyId, byte[] privateKeyBytes, byte[] publicKeyBytes) {
        try {
            KeyFactory kf;
            try {
                kf = KeyFactory.getInstance(ALGORITHM);
            } catch (NoSuchAlgorithmException e) {
                kf = KeyFactory.getInstance(ALGORITHM, "BC");
            }
            PrivateKey priv = kf.generatePrivate(new PKCS8EncodedKeySpec(privateKeyBytes));
            PublicKey pub = kf.generatePublic(new X509EncodedKeySpec(publicKeyBytes));
            return new PeerCryptoSigner(new KeyPair(pub, priv), keyId);
        } catch (Exception e) {
            throw new IllegalArgumentException("Failed to restore Ed25519 keypair from encoded bytes", e);
        }
    }

    /**
     * Stable Peer ID derivation rule (Version 1: SHA-256 of public key).
     * Derivation: "peer_" + first 16 hex chars of SHA-256(publicKeyEncoded).
     */
    public static String deriveStablePeerId(byte[] publicKeyEncoded) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(publicKeyEncoded);
            return "peer_" + HexFormat.of().formatHex(hash).substring(0, 16);
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException("SHA-256 algorithm missing", e);
        }
    }

    public PublicKey getPublicKey() {
        return keyPair.getPublic();
    }

    public byte[] getPublicKeyEncoded() {
        return keyPair.getPublic().getEncoded();
    }

    public byte[] getPublicKeyBytes() {
        return getPublicKeyEncoded();
    }

    public byte[] getPrivateKeyBytes() {
        return keyPair.getPrivate().getEncoded();
    }

    public String getKeyId() {
        return keyId;
    }

    public String getFingerprintHex() {
        return computeFingerprint();
    }

    public CryptographicKey toProtobufKey(long createdAtUtcMs) {
        return CryptographicKey.newBuilder()
                .setKeyType(KeyType.KEY_TYPE_ED25519)
                .setPublicKeyBytes(com.google.protobuf.ByteString.copyFrom(getPublicKeyEncoded()))
                .setKeyId(keyId)
                .setCreatedAtUtcMs(createdAtUtcMs)
                .build();
    }

    public String computeFingerprint() {
        return computeFingerprint(getPublicKeyEncoded());
    }

    public static String computeFingerprint(byte[] publicKeyEncoded) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(publicKeyEncoded);
            return "SHA256:" + HexFormat.of().formatHex(hash).substring(0, 16);
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    public String getFullFingerprintHex() {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            byte[] hash = digest.digest(getPublicKeyEncoded());
            return "SHA256:" + HexFormat.of().formatHex(hash);
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    /**
     * Deterministic symmetric pairwise safety number (6 blocks of 5 digits, 35 chars).
     */
    public static String computeSafetyNumber(byte[] publicKeyA, byte[] publicKeyB) {
        try {
            byte[] first = publicKeyA;
            byte[] second = publicKeyB;
            if (compareBytes(publicKeyA, publicKeyB) > 0) {
                first = publicKeyB;
                second = publicKeyA;
            }
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            digest.update(first);
            digest.update((byte) 0x7C);
            digest.update(second);
            byte[] hash = digest.digest();
            StringBuilder sb = new StringBuilder(35);
            for (int i = 0; i < 6; i++) {
                if (i > 0) sb.append(' ');
                int off = i * 4;
                long v = ((long) (hash[off] & 0xFF) << 24)
                        | ((long) (hash[off + 1] & 0xFF) << 16)
                        | ((long) (hash[off + 2] & 0xFF) << 8)
                        | ((long) (hash[off + 3] & 0xFF));
                long block = v % 100000L;
                sb.append(String.format(java.util.Locale.ROOT, "%05d", block));
            }
            return sb.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    /**
     * Symmetric ephemeral 6-digit session authentication code bound to sessionId, nonces, keys, and timestamp.
     */
    public static String computeSessionAuthCode(
            String sessionId,
            byte[] nonceA,
            byte[] nonceB,
            byte[] publicKeyA,
            byte[] publicKeyB,
            long timestampUtcMs) {
        try {
            byte[] firstKey = publicKeyA;
            byte[] secondKey = publicKeyB;
            if (compareBytes(publicKeyA, publicKeyB) > 0) {
                firstKey = publicKeyB;
                secondKey = publicKeyA;
            }
            byte[] firstNonce = nonceA;
            byte[] secondNonce = nonceB;
            if (compareBytes(nonceA, nonceB) > 0) {
                firstNonce = nonceB;
                secondNonce = nonceA;
            }
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            digest.update((sessionId == null ? "" : sessionId).getBytes(StandardCharsets.UTF_8));
            digest.update((byte) 0x3A);
            digest.update(firstNonce);
            digest.update((byte) 0x3A);
            digest.update(secondNonce);
            digest.update((byte) 0x3A);
            digest.update(firstKey);
            digest.update((byte) 0x3A);
            digest.update(secondKey);
            digest.update((byte) 0x3A);
            digest.update(Long.toString(timestampUtcMs).getBytes(StandardCharsets.UTF_8));
            byte[] hash = digest.digest();
            long v = ((long) (hash[0] & 0xFF) << 24)
                    | ((long) (hash[1] & 0xFF) << 16)
                    | ((long) (hash[2] & 0xFF) << 8)
                    | ((long) (hash[3] & 0xFF));
            return String.format(java.util.Locale.ROOT, "%06d", v % 1000000L);
        } catch (NoSuchAlgorithmException e) {
            throw new RuntimeException(e);
        }
    }

    private static int compareBytes(byte[] a, byte[] b) {
        int len = Math.min(a.length, b.length);
        for (int i = 0; i < len; i++) {
            int cmp = Integer.compare(a[i] & 0xFF, b[i] & 0xFF);
            if (cmp != 0) return cmp;
        }
        return Integer.compare(a.length, b.length);
    }

    /**
     * Signs challenge data: peerId:connectionId:sessionId:nonceHex:timestamp
     */
    public byte[] signChallenge(String peerId, String connectionId, String sessionId, byte[] nonce, long timestampUtcMs) {
        byte[] payload = formatChallengePayload(peerId, connectionId, sessionId, nonce, timestampUtcMs);
        try {
            Signature sig = Signature.getInstance(ALGORITHM);
            sig.initSign(keyPair.getPrivate());
            sig.update(payload);
            return sig.sign();
        } catch (Exception e) {
            throw new RuntimeException("Failed to sign challenge payload", e);
        }
    }

    /**
     * Verifies signature against a remote peer's public key bytes.
     */
    public static boolean verifyChallenge(byte[] remotePublicKeyEncoded,
                                          String peerId,
                                          String connectionId,
                                          String sessionId,
                                          byte[] nonce,
                                          long timestampUtcMs,
                                          byte[] signature) {
        byte[] payload = formatChallengePayload(peerId, connectionId, sessionId, nonce, timestampUtcMs);
        try {
            KeyFactory kf = KeyFactory.getInstance(ALGORITHM);
            PublicKey pub = kf.generatePublic(new X509EncodedKeySpec(remotePublicKeyEncoded));
            Signature sig = Signature.getInstance(ALGORITHM);
            sig.initVerify(pub);
            sig.update(payload);
            return sig.verify(signature);
        } catch (Exception e) {
            return false;
        }
    }

    public static byte[] generateNonce(int lengthBytes) {
        byte[] nonce = new byte[lengthBytes];
        new SecureRandom().nextBytes(nonce);
        return nonce;
    }

    private static byte[] formatChallengePayload(String peerId, String connectionId, String sessionId, byte[] nonce, long timestampUtcMs) {
        String nonceHex = HexFormat.of().formatHex(nonce);
        String s = peerId + ":" + connectionId + ":" + sessionId + ":" + nonceHex + ":" + timestampUtcMs;
        return s.getBytes(StandardCharsets.UTF_8);
    }
}
