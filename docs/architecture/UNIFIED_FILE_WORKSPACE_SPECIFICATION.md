# PeerLink Work Part B — Unified File Workspace Architecture & UI/UX Specification

**Document Version:** 2.0.0-PROD  
**Status:** Approved Architecture — Design & Implementation Specification  
**Platforms:** Windows Desktop (x64) & Android Mobile (ARM64/v7a/x86)  
**Authority:** `AGENTS.md`, Frozen Protocol Contracts, PeerLink P2P Security Model  

---

## 1. Executive Mission & System Architecture

PeerLink Work Part B establishes a **Unified File Workspace** uniting local storage management, nearby peer device interaction, contextual sharing, high-speed P2P transfers, and immutable activity auditing into one coherent, multi-platform application.

### Non-Negotiable Semantic Rules
In strict conformance with PeerLink's core identity, all resources and operations maintain absolute semantic boundaries:
1. **OBJECT**: What is being handled (File, Directory, Staged Item, Stream).
2. **PEER**: Who is involved (Local Host, Discovered Peer, Trusted Peer, Anonymous Web Client).
3. **OPERATION**: What is being done:
   - **SEND**: Copy an object once to another device (creates an independent received copy with SHA-256 receipt).
   - **ACCESS**: Authorized remote use or on-demand streaming (does not download or duplicate files).
   - **SYNC**: Maintain convergent replicas across devices (state-vector driven, explicit sync relationship).
   - **BACKUP**: Preserve protected historical copies for recovery (immutable, distinct recovery workflow).
   - **CONNECT**: Establish a secure network relationship (zero-trust cryptographic pairing).

---

## 2. Navigation Taxonomy & Structural Trees

### 2.1 Seven Core Workspace Destinations
1. **Home** (`/home`): Central dashboard, storage meters, recent activity, quick-access stashes, active transfer pill, and nearby radar.
2. **Files** (`/files`): Local files, PeerLink Vault, system drives, media categories, file viewer, EXIF/metadata inspector.
3. **Devices** (`/devices`): Nearby device discovery, trusted device pairing, remote device inspection, and on-demand remote browsing.
4. **Shared** (`/shared`): Unified sharing hub divided into *Shared With Me* (inbound accessible) and *Shared By Me* (outbound shared), with granular token/permission controls.
5. **Transfers** (`/transfers`): Dedicated transfer center displaying active, queued, and historical P2P transfers, throughput telemetry, and 1 MB chunk bitmasks.
6. **Activity** (`/activity`): Tamper-evident operation journal, security quarantine alerts, and audit search.
7. **Settings** (`/settings`): Storage roots, network ports, bandwidth limits, cryptographic key management, and Rule 11 guard.

### 2.2 Complete Navigation Hierarchy (Mermaid)

```mermaid
graph TD
    Root["PeerLink Application Root"]
    
    Root --> DeskNav["Windows Desktop Shell (>= 960dp)"]
    Root --> MobNav["Android Mobile Shell (< 600dp)"]
    
    DeskNav --> DeskSide["Collapsible Navigation Rail (Expanded: 240px | Compact: 68px)"]
    DeskSide --> D1["1. Home Dashboard"]
    DeskSide --> D2["2. Files Workspace (Multi-Tab & Dual-Pane)"]
    DeskSide --> D3["3. Device Manager"]
    DeskSide --> D4["4. Shared Hub (Inbound / Outbound)"]
    DeskSide --> D5["5. Transfer Center (Live Telemetry)"]
    DeskSide --> D6["6. Activity Journal"]
    DeskSide --> D7["7. Settings & Security"]
    
    MobNav --> MobBottom["5-Tab Ergonomic Bottom Navigation Bar"]
    MobNav --> MobAppBar["Adaptive Header (Omni-Search, Activity, Overflow Menu)"]
    
    MobBottom --> M1["1. Home"]
    MobBottom --> M2["2. Files"]
    MobBottom --> M3["3. Devices"]
    MobBottom --> M4["4. Shared"]
    MobBottom --> M5["5. Transfers"]
    
    MobAppBar --> MA1["Activity Log Sheet"]
    MobAppBar --> MA2["Settings & Security Page"]
    MobAppBar --> MA3["QR Scanner & Pairing Modal"]
    
    D2 --> D2_Local["Local Storage & Categories"]
    D2 --> D2_Dual["Dual-Pane Split Browser"]
    D2 --> D2_Insp["Docked Metadata Inspector"]
    
    D3 --> D3_Radar["Nearby Discovery Radar"]
    D3 --> D3_Remote["Live Remote File Browser"]
    
    D4 --> D4_In["Shared With Me (Remote Stream)"]
    D4 --> D4_Out["Shared By Me (Access Grants)"]
    
    D5 --> D5_Bitmask["1 MB Chunk Bitmask Visualizer"]
    D5 --> D5_Bonding["Multi-Stream Channel Bonding"]
```

