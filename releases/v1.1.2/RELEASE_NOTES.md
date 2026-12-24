# PeerLink v1.1.2+4 — Release Notes

**Release Date:** 2026-12-24  
**Branch:** `feature/unified-mobile-shell`  
**Cross-Platform Parity:** `100.0%` (`340/340` identical files across all 4 Flutter trees)

---

## What's New in v1.1.2

### Real-Hardware Transfer Fixes (Verified on POCO X7 Pro ↔ moto g max)
- **Fixed `refreshDiscovery()` wiping all discovered peers** (`AndroidPigeonBridge.kt`): replaced `sweepStalePeers(0)` with `sweepStalePeers(60_000L)`, restarting discovery and re-advertising with the real device name (`Settings.Global.DEVICE_NAME` → `Build.MODEL`) on `nodeFacade.listeningPort`.
- **Fixed hardcoded `"Android Peer"` advertising** (`AndroidNodeFacade.java`).
- **Removed fake `127.0.0.1` loopback peers on Android** (`PeerLinkSendRadarView`): shows an honest empty state with **Enter IP Address** (manual LAN/Hotspot dialog) when no live peers are visible.
- **Live `"Sent!"` & `"Received!"` transfer completion banners**:
  - Wired `PeerLinkSendRadarView` and `PeerLinkReceiveRadarView` directly to native `incomingTransferOffer`, `transferProgress`, and `transferCompleted` events on `AndroidNodeBridge.instance.events`.
  - Synced `OperationJournalService` (`updateProgress`, `updateStage(commit)`, `updateState(committed / failed)`) so completed transfers clear from `Activity → ACTIVE` and move cleanly to `HISTORY`.
- **Live hardware readiness chips on `Receive Files`**: replaced fake hardcoded radio chips with live `PermissionPreflight.checkLive()` chips (`Wi-Fi: ON/OFF`, `Bluetooth: ON/OFF`, `Hotspot: ON/OFF`), auto-refreshing on app resume.

### SHAREit-Style UI/UX Polish
- **Real photo thumbnails in `Select files → Photos`**: switched to a 3-column grid using `Image.file(..., fit: BoxFit.cover, cacheWidth: 320)` with sleek `22px` circular selection rings.
- **Fixed crushed `Select files` header** (`"Se..."` / `"Cho..."` → full **`Select files`**), shortened `EXIF cleaned` privacy strip, and added an inline **`Allow`** storage access banner when `MANAGE_EXTERNAL_STORAGE` is not granted.
- **Fixed text truncation & overlap**:
  - `Send Radar` peer card IP wrapped in `Flexible` (no overlap under `Verify & send →`).
  - `Receive Files` removed duplicate bottom QR bar, widened `RadarSonarView` peer bubble (`136dp`), shortened to `Scan Sender QR` and `1 nearby`.
  - Shortened `Home` hairline row subtitles so zero truncation occurs at normal phone font sizes.

---

## Consolidated Release Artifacts (`releases/v1.1.2/`)

| File | Platform | Size | SHA-256 |
| :--- | :--- | :---: | :--- |
| `app-arm64-v8a-release.apk` | Android ARM64 (recommended) | `42.7 MB` | `bb461002a7a7f5cf4ff22a1050eeea53b03c5ae3593b91fabe879b2bc9b2d017` |
| `app-armeabi-v7a-release.apk` | Android ARMv7 | `38.2 MB` | `0438e5774bda2ac26e00d60a15342b218222d66ac34c8c3c2f67e60eac46ceb8` |
| `app-x86_64-release.apk` | Android x86_64 / Emulator | `48.4 MB` | `b76de09764c872798ce6c8392abfd344bb93bf1405e9b81b2d53b2d2f7ddb205` |
| `app-release.apk` | Android Universal | `116.7 MB` | `13c092b98180ac60e32d0fa5095e097efa7d05a557de02fe605c049cfa9bc25e` |

*(Checksums verified in `releases/v1.1.2/SHA256SUMS.txt`.)*

---

## Verification Evidence
- **Cross-platform parity:** `100.0%` (`340/340` identical across all 4 Flutter trees).
- **Automated tests:** `flutter test test/peerlink_send_radar_view_test.dart test/peerlink_send_select_view_test.dart test/widget_test.dart test/permission_preflight_test.dart test/bluetooth_calling_and_chat_test.dart` → **`+21: All tests passed!`**
- **Real-device testing (`POCO X7 Pro` `192.168.1.4` → `moto g max` `192.168.1.7`, Android 16):**
  - Automatic `NSD_MDNS` discovery with real device names verified on both phones.
  - Real end-to-end Wi-Fi photo transfers verified on `moto g max` (`/sdcard/Download/PeerLink/`): `411K` + `394K` files received byte-for-byte with live **`Sent 1 item to moto g max!`** and **`Received: Screenshot_...`** banners.
  - Real photo thumbnails rendered across `2,395` photos on POCO X7 Pro.
  - `0` `AndroidRuntime:E` / `0` `flutter:E` crashes across full tab sweep.
- **Note / Pending Manual Re-test:** Post-`v1.1.2` `Activity → ACTIVE` journal clearing should be visually confirmed on the next manual transfer (the automated tap script missed the 3rd photo coordinate after reinstall), and `BT Chat`/`BT Call` live audio requires pairing the two phones once in Android Bluetooth Settings.
