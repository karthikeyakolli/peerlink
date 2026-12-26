package org.peerlink.core.mesh.bitchat;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.zip.Deflater;
import java.util.zip.Inflater;

/**
 * Byte-for-byte compatible encoder/decoder for permissionlesstech/bitchat-android
 * BinaryProtocol (v1 & v2) pinned at 6fee30a5fb504822a8f67d76892f181862b6659c.
 *
 * Pure Java 17 implementation (no Android framework dependencies).
 */
public final class BitchatBinaryProtocol {
    private static final int[] PADDING_BLOCK_SIZES = new int[] { 256, 512, 1024, 2048 };

    private BitchatBinaryProtocol() {}

    public static final class WirePayload {
        public final byte[] bytes;
        public final boolean compressed;
        public final byte[] forPayload;

        public WirePayload(byte[] bytes, boolean compressed, byte[] forPayload) {
            this.bytes = bytes;
            this.compressed = compressed;
            this.forPayload = forPayload;
        }
    }

    public static final class Packet {
        public final int version;
        public final int type;
        public final byte[] senderId;
        public final byte[] recipientId;
        public final long timestampMs;
        public final byte[] payload;
        public final byte[] signature;
        public final int ttl;
        public final List<byte[]> route;
        public final WirePayload wirePayload;
        public final boolean isSyncReply;

        public Packet(
            int version,
            int type,
            byte[] senderId,
            byte[] recipientId,
            long timestampMs,
            byte[] payload,
            byte[] signature,
            int ttl,
            List<byte[]> route,
            WirePayload wirePayload,
            boolean isSyncReply
        ) {
            this.version = version & 0xFF;
            this.type = type & 0xFF;
            this.senderId = fixed8(senderId);
            this.recipientId = recipientId == null ? null : fixed8(recipientId);
            this.timestampMs = timestampMs;
            this.payload = payload == null ? new byte[0] : payload;
            this.signature = signature == null ? null : signature.clone();
            this.ttl = ttl & 0xFF;
            this.route = route == null ? null : copyRoute(route);
            this.wirePayload = wirePayload;
            this.isSyncReply = isSyncReply;
        }

        public Packet withTtl(int newTtl) {
            return new Packet(
                version, type, senderId, recipientId, timestampMs,
                payload, signature, newTtl, route, wirePayload, isSyncReply
            );
        }

        public Packet withSignature(byte[] newSignature) {
            return new Packet(
                version, type, senderId, recipientId, timestampMs,
                payload, newSignature, ttl, route, wirePayload, isSyncReply
            );
        }

        public byte[] toBinaryForSigning() {
            Packet unsigned = new Packet(
                version, type, senderId, recipientId, timestampMs,
                payload, null, BitchatConstants.SYNC_TTL_HOPS, route, wirePayload, false
            );
            return encode(unsigned, true);
        }

        public String senderIdHex() {
            return bytesToHex(senderId);
        }

        public String recipientIdHex() {
            return recipientId == null ? null : bytesToHex(recipientId);
        }

        public boolean isBroadcast() {
            return recipientId == null || Arrays.equals(recipientId, BitchatConstants.BROADCAST_RECIPIENT);
        }

        private static List<byte[]> copyRoute(List<byte[]> src) {
            List<byte[]> out = new ArrayList<>(src.size());
            for (byte[] hop : src) {
                out.add(fixed8(hop));
            }
            return out;
        }

        private static byte[] fixed8(byte[] in) {
            byte[] out = new byte[BitchatConstants.SENDER_ID_SIZE];
            if (in != null) {
                System.arraycopy(in, 0, out, 0, Math.min(in.length, out.length));
            }
            return out;
        }
    }