---

## 3. Windows Information Architecture

```
+---------------------------------------------------------------------------------------------------+
|  [Tabs: [Files: /Vault] [Remote: Pixel 8] [+] ]                              [_] [^] [X] (Window) |
+------------------+-------------------------------------------------------------+------------------+
| PEERLINK DESKTOP | [<-] [->] [^] Path: Vault > Projects > Release_v1 [Refresh] | Search (Ctrl+F)  |
+------------------+-------------------------------------------------------------+------------------+
| [=] Collapsible  | Toolbar: [+ New Folder] [^ Upload] [Beam Send] [Dual-Pane]  | VIEW: [=] [::] |
+------------------+-------------------------------------------------------------+------------------+
| WORKSPACE        | [ ] Name               Date Modified    Type      Size  Origin| INSPECTOR PANEL  |
| (•) Home         |-------------------------------------------------------------| (Width: 300px)   |
| ( ) Files        | [>] [Folder] Documents 2026-11-20 18:30  Folder    --    LOCAL | [Preview Thumb]  |
| ( ) Devices      | [ ] [Video] Demo.mp4   2026-11-20 17:15  Video MP4 1.2 GB LOCAL| Demo.mp4         |
| ( ) Shared       | [ ] [Image] Banner.png 2026-11-20 16:40  PNG Image 3.4 MB RCV_CP| 1.2 GB (1280 Chk)|
| ( ) Transfers (3)| [ ] [Data]  Ledger.csv 2026-11-20 14:10  CSV Sheet 120 KB SHARED| SHA-256: 8a9f... |
|                  |                                                             | Origin: Local    |
| SYSTEM           |                                                             | EXIF / Bitmask   |
| ( ) Activity     |                                                             | [Open] [Beam]    |
| ( ) Settings     |                                                             | [Properties]     |
+------------------+-------------------------------------------------------------+------------------+
| Storage: 45/256GB| Selected: 1 item (1.2 GB)             Transfer Engine: 42.4 MB/s (Bonded LAN)  |
+------------------+--------------------------------------------------------------------------------+
```

### Windows Desktop Features
1. **Collapsible Sidebar Rail**: Expanded (240px) shows labeled destinations, storage gauge, and active transfer badge; Compact (68px) shows tooltip-driven iconography.
2. **Multi-Tab File Browsing**: Native tabs allowing independent navigation paths (e.g., Tab 1: Local Vault, Tab 2: Remote Device `/sdcard/DCIM`, Tab 3: Shared Folder).
3. **Optional Dual-Pane Mode**: Split-screen left and right file trees with independent sorting and filtering. Dragging files between panes triggers seamless copy/move or P2P transfer.
4. **Docked Contextual Inspector**: Resizable panel (280px–420px) displaying high-fidelity preview thumbnail, metadata, SHA-256 hash, chunk verification status, and contextual actions.
5. **Command Toolbar & Breadcrumbs**: Interactive breadcrumbs with click-to-navigate path tokens, direct text editing, and quick action buttons.
6. **Desktop Keyboard Accelerators**:
   - `Ctrl + T`: New Tab, `Ctrl + W`: Close Tab, `Ctrl + Tab`: Cycle Tabs.
   - `Ctrl + Shift + D`: Toggle Dual-Pane Mode.
   - `Ctrl + I`: Toggle Inspector Panel.
   - `Ctrl + F`: Focus Search Bar.
   - `Space`: Quick Look Instant Preview.
   - `F2`: Inline Rename, `Del`: Soft Delete, `Shift + Del`: Secure Shred.
   - `Ctrl + Shift + S`: Contextual Share / Send Dialog.

