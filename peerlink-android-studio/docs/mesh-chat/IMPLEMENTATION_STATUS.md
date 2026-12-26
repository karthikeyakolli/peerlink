# Implementation Status — Mesh Chat & Bitchat Interoperability

Pinned Bitchat reference: `permissionlesstech/bitchat-android` @ `6fee30a5fb504822a8f67d76892f181862b6659c` (MIT License, see `THIRD_PARTY_NOTICES.md`).

| Component | Status | Notes |
|---|---|---|
| Bitchat v1/v2 binary codec (`BitchatBinaryProtocol`) | Implemented + JUnit tested | Big-endian header, PKCS#7 padding, DEFLATE + bomb guard, `toBinaryForSigning()` (`ttl=0`) |
| Bitchat `IdentityAnnouncement` TLV + peer ID derivation | Implemented + JUnit tested | Preserves unknown TLVs (`0x04`, etc.), `SHA-256(noisePub)[0..8]` |
| `Noise_XX_25519_ChaChaPoly_SHA256` (`NoiseXXSession`) | Implemented + JUnit tested | BouncyCastle X25519/ChaCha20-Poly1305/SHA-256, 4B nonce prefix, 1024-bit replay window |
| `BitchatFragmentManager` | Implemented + JUnit tested | 13B header, 512/469 MTU caps, 4MB global budget, 64 active sets |
| Native `PeerLinkMeshPacket` (`PLM1`) | Implemented + JUnit tested | Separate magic header so Bitchat & native frames never collide |
| `MeshRouter` multi-hop relay & outbox | Implemented + JUnit tested | 10,000-entry LRU dedup, TTL decrement, bounded store-and-forward queue |
| `MeshMessageRepository` | Implemented | Thread-safe in-memory store with honest `QUEUED`/`SENT`/`DELIVERED`/`FAILED` states |
| `UnifiedBleMeshRuntime` (dual GATT Profile A + B) | Implemented, compiles | Real scanner/advertiser/GATT server/client; **physical BLE test pending** |
| `MeshForegroundService` (`connectedDevice`) | Implemented | Declared in `AndroidManifest.xml` |
| Flutter UI (Home, Conversation, Peers, Radar, Settings) | Implemented | Synced across all 4 Flutter trees |
| Persistent encrypted SQLite chat history / outbox | Pending next phase | Currently in-memory across app lifetime |
| Official Bitchat physical-device interop test | Pending hardware | No USB Android devices attached in this session |
| 3-device multi-hop physical relay test | Pending hardware | Requires 3 physical Android devices |
| Windows BLE transport adapter | Documented future phase | Pure Java 17 core already Android-free |
