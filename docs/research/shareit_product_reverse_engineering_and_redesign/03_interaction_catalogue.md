# SHAREit Interaction & Micro-Interaction Catalogue

**Document ID:** `PEERLINK-RESEARCH-03`  
**Reference Target:** `com.lenovo.anyshare.gps` (v6.55.59_ud)  
**Scope:** Exhaustive catalog of physical gestures, animations, touch feedback, state machines, and failure handling  

---

## 1. Physical Touch Feedback & State Transitions

### 1.1 Tactile Feedback & Spring Dynamics
- **Send & Receive Hero Action Buttons:**
  - **Resting State:** Elevation `4dp`, subtle ambient drop-shadow (`rgba(0, 0, 0, 0.08)` blur 12dp, spread 0, y: 4dp).
  - **Press Down (`onTapDown`):** Scale transform compresses down to `0.96` over 80ms using a fast cubic-bezier curve (`cubic(0.2, 0.8, 0.2, 1.0)`). Light haptic impulse (`HapticFeedback.lightImpact()`).
  - **Release (`onTapUp` / `onTapCancel`):** Elastic rebound to `1.0` scale over 160ms with zero overshoot.
- **Transfer Option Grid Tiles:**
  - **Resting State:** Clean bordered card with 1dp border (`#E2E8F0` light / `#334155` dark), background `#FFFFFF` / `#1E293B`.
  - **Press Down:** Background shifts to 8% tint of accent color; tile scales to `0.97`.
  - **Badge Pulsing:** In-progress badges (e.g. active WebShare or active Hotspot) emit a continuous gentle pulse (opacity `1.0` $\to$ `0.6` $\to$ `1.0` over 1400ms).

---

## 2. Selection Mechanics & Drag-to-Select

### 2.1 Category Picker Touch Behaviors
- **Single Tap on Thumbnail:**
  - In photo/video tabs, tapping the center of the thumbnail opens a media preview dialog with zoom/pan capabilities.
  - Tapping the top-right selection badge directly toggles selection state without opening the preview.
- **Checkmark Badge Micro-Animation:**
  - **Unselected:** Translucent circular ring (`border: 2dp solid #CBD5E1`).
  - **Selected:** Circle fills with primary blue (`#2563EB`) accompanied by a snappy checkmark stroke draw animation (scale pop: `0.8` $\to$ `1.2` $\to$ `1.0` over 120ms).
- **Persistent Bottom Dock Docking Animation:**
  - When the first item is selected (count changes from $0 \to 1$), the bottom selection dock slides up from off-screen ($Y = 100\%$ to $0$) over 220ms (`easeOutCubic`).
  - When selection clears ($1 \to 0$), dock slides down off-screen.
  - The "SEND (N)" button text smoothly animates the number count using a vertical rolling odometer transition.

---

## 3. Radar & Discovery State Machine

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> InitializingHardware: User taps Send / Receive
    InitializingHardware --> ProactivePermissionCheck: Check Wi-Fi / BLE / Camera
    ProactivePermissionCheck --> PermissionBlocked: Missing Permission
    PermissionBlocked --> ProactivePermissionCheck: User grants via Inline Banner
    ProactivePermissionCheck --> ScanningActive: Hardware Ready
    
    state ScanningActive {
        [*] --> PulsingRings
        PulsingRings --> PeerDiscovered: Beacon / mDNS detected
        PeerDiscovered --> OrbitNodeRendered: Spawn device avatar
    }

    ScanningActive --> HandshakeInitiating: User taps device node
    ScanningActive --> OpticalFallback: User taps Scan QR
    OpticalFallback --> QRScanning: Viewfinder active
    QRScanning --> HandshakeInitiating: QR decoded successfully

    HandshakeInitiating --> TransferSessionActive: Handshake verified & accepted
    HandshakeInitiating --> ConnectionFailed: Timeout / Rejected
    ConnectionFailed --> ScanningActive: User taps Retry
```

### 3.1 Radar Orbital Physics
- **Concentric Radar Waves:**
  - Three rings radiate from the center outwards with radii expanding from $r = 20\text{dp}$ to $r = 160\text{dp}$.
  - Opacity begins at `0.8` at the center and attenuates to `0.0` at outer boundary.
  - Cycle period: $2400\text{ms}$ with staggered offsets ($800\text{ms}$ between waves).
- **Peer Node Spawning & Positioning:**
  - As peers are discovered via Wi-Fi Direct or BLE, they are placed around the center node on an orbital radius ($R \approx 110\text{dp}$).
  - Collision avoidance: Newly discovered peers take angular positions calculated as $\theta_k = \frac{2\pi k}{N}$ to ensure distinct spacing.
  - Each peer avatar features an entrance scale-and-fade animation ($180\text{ms}$).

---

## 4. Transfer Progress Micro-Interactions

### 4.1 Speedometer & Real-time Throughput Display
- **Metric Formatting:** Automatically switches between `KB/s` ($< 1024\text{ KB/s}$) and `MB/s` with 1 decimal precision (e.g. `24.6 MB/s`).
- **Smoothing Filter:** Throughput is calculated using an Exponential Moving Average (EMA):
  $$S_t = \alpha \cdot S_{\text{inst}} + (1 - \alpha) \cdot S_{t-1}$$
  where $\alpha = 0.35$ to eliminate erratic jitter caused by TCP chunk bursts.
- **Estimated Time Remaining (ETA):**
  $$\text{ETA} = \frac{\text{Bytes Remaining}}{\max(S_t, 1024)}$$
  Presented as `mm:ss` or `hh:mm:ss`.

### 4.2 Interactive Transfer Controls
- **Pause / Resume:**
  - Tapping Pause halts socket reads, transmits a `0x04 PAUSE` control frame to the sender, and displays an amber "Paused" badge.
  - Resuming sends `0x05 RESUME` containing the last successfully written byte offset.
- **Cancel Confirmation:**
  - Tapping Cancel pops a modal sheet: "Cancel Transfer? 3 of 7 files remaining." with options: "Cancel Transfer" (destructive red) and "Continue Transfer" (neutral).

---

## 5. Edge-Case Matrix & Error Recovery

| Edge Case Scenario | Physical Manifestation | Protocol Action | User Experience Recovery |
| :--- | :--- | :--- | :--- |
| **Wi-Fi Direct Group Owner Timeout** | Discovery hangs for > 20s without finding peers. | Cancels `discoverPeers()`, cycles Wi-Fi radio. | Displays inline helper card: "Having trouble? Tap here to switch to QR Code Hotspot mode." |
| **Mid-Transfer Socket Disconnect** | Stream halts abruptly due to user walking out of range. | Socket throws `SocketException: Connection reset by peer`. | Transfer is placed in `Interrupted` state. Progress bar turns Amber. User prompted: "Reconnect to resume from 64%". |
| **Storage Space Exhaustion** | Storage drops below incoming payload size. | OS throws `ENOSPC: No space left on device`. | Sender alerted with `INSUFFICIENT_STORAGE` frame. Receiver shows modal: "Not enough storage. 450 MB required, 120 MB available." |
| **File Collision / Duplicate Name** | Received file already exists in target directory. | Hash verification compares SHA-256 of existing file. | If hash matches: instant skip (100% complete). If hash differs: automatically renames to `filename (1).ext` without overwriting. |
| **Background Process Killed by OS** | Android OEM battery manager kills transfer process. | Foreground Service Notification with ongoing flag keeps process pinned. | Notification displays persistent progress bar with high-priority channel and `FOREGROUND_SERVICE_DATA_SYNC` type. |