---

## 4. Android Information Architecture

```
+-------------------------------------------------------+
|  PeerLink                       [Search] [Logs] [ ⋮ ]  |
+-------------------------------------------------------+
|  [Storage Scope: [•] Vault  [ ] Internal Device     ] |
+-------------------------------------------------------+
|  Categories:                                          |
|  [ [P] Photos ] [ [V] Videos ] [ [D] Docs ] [ [A] APK ]
+-------------------------------------------------------+
|  Recent Files                                [See All] |
|  [Item: Invoice_Nov.pdf   | 2.4 MB | Local Vault    ] |
|  [Item: Meeting_Audio.m4a | 14.1 MB| Received Copy  ] |
|  [Item: Site_Survey.mp4   | 88.5 MB| Shared Inbound ] |
+-------------------------------------------------------+
|  [ FAB: + Action (Scan / Import / Send Beam)        ] |
+-------------------------------------------------------+
|   (•)        📁         📱          🔗         ⚡     |
|   Home     Files     Devices     Shared    Transfers  |
+-------------------------------------------------------+
```

### Android Touch-First Features
1. **5 Ergonomic Bottom Destinations**:
   - `Home`: Dashboard with Quick Glance cards, active transfer pill, and nearby radar.
   - `Files`: Dedicated file manager with Storage Scope toggle (Vault vs Device) and Category tiles.
   - `Devices`: Nearby peer discovery sonar, paired device list, and live remote access launcher.
   - `Shared`: Segmented view for *Shared With Me* and *Shared By Me*.
   - `Transfers`: Active transfers list with real-time speed gauges and 1 MB chunk progress.
2. **Contextual Selection Action Bar (CAB)**:
   - Long-press triggers multi-select mode: Top app bar transforms into selection chrome showing selected count, `Select All`, `Send Beam`, `Copy/Move`, `Properties`, and `Delete`.
3. **Touch Gestures & Interactions**:
   - Pull-to-refresh on all storage and peer views.
   - Swipe actions: Swipe right to stage for sending; swipe left for properties sheet.
   - Bottom sheet modals for context menus, EXIF inspection, and transfer confirmations.
4. **Android OS Integration**:
   - Native file picker (`ACTION_OPEN_DOCUMENT`) and system share sheet target (`ACTION_SEND` / `ACTION_SEND_MULTIPLE`).
   - Ongoing system notifications for background transfers with pause/cancel actions.

---

## 5. Screen Inventory & Complete Specifications (All 20 Screens)

