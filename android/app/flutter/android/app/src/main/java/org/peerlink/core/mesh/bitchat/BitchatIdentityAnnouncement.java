package org.peerlink.core.mesh.bitchat;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * Bitchat IdentityAnnouncement TLV encoder/decoder matching pinned commit
 * 6fee30a5fb504822a8f67d76892f181862b6659c.
 *
 * Preserves unknown TLV extensions (such as gossip TLV 0x04) for forward compatibility.
 */
public final class BitchatIdentityAnnouncement {
    public static final int TLV_NICKNAME = 0x01;
    public static final int TLV_NOISE_PUBLIC_KEY = 0x02;
    public static final int TLV_SIGNING_PUBLIC_KEY = 0x03;
    public static final int TLV_CAPABILITIES = 0x05;
    public static final int TLV_BRIDGE_GEOHASH = 0x06;
    private static final int MAX_BRIDGE_GEOHASH_BYTES = 12;

    public static final class UnknownTlv {
        public final int type;
        public final byte[] value;

        public UnknownTlv(int type, byte[] value) {
            this.type = type & 0xFF;
            this.value = value == null ? new byte[0] : value.clone();
        }
    }

    public final String nickname;
    public final byte[] noisePublicKey;
    public final byte[] signingPublicKey;
    public final byte[] capabilities;
    public final String bridgeGeohash;
    public final List<UnknownTlv> unknownTlvs;

    public BitchatIdentityAnnouncement(
        String nickname,
        byte[] noisePublicKey,
        byte[] signingPublicKey,
        byte[] capabilities,
        String bridgeGeohash,
        List<UnknownTlv> unknownTlvs
    ) {
        this.nickname = nickname;
        this.noisePublicKey = noisePublicKey.clone();
        this.signingPublicKey = signingPublicKey.clone();
        this.capabilities = capabilities == null ? null : capabilities.clone();
        this.bridgeGeohash = bridgeGeohash;
        this.unknownTlvs = unknownTlvs == null ? List.of() : List.copyOf(unknownTlvs);
    }

    /**
     * Derives the 8-byte Bitchat wire peer ID: first 8 bytes of SHA-256(noiseStaticPublicKey).
     */
    public static byte[] derivePeerId(byte[] noisePublicKey) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] digest = md.digest(noisePublicKey);
            return Arrays.copyOf(digest, BitchatConstants.SENDER_ID_SIZE);
        } catch (Exception e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }

    public static String derivePeerIdHex(byte[] noisePublicKey) {
        return BitchatBinaryProtocol.bytesToHex(derivePeerId(noisePublicKey));
    }

    public byte[] encode() {
        byte[] nickBytes = nickname.getBytes(StandardCharsets.UTF_8);
        if (nickBytes.length > 255 || noisePublicKey.length > 255 || signingPublicKey.length > 255) {
            return null;
        }
        if (capabilities != null && capabilities.length > 255) return null;
        for (UnknownTlv tlv : unknownTlvs) {
            if (tlv.value.length > 255) return null;
        }

        ByteArrayOutputStream out = new ByteArrayOutputStream();
        writeTlv(out, TLV_NICKNAME, nickBytes);
        writeTlv(out, TLV_NOISE_PUBLIC_KEY, noisePublicKey);
        writeTlv(out, TLV_SIGNING_PUBLIC_KEY, signingPublicKey);
        if (capabilities != null) {
            writeTlv(out, TLV_CAPABILITIES, capabilities);
        }
        if (bridgeGeohash != null && !bridgeGeohash.isEmpty()) {
            byte[] geoBytes = bridgeGeohash.getBytes(StandardCharsets.UTF_8);
            if (geoBytes.length >= 1 && geoBytes.length <= MAX_BRIDGE_GEOHASH_BYTES) {
                writeTlv(out, TLV_BRIDGE_GEOHASH, geoBytes);
            }
        }
        for (UnknownTlv tlv : unknownTlvs) {
            writeTlv(out, tlv.type, tlv.value);
        }
        return out.toByteArray();
    }

    public static BitchatIdentityAnnouncement decode(byte[] data) {
        if (data == null || data.length < 2) return null;
        int offset = 0;
        String nickname = null;
        byte[] noiseKey = null;
        byte[] signingKey = null;
        byte[] capabilities = null;
        String bridgeGeohash = null;
        List<UnknownTlv> unknowns = new ArrayList<>();

        while (offset + 2 <= data.length) {
            int type = data[offset++] & 0xFF;
            int length = data[offset++] & 0xFF;
            if (offset + length > data.length) return null;
            byte[] value = Arrays.copyOfRange(data, offset, offset + length);
            offset += length;

            switch (type) {
                case TLV_NICKNAME -> nickname = new String(value, StandardCharsets.UTF_8);
                case TLV_NOISE_PUBLIC_KEY -> noiseKey = value;
                case TLV_SIGNING_PUBLIC_KEY -> signingKey = value;
                case TLV_CAPABILITIES -> capabilities = value;
                case TLV_BRIDGE_GEOHASH -> {
                    if (value.length >= 1 && value.length <= MAX_BRIDGE_GEOHASH_BYTES) {
                        bridgeGeohash = new String(value, StandardCharsets.UTF_8);
                    }
                }
                default -> unknowns.add(new UnknownTlv(type, value));
            }
        }
        if (nickname == null || noiseKey == null || signingKey == null) return null;
        return new BitchatIdentityAnnouncement(nickname, noiseKey, signingKey, capabilities, bridgeGeohash, unknowns);
    }

    private static void writeTlv(ByteArrayOutputStream out, int type, byte[] value) {
        out.write(type & 0xFF);
        out.write(value.length & 0xFF);
        out.write(value, 0, value.length);
    }
}
