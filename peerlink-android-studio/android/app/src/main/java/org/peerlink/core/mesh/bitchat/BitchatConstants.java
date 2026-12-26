package org.peerlink.core.mesh.bitchat;

/**
 * Protocol constants verified against permissionlesstech/bitchat-android
 * pinned commit 6fee30a5fb504822a8f67d76892f181862b6659c (MIT License).
 *
 * Pure Java 17 (no Android framework imports) for Windows & Android sharing.
 */
public final class BitchatConstants {
    private BitchatConstants() {}

    // GATT Profile A (Bitchat interoperability)
    public static final String GATT_SERVICE_UUID = "F47B5E2D-4A9E-4C5A-9B3F-8E1D2C3A4B5C";
    public static final String GATT_CHARACTERISTIC_UUID = "A1B2C3D4-E5F6-4A5B-8C9D-0E1F2A3B4C5D";
    public static final String CCCD_UUID = "00002902-0000-1000-8000-00805f9b34fb";

    // Packet header & field sizes
    public static final int HEADER_SIZE_V1 = 14;
    public static final int HEADER_SIZE_V2 = 16;
    public static final int SENDER_ID_SIZE = 8;
    public static final int RECIPIENT_ID_SIZE = 8;
    public static final int SIGNATURE_SIZE = 64;

    // Broadcast recipient (8 bytes of 0xFF)
    public static final byte[] BROADCAST_RECIPIENT = new byte[] {
        (byte) 0xFF, (byte) 0xFF, (byte) 0xFF, (byte) 0xFF,
        (byte) 0xFF, (byte) 0xFF, (byte) 0xFF, (byte) 0xFF
    };

    // Header flags
    public static final int FLAG_HAS_RECIPIENT = 0x01;
    public static final int FLAG_HAS_SIGNATURE = 0x02;
    public static final int FLAG_IS_COMPRESSED = 0x04;
    public static final int FLAG_HAS_ROUTE = 0x08;
    public static final int FLAG_IS_SYNC_REPLY = 0x10;

    // Message types (unsigned byte values)
    public static final int TYPE_ANNOUNCE = 0x01;
    public static final int TYPE_MESSAGE = 0x02;
    public static final int TYPE_LEAVE = 0x03;
    public static final int TYPE_NOISE_HANDSHAKE = 0x10;
    public static final int TYPE_NOISE_ENCRYPTED = 0x11;
    public static final int TYPE_FRAGMENT = 0x20;
    public static final int TYPE_REQUEST_SYNC = 0x21;
    public static final int TYPE_FILE_TRANSFER = 0x22;
    public static final int TYPE_BOARD_POST = 0x23;
    public static final int TYPE_GROUP_MESSAGE = 0x25;
    public static final int TYPE_NOSTR_CARRIER = 0x28;
    public static final int TYPE_VOICE_FRAME = 0x29;
    public static final int TYPE_VIDEO_FRAME = 0x2D;

    // Routing TTL defaults
    public static final int MESSAGE_TTL_HOPS = 7;
    public static final int SYNC_TTL_HOPS = 0;
    public static final int LIVE_VIDEO_TTL_HOPS = 1;

    // Compression & payload limits
    public static final int COMPRESSION_THRESHOLD_BYTES = 100;
    public static final int MAX_PAYLOAD_LENGTH = 10_485_760;
    public static final int MAX_DEFLATE_RATIO = 100;
    public static final int MAX_FILE_TRANSFER_DEFLATE_RATIO = 10;

    // Fragmentation limits
    public static final int FRAGMENT_SIZE_THRESHOLD = 512;
    public static final int MAX_FRAGMENT_SIZE = 469;
    public static final int FRAGMENT_HEADER_SIZE = 13;
    public static final long FRAGMENT_TIMEOUT_MS = 30_000L;
    public static final long MAX_ASSEMBLY_LIFETIME_MS = 5 * 60_000L;
    public static final int MAX_FRAGMENTS_PRIVATE_MEDIA = 256;
    public static final int MAX_REASSEMBLY_FRAGMENTS = 10_000;
    public static final int MAX_FRAGMENT_TOTAL_BYTES = 1_182_156;
    public static final int MAX_ACTIVE_FRAGMENT_SETS = 64;
    public static final long MAX_GLOBAL_FRAGMENT_TOTAL_BYTES = 4L * 1_048_576L;
    public static final int FRAGMENT_MAP_ENTRY_OVERHEAD_BYTES = 64;

    // Noise XX protocol constants
    public static final String NOISE_PROTOCOL_NAME = "Noise_XX_25519_ChaChaPoly_SHA256";
    public static final int NOISE_XX_MSG1_SIZE = 32;
    public static final int NOISE_XX_MSG2_SIZE = 96;
    public static final int NOISE_XX_MSG3_SIZE = 48;
    public static final int NOISE_NONCE_PREFIX_SIZE = 4;
    public static final int NOISE_REPLAY_WINDOW_SIZE = 1024;
    public static final int NOISE_REPLAY_WINDOW_BYTES = NOISE_REPLAY_WINDOW_SIZE / 8;
    public static final long NOISE_REKEY_TIME_LIMIT_MS = 3_600_000L;
    public static final long NOISE_REKEY_MESSAGE_LIMIT = 10_000L;

    // Security & dedup
    public static final int MAX_PROCESSED_MESSAGES = 10_000;
    public static final long OUTBOX_TTL_MS = 86_400_000L;
    public static final int OUTBOX_MAX_PER_PEER = 100;
    public static final int OUTBOX_MAX_TOTAL = 1_000;
    public static final int OUTBOX_MAX_ATTEMPTS = 8;

    public static String messageTypeName(int type) {
        return switch (type & 0xFF) {
            case TYPE_ANNOUNCE -> "ANNOUNCE";
            case TYPE_MESSAGE -> "MESSAGE";
            case TYPE_LEAVE -> "LEAVE";
            case TYPE_NOISE_HANDSHAKE -> "NOISE_HANDSHAKE";
            case TYPE_NOISE_ENCRYPTED -> "NOISE_ENCRYPTED";
            case TYPE_FRAGMENT -> "FRAGMENT";
            case TYPE_REQUEST_SYNC -> "REQUEST_SYNC";
            case TYPE_FILE_TRANSFER -> "FILE_TRANSFER";
            case TYPE_BOARD_POST -> "BOARD_POST";
            case TYPE_GROUP_MESSAGE -> "GROUP_MESSAGE";
            case TYPE_NOSTR_CARRIER -> "NOSTR_CARRIER";
            case TYPE_VOICE_FRAME -> "VOICE_FRAME";
            case TYPE_VIDEO_FRAME -> "VIDEO_FRAME";
            default -> String.format("UNKNOWN_0x%02X", type & 0xFF);
        };
    }

    public static int maxPayloadBytesForType(int type) {
        return switch (type & 0xFF) {
            case TYPE_ANNOUNCE, TYPE_LEAVE, TYPE_NOISE_HANDSHAKE -> 4_096;
            case TYPE_FILE_TRANSFER -> 1_179_760;
            default -> MAX_PAYLOAD_LENGTH;
        };
    }

    public static int maxDeflateRatioForType(int type) {
        return (type & 0xFF) == TYPE_FILE_TRANSFER
            ? MAX_FILE_TRANSFER_DEFLATE_RATIO
            : MAX_DEFLATE_RATIO;
    }
}
