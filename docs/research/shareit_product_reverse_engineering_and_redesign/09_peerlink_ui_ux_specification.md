# PeerLink Complete UI/UX Screen Specifications

**Document ID:** `PEERLINK-RESEARCH-09`  
**Scope:** Exhaustive component-level UI/UX specifications for every primary and secondary screen  
**Design Standard:** Material 3 / Modern Fluent Hybrid, 60fps Flutter rendering, responsive mobile & desktop  

---

## 1. Screen SPEC-01: Home Dashboard (`HomeDashboard`)

### 1.1 Layout & Hierarchy
- **Container:** `Scaffold` with adaptive background (`#F8FAFC` light / `#0F172A` dark).
- **Header Section:**
  - Left: User profile avatar (40dp circle) with online status dot (10dp green `#10B981`).
  - Center: Search bar container (`height: 44dp`, rounded pill `22dp`, subtle border `#E2E8F0`).
  - Right: Quick QR Scanner icon button (`IconButton`) + Notifications bell icon with unread badge.
- **Section 1: Send / Receive Hero Banner (`SendReceiveHero`):**
  - **Grid Layout:** Row with two equal `Expanded` cards separated by `12dp` horizontal spacing.
  - **Send Hero (Left):**
    - Gradient: Linear from `#1D4ED8` (top left) to `#2563EB` (bottom right).
    - Icon: Upward angled sending arrow in 44dp circular translucent white container (`rgba(255,255,255,0.2)`).
    - Label: "SEND", font size `18sp`, weight `700`, color `#FFFFFF`.
    - Subtext: "Share files at high speed", font size `12sp`, color `#DBEAFE`.
    - Touch: Animated spring press (`scale: 0.96`), light haptic feedback.
  - **Receive Hero (Right):**
    - Gradient: Linear from `#047857` (top left) to `#059669` (bottom right).
    - Icon: Downward angled receiving arrow in 44dp circular translucent white container.
    - Label: "RECEIVE", font size `18sp`, weight `700`, color `#FFFFFF`.
    - Subtext: "Visible to nearby peers", font size `12sp`, color `#D1FAE5`.
    - Touch: Animated spring press (`scale: 0.96`), light haptic feedback.
- **Section 2: Transfer Options Spaced Grid (`_buildTransferOptionsSection`):**
  - **Header:** Row with section title "Transfer Options" (`16sp`, semi-bold) + channel count badge ("6 Channels").
  - **Grid View:** `GridView.count` with `crossAxisCount: 3` (on mobile) or `6` (on desktop), child aspect ratio `0.92`, main/cross axis spacing `12dp`.
  - **6 Interactive Option Cards:**
    1. **Connect PC:** Indigo accent (`#4F46E5`), Laptop icon, "Connect PC", subtitle "LAN / Wi-Fi".
    2. **WebShare:** Cyan accent (`#0891B2`), Browser globe icon, "WebShare", subtitle "Zero Install".
    3. **Group Share:** Purple accent (`#9333EA`), People cluster icon, "Group Share", subtitle "1-to-Many".
    4. **Phone Clone:** Amber accent (`#D97706`), Phone swap icon, "Phone Clone", subtitle "Full Migration".
    5. **Scan QR:** Blue accent (`#2563EB`), Viewfinder reticle icon, "Scan QR", subtitle "Optical Connect".
    6. **Radar:** Teal accent (`#0D9488`), Radar sonar icon, "Nearby Radar", subtitle "Local Peers".
- **Section 3: Storage KPI Overview Bar:**
  - Clean card displaying internal storage status: "Used 48.2 GB of 128.0 GB (62% Free)".
  - Multi-segmented progress bar (Media: Blue, Apps: Purple, System: Slate, Free: Light gray).
- **Section 4: Recent Transfers Carousel (`_buildRecentTransfersSection`):**
  - Horizontal list of received files.
  - Card elements: Thumbnail, file name (`maxLines: 1`), size chip (`14.2 MB`), time ago (`2h ago`), instant "Play/Open" action button.

---

## 2. Screen SPEC-02: Send Category Source Picker (`PeerLinkSendSelectView`)

### 2.1 Tab Bar & Category Structure
- **Top App Bar:** Title "Select Files to Send", back arrow, multi-select search filter.
- **Horizontal Category Tab Bar:** 6 tabs with badge counters:
  1. **Apps:** Installed user applications with app icons, package names, versions, and APK sizes.
  2. **Photos:** Photo grid grouped by timeline (Today, Yesterday, Last Week); thumbnail cache with glide-like smoothness.
  3. **Videos:** Video thumbnails with duration overlay chip (`14:20`) and file size (`240 MB`).
  4. **Audio / Music:** Audio track list with artist, album, duration, and inline preview play button.
  5. **Documents:** Filter chips: All, PDF, DOC, XLS, PPT, TXT; display icon and page count.
  6. **Files / Storage:** Scoped directory hierarchy with breadcrumb bar.