    public static byte[] encode(Packet packet, boolean padding) {
        if (packet == null) return null;
        if (packet.version != 1 && packet.version != 2) return null;
        if (packet.payload.length > BitchatConstants.MAX_PAYLOAD_LENGTH) return null;

        byte[] payloadBytes = packet.payload;
        Integer originalPayloadSize = null;
        boolean isCompressed = false;

        WirePayload wire = packet.wirePayload;
        if (wire != null && Arrays.equals(wire.forPayload, packet.payload)) {
            if (wire.compressed) {
                payloadBytes = wire.bytes;
                originalPayloadSize = packet.payload.length;
                isCompressed = true;
            }
        } else if (shouldCompress(packet.payload)) {
            byte[] compressed = compressDeflate(packet.payload);
            int maxRatio = BitchatConstants.maxDeflateRatioForType(packet.type);
            if (compressed != null
                && compressed.length < packet.payload.length
                && (long) packet.payload.length <= (long) compressed.length * maxRatio) {
                originalPayloadSize = packet.payload.length;
                payloadBytes = compressed;
                isCompressed = true;
            }
        }

        boolean isV2 = packet.version >= 2;
        int headerSize = isV2 ? BitchatConstants.HEADER_SIZE_V2 : BitchatConstants.HEADER_SIZE_V1;
        List<byte[]> routeList = (isV2 && packet.route != null && !packet.route.isEmpty()) ? packet.route : null;
        int routeCount = routeList == null ? 0 : Math.min(routeList.size(), 255);
        int recipientBytes = packet.recipientId != null ? BitchatConstants.RECIPIENT_ID_SIZE : 0;
        int sigBytes = packet.signature != null ? Math.min(packet.signature.length, BitchatConstants.SIGNATURE_SIZE) : 0;
        int sizeFieldBytes = isCompressed ? (isV2 ? 4 : 2) : 0;
        int payloadDataSize = payloadBytes.length + sizeFieldBytes;

        if (!isV2 && (payloadDataSize > 0xFFFF || (originalPayloadSize != null && originalPayloadSize > 0xFFFF))) {
            return null;
        }

        int routeBytes = routeCount > 0 ? 1 + (routeCount * BitchatConstants.SENDER_ID_SIZE) : 0;
        int unpaddedSize = headerSize + BitchatConstants.SENDER_ID_SIZE + recipientBytes + routeBytes + payloadDataSize + sigBytes;

        int finalSize = unpaddedSize;
        if (padding) {
            int optimal = optimalBlockSize(unpaddedSize);
            int padNeeded = optimal - unpaddedSize;
            if (padNeeded >= 1 && padNeeded <= 255) {
                finalSize = optimal;
            }
        }

        ByteBuffer buf = ByteBuffer.allocate(finalSize).order(ByteOrder.BIG_ENDIAN);
        buf.put((byte) packet.version);
        buf.put((byte) packet.type);
        buf.put((byte) packet.ttl);
        buf.putLong(packet.timestampMs);

        int flags = 0;
        if (packet.recipientId != null) flags |= BitchatConstants.FLAG_HAS_RECIPIENT;
        if (packet.signature != null && sigBytes > 0) flags |= BitchatConstants.FLAG_HAS_SIGNATURE;
        if (isCompressed) flags |= BitchatConstants.FLAG_IS_COMPRESSED;
        if (routeCount > 0) flags |= BitchatConstants.FLAG_HAS_ROUTE;
        if (packet.isSyncReply) flags |= BitchatConstants.FLAG_IS_SYNC_REPLY;
        buf.put((byte) flags);

        if (isV2) {
            buf.putInt(payloadDataSize);
        } else {
            buf.putShort((short) payloadDataSize);
        }

        buf.put(packet.senderId, 0, BitchatConstants.SENDER_ID_SIZE);
        if (packet.recipientId != null) {
            buf.put(packet.recipientId, 0, BitchatConstants.RECIPIENT_ID_SIZE);
        }
        if (routeCount > 0 && routeList != null) {
            buf.put((byte) routeCount);
            for (int i = 0; i < routeCount; i++) {
                buf.put(routeList.get(i), 0, BitchatConstants.SENDER_ID_SIZE);
            }
        }
        if (isCompressed && originalPayloadSize != null) {
            if (isV2) {
                buf.putInt(originalPayloadSize);
            } else {
                buf.putShort((short) originalPayloadSize.intValue());
            }
        }
        buf.put(payloadBytes);
        if (packet.signature != null && sigBytes > 0) {
            buf.put(packet.signature, 0, sigBytes);
        }

        byte[] out = buf.array();
        if (finalSize > buf.position()) {
            byte padByte = (byte) (finalSize - buf.position());
            Arrays.fill(out, buf.position(), finalSize, padByte);
        }
        return out;
    }

