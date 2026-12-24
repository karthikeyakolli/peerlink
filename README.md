# PeerLink

**Privacy-first, direct peer-to-peer file sharing, device pairing, folder sync, and local media playback for Android and Windows.**

PeerLink transfers files directly over local Wi-Fi, Hotspot, WebShare, QR pairing, and Bluetooth — **no cloud storage, no accounts, no ads, and strictly light-mode UI.**

> **Version:** `1.1.2+4` · **Cross-Platform Parity:** `100.0%` (`340/340` identical source files across all 4 Flutter trees) · **Branch:** `feature/unified-mobile-shell`

---

## Highlights (v1.1.1)

- **Geometric Brand Mark & Frosted Circular Nav Bars** — New vector `PeerLinkLogoMark` (replacing the link icon + `"PeerLink"` text on `Home`) with frosted-glass translucent circular top (`Home`) and bottom navigation bars so scrolled content shows softly behind them.
- **Real-Time Android Bluetooth RFCOMM Suite** — Native `AndroidBluetoothBridge.kt` for bonded + live discovery, offline text/small-file chat (`BT Chat`), call signaling, and live `16 kHz` PCM voice streaming (`BT Call`), with honest `BluetoothDevicePickerSheet` (zero hardcoded fake peers).
- **On-Demand Permission & Connectivity Verification** — Centralized `PermissionPreflight` + `PermissionReadinessSheet` verifying `storage`, `wifi`, `hotspot`, `bluetooth`, `camera`, `microphone`, and `anyTransport` right before invoking actions.
- **Real Hardware Device Names** — Android reads `Settings.Global.DEVICE_NAME` → `bluetoothAdapter.name` → `Manufacturer Model`; Windows reads `COMPUTERNAME` / `localHostname`.
- **Single-Source Version Badge** — `Home` version pill reads `AppConstants.appVersion` (`1.1.1`).

- **Light-Only Stitch Design System** — Crisp `#F6F8FB` canvas, pure `#FFFFFF` hairline cards (`#E5EAF1`), restrained cobalt blue (`#2B66BD`), semantic green/amber/red status pills, full-pill (`StadiumBorder`) buttons, and zero dark mode.
- **Focused Navigation & Zero Button Clutter**
  - **Mobile (Android):** Floating circular pill top bar on `Home` + floating circular pill 5-tab bottom bar (`Home`, `Sync`, `Devices`, `Activity`, `Settings`) with smooth `#ECF2FC` active indicator.
  - **Desktop (Windows):** Docked `NavigationRail` with all 6 destinations (`Home`, `Sync`, `Devices`, `Activity`, `Search`, `Settings`).
  - Secondary tools are grouped cleanly into divided rows and focused bottom sheets instead of cluttered icon grids.
- **Curved-Square File Selector (`Select files`)**
  - 6 category tabs: `Apps`, `Photos`, `Videos`, `Audio`, `Documents`, `Files`.
  - Toggle between **Grid (column)** and **Row (list)** layouts using curved-square cards (`16px` radius) displaying **file name**, **size**, and **date**.
  - One-tap sort pill cycling **`Newest` → `Name` → `Size`**.
  - Contextual photo-location privacy notice shown only on the `Photos` tab.
- **Built-in Native Media Player (`media_kit` / `libmpv`)**
  - Direct **Play** buttons inside the `Videos` and `Audio` tabs (supports MP4, MKV, WebM, MOV, AVI, MP3, WAV, M4A, AAC, FLAC, OGG, Opus).
  - Dedicated light-mode **Now Playing** card and light top/bottom chrome for audio-only tracks.
  - Compact `FloatingAudioMiniPlayer` bar (rendered *only* while audio is actively playing).
- **Transfer Channels & Offline Tools**
  - Direct Send & Receive radars (clean 2-row header, equal-height `QR Pair`, `Web Beam`, and `Hotspot` pills).
  - **WebShare & Connect PC**, **Group Share (`PeerRoom`)**, **Phone Clone**, **Direct IP**.
  - Offline **Bluetooth Suite**: `BT Share`, `BT Chat`, `BT Call` (Android 12–17 `BLUETOOTH_*` permissions declared).
  - **Device Tools**: Clipboard Sync, Stream Folder, WebDAV Drive, Remote Deck, Speed Test.
- **Sync & Backup (`Sync`)**
  - Renamed from `Spaces` to **`Sync`** with plain user-facing language (`Automatic Folder Sync`, `Check changes`, `Sync Now`, `Safe Backup Snapshots`).
  - Friendly folder & device labels (`PeerLink / My Space`, `Device: Any paired device`).
  - Non-destructive `Keep Both` conflict resolution and mass-deletion safety holds.

