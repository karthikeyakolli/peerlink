# Comprehensive Existing PeerLink Architecture & Implementation Audit

**Document ID:** `PEERLINK-RESEARCH-06`  
**Target Repository:** `https://github.com/karthikeyakolli/peerlink`  
**Scope:** Architectural baseline, core operations, native bridges, state engines, and platform parity  

---

## 1. Core Architectural Tenets & Mandatory Rules

PeerLink is engineered from the ground up as a decentralized, privacy-first, local-first cross-platform synchronization and transfer platform. Unlike cloud-dependent services or commercial ad-monetized utilities, PeerLink is strictly governed by 12 non-negotiable architectural mandates:

1. **Read Relevant Specs Before Coding:** All changes must comply with frozen specifications.
2. **Never Change Frozen Architecture Silently:** Foundational interfaces and state machines are immutable without ADR consensus.
3. **Work in One Vertical Slice at a Time:** Maintain isolation and verify end-to-end functionality.
4. **Mandatory Verification Before Completion:** No fabricated assertions; tests, builds, and logs must be executed and recorded.
5. **Rule 5 Compliance (Strict Data Sovereignity):** Normal user file content NEVER touches Supabase or external servers. Transfers and storage are strictly local peer-to-peer.
6. **Rule 6 (Zero-Trust Discovery):** Discovery does not equal trust. All peers require explicit cryptographic authentication.
7. **Rule 7 (No Timestamp Truth):** Timestamps are never used as authoritative sync truth; causal vector clocks and version vectors dictate causality.
8. **Rule 8 (No Watcher Truth):** Filesystem watcher events are treated as hints, not absolute truth. Full filesystem scans and hash checks verify actual disk state.
9. **Rule 9 (No Blind Replay):** Destructive operations (e.g. deletions) are never blindly replayed after network partitions.
10. **Rule 10 (No Auto-Execution):** Received files are NEVER automatically executed.
11. **Rule 11 (AI Containment):** AI has zero authority over identity, trust, encryption, sync truth, authorization, or execution.
12. **Rule 12 (Localhost Zero-Trust):** Localhost connections require the same cryptographic authentication as remote connections.

---

## 2. The Five Frozen Core Operations

```mermaid
graph TD
    subgraph PeerLink Core Engine
        SEND[1. SEND Operation]
        ACCESS[2. ACCESS Operation]
        SYNC[3. SYNC Operation]
        BACKUP[4. BACKUP Operation]
        CONNECT[5. CONNECT Operation]
    end

    SEND -->|P2P Chunked Stream| Socket[Encrypted TLS Socket / WebRTC]
    ACCESS -->|Scoped Remote RPC| VFS[Virtual File System]
    SYNC -->|Causal Replication| Vector[Vector Clocks & Merkle Deltas]
    BACKUP -->|Point-in-Time Merkle| Vault[Local Storage Vault]
    CONNECT -->|Ed25519 & SAS| Trust[Trust & Pairing Engine]
```

### 2.1 SEND Operation
- **Scope:** Direct point-to-point transfer of single files, batches, or folder hierarchies.
- **Protocol:** Chunks (64KB to 256KB) with streaming SHA-256 verification.
- **Resilience:** Resumable chunk offsets; partial transfers stored with `.part` staging extensions until final hash validation completes.
- **Status:** Fully implemented in engine; recently enhanced with SHAREit-style `SendReceiveHero` and category-based `PeerLinkSendSelectView`.

### 2.2 ACCESS Operation
- **Scope:** Scoped remote file browsing and on-demand streaming without requiring full local replication.
- **Security:** Strict directory isolation; path traversal attempts (`../`) are intercepted and rejected at the protocol layer.
- **Storage Footprint:** Zero permanent local footprint unless explicitly pinned or downloaded by the user.

### 2.3 SYNC Operation
- **Scope:** Continuous bidirectional or unidirectional directory replication across trusted nodes.
- **Causality:** Version vectors and causal ordering resolve conflicts deterministically.
- **Safety Rails:** Mass-deletion protection (tombstone safety limit) prevents accidental whole-folder wiping.

### 2.4 BACKUP Operation
- **Scope:** Point-in-time Merkle tree snapshots of selected local folders.
- **Deduplication:** Block-level content-addressable storage ensures identical files or chunks across backups occupy space only once.
- **Restoration:** Safe non-destructive dry-run preview before restoring files.

### 2.5 CONNECT Operation
- **Scope:** Cryptographic node discovery, pairing, and mutual trust establishment.
- **Identity:** Ed25519 public key pairs generated per device node.
- **Pairing Channels:** Local subnet mDNS, BLE beaconing, Wi-Fi Direct, and visual QR code pairing with Short Authentication Strings (SAS).

---

## 3. Four-Tree Parity Architecture

The PeerLink codebase enforces a 100% byte-exact parity across four Flutter deployment targets:

1. **`windows/app/flutter`:** Canonical desktop target for Windows 10/11 (x64). Supports multi-pane layout, drag-and-drop, and system tray integration.
2. **`android/app/flutter`:** Native mobile build tree for Android (ARM64, ARMv7, x86_64).
3. **`peerlink-android-studio`:** Standalone Android Studio project mirror for native Gradle builds and Android APK compilation.
4. **`shared-source/canonical/flutter`:** Canonical shared source repository mirroring the active UI and core logic.

All four trees are validated with automated parity verification scripts, ensuring that UI components, models, and service bridges remain synchronized at **100.0%**.

---

## 4. UI/UX Shell & Navigation State

### 4.1 Root Shell (`peerlink_app.dart`)
The navigation shell (`MainNavigationShell`) coordinates a responsive multi-platform layout:
- **Mobile (< 720dp):** Bottom Navigation Bar with 4 primary destinations (Home, Devices, Activity, Settings).
- **Tablet / Desktop (>= 720dp):** Collapsible Left Navigation Rail with quick-action badges and persistent status indicators.

### 4.2 Complete 9-Destination Navigation Matrix
- Index 0: `HomeDashboard` (Hero Send/Receive, Options Grid, Recent Transfers, Storage KPI).
- Index 1 / 7: `SpacesScreen` (Sync and Backup Spaces management).
- Index 2: `DevicesScreen` (Trusted peers, active pairing requests, discovery radar).
- Index 3: `SharedHubScreen` (Scoped shared folders and remote access roots).
- Index 4: `TransferCenterScreen` (Active transfer queues, throughput speeds, session logs).
- Index 5: `ActivityScreen` (Audit log of all transfers, sync events, and connection handshakes).
- Index 6: `SettingsScreen` (Device identity, network preferences, storage paths, encryption keys).
- Index 8: `SearchScreen` (Global search across transfer history, trusted devices, and spaces).

### 4.3 Clean Vault & Recents Model
As established by architectural rule, generic device-wide file manager bloat (file explorers, disk cleaners, junk removers) has been completely eradicated. PeerLink displays only files obtained through PeerLink transfers in its Recents / Vault views, backed by native media viewers (photos, video playback, audio waveform preview, universal document viewer).