| # | Screen Name | Route | Entry Points (Windows & Android) | Primary Responsibility |
|---|---|---|---|---|
| 1 | **Home Dashboard** | `/home` | Windows Sidebar #1, Android Bottom Nav #1 | Workspace overview, storage usage, quick actions, active transfers |
| 2 | **Local File Browser** | `/files/browse` | Windows Sidebar #2, Android Bottom Nav #2 | Directory tree navigation, file listing, grid/list/details views |
| 3 | **Category Browser** | `/files/categories` | Quick chips on Files screen, Search filters | Filtered media views (Images, Videos, Audio, Docs, APKs) |
| 4 | **Search Results** | `/search` | Toolbar search bar (`Ctrl+F`), Mobile top AppBar search | Cross-workspace search across names, tags, hashes, and origins |
| 5 | **File Preview** | `/preview` | Double-click item, spacebar Quick Look, mobile tap | Hardware video player, image viewer, PDF render, CSV data table |
| 6 | **File Properties** | `/properties` | Inspector panel, right-click context menu, mobile bottom sheet | Size, dates, permissions, SHA-256 hash, EXIF metadata, origin badge |
| 7 | **Batch Operations** | `/files/batch` | Checkbox selection, drag select, mobile long-press CAB | Batch rename, compress, move, delete, and multi-file beam staging |
| 8 | **Folder Operations** | `/files/folder-ops` | Toolbar `+ New Folder`, folder context menu | Creation, renaming, permission rules, and storage breakdown |
| 9 | **Device Discovery** | `/devices/radar` | Devices tab #3, contextual share sheet | Radar sonar view, mDNS/BLE scans, manual IP pairing |
| 10 | **Device Details** | `/devices/details` | Tap paired device card | Trust level, public key fingerprint, capability flags, connection routes |
| 11 | **Remote File Browser** | `/devices/remote-fs` | Device card `Browse Files`, Desktop dual-pane remote target | On-demand remote browsing over secure peer session (no auto-download) |
| 12 | **Shared With Me** | `/shared/inbound` | Shared tab #4 (Tab 1), Desktop sidebar #4 | Inbound authorized resources, on-demand streaming without duplicating |
| 13 | **Shared By Me** | `/shared/outbound` | Shared tab #4 (Tab 2), Desktop sidebar #4 | Outbound hosted files/folders, active access grants, token tracking |
| 14 | **Permission Manager** | `/shared/permissions` | Shared item context menu `Manage Access` | Grant creation, Read vs Read/Write scopes, token revocation |
| 15 | **Send Workflow** | `/transfers/send` | Toolbar `Beam Send`, mobile FAB, context menu `Send` | Staging review, peer picker, bandwidth limits, cryptographic manifest |
| 16 | **Receive Workflow** | `/transfers/receive` | Incoming beam notification, Radar waiting mode | Trust check, quarantine gate, SHA-256 validation, destination routing |
| 17 | **Transfer Center** | `/transfers` | Windows Sidebar #5, Android Bottom Nav #5 | Live transfer list, active speed meters, historical transfers |
| 18 | **Transfer Details** | `/transfers/details` | Tap any transfer item in Transfer Center | 1 MB chunk bitmask visualizer, route diagnostics, resume/cancel |
| 19 | **Activity History** | `/activity` | Windows Sidebar #6, Mobile top-right log icon | Tamper-evident journal of Send, Access, Sync, Backup, Connect events |
| 20 | **Settings & Security** | `/settings` | Windows Sidebar #7, Mobile top-right menu | Storage roots, network ports, crypto identity, Rule 11 guard |

---

## 6. Resource Identity & State Design

To prevent confusion between distinct operations, every resource rendered in the workspace carries an explicit **Origin Badge**:

```
+-------------------------------------------------------------------------------------------+
| Origin Type     | Visual Badge         | Semantics & Ownership                            |
+-------------------------------------------------------------------------------------------+
| LOCAL           | [📁 LOCAL]           | Host storage item. Full local read/write/delete. |
| REMOTE          | [📱 REMOTE: Device]  | Lives on remote peer. Read-only on-demand view.   |
| SHARED_INBOUND  | [🔗 SHARED WITH ME]  | Remote resource authorized for host access.      |
| SHARED_OUTBOUND | [⬆️ SHARED BY ME]   | Local resource hosted for authorized peers.      |
| RECEIVED_COPY   | [⚡ RECEIVED COPY]   | Independent immutable copy received via SEND.    |
+-------------------------------------------------------------------------------------------+
```

### State Indicators
- **Verification Status**:
  - `VERIFIED_CLEAN` (Green Shield): Cryptographic SHA-256 validated against transfer manifest.
  - `QUARANTINED` (Red Shield): Failed canary check or corrupted checksum; held in isolation.
  - `STREAMING` (Blue Waves): Active real-time LAN media stream.
