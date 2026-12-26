package org.peerlink.core.mesh.bitchat;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Arrays;
import org.bouncycastle.crypto.agreement.X25519Agreement;
import org.bouncycastle.crypto.digests.SHA256Digest;
import org.bouncycastle.crypto.macs.HMac;
import org.bouncycastle.crypto.modes.ChaCha20Poly1305;
import org.bouncycastle.crypto.params.AEADParameters;
import org.bouncycastle.crypto.params.KeyParameter;
import org.bouncycastle.crypto.params.X25519PrivateKeyParameters;
import org.bouncycastle.crypto.params.X25519PublicKeyParameters;

/**
 * Pure Java 17 implementation of Noise_XX_25519_ChaChaPoly_SHA256 matching
 * permissionlesstech/bitchat-android pinned commit 6fee30a5fb504822a8f67d76892f181862b6659c.
 *
 * Uses BouncyCastle (already bundled in PeerLink) for X25519 & ChaCha20-Poly1305.
 * Wire transport payload prepends a 4-byte big-endian nonce and enforces a
 * 1024-bit sliding-window replay filter.
 */
public final class NoiseXXSession {
    public enum State {
        UNINITIALIZED,
        HANDSHAKING,
        ESTABLISHED,
        FAILED
    }

    private static final int KEY_LEN = 32;
    private static final int TAG_LEN = 16;
    private static final int MAC_BITS = 128;
    private static final SecureRandom RNG = new SecureRandom();

    private final String peerIdHex;
    private final boolean isInitiator;
    private final byte[] localStaticPriv;
    private final byte[] localStaticPub;

    private State state = State.UNINITIALIZED;
    private int handshakeStep = 0;

    // SymmetricState
    private byte[] h = new byte[KEY_LEN];
    private byte[] ck = new byte[KEY_LEN];
    private byte[] k = null;
    private long cipherNonce = 0L;

    // Ephemeral & remote static keys
    private byte[] ePriv = null;
    private byte[] ePub = null;
    private byte[] rePub = null;
    private byte[] rsPub = null;

    // Transport CipherStates
    private byte[] sendKey = null;
    private byte[] recvKey = null;
    private long sendNonce = 0L;
    private long highestRecvNonce = -1L;
    private final byte[] replayWindow = new byte[BitchatConstants.NOISE_REPLAY_WINDOW_BYTES];
    private long establishedAtMs = 0L;
    private long sentMessages = 0L;

    private final Object lock = new Object();

    public NoiseXXSession(
        String peerIdHex,
        boolean isInitiator,
        byte[] localStaticPrivateKey,
        byte[] localStaticPublicKey
    ) {
        if (localStaticPrivateKey == null || localStaticPrivateKey.length != KEY_LEN
            || localStaticPublicKey == null || localStaticPublicKey.length != KEY_LEN) {
            throw new IllegalArgumentException("X25519 keys must be 32 bytes");
        }
        this.peerIdHex = peerIdHex;
        this.isInitiator = isInitiator;
        this.localStaticPriv = localStaticPrivateKey.clone();
        this.localStaticPub = localStaticPublicKey.clone();
    }

    public static byte[][] generateStaticKeyPair() {
        X25519PrivateKeyParameters priv = new X25519PrivateKeyParameters(RNG);
        X25519PublicKeyParameters pub = priv.generatePublicKey();
        return new byte[][] { priv.getEncoded(), pub.getEncoded() };
    }

    public State getState() {
        synchronized (lock) {
            return state;
        }
    }

    public boolean isEstablished() {
        synchronized (lock) {
            return state == State.ESTABLISHED;
        }
    }

    public byte[] getRemoteStaticPublicKey() {
        synchronized (lock) {
            return rsPub == null ? null : rsPub.clone();
        }
    }

    public boolean needsRekey(long nowMs) {
        synchronized (lock) {
            if (state != State.ESTABLISHED) return false;
            return (nowMs - establishedAtMs) >= BitchatConstants.NOISE_REKEY_TIME_LIMIT_MS
                || sentMessages >= BitchatConstants.NOISE_REKEY_MESSAGE_LIMIT;
        }
    }

    /** Initiator step 1: generates `-> e` (32 bytes). */
    public byte[] startHandshake() {
        synchronized (lock) {
            if (!isInitiator) {
                throw new IllegalStateException("Only initiator may call startHandshake()");
            }
            initSymmetricState();
            byte[][] e = generateStaticKeyPair();
            ePriv = e[0];
            ePub = e[1];
            mixHash(ePub);
            state = State.HANDSHAKING;
            handshakeStep = 1;
            return ePub.clone();
        }
    }

