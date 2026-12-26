package org.peerlink.core.mesh.nativeproto;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.UUID;

/**
 * PeerLink-native decentralized mesh packet envelope (completely separate from Bitchat).
 *
 * Pure Java 17 implementation for Android & Windows parity.
 * Uses magic header "PLM1" (0x50, 0x4C, 0x4D, 0x31) so native packets can never be
 * misclassified as Bitchat wire frames.
 */
public final class PeerLinkMeshPacket {
    public static final byte[] MAGIC = new byte[] { 'P', 'L', 'M', '1' };
    public static final int PROTOCOL_VERSION = 1;
    public static final int MAX_PACKET_BYTES = 16 * 1024;
    public static final int DEFAULT_TTL = 7;

    public enum MessageType {
        TEXT_MESSAGE(0x01),
        PRIVATE_MESSAGE(0x02),
        GROUP_MESSAGE(0x03),
        GROUP_INVITATION(0x04),
        GROUP_MEMBERSHIP_UPDATE(0x05),
        DELIVERY_ACK(0x10),
        READ_RECEIPT(0x11),
        TYPING_INDICATOR(0x12),
        ATTACHMENT_REFERENCE(0x20),
        FILE_TRANSFER_REQUEST(0x21),
        FILE_TRANSFER_STATUS(0x22),
        PEER_PRESENCE(0x30),
        CHANNEL_EVENT(0x31),
        MESSAGE_REACTION(0x32),
        MESSAGE_EDIT(0x33),
        MESSAGE_DELETE(0x34),
        SYSTEM_EVENT(0x3F);

        public final int code;

        MessageType(int code) {
            this.code = code;
        }

        public static MessageType fromCode(int code) {
            for (MessageType t : values()) {
                if (t.code == (code & 0xFF)) return t;
            }
            return null;
        }
    }

    public final int version;
    public final MessageType type;
    public final String messageId;
    public final String conversationId;
    public final String senderPeerId;
    public final String destinationPeerId; // empty for broadcast/public
    public final String groupId;           // empty when not a group message
    public final long createdAtMs;
    public final long expiresAtMs;
    public final int hopLimit;
    public final int ttl;
    public final byte[] payload;

    public PeerLinkMeshPacket(
        int version,
        MessageType type,
        String messageId,
        String conversationId,
        String senderPeerId,
        String destinationPeerId,
        String groupId,
        long createdAtMs,
        long expiresAtMs,
        int hopLimit,
        int ttl,
        byte[] payload
    ) {
        this.version = version;
        this.type = type;
        this.messageId = messageId != null && !messageId.isEmpty() ? messageId : UUID.randomUUID().toString();
        this.conversationId = conversationId == null ? "" : conversationId;
        this.senderPeerId = senderPeerId == null ? "" : senderPeerId;
        this.destinationPeerId = destinationPeerId == null ? "" : destinationPeerId;
        this.groupId = groupId == null ? "" : groupId;
        this.createdAtMs = createdAtMs;
        this.expiresAtMs = expiresAtMs;
        this.hopLimit = Math.max(0, Math.min(255, hopLimit));
        this.ttl = Math.max(0, Math.min(255, ttl));
        this.payload = payload == null ? new byte[0] : payload.clone();
    }

    public PeerLinkMeshPacket withTtl(int newTtl) {
        return new PeerLinkMeshPacket(
            version, type, messageId, conversationId, senderPeerId,
            destinationPeerId, groupId, createdAtMs, expiresAtMs,
            hopLimit, newTtl, payload
        );
    }

    public boolean isBroadcast() {
        return destinationPeerId.isEmpty() || "*".equals(destinationPeerId);
    }

    public byte[] encode() {
        byte[] msgIdB = messageId.getBytes(StandardCharsets.UTF_8);
        byte[] convIdB = conversationId.getBytes(StandardCharsets.UTF_8);
        byte[] senderB = senderPeerId.getBytes(StandardCharsets.UTF_8);
        byte[] destB = destinationPeerId.getBytes(StandardCharsets.UTF_8);
        byte[] groupB = groupId.getBytes(StandardCharsets.UTF_8);

        int size = 4 + 1 + 1 + 1 + 1 + 8 + 8
            + (2 + msgIdB.length)
            + (2 + convIdB.length)
            + (2 + senderB.length)
            + (2 + destB.length)
            + (2 + groupB.length)
            + (4 + payload.length);
        if (size > MAX_PACKET_BYTES) return null;

        ByteBuffer buf = ByteBuffer.allocate(size).order(ByteOrder.BIG_ENDIAN);
        buf.put(MAGIC);
        buf.put((byte) version);
        buf.put((byte) type.code);
        buf.put((byte) hopLimit);
        buf.put((byte) ttl);
        buf.putLong(createdAtMs);
        buf.putLong(expiresAtMs);
        putString(buf, msgIdB);
        putString(buf, convIdB);
        putString(buf, senderB);
        putString(buf, destB);
        putString(buf, groupB);
        buf.putInt(payload.length);
        buf.put(payload);
        return buf.array();
    }

    public static PeerLinkMeshPacket decode(byte[] raw) {
        if (raw == null || raw.length < 24 || raw.length > MAX_PACKET_BYTES) return null;
        if (raw[0] != MAGIC[0] || raw[1] != MAGIC[1] || raw[2] != MAGIC[2] || raw[3] != MAGIC[3]) {
            return null;
        }
        try {
            ByteBuffer buf = ByteBuffer.wrap(raw).order(ByteOrder.BIG_ENDIAN);
            buf.position(4);
            int version = buf.get() & 0xFF;
            if (version != PROTOCOL_VERSION) return null;
            MessageType type = MessageType.fromCode(buf.get() & 0xFF);
            if (type == null) return null;
            int hopLimit = buf.get() & 0xFF;
            int ttl = buf.get() & 0xFF;
            long createdAtMs = buf.getLong();
            long expiresAtMs = buf.getLong();
            String msgId = getString(buf);
            String convId = getString(buf);
            String sender = getString(buf);
            String dest = getString(buf);
            String group = getString(buf);
            if (msgId == null || convId == null || sender == null || dest == null || group == null) return null;
            if (buf.remaining() < 4) return null;
            int payloadLen = buf.getInt();
            if (payloadLen < 0 || payloadLen > buf.remaining()) return null;
            byte[] payload = new byte[payloadLen];
            buf.get(payload);
            return new PeerLinkMeshPacket(
                version, type, msgId, convId, sender, dest, group,
                createdAtMs, expiresAtMs, hopLimit, ttl, payload
            );
        } catch (Throwable t) {
            return null;
        }
    }

    private static void putString(ByteBuffer buf, byte[] bytes) {
        buf.putShort((short) bytes.length);
        buf.put(bytes);
    }

    private static String getString(ByteBuffer buf) {
        if (buf.remaining() < 2) return null;
        int len = buf.getShort() & 0xFFFF;
        if (len > buf.remaining()) return null;
        byte[] bytes = new byte[len];
        buf.get(bytes);
        return new String(bytes, StandardCharsets.UTF_8);
    }
}
