# PeerLink Redesigned Information Architecture & Navigation Hierarchy

**Document ID:** `PEERLINK-RESEARCH-08`  
**Scope:** Complete Information Architecture, Route Map, Screen Hierarchy, and Modal Flows  

---

## 1. Information Architecture Overview

The redesigned PeerLink Information Architecture unifies the best elements of SHAREit's intuitive transfer flows with PeerLink's frozen five core operations (SEND, ACCESS, SYNC, BACKUP, CONNECT):

```mermaid
graph TD
    Root[PeerLink Application Shell] --> Home[1. Home Dashboard]
    Root --> Spaces[2. Spaces: Sync & Backup]
    Root --> Devices[3. Devices & Trust]
    Root --> SharedHub[4. Shared Hub: Access]
    Root --> Transfers[5. Transfer Center]
    Root --> Activity[6. Activity & Audit]
    Root --> Settings[7. Settings & Security]

    subgraph Home Dashboard Sub-Architecture
        Home --> HeroSend[Send Hero -> Category Picker -> Radar -> Transfer]
        Home --> HeroReceive[Receive Hero -> Hardware Guard -> Radar Beacon -> Transfer]
        Home --> GridOptions[6-Tile Spaced Options Grid]
        Home --> RecentsReel[Recent Received Vault Carousel]
        Home --> StorageKPI[Device Storage KPI Bar]
    end

    subgraph Transfer Options Modalities
        GridOptions --> OptPC[Connect PC: LAN / Hotspot / Desktop Client]
        GridOptions --> OptWeb[WebShare: Local Zero-Install HTTP Portal]
        GridOptions --> OptGroup[Group Share: 1-to-Many Multi-Client]
        GridOptions --> OptClone[Phone Clone: Full Device Migration Wizard]
        GridOptions --> OptQR[Scan QR: Optical Pair & Instant Connect]
        GridOptions --> OptRadar[Nearby Radar: Orbital Sonar Discovery]
    end

    subgraph Spaces Sub-Architecture
        Spaces --> SyncSpaces[Sync Spaces: Continuous Replication]
        Spaces --> BackupSpaces[Backup Spaces: Merkle Snapshots]
    end

    subgraph Devices Sub-Architecture
        Devices --> TrustedPeers[Trusted Peer Nodes]
        Devices --> PairingRequests[Pairing Requests & SAS Codes]
        Devices --> DeviceIdentity[This Device Identity & Keypair]
    end
```

---

## 2. Complete Screen Navigation Route Map

| Route Name | Widget Class | Screen Purpose | Parent / Entry Point |
| :--- | :--- | :--- | :--- |
| `/` | `MainNavigationShell` | Adaptive shell (Bottom nav on mobile, rail on desktop) | Application launch |
| `/home` | `HomeDashboard` | Primary launch pad: Hero, Options Grid, Recents, Storage | Bottom Nav Tab 0 |
| `/send/select` | `PeerLinkSendSelectView` | Multi-category asset picker (Apps, Photos, Videos, Audio, Docs, Files) | Home -> [SEND] |
| `/send/radar` | `SendRadarScreen` | Orbital sonar discovery of nearby receiving devices | Send Select -> [SEND (N)] |
| `/receive/radar` | `ReceiveRadarScreen` | Radar beaconing, proactive hardware banner, pairing QR sheet | Home -> [RECEIVE] |
| `/qr/scan` | `QRScanView` | High-speed optical QR code scanner and token handshake | Home -> Scan QR / Radar |
| `/transfer/active` | `TransferCenterScreen` | Real-time transfer monitor, throughput speedometer, file queue | Handshake confirmed |
| `/transfer/history`| `TransferCenterScreen` | History of completed sessions, file details, retry failed | Home / Transfers Tab |
| `/channels/pc` | `ConnectPCScreen` | Desktop pairing via mDNS, LAN IP, or desktop QR | Home -> Connect PC |
| `/channels/webshare`| `WebShareScreen` | In-app HTTP server status, URL display, active clients | Home -> WebShare |
| `/channels/group` | `GroupShareScreen` | 1-to-many SoftAP coordination and batch broadcast | Home -> Group Share |
| `/channels/clone` | `PhoneCloneScreen` | Full migration wizard (Old Phone -> New Phone) | Home -> Phone Clone |
| `/spaces` | `SpacesScreen` | Causal Sync Folders and Merkle Backup Snapshots | Bottom Nav Tab 1 |
| `/devices` | `DevicesScreen` | Device pairing, trust authorization, Ed25519 fingerprints | Bottom Nav Tab 2 |
| `/shared` | `SharedHubScreen` | Scoped remote folder access and virtual mount points | Bottom Nav Tab 3 |
| `/activity` | `ActivityScreen` | Append-only audit log of sync, transfers, and security events | Bottom Nav Tab 4 |
| `/settings` | `SettingsScreen` | Cryptographic keys, storage paths, network toggles | Bottom Nav Tab 5 |

---

## 3. Responsive Adaptability Rules

### 3.1 Mobile Viewport (< 720dp)
- Bottom Navigation Bar with 4 primary icons: Home, Devices, Transfers, Settings.
- Quick access to Spaces, Shared Hub, and Activity via Home Dashboard cards or header shortcuts.
- Full-screen modal sheets for Send File Selection, Radar Discovery, and Active Transfers.

### 3.2 Desktop / Tablet Viewport (>= 720dp)
- Persistent Left Navigation Rail (width: 72dp collapsed, 240dp expanded).
- Multi-pane master-detail layout:
  - Left pane: Device list, transfer queue, or category tree.
  - Right pane: Active transfer throughput, file inspection, media preview, or remote directory contents.
- Drag-and-drop target zone across the entire viewport for instant sending.