    /**
     * Advances the XX 3-message handshake.
     * - Responder receives msg1 (32B `-> e`) and returns msg2 (96B `<- e, ee, s, es`).
     * - Initiator receives msg2 (96B) and returns msg3 (48B `-> s, se`). Session ESTABLISHED.
     * - Responder receives msg3 (48B) and returns null. Session ESTABLISHED.
     */
    public byte[] processHandshakeMessage(byte[] message) {
        synchronized (lock) {
            try {
                if (state == State.FAILED || state == State.ESTABLISHED) {
                    throw new IllegalStateException("Invalid handshake state: " + state);
                }
                if (!isInitiator && handshakeStep == 0) {
                    // Responder: consume msg1 (`-> e`), produce msg2 (`<- e, ee, s, es`)
                    if (message == null || message.length != BitchatConstants.NOISE_XX_MSG1_SIZE) {
                        throw new IllegalArgumentException("Invalid Noise XX msg1 size");
                    }
                    initSymmetricState();
                    rePub = message.clone();
                    mixHash(rePub);

                    byte[][] e = generateStaticKeyPair();
                    ePriv = e[0];
                    ePub = e[1];
                    mixHash(ePub);
                    mixKey(dh(ePriv, rePub)); // ee

                    byte[] encS = encryptAndHash(localStaticPub); // s (32 + 16 = 48B)
                    mixKey(dh(localStaticPriv, rePub)); // es
                    byte[] encEmpty = encryptAndHash(new byte[0]); // 16B MAC

                    handshakeStep = 2;
                    state = State.HANDSHAKING;

                    ByteBuffer out = ByteBuffer.allocate(BitchatConstants.NOISE_XX_MSG2_SIZE);
                    out.put(ePub);
                    out.put(encS);
                    out.put(encEmpty);
                    return out.array();
                } else if (isInitiator && handshakeStep == 1) {
                    // Initiator: consume msg2 (`<- e, ee, s, es`), produce msg3 (`-> s, se`)
                    if (message == null || message.length != BitchatConstants.NOISE_XX_MSG2_SIZE) {
                        throw new IllegalArgumentException("Invalid Noise XX msg2 size");
                    }
                    rePub = Arrays.copyOfRange(message, 0, KEY_LEN);
                    mixHash(rePub);
                    mixKey(dh(ePriv, rePub)); // ee

                    byte[] encRemoteS = Arrays.copyOfRange(message, KEY_LEN, KEY_LEN + KEY_LEN + TAG_LEN);
                    rsPub = decryptAndHash(encRemoteS); // s
                    mixKey(dh(ePriv, rsPub)); // es

                    byte[] encEmpty = Arrays.copyOfRange(message, KEY_LEN + KEY_LEN + TAG_LEN, BitchatConstants.NOISE_XX_MSG2_SIZE);
                    decryptAndHash(encEmpty);

                    byte[] encLocalS = encryptAndHash(localStaticPub); // s (48B)
                    mixKey(dh(localStaticPriv, rePub)); // se

                    // Split into transport keys (initiator: c1=send, c2=recv)
                    byte[][] split = hkdf(ck, new byte[0], 2);
                    sendKey = split[0];
                    recvKey = split[1];
                    wipeHandshakeSecrets();
                    state = State.ESTABLISHED;
                    establishedAtMs = System.currentTimeMillis();
                    handshakeStep = 3;

                    // Exact Bitchat Noise XX msg3 wire size: 48 bytes (encrypted static key + 16B tag)
                    return encLocalS;
                } else if (!isInitiator && handshakeStep == 2) {
                    // Responder: consume msg3 (`-> s, se`)
                    if (message == null || message.length != BitchatConstants.NOISE_XX_MSG3_SIZE) {
                        throw new IllegalArgumentException("Invalid Noise XX msg3 size");
                    }
                    rsPub = decryptAndHash(message);
                    mixKey(dh(ePriv, rsPub)); // se: DH(responder.e, initiator.s)

                    // Split into transport keys (responder: c1=recv, c2=send)
                    byte[][] split = hkdf(ck, new byte[0], 2);
                    recvKey = split[0];
                    sendKey = split[1];
                    wipeHandshakeSecrets();
                    state = State.ESTABLISHED;
                    establishedAtMs = System.currentTimeMillis();
                    handshakeStep = 3;
                    return null;
                }
                throw new IllegalStateException("Unexpected handshake step: " + handshakeStep);
            } catch (Throwable t) {
                state = State.FAILED;
                wipeAllSecrets();
                throw new IllegalStateException("Noise XX handshake failed for peer " + peerIdHex, t);
            }
        }
    }

