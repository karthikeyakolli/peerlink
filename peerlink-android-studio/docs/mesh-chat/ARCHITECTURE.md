# PeerLink Dual-Protocol Mesh Chat Architecture

## Overview

PeerLink integrates two strictly isolated offline messaging protocols inside one coordinated Android BLE runtime:

1. **PeerLink Native Mesh** (`PLM1` magic header, GATT Profile B `7E1A0001-5045-4552-4C49-4E4B-4D4553480001`)
2. **Bitchat Compatibility** (pinned upstream `permissionlesstech/bitchat-android` commit `6fee30a5fb504822a8f67d76892f181862b6659c`, MIT License, GATT Profile A `F47B5E2D-4A9E-4C5A-9B3F-8E1D2C3A4B5C`)

## Layers

| Layer | Implementation | Notes |
|---|---|---|
| Pure Java 17 Core (shared w/ Windows) | `org.peerlink.core.mesh.bitchat.*`, `nativeproto.*`, `router.*`, `store.*` | Zero Android imports; reusable by Windows |
| Android BLE Dual-GATT Runtime | `org.peerlink.app.mesh.UnifiedBleMeshRuntime` | Single scanner, advertiser, GATT server hosting both profiles |
| Background Service | `org.peerlink.app.mesh.MeshForegroundService` | `FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE` (separate from `dataSync`) |
| Flutter Bridge | `MeshBridge.kt` (`org.peerlink/mesh`, `org.peerlink/mesh_events`) ↔ `MeshChatService` | Real events only; zero simulated peers/receipts |
| Flutter UI | `lib/features/mesh/*` | Chat Home, Conversation, Nearby Peers, Mesh Radar, Settings |

## Security Boundaries

- Separate cryptographic identities: PeerLink Ed25519 identity remains unchanged; Bitchat uses an independent X25519 static keypair with peer ID = first 8 bytes of `SHA-256(noiseStaticPublicKey)`.
- Discovery is never treated as authentication or identity verification.
- Relays forward opaque frames using TTL decrement + bounded LRU duplicate suppression (`10,000` entries) and never decrypt private payloads.
- Existing high-bandwidth file transfer engine (`AndroidNodeFacade` / Wi-Fi Direct / LAN) remains untouched and is launched from chat attachments.