- **Transfer States**:
  - `PENDING_CONSENT`: Waiting for receiver approval.
  - `TRANSFERRING`: Active 1 MB chunk exchange with live bitmask progress.
  - `PAUSED`: Resumable bitmask state preserved on disk.
  - `COMPLETED`: SHA-256 verified, journal receipt written.
  - `FAILED`: Interrupted with retry capability.

---

## 7. Component Library & Design Tokens

### 7.1 Design Tokens (Strict Light-Mode Enforcement)
- **Background Tokens**:
  - Canvas / Scaffold: `#F8FAFC` (Slate-50)
  - Card / Surface: `#FFFFFF` (Pure White)
  - Sidebar / Header: `#FFFFFF` (Border: `#E2E8F0`)
  - Subdued Container: `#F1F5F9` (Slate-100)
- **Border & Dividers**:
  - Border Primary: `#E2E8F0` (1.0px solid)
  - Focus Ring: `#2563EB` (2.0px solid)
  - Zero glowing drop shadows (`boxShadow: null` everywhere).
- **Text Tokens**:
  - Heading / Title: `#0F172A` (Slate-900, Bold/W700)
  - Body Text: `#334155` (Slate-700, Regular/W400)
  - Muted / Caption: `#64748B` (Slate-500, Medium/W500)
- **Brand & Accent Tokens**:
  - PeerLink Primary: `#2563EB` (Blue-600)
  - Primary Hover: `#1D4ED8` (Blue-700)
  - Success / Clean: `#16A34A` (Green-600)
  - Warning / Quarantine: `#D97706` (Amber-600)
  - Danger / Error: `#DC2626` (Red-600)

### 7.2 File Type Indicators
- **Photos / Images**: `#2563EB` icon with thumbnail preview.
- **Videos**: `#7C3AED` (Purple) with duration pill.
- **Audio**: `#0D9488` (Teal) with waveform mini-indicator.
- **Documents / PDF**: `#E11D48` (Rose) with page count badge.
- **APKs / Executables**: `#059669` (Emerald) with version badge.
- **Archives / Zip**: `#D97706` (Amber) with item count badge.

---

## 8. Core User-Flow Diagrams (Mermaid)

### Flow 1: P2P Send Workflow with Manifest Validation

```mermaid
sequenceDiagram
    autonumber
    actor Sender as Sender (Host Device)
    participant Engine as PeerTransferEngine
    participant Proto as Protobuf Handshake
    actor Receiver as Receiver (Remote Peer)
    
    Sender->>Engine: Select files & tap "Beam Send"
    Engine->>Engine: Stage items & calculate per-file SHA-256
    Engine->>Proto: Send TransferOffer (Manifest with chunk count)
    Proto->>Receiver: Incoming Transfer Dialog (Origin & Hash)
    Receiver->>Proto: Consent Approved (ReceiverConsentMode = ALLOW)
    loop For each 1 MB Chunk
        Engine->>Proto: Send Chunk(offset, data, chunkSha256)
        Proto->>Receiver: Verify Chunk SHA-256 & write to staging
        Receiver-->>Proto: Acknowledge ChunkAck(success=true)
    end
    Engine->>Proto: TransferCommit()
    Receiver->>Receiver: Final Assembly & SHA-256 Whole-File Verification
    Receiver-->>Sender: TransferCompletedReceipt(status=SUCCESS)
    Sender->>Sender: Log to OperationJournal (Operation: SEND)
    Receiver->>Receiver: Log to OperationJournal (Operation: RECEIVE)
```

### Flow 2: On-Demand Remote File Browsing (ACCESS Semantics)

