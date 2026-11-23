# SHAREit Screen Inventory & Navigation Architecture

**Document ID:** `PEERLINK-RESEARCH-02`  
**Reference Target:** `com.lenovo.anyshare.gps` (v6.55.59_ud)  
**Scope:** Complete screen-by-screen technical catalog and navigation hierarchy  

---

## 1. Application Navigation Hierarchy

```mermaid
graph TD
    Splash[FlashActivity / Splash Screen] --> Home[Main Home Dashboard]
    
    subgraph Bottom Navigation
        Home --> TabHome[Home Tab]
        Home --> TabFiles[Files Tab]
        Home --> TabDiscover[Discover / Clean Tab]
        Home --> TabProfile[Me / Profile Tab]
    end

    subgraph Transfer Entry Points
        TabHome --> SendHero[Send Button Hero]
        TabHome --> ReceiveHero[Receive Button Hero]
        TabHome --> OptionsGrid[Quick Options Grid]
    end

    subgraph Sending Workflow
        SendHero --> SendSelect[ContentPagersActivity / File Selector]
        SendSelect --> SendRadar[Search / Radar Discovery Screen]
        SendRadar --> SendProgress[ShareActivity / Transfer Progress]
    end

    subgraph Receiving Workflow
        ReceiveHero --> ReceiveRadar[Receive Radar / Beaconing Screen]
        ReceiveRadar --> QRDisplay[QR Code Pairing Sheet]
        ReceiveRadar --> ReceiveProgress[ShareActivity / Transfer Progress]
    end

    subgraph Channel Destinations
        OptionsGrid --> ConnectPC[PCContentActivity / Connect to PC]
        OptionsGrid --> WebShare[WebShareActivity / Zero-Install Browser Share]
        OptionsGrid --> GroupShare[CooperationTransferActivity / Group Share]
        OptionsGrid --> PhoneClone[CloneActivity / Phone Clone Migration]
        OptionsGrid --> QRScan[QRScanActivity / Scan QR Code]
        OptionsGrid --> RadarView[Nearby Radar View]
    end

    SendProgress --> HistoryView[Transfer History / Session Summary]
    ReceiveProgress --> HistoryView
```

---

## 2. Exhaustive Screen-by-Screen Inventory

### Screen 01: Flash Splash Screen (`FlashActivity`)
- **Purpose:** Cold-start splash screen, initialization of multi-dex, local database, permission pre-flight check, and interstitial ad preload.
- **Layout Structure:** Full-screen portrait container with central app logo, tagline, and bottom branding.
- **Header Elements:** None (immersive full-screen mode).
- **Main Content:** App logo centered at $Y = 38\%$; animated progress spinner or smooth fade-in; version number at bottom footer.
- **Interactive Elements:** "Skip" button (top right, 32dp circular pill) appearing after 1.5s if an ad is rendered.
- **Navigation Destination:** Routes immediately to `MainActivity` upon warm start, or `PermissionGuideActivity` on fresh install.

---

### Screen 02: Main Home Dashboard (`MainActivity` -> `HomeFragment`)
- **Purpose:** Primary hub providing instant access to transfer modes, storage overview, channel options, and recent activity.
- **Layout Structure:** Sticky app bar + vertical scrollable viewport containing Hero, Options Grid, Recent Media, and Transfer Stats.
- **Header Elements:**
  - Left: Brand Avatar / Profile Icon (taps to `MeProfileActivity`).
  - Center: Search Bar / Quick Action Bar.
  - Right: QR Scanner Icon Button (launches camera scanner) + Notification Bell.
- **Main Content Components:**
  1. **Send / Receive Hero Banner:**
     - Left Half: Vibrant Electric Blue card (`#1D4ED8` to `#2563EB`) with upward angled arrow icon and bold label "SEND".
     - Right Half: Vibrant Emerald Green card (`#047857` to `#059669`) with downward angled arrow icon and bold label "RECEIVE".
     - Elevation: 4dp shadow with tactile spring press feedback (`transform: scale(0.97)`).
  2. **Transfer Options Spaced Grid (6-Tile Matrix):**
     - Tile 1: Connect PC (Laptop monitor icon, Indigo `#4F46E5`).
     - Tile 2: WebShare (Globe / browser icon, Cyan `#0891B2`).
     - Tile 3: Group Share (Users cluster icon, Purple `#9333EA`).
     - Tile 4: Phone Clone (Two rotating phones icon, Amber `#D97706`).
     - Tile 5: Scan QR (Viewfinder crosshair icon, Blue `#2563EB`).
     - Tile 6: Radar (Sonar pulse rings icon, Teal `#0D9488`).
  3. **Recent Transfers & Media Carousel:**
     - Horizontal card slider displaying files received within the last 72 hours.
     - Play/Open badges, file size chips, and quick-share action menu.
  4. **Device Storage KPI Bar:**
     - Segmented storage bar showing Used vs Free space (System, Media, Apps).