- **Asset Selection State:**
  - Checkbox toggle in upper-right corner of each card.
  - Tapping image/video center opens instant high-res preview dialog.
  - Tapping checkbox toggles selection with spring pop animation.

### 2.2 Floating Selection Dock
- **Dock Container:** Elevated bottom bar (`height: 64dp`, elevation: `16dp`, background `#FFFFFF` / `#1E293B`).
- **Dock Content:**
  - Left: Selection summary text: "Selected: 4 files (148.6 MB)".
  - Center: Preview tray toggle chevron.
  - Right: Large elevated action button: "SEND (4)" (`#1D4ED8` background, `#FFFFFF` text, `16sp` bold).

---

## 3. Screen SPEC-03: Sender Radar Discovery Screen (`SendRadarScreen`)

### 3.1 Radar Canvas & Orbit Mechanics
- **Radar Canvas:** Custom painted canvas (`PeerRadarPainter`) with 3 concentric sonar waves pulsating outward continuously.
- **Center Node (Self):** Circle avatar with user device icon and "Searching..." pulsing status text.
- **Discovered Peer Nodes:**
  - Dynamically placed around radar circumference.
  - Peer avatar (48dp circle) with platform icon badge (Android icon, Windows monitor icon, Apple icon).
  - Device label below avatar (e.g. "Office-Laptop", "Sarah's Pixel").
  - Tapping peer node freezes radar, outlines avatar with glowing selection ring, and triggers `CONNECT` handshake.
- **Bottom Actions:**
  - "Scan QR Code Instead" button with camera icon for instant optical fallback.

---

## 4. Screen SPEC-04: Receiver Radar & Beacon Screen (`ReceiveRadarScreen`)

### 4.1 Beaconing Orb & Proactive Hardware Access
- **Top Status:** "Ready to Receive", animated green orb radiating reception rings.
- **Proactive Hardware Banner:**
  - Proactively checks and displays:
    1. **Wi-Fi / Wi-Fi Direct:** Ready (Green check) or Turned Off (Amber toggle).
    2. **Bluetooth:** Active (Green check) or Disabled (Amber toggle).
    3. **Storage Access:** Granted (Green check) or Needed (Amber toggle).
  - Inline "Turn On" / "Allow" button next to any unready hardware item.
- **QR Code Viewfinder Sheet:**
  - Displays pairing QR code encoding encrypted handshake credentials (`wfd_ssid`, `ip`, `port`, `ed25519_pubkey`, `auth_token`).
  - Subtext: "Have sender scan this QR code to connect instantly".

---

## 5. Screen SPEC-05: Optical QR Scanner View (`QRScanView`)

### 5.1 Viewfinder Reticle & Handshake Execution
- **Camera Viewfinder:** Full-screen live camera stream.
- **Square Reticle Frame:** Centered 260dp square with 4 rounded corner alignment brackets (`3dp` stroke, `#2563EB`).
- **Laser Scan Beam:** Animated horizontal laser line moving continuously up and down across the reticle.
- **Top Controls:** Flashlight toggle button, camera switch button.
- **Bottom Guidance:** Text banner: "Point camera at receiver's PeerLink QR code".
- **Optical Handshake:** Automatically decodes QR payload, validates Ed25519 signature, connects to Wi-Fi SSID, and initiates encrypted socket stream.

---

## 6. Screen SPEC-06: Active Transfer Progress (`TransferCenterScreen`)

### 6.1 Real-Time Speedometer & Transfer Queue
- **Header Card:**
  - Peer Device Name + Connection Type ("Wi-Fi Direct P2P - 5GHz - TLS 1.3").
  - Speedometer: Large digital readout `34.8 MB/s` with smoothed EMA filter.
  - Overall progress bar with percentage (`72%`) and ETA (`00:14 remaining`).
- **File Transfer Queue List:**
  - Scrollable list of all items in current batch.
  - Status states per item:
    - `Completed`: Green checkmark, instant "Open" button.
    - `Transferring`: Active blue progress bar with individual transfer speed.
    - `Queued`: Clock icon with "Waiting in queue".
    - `Failed`: Red exclamation with instant "Retry" action.
- **Bottom Controls:** "Pause Session", "Cancel Transfer" (with confirmation dialog), "Minimize to Background".