    /** Encrypts plaintext and prepends the 4-byte big-endian nonce. */
    public byte[] encrypt(byte[] plaintext) {
        synchronized (lock) {
            if (state != State.ESTABLISHED || sendKey == null) {
                throw new IllegalStateException("Noise session not established");
            }
            long nonce = sendNonce++;
            sentMessages++;
            byte[] ct = aeadEncrypt(sendKey, nonce, new byte[0], plaintext);
            ByteBuffer out = ByteBuffer
                .allocate(BitchatConstants.NOISE_NONCE_PREFIX_SIZE + ct.length)
                .order(ByteOrder.BIG_ENDIAN);
            out.putInt((int) nonce);
            out.put(ct);
            return out.array();
        }
    }

    /** Validates 4-byte nonce against 1024-bit sliding replay window and decrypts. */
    public byte[] decrypt(byte[] combined) {
        synchronized (lock) {
            if (state != State.ESTABLISHED || recvKey == null) {
                throw new IllegalStateException("Noise session not established");
            }
            if (combined == null || combined.length < BitchatConstants.NOISE_NONCE_PREFIX_SIZE + TAG_LEN) {
                throw new IllegalArgumentException("Ciphertext too short");
            }
            ByteBuffer buf = ByteBuffer.wrap(combined).order(ByteOrder.BIG_ENDIAN);
            long nonce = Integer.toUnsignedLong(buf.getInt());
            if (!isValidNonce(nonce, highestRecvNonce, replayWindow)) {
                throw new SecurityException("Replay or stale nonce rejected: " + nonce);
            }
            byte[] ct = new byte[combined.length - BitchatConstants.NOISE_NONCE_PREFIX_SIZE];
            buf.get(ct);
            byte[] pt = aeadDecrypt(recvKey, nonce, new byte[0], ct);
            highestRecvNonce = markNonceSeen(nonce, highestRecvNonce, replayWindow);
            return pt;
        }
    }

    public static boolean isValidNonce(long receivedNonce, long highestReceived, byte[] window) {
        if (highestReceived >= 0 && receivedNonce + BitchatConstants.NOISE_REPLAY_WINDOW_SIZE <= highestReceived) {
            return false;
        }
        if (receivedNonce > highestReceived) {
            return true;
        }
        int offset = (int) (highestReceived - receivedNonce);
        int byteIdx = offset >>> 3;
        int bitIdx = offset & 7;
        return (window[byteIdx] & (1 << bitIdx)) == 0;
    }

    public static long markNonceSeen(long receivedNonce, long highestReceived, byte[] window) {
        if (receivedNonce > highestReceived) {
            long shift = highestReceived < 0 ? BitchatConstants.NOISE_REPLAY_WINDOW_SIZE : (receivedNonce - highestReceived);
            if (shift >= BitchatConstants.NOISE_REPLAY_WINDOW_SIZE) {
                Arrays.fill(window, (byte) 0);
            } else {
                int byteShift = (int) (shift >>> 3);
                int bitShift = (int) (shift & 7);
                for (int i = window.length - 1; i >= 0; i--) {
                    int srcIdx = i - byteShift;
                    int val = 0;
                    if (srcIdx >= 0) {
                        val = (window[srcIdx] & 0xFF) << bitShift;
                        if (srcIdx > 0 && bitShift != 0) {
                            val |= (window[srcIdx - 1] & 0xFF) >>> (8 - bitShift);
                        }
                    }
                    window[i] = (byte) (val & 0xFF);
                }
            }
            window[0] = (byte) (window[0] | 1);
            return receivedNonce;
        }
        int offset = (int) (highestReceived - receivedNonce);
        window[offset >>> 3] = (byte) (window[offset >>> 3] | (1 << (offset & 7)));
        return highestReceived;
    }

    public void destroy() {
        synchronized (lock) {
            state = State.FAILED;
            wipeAllSecrets();
        }
    }

    private void initSymmetricState() {
        byte[] nameBytes = BitchatConstants.NOISE_PROTOCOL_NAME.getBytes(StandardCharsets.UTF_8);
        if (nameBytes.length <= KEY_LEN) {
            h = Arrays.copyOf(nameBytes, KEY_LEN);
        } else {
            h = sha256(nameBytes);
        }
        ck = h.clone();
        k = null;
        cipherNonce = 0L;
        mixHash(new byte[0]); // empty prologue
    }

    private void mixHash(byte[] data) {
        byte[] combined = new byte[h.length + data.length];
        System.arraycopy(h, 0, combined, 0, h.length);
        System.arraycopy(data, 0, combined, h.length, data.length);
        h = sha256(combined);
    }