- **Empty States:** When no recent transfers exist, displays clean illustration: "No recent transfers. Tap Send to share with nearby devices."
- **Navigation Outcomes:**
  - Tap "SEND" $\to$ `ContentPagersActivity`.
  - Tap "RECEIVE" $\to$ `ReceiveRadarScreen`.
  - Tap any Grid Tile $\to$ respective channel bottom sheet / dedicated activity.

---

### Screen 03: File Selector & Category Pagers (`ContentPagersActivity`)
- **Purpose:** High-density, multi-category asset picker allowing users to assemble a multi-file, multi-type batch transfer.
- **Layout Structure:** Top category tab bar (horizontal scrollable) + full-height category viewpager + persistent floating bottom action dock.
- **Header Elements:**
  - Back Button: Navigates back to Home.
  - Title: "Select Files".
  - Right Actions: Search Filter icon + Multi-select All toggle.
- **Category Tabs:**
  1. **Apps:** Installed APKs list, system apps toggle, app icons, version, APK byte sizes.
  2. **Photos:** Grouped by date/month (Camera, Screenshots, WhatsApp, Downloads); thumbnail grid (3-4 columns).
  3. **Videos:** Video thumbnails with duration overlay badges (e.g. `12:45`) and resolution chips (1080p).
  4. **Music / Audio:** Audio track title, artist name, album art, duration, size, inline preview play button.
  5. **Documents:** Filter chips (PDF, DOCX, XLSX, PPTX, TXT); icon, page count, file size.
  6. **Files / Storage:** Scoped folder hierarchy traversal with breadcrumb navigation.
- **Interactive Element Details:**
  - Checkbox / Radio toggle on each asset: Top-right corner of thumbnail.
  - Tap on thumbnail: Full-screen media preview modal.
  - Long press: Multi-select drag trigger.
- **Persistent Bottom Selection Dock:**
  - Left: Selection summary counter chip (e.g. `Selected: 5 files (128.4 MB)`).
  - Center: Expandable preview drawer chevron.
  - Right: Large "SEND (5)" elevated primary action button (`#1D4ED8`).
- **Navigation Outcome:** Tapping "SEND" validates selection and transitions to `SendRadarScreen`.

---

### Screen 04: Sender Device Discovery & Radar Screen (`SendRadarScreen`)
- **Purpose:** Searches local Wi-Fi Direct and BLE bands for nearby receivers; displays targets as animated orbital nodes around a central radar beacon.
- **Layout Structure:** Dark/Light adaptive canvas with central pulsating sonar rings and floating device avatar nodes.
- **Header Elements:**
  - Cancel / Close Cross button (`X`) top left.
  - Header text: "Searching for receivers...".
  - Subtext: "Ensure recipient is on the Receive screen".
  - Right action: "Scan QR" button for optical fallback pairing.
- **Main Content:**
  - **Animated Radar Canvas:** 3 concentric circles expanding from center with continuous ripple animation.
  - **Self Node:** Center circle displaying current device avatar, device name, and Wi-Fi Direct status.
  - **Discovered Device Nodes:** Circular avatar badges orbiting the radar canvas, labeled with peer device name (e.g., "Pixel 8 Pro", "Windows-Office").
  - **Discovery Status Pill:** Displays hardware status ("Wi-Fi Active", "BLE Beaconing").
- **Interactive Outcomes:**
  - Tap on any Discovered Device Node: Initiates cryptographic handshake, freezes radar, displays "Connecting to [Device Name]...", and launches `ShareActivity`.
  - Tap "Scan QR": Opens camera scanner viewfinder.

---

### Screen 05: Receiver Radar & Beacon Screen (`ReceiveRadarScreen`)
- **Purpose:** Prepares receiver hardware (enables Wi-Fi Direct / Local Hotspot), broadcasts presence, and displays pairing QR code.
- **Layout Structure:** Central pulsating radar receiver orb + bottom drawer with QR code toggle and hardware readiness indicators.
- **Header Elements:**
  - Close button (`X`).
  - Status Title: "Ready to Receive".
  - Subtitle: "Waiting for sender to connect...".
- **Main Content:**
  - **Central Radar Orb:** Green beaconing rings radiating outwards (`#059669`).
  - **Device Identity Card:** Displaying device avatar, custom name, and IP address.
  - **Inline Hardware Access Banner:** Proactive status of Camera, Location, Wi-Fi Direct, and Storage permissions with "Grant" quick buttons.
  - **QR Code Viewfinder Sheet:** Expandable modal displaying generated pairing QR code containing connection credentials.
  - **Action Button:** "Scan Sender's QR" button at bottom for bidirectional connection.