    public static Packet decode(byte[] data) {
        if (data == null || data.length < BitchatConstants.HEADER_SIZE_V1 + BitchatConstants.SENDER_ID_SIZE) {
            return null;
        }
        Packet direct = decodeCore(data);
        if (direct != null) return direct;

        byte[] unpadded = pkcs7Unpad(data);
        if (unpadded == data) return null;
        return decodeCore(unpadded);
    }

    private static Packet decodeCore(byte[] raw) {
        if (raw.length < BitchatConstants.HEADER_SIZE_V1 + BitchatConstants.SENDER_ID_SIZE) {
            return null;
        }
        try {
            ByteBuffer buf = ByteBuffer.wrap(raw).order(ByteOrder.BIG_ENDIAN);
            int version = buf.get() & 0xFF;
            if (version != 1 && version != 2) return null;

            boolean isV2 = version >= 2;
            int headerSize = isV2 ? BitchatConstants.HEADER_SIZE_V2 : BitchatConstants.HEADER_SIZE_V1;
            int type = buf.get() & 0xFF;
            int ttl = buf.get() & 0xFF;
            long timestampMs = buf.getLong();
            int flags = buf.get() & 0xFF;

            boolean hasRecipient = (flags & BitchatConstants.FLAG_HAS_RECIPIENT) != 0;
            boolean hasSignature = (flags & BitchatConstants.FLAG_HAS_SIGNATURE) != 0;
            boolean isCompressed = (flags & BitchatConstants.FLAG_IS_COMPRESSED) != 0;
            boolean hasRoute = isV2 && (flags & BitchatConstants.FLAG_HAS_ROUTE) != 0;
            boolean isSyncReply = (flags & BitchatConstants.FLAG_IS_SYNC_REPLY) != 0;

            long payloadLengthUnsigned = isV2 ? Integer.toUnsignedLong(buf.getInt()) : (buf.getShort() & 0xFFFFL);
            if (payloadLengthUnsigned > BitchatConstants.MAX_PAYLOAD_LENGTH) return null;
            int payloadLength = (int) payloadLengthUnsigned;

            long expectedSize = (long) headerSize + BitchatConstants.SENDER_ID_SIZE + payloadLength;
            if (hasRecipient) expectedSize += BitchatConstants.RECIPIENT_ID_SIZE;

            int routeCount = 0;
            if (hasRoute) {
                int routeOffset = buf.position() + BitchatConstants.SENDER_ID_SIZE
                    + (hasRecipient ? BitchatConstants.RECIPIENT_ID_SIZE : 0);
                if (raw.length < routeOffset + 1) return null;
                routeCount = raw[routeOffset] & 0xFF;
                expectedSize += 1 + ((long) routeCount * BitchatConstants.SENDER_ID_SIZE);
            }
            if (hasSignature) expectedSize += BitchatConstants.SIGNATURE_SIZE;
            if (raw.length < expectedSize) return null;

            byte[] senderId = new byte[BitchatConstants.SENDER_ID_SIZE];
            buf.get(senderId);

            byte[] recipientId = null;
            if (hasRecipient) {
                recipientId = new byte[BitchatConstants.RECIPIENT_ID_SIZE];
                buf.get(recipientId);
            }

            List<byte[]> route = null;
            if (hasRoute) {
                int count = buf.get() & 0xFF;
                if (count > 0) {
                    route = new ArrayList<>(count);
                    for (int i = 0; i < count; i++) {
                        byte[] hop = new byte[BitchatConstants.SENDER_ID_SIZE];
                        buf.get(hop);
                        route.add(hop);
                    }
                }
            }

            int maxPayloadBytes = BitchatConstants.maxPayloadBytesForType(type);
            byte[] receivedCompressed = null;
            byte[] payload;
            if (isCompressed) {
                int sizeFieldBytes = isV2 ? 4 : 2;
                if (payloadLength < sizeFieldBytes) return null;
                int originalSize = isV2 ? buf.getInt() : (buf.getShort() & 0xFFFF);
                if (originalSize <= 0 || originalSize > maxPayloadBytes) return null;

                int compressedSize = payloadLength - sizeFieldBytes;
                if (compressedSize <= 0) return null;

                int maxRatio = BitchatConstants.maxDeflateRatioForType(type);
                if ((long) originalSize > (long) compressedSize * maxRatio) return null;

                receivedCompressed = new byte[compressedSize];
                buf.get(receivedCompressed);
                payload = decompressDeflate(receivedCompressed, originalSize);
                if (payload == null || payload.length != originalSize) return null;
            } else {
                if (payloadLength > maxPayloadBytes) return null;
                payload = new byte[payloadLength];
                buf.get(payload);
            }

            byte[] signature = null;
            if (hasSignature) {
                signature = new byte[BitchatConstants.SIGNATURE_SIZE];
                buf.get(signature);
            }

            return new Packet(
                version, type, senderId, recipientId, timestampMs, payload, signature, ttl, route,
                new WirePayload(receivedCompressed != null ? receivedCompressed : payload, receivedCompressed != null, payload),
                isSyncReply
            );
        } catch (Throwable t) {
            return null;
        }
    }