---

## Architecture

```text
peerlink-master/
├── windows/app/flutter/          # Source-of-truth Flutter app (Windows + shared UI/services)
├── android/app/flutter/          # Android Flutter project + AndroidManifest.xml / native bridge
├── peerlink-android-studio/      # Android Studio reference Flutter tree (100% synced)
├── shared-source/canonical/      # Canonical Flutter snapshot (100% synced)
├── core/                         # Shared Java core runtime
├── desktop-node/                 # Windows local Java node/runtime
├── protocol/peerlink/v1/         # 17 shared gRPC / Protobuf contracts
├── relay/                        # Optional signaling layer
├── scripts/                      # sync_windows_to_all.py, check_cross_platform_parity.py, etc.
├── docs/                         # Architecture & audit documentation
│   └── DEBUGGING_AND_SECURITY_AUDIT.md
└── releases/v1.1.2/              # Consolidated release artifacts + SHA256SUMS.txt + RELEASE_NOTES.md
```

---

## Releases & Downloads

All compiled Android release binaries for `v1.1.2+4` are consolidated in [`releases/v1.1.2/`](releases/v1.1.2/) (git-ignored binary outputs) and published automatically on GitHub Releases via `.github/workflows/release.yml`:

| Artifact | Platform | Size |
| :--- | :--- | :---: |
| `app-arm64-v8a-release.apk` | Android 64-bit ARM (recommended) | `42.7 MB` |
| `app-armeabi-v7a-release.apk` | Android 32-bit ARM | `38.2 MB` |
| `app-x86_64-release.apk` | Android x86_64 / Emulator | `48.4 MB` |
| `app-release.apk` | Android Universal (all ABIs) | `116.7 MB` |

See [`releases/v1.1.2/RELEASE_NOTES.md`](releases/v1.1.2/RELEASE_NOTES.md) and [`releases/v1.1.2/SHA256SUMS.txt`](releases/v1.1.2/SHA256SUMS.txt) for checksums and details.

---

## Development & Verification

### 1. Run Tests & Parity Check
```powershell
# Check cross-platform parity across all 4 Flutter trees
python scripts/check_cross_platform_parity.py

# Sync changes from windows/app/flutter to all other trees
python scripts/sync_windows_to_all.py

# Run key Flutter widget & responsive test suites
cd windows/app/flutter
flutter test test/widget_test.dart test/p2p_ux_components_test.dart test/peerlink_send_select_view_test.dart test/peerlink_send_radar_view_test.dart test/spaces_real_sync_backup_test.dart test/responsive_viewport_constraints_test.dart
```

### 2. Build Android APKs
```powershell
cd android/app/flutter
flutter build apk --split-per-abi
flutter build apk
```

### 3. Build Windows Desktop Release
```powershell
cd windows/app/flutter
flutter build windows --release
```

---

## Verification Status & Known Gaps

- **Verified:**
  - `flutter analyze`: **0 errors** (115 warnings, 118 infos — see [`docs/DEBUGGING_AND_SECURITY_AUDIT.md`](docs/DEBUGGING_AND_SECURITY_AUDIT.md)).
  - **128/128** tests passed across 9 feature suites prior to the final polish; **93/93** (`widget_test`, `peerlink_send_select_view_test`, `responsive_viewport_constraints_test`) and **6/6** (`widget_test`, `spaces_real_sync_backup_test`) passed after the final edits.
  - **100.0%** source parity across all 4 Flutter trees (`334/334` identical).
  - Live Android 17 emulator (`Medium_Phone_2`, `x86_64`) verification: launch, all 5 tabs, floating pill nav, curved-square file grid, `media_kit` playback of `mdn_cc0_flower.mp4` (`960×540`) and `peerlink_test_tone.wav`, **0 crashes** in `logcat`.
- **Pending Real-Hardware Verification:**
  - 2-device physical transfers (Android ↔ Windows over Wi-Fi, Hotspot, Direct IP, WebShare, PeerRoom, Phone Clone).
  - Physical Bluetooth radio testing (`BT Share`, `BT Chat`, `BT Call`).
  - Visual GPU frame output check on a physical ARM64 phone (emulator enforces `media_kit` S/W rendering).
  - Interactive visual testing of the freshly built `peerlink.exe` on Windows.

---

## License & Privacy Principles

- Normal user file content is never placed in cloud databases.
- Device discovery is never treated as trust — pairing requires explicit verification.
- Destructive operations require confirmation or safety-hold review.
- Received files are never auto-executed.