    private void mixKey(byte[] ikm) {
        byte[][] out = hkdf(ck, ikm, 2);
        ck = out[0];
        k = out[1];
        cipherNonce = 0L;
    }

    private byte[] encryptAndHash(byte[] plaintext) {
        byte[] ct = (k == null) ? plaintext.clone() : aeadEncrypt(k, cipherNonce++, h, plaintext);
        mixHash(ct);
        return ct;
    }

    private byte[] decryptAndHash(byte[] ciphertext) {
        byte[] pt = (k == null) ? ciphertext.clone() : aeadDecrypt(k, cipherNonce++, h, ciphertext);
        mixHash(ciphertext);
        return pt;
    }

    private static byte[] dh(byte[] privBytes, byte[] pubBytes) {
        X25519Agreement agreement = new X25519Agreement();
        agreement.init(new X25519PrivateKeyParameters(privBytes, 0));
        byte[] out = new byte[KEY_LEN];
        agreement.calculateAgreement(new X25519PublicKeyParameters(pubBytes, 0), out, 0);
        return out;
    }

    private static byte[] aeadEncrypt(byte[] key, long nonce, byte[] ad, byte[] plaintext) {
        ChaCha20Poly1305 cipher = new ChaCha20Poly1305();
        cipher.init(true, new AEADParameters(new KeyParameter(key), MAC_BITS, noiseNonce12(nonce), ad));
        byte[] out = new byte[cipher.getOutputSize(plaintext.length)];
        int len = cipher.processBytes(plaintext, 0, plaintext.length, out, 0);
        try {
            len += cipher.doFinal(out, len);
        } catch (Exception e) {
            throw new IllegalStateException("AEAD encrypt failed", e);
        }
        return Arrays.copyOf(out, len);
    }

    private static byte[] aeadDecrypt(byte[] key, long nonce, byte[] ad, byte[] ciphertext) {
        ChaCha20Poly1305 cipher = new ChaCha20Poly1305();
        cipher.init(false, new AEADParameters(new KeyParameter(key), MAC_BITS, noiseNonce12(nonce), ad));
        byte[] out = new byte[cipher.getOutputSize(ciphertext.length)];
        int len = cipher.processBytes(ciphertext, 0, ciphertext.length, out, 0);
        try {
            len += cipher.doFinal(out, len);
        } catch (Exception e) {
            throw new SecurityException("AEAD authentication failed", e);
        }
        return Arrays.copyOf(out, len);
    }

    /** Noise ChaChaPoly nonce: 4 zero bytes + 8-byte little-endian counter. */
    private static byte[] noiseNonce12(long n) {
        byte[] nonce = new byte[12];
        ByteBuffer.wrap(nonce).order(ByteOrder.LITTLE_ENDIAN).putLong(4, n);
        return nonce;
    }

    private static byte[] sha256(byte[] input) {
        try {
            return MessageDigest.getInstance("SHA-256").digest(input);
        } catch (Exception e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }

    private static byte[][] hkdf(byte[] chainingKey, byte[] inputKeyMaterial, int numOutputs) {
        byte[] tempKey = hmacSha256(chainingKey, inputKeyMaterial);
        byte[][] out = new byte[numOutputs][];
        byte[] prev = new byte[0];
        for (int i = 0; i < numOutputs; i++) {
            byte[] in = new byte[prev.length + 1];
            System.arraycopy(prev, 0, in, 0, prev.length);
            in[prev.length] = (byte) (i + 1);
            prev = hmacSha256(tempKey, in);
            out[i] = prev;
        }
        return out;
    }

    private static byte[] hmacSha256(byte[] key, byte[] data) {
        HMac hmac = new HMac(new SHA256Digest());
        hmac.init(new KeyParameter(key));
        hmac.update(data, 0, data.length);
        byte[] out = new byte[KEY_LEN];
        hmac.doFinal(out, 0);
        return out;
    }

    private void wipeHandshakeSecrets() {
        if (k != null) Arrays.fill(k, (byte) 0);
        if (ck != null) Arrays.fill(ck, (byte) 0);
        if (ePriv != null) Arrays.fill(ePriv, (byte) 0);
        k = null;
        ck = null;
        ePriv = null;
    }

    private void wipeAllSecrets() {
        wipeHandshakeSecrets();
        if (sendKey != null) Arrays.fill(sendKey, (byte) 0);
        if (recvKey != null) Arrays.fill(recvKey, (byte) 0);
        sendKey = null;
        recvKey = null;
    }
}