    public static int optimalBlockSize(int dataSize) {
        int total = dataSize + 16;
        for (int block : PADDING_BLOCK_SIZES) {
            if (total <= block) return block;
        }
        return dataSize;
    }

    public static byte[] pkcs7Unpad(byte[] data) {
        if (data == null || data.length == 0) return data;
        int padLen = data[data.length - 1] & 0xFF;
        if (padLen <= 0 || padLen > data.length) return data;
        int start = data.length - padLen;
        byte last = data[data.length - 1];
        for (int i = start; i < data.length; i++) {
            if (data[i] != last) return data;
        }
        return Arrays.copyOfRange(data, 0, start);
    }

    public static boolean shouldCompress(byte[] data) {
        return data != null && data.length >= BitchatConstants.COMPRESSION_THRESHOLD_BYTES;
    }

    private static byte[] compressDeflate(byte[] input) {
        Deflater deflater = new Deflater(Deflater.DEFAULT_COMPRESSION, true);
        try {
            deflater.setInput(input);
            deflater.finish();
            byte[] buf = new byte[input.length + 64];
            int len = deflater.deflate(buf);
            if (!deflater.finished()) return null;
            return Arrays.copyOf(buf, len);
        } catch (Throwable t) {
            return null;
        } finally {
            deflater.end();
        }
    }

    private static byte[] decompressDeflate(byte[] compressed, int expectedSize) {
        Inflater inflater = new Inflater(true);
        try {
            inflater.setInput(compressed);
            byte[] out = new byte[expectedSize];
            int total = 0;
            while (!inflater.finished() && total < expectedSize) {
                int count = inflater.inflate(out, total, expectedSize - total);
                if (count == 0) {
                    if (inflater.needsInput() || inflater.needsDictionary()) break;
                }
                total += count;
            }
            if (total != expectedSize || !inflater.finished()) return null;
            return out;
        } catch (Throwable t) {
            return null;
        } finally {
            inflater.end();
        }
    }

    public static String bytesToHex(byte[] bytes) {
        char[] hex = new char[bytes.length * 2];
        final char[] digits = "0123456789abcdef".toCharArray();
        for (int i = 0; i < bytes.length; i++) {
            int v = bytes[i] & 0xFF;
            hex[i * 2] = digits[v >>> 4];
            hex[i * 2 + 1] = digits[v & 0x0F];
        }
        return new String(hex);
    }

    public static byte[] hexToBytes(String hex) {
        if (hex == null || (hex.length() & 1) != 0) return new byte[0];
        byte[] out = new byte[hex.length() / 2];
        for (int i = 0; i < out.length; i++) {
            int hi = Character.digit(hex.charAt(i * 2), 16);
            int lo = Character.digit(hex.charAt(i * 2 + 1), 16);
            if (hi < 0 || lo < 0) return new byte[0];
            out[i] = (byte) ((hi << 4) | lo);
        }
        return out;
    }
}