- **Interactive Outcomes:** Incoming handshake prompts authorization modal; acceptance transitions immediately to `ShareActivity`.

---

### Screen 06: QR Code Optical Scanner (`QRScanActivity`)
- **Purpose:** Zero-configuration optical pairing fallback when multicast discovery or Wi-Fi Direct fails.
- **Layout Structure:** Camera viewfinder stream with square targeting reticle, corner alignment marks, and laser sweep animation.
- **Header Elements:**
  - Back arrow.
  - Flashlight toggle button (top right).
  - Help / Connection Guide button.
- **Main Content:**
  - Viewfinder with animated red/green scanning beam.
  - Guidance text below reticle: "Align QR code inside the frame to connect automatically".
  - Manual Connection Link: "Can't scan? Connect via Local LAN / Hotspot".
- **Outcome:** Detects JSON payload, extracts IP/port/Ed25519 public key, performs link establishment, and opens `ShareActivity`.

---

### Screen 07: Active Transfer Progress (`ShareActivity`)
- **Purpose:** Real-time transfer monitoring displaying current throughput, progress bars, file queues, and pause/cancel controls.
- **Layout Structure:** Fixed header with overall progress + scrollable list of individual file transfer items + bottom action toolbar.
- **Header Elements:**
  - Peer Device Info: Avatar, device model name, connection type badge ("Wi-Fi Direct", "5 GHz", "Speed: 38.2 MB/s").
  - Minimize / Background button: Docks transfer to system notification.
  - Cancel Session button: Confirmation dialog before aborting.
- **Main Content Components:**
  1. **Overall Progress Card:**
     - Circular or linear progress indicator (e.g., `68%`).
     - Cumulative data transferred (e.g., `1.2 GB / 1.8 GB`).
     - Real-time speedometer gauge (`34.5 MB/s`).
     - Estimated time remaining (e.g., `00:18 remaining`).
  2. **File Transfer Queue List:**
     - Each item displays thumbnail/icon, filename, file size, status icon (Completed checkmark, In-Progress spinner, Queued clock, Failed exclamation).
     - Inline progress bar per active file.
- **Contextual Actions:**
  - Tap on completed item: Instantly opens or plays media.
  - Tap on queued item: Pause or remove from batch.
- **Interactive Outcomes:** Upon completion of all items, transitions to Session Summary / Transfer History.

---

### Screen 08: Connect to PC (`PCMainActivity` / `PCContentActivity`)
- **Purpose:** Cross-platform transfer between mobile device and Windows/Mac desktop without requiring cable tethering.
- **Modes Supported:**
  1. **LAN Mode:** Both devices on same Wi-Fi network; desktop app broadcasts mDNS service.
  2. **Hotspot Mode:** Mobile creates hotspot; PC connects to mobile SSID.
  3. **QR Pairing:** Desktop app displays pairing QR on monitor; mobile scans it to link.
- **Features Exposed:** Bidirectional file dragging, shared clipboard, mobile photos gallery mirror on desktop.

---

### Screen 09: WebShare Zero-Install Server (`WebShareActivity`)
- **Purpose:** Distributes files to any device with a standard web browser (iOS, Linux, Android) without requiring client software.
- **Layout Structure:** Server initialization card + QR code + URL link + active client list.
- **Main Content:**
  - Hotspot SSID & Password (if in Hotspot mode).
  - Server URL banner: `http://192.168.43.1:52042` or `http://192.168.1.15:8080`.
  - Big QR code encoding the exact HTTP URL for instant mobile browser scanning.
  - Selected files preview tray.
  - Connected browser client badges.

---

### Screen 10: Phone Clone Migration Wizard (`CloneActivity`)
- **Purpose:** Full-device data migration from old phone to new phone.
- **Role Selection:** "I am Old Phone (Sender)" vs "I am New Phone (Receiver)".
- **Selectable Categories:** Contacts (vCard), SMS messages, Call history, Installed Apps (APKs), Photos, Videos, Documents, Downloads.
- **Progress Tracking:** Category-by-category transfer status, item counts, error logs.

---

### Screen 11: Group Share Coordination (`CooperationTransferActivity`)
- **Purpose:** One-to-many multicast/multi-unicast file distribution (e.g., one sender sharing an APK to 4 friends simultaneously).
- **Architecture:** Sender acts as SoftAP hub; up to 5 receivers connect simultaneously. Sender streams packets via parallel socket channels.

---

### Screen 12: Transfer History & Session Vault
- **Purpose:** Chronological record of all sent and received files, organized by session date and peer device.
- **Filter Chips:** "All", "Received", "Sent", "Photos", "Videos", "Documents", "Apps".
- **Item Actions:** Open, Share to other apps, View File Info (path, hash, timestamp), Re-send to device, Delete.
