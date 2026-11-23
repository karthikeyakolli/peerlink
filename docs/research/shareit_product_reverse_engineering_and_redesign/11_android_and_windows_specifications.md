# Platform-Specific Implementation Specifications: Android vs. Windows

**Document ID:** `PEERLINK-RESEARCH-11`  
**Scope:** Deep OS-level integration requirements, permissions, hardware bridges, and platform divergence  

---

## 1. Android-Specific Platform Architecture

```mermaid
graph TD
    subgraph Android Native Subsystem
        FG[Foreground Service: DATA_SYNC]
        WFD[WifiP2pManager: Wi-Fi Direct]
        BLE[BluetoothLeScanner: BLE Beacons]
        SAF[Storage Access Framework / MediaStore]
        CAM[CameraX: QR Optical Viewfinder]
        HOT[LocalOnlyHotspotReservation: SoftAP]
    end

    FG -->|Wakelock & Notification| LifeCycle[Uninterrupted Transfers]
    WFD -->|P2P Group Owner / Client| Sockets[Encrypted TCP Sockets]
    BLE -->|Fast Discovery| Sockets
    SAF -->|Zero-Copy I/O| Sockets
    CAM -->|Decodes Token| Sockets
    HOT -->|Fallback AP| Sockets
```

### 1.1 Storage Access & Media Security (Android 10 - 15)
- **MediaStore Integration:** Uses `MediaStore.Images`, `MediaStore.Video`, and `MediaStore.Audio` for fast category indexing without requesting dangerous broad storage permissions.
- **Photo Picker Standard:** On Android 13+ (API 33+), leverages system Photo Picker (`ACTION_PICK_IMAGES`), eliminating all storage permission popups for photo/video sharing.
- **Document & Folder Export:** Received files are written directly into standard public directories (`Download/PeerLink/` or `Documents/PeerLink/`) via SAF content URIs, guaranteeing user accessibility from third-party file viewers.
- **Clean Vault Rule:** Normal user file content NEVER leaves local device storage. PeerLink displays only PeerLink-received assets in its Recents reel.

### 1.2 Foreground Service & Battery Optimization
- **Foreground Service Type:** Declares `android:foregroundServiceType="dataSync"` in `AndroidManifest.xml`.
- **Ongoing Notification:** Displays persistent notification with real-time transfer progress, current throughput (`34.5 MB/s`), and interactive "Cancel" button.
- **Power Management:** Acquires a partial wake lock (`PowerManager.PARTIAL_WAKE_LOCK`) and Wi-Fi lock (`WifiManager.WIFI_MODE_FULL_HIGH_PERF`) during active transfers, preventing OEM aggressive battery savers from terminating connections mid-stream.

### 1.3 Wi-Fi Direct & SoftAP Hotspot
- **Wi-Fi Direct (`WifiP2pManager`):** Requests `NEARBY_WIFI_DEVICES` with `neverForLocation` flag on Android 13+, preserving user privacy while enabling zero-data P2P throughput.
- **SoftAP Hotspot (`startLocalOnlyHotspot`):** When Wi-Fi Direct fails, activates Android's sandboxed local-only hotspot, publishing credentials via dynamic QR code.

---

## 2. Windows-Specific Platform Architecture

```mermaid
graph TD
    subgraph Windows Native Subsystem
        WLAN[Windows Native Wi-Fi API: WlanApi.dll]
        MDNS[mDNS / DNS-SD Subsystem: 224.0.0.251]
        TRAY[Windows System Tray & Notification Area]
        SHELL[Shell Drag-and-Drop Handler]
        FW[Windows Defender Firewall Integration]
        VFS[Win32 Direct File I/O: CreateFileW]
    end

    MDNS -->|Subnet Peer Discovery| Net[Network Engine]
    WLAN -->|Direct AP Connection| Net
    SHELL -->|Drop Files on Window| Send[PeerLink Send Pipeline]
    VFS -->|Overlapped I/O High Performance| Net
    TRAY -->|Minimize to Background| Service[Background Node]
    FW -->|Port 55283 / 5353 Inbound| Net
```

### 2.1 Multi-Column Adaptive Desktop UI
- **Left Navigation Rail:** Permanent vertical sidebar (`width: 72dp` or `240dp`) featuring quick icons for Home, Spaces, Devices, Shared Hub, Transfers, and Settings.
- **Master-Detail Multi-Pane Layout:**
  - Column 1: Categories or active devices list.
  - Column 2: File explorer grid or transfer queue.
  - Column 3: Detailed inspector pane with SHA-256 verification, file properties, and playback preview.
- **Drag-and-Drop Desktop Target:**
  - Entire application window acts as an active drag-and-drop listener (`desktop_drop` Flutter plugin).
  - Dragging files or folders directly into the window triggers the Send Target Modal with instant peer selection.

### 2.2 System Tray & Background Daemon
- **System Tray Integration:** When minimized, PeerLink docks to the Windows Taskbar Notification Area with an interactive context menu ("Open PeerLink", "Recent Transfers", "Pause Sync", "Exit").
- **Firewall & Socket Binding:**
  - Automatically registers Windows Defender Firewall rules for incoming TCP `55283` (PeerLink P2P stream) and UDP `5353` (mDNS multicast).
  - High-performance overlapped Win32 I/O (`FILE_FLAG_OVERLAPPED`) enables disk writes exceeding 80 MB/s on NVMe drives.

---

## 3. Platform Parity Matrix: Android vs. Windows

| Functional Area | Android Implementation | Windows Implementation | Shared Abstraction Layer |
| :--- | :--- | :--- | :--- |
| **P2P Socket Engine** | Java/Kotlin SocketChannel | WinSock2 TCP Socket | `Dart:io` RawSecureServerSocket (TLS 1.3) |
| **Peer Discovery** | Wi-Fi Direct + BLE Beacon | mDNS (`_peerlink._tcp`) + LAN scan | `DiscoveryService` interface |
| **File Selection** | SAF / MediaStore / Photo Picker | Win32 Common File Dialog / Drag-and-Drop | `FilePickerService` interface |
| **Background Continuity**| Android Foreground Service | Windows System Tray Background Loop | `BackgroundTransferCoordinator` |
| **Optical Handshake** | CameraX Viewfinder / BarcodeScanner | WebCam Viewfinder / External Scanner | `QRScannerBridge` |
| **Storage Destination** | `Download/PeerLink/` (Scoped) | `C:\Users\<User>\Downloads\PeerLink\` | `StorageDirectoryProvider` |
