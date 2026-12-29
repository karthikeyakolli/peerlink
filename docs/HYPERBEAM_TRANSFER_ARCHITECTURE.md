# PeerLink HyperBeam — Unified High-Speed Offline Transfer Architecture

## Mission
Combine all PeerLink transports behind a single automatic **Control Plane + Multi-Path Data Plane + No-Internet Fallback Ladder**, delivering maximum real-world throughput across Android, Windows, and browser-based devices (iOS, macOS, Linux, Smart TV) with zero internet requirement.

## Fallback Ladder (Fastest Verified Link First)
1. **Tier 1 — Wired USB Direct / RNDIS** (`rndis0` / `usb0` / USB Ethernet): `~30–40 MB/s` (USB 2.0) / `~150–350 MB/s` (USB 3.x)
2. **Tier 2 — Direct 5 GHz Wi-Fi P2P (No Router / No Internet)**:
   - Android ↔ Android: `WifiP2pConfig.GROUP_OWNER_BAND_5GHZ` (API 29+)
   - Windows ↔ Android: Windows Mobile Hotspot (`NetworkOperatorTetheringManager`)
   - Credentials exchanged out-of-band via BLE/BT RFCOMM or QR code
   - Throughput: `~50–150 MB/s`
3. **Tier 3 — Shared Offline LAN**: mDNS (`_peerlink._tcp`) + UDP `:45824` + TCP `:8765` (`~25–100 MB/s`)
4. **Tier 4 — Zero-Install Local HTTP (`Web Beam` / `PeerRoom`)**: Token-gated HTTP `206 Partial Content` Range streaming (`~25–100 MB/s`, universal browser support)
5. **Tier 5 — Bluetooth Classic RFCOMM**: Control bootstrap, chat, encrypted voice/PTT, tiny payloads `< 2 MB` (`~0.15–0.25 MB/s`)

## `PLHB/1` Wire Protocol Frame (16-Byte Big-Endian Header)
| Offset | Size | Field |
| ---: | ---: | :--- |
| `0` | `2` | Magic `0x50 0x4C` (`"PL"`) |
| `2` | `1` | Version `0x01` |
| `3` | `1` | `FrameType` (`0x01 HELLO`, `0x02 MANIFEST`, `0x03 ACCEPT`, `0x04 CHUNK_DATA`, `0x05 CHUNK_ACK`, `0x06 CANCEL_FILE`, `0x07 CANCEL_ALL`, `0x08 LINK_PROBE`, `0x09 COMPLETE`) |
| `4` | `4` | `PayloadLength` (`uint32`) |
| `8` | `8` | `Nonce/Counter` (`uint64`) |
| `16` | `N` | Payload (+ 16B AES-256-GCM auth tag on encrypted frames) |

## Socket & I/O Tuning Targets
- `TCP_NODELAY = true`
- `SO_SNDBUF = SO_RCVBUF = 4 * 1024 * 1024` (4 MB)
- Adaptive chunk size: `256 KB` (`< 4 MB`), `2 MB` (`4–500 MB`), `4 MB` (`> 500 MB`)
- Parallel workers: `4–8` sockets drawing from a single work-stealing chunk queue
- Crash-safe `<name>.part` + 1-bit-per-chunk `.resume` bitmask
- Smart compression: skip pre-compressed media/archives; LZ4 only when sample shrinks `> 15%`
- Security invariants: Discovery ≠ Trust (Rule #6), per-session AES-256-GCM (HKDF-SHA256), path traversal rejected, never auto-execute received files (Rule #10).