```mermaid
sequenceDiagram
    autonumber
    actor User as Host User
    participant RemoteClient as RemoteAccessClient
    participant Session as PeerSession
    participant RemoteServer as RemotePeerNode
    
    User->>RemoteClient: Open Device Card -> "Browse Files"
    RemoteClient->>Session: Request RemoteFolderQuery(path="/sdcard/Documents")
    Session->>RemoteServer: Verify AccessGrant & Path Sandbox
    RemoteServer-->>Session: Return RemoteFolderContents(List<RemoteItemMetadata>)
    Session-->>RemoteClient: Display files in Remote Browser with Origin [REMOTE]
    User->>RemoteClient: Tap "View Image / Stream Video"
    RemoteClient->>Session: Request ByteRangeStream(fileId, offset, length)
    Session-->>RemoteClient: Stream bytes directly to MediaTheater (0 disk duplication)
```

---

## 9. Responsive Behavior & Platform Adaptation

| Viewport Category | Width Range | Layout Strategy | Navigation Chrome | Detail Inspector |
|---|---|---|---|---|
| **Compact (Mobile)** | `< 600dp` | Single-column list / 2-column card grid | 5-Tab Bottom Navigation Bar | Modal Bottom Sheet on demand |
| **Medium (Tablet / Foldable)** | `600dp – 959dp` | 3-column card grid / Master-Detail split | Compact Navigation Rail (68px) | Slide-over drawer |
| **Expanded (Desktop)** | `>= 960dp` | Multi-pane / Data table with sortable columns | Full Sidebar (240px) + Multi-Tab Bar | Docked Resizable Right Panel (300px) |

---

## 10. Step-by-Step Implementation & Verification Plan

### Phase 1: Navigation Architecture Shell
- [ ] Task 1.1: Build `UnifiedWorkspaceShell` managing responsive transition between Desktop Navigation Rail (240px/68px) and Android 5-Tab Bottom Bar.
- [ ] Task 1.2: Integrate multi-tab browsing controller for Windows desktop.

### Phase 2: Design System & Origin Badges
- [ ] Task 2.1: Implement unified `ResourceOriginBadge` (`LOCAL`, `REMOTE`, `SHARED_IN`, `SHARED_OUT`, `RECEIVED_COPY`).
- [ ] Task 2.2: Implement flat light-mode cards, zero-boxShadow containers, and tokenized typography.

### Phase 3: Files & Dual-Pane Workspace
- [ ] Task 3.1: Reconstruct `FilesScreen` with multi-view switcher (Grid, Compact List, Data Table).
- [ ] Task 3.2: Implement `DesktopDualPaneWorkspace` with cross-pane drag-and-drop.
- [ ] Task 3.3: Implement docked `FileInspectorPanel` with EXIF and technical metadata.

### Phase 4: Shared Workspaces (Inbound & Outbound)
- [ ] Task 4.1: Build `SharedHubScreen` with segmented *Shared With Me* and *Shared By Me*.
- [ ] Task 4.2: Implement `PermissionManagementDialog` with token creation and instant revocation.

### Phase 5: Transfer Center & Bitmask Telemetry
- [ ] Task 5.1: Build `TransferCenterScreen` with active speed gauges, pause/resume, and queue reordering.
- [ ] Task 5.2: Implement `ChunkBitmaskVisualizer` rendering real-time 1 MB chunk receipt status.

### Phase 6: Device Discovery & Remote Browsing
- [ ] Task 6.1: Build `DevicesWorkspace` with live radar sonar and paired device cards.
- [ ] Task 6.2: Implement `RemoteFileBrowserScreen` strictly preserving ACCESS semantics (no auto-download).

### Phase 7: Activity Journal & Settings
- [ ] Task 7.1: Build `ActivityJournalScreen` with filterable tamper-evident records.
- [ ] Task 7.2: Build `SettingsWorkspace` with storage roots and Rule 11 guard.

### Phase 8: Verification & Release Packaging
- [ ] Task 8.1: Run full unit & widget test suite (`flutter test`).
- [ ] Task 8.2: Verify 100.0% cross-platform parity across all trees.
- [ ] Task 8.3: Build Android APK and Windows release package.
