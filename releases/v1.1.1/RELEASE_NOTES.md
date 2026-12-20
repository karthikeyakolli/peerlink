# PeerLink v1.1.1+3 — Release Notes

**Release Date:** 2026-12-20  
**Branch:** `feature/unified-mobile-shell`  
**Cross-Platform Parity:** `100.0%` (`340/340` identical files across all 4 Flutter trees)

---

## What's New in v1.1.1

### Brand Mark & Frosted Circular Navigation
- Added vector **`PeerLinkLogoMark`** (geometric interlocking peer nodes forming a stylized `"P"` inside a circular `#2B66BD` cobalt badge) on `Home` (replacing the link icon + `"PeerLink"` text, keeping the small `v1.1.1` pill sourced from `AppConstants.appVersion`) and on the desktop `NavigationRail`.
- Upgraded the **floating circular pill top bar (`Home`)** and **floating circular pill bottom navigation bar (mobile)** to **frosted glass** (`BackdropFilter` blur `16px` + `~70%` translucent white) with `extendBodyBehindAppBar: true` and `extendBody: true`, so scrolled content glides softly behind both bars.
- Excluded floating pill top bars from `Sync`, `Devices`, `Activity`, and `Settings` as requested.

### Real-Time Android Bluetooth RFCOMM Suite (`BT Chat` & `BT Call`)
- Replaced prototype/simulated Bluetooth code with a real native Android Classic RFCOMM bridge (**`AndroidBluetoothBridge.kt`**) wired to `MethodChannel("org.peerlink/bluetooth")` and `EventChannel("org.peerlink/bluetooth_events")`.
- Supports bonded + active discovery scan, length-prefixed framing (`[1-byte type][4-byte big-endian length][payload]`), offline text messaging, small file payloads (`< 512 KB`), call signaling (`call_offer`, `call_accept`, `call_decline`, `call_end`), and live **`16 kHz` mono PCM** voice streaming via `AudioRecord` / `AudioTrack`.
- Added **`BluetoothDevicePickerSheet`** backed live by `nearbyDevicesStream` — removed hardcoded `'nearby_peer'` / `'Nearby Peer'` fallbacks.
- Restyled `BluetoothChatSheet`, `BluetoothCallingModal`, and `BluetoothShareModal` to the unified **Stitch Light-Only** palette using the new reusable **`StitchSheetHeader`**.

### On-Demand Permission & Connectivity Verification System
- Added **`PermissionPreflight`**, **`PermissionSnapshot`**, and **`PermissionReadinessSheet`** covering `storage`, `wifi`, `hotspot`, `bluetooth`, `camera`, `microphone`, `notifications`, and `anyTransport`.
- Every protected action (`Send`, `Receive`, `QR Scanner`, `BT Share`, `BT Chat`, `BT Call`) verifies live runtime permissions and radio states right before invoking.
- Added `"microphone"` (`RECORD_AUDIO`) checking/requesting to `MainActivity.kt` and `AndroidPigeonBridge.kt`, plus `RECORD_AUDIO` and `MODIFY_AUDIO_SETTINGS` to both `AndroidManifest.xml` files.

### Real Hardware Device Names
- Added native `getLocalDeviceName` on Android (`Settings.Global.DEVICE_NAME` → `bluetoothAdapter.name` → `Manufacturer Model`) and `COMPUTERNAME` / `localHostname` on Windows via `AppSettingsService.resolveDeviceName()`, replacing hardcoded `'Android Peer'` labels.

### Security Hardening (`SEC-BT-01`)
- Hardened `AndroidBluetoothBridge.kt` to immediately reject unexpected frame types and out-of-bounds frame lengths (`> 640 KB`) before allocating buffers.
- Confirmed **0 hardcoded secrets**, **0 private keys**, **0 TLS bypasses**, and **0 `Process.run` calls** in the new Bluetooth/permission code.

---

## Consolidated Release Artifacts (`releases/v1.1.1/`)

| File | Platform | Size | SHA-256 |
| :--- | :--- | :---: | :--- |
| `app-arm64-v8a-release.apk` | Android ARM64 (recommended) | `42.7 MB` | `661566f872a615959b97cad2302ffbc57358000941d7d906526b7667385b9900` |
| `app-armeabi-v7a-release.apk` | Android ARMv7 | `38.2 MB` | `2bc291ec8d771ededc777a8eee5c07b5b65c8227608e12f5f88a7eecae6d10c4` |
| `app-x86_64-release.apk` | Android x86_64 / Emulator | `48.4 MB` | `628af8744fbf0a55b15e0af82943c50c2576847e8a93563fad30f6fef3d3c1a8` |
| `app-release.apk` | Android Universal | `116.7 MB` | `349f3b07582c3593ac141c0af48fe9c8d23ac3ee4a18d8239e8c6138c823990f` |

*(Checksums verified in `releases/v1.1.1/SHA256SUMS.txt`.)*

---

## Verification Summary
- `check_cross_platform_parity.py`: **`100.0%`** (`340/340` identical across all 4 Flutter trees).
- `flutter analyze --no-pub` (12 new/modified Dart files): **`No issues found!`**
- `flutter test test/permission_preflight_test.dart test/widget_test.dart test/bluetooth_calling_and_chat_test.dart`: **`+9: All tests passed!`**
- Gradle release APK build (split-per-ABI + universal): **succeeded**, confirming Kotlin compilation of `AndroidBluetoothBridge.kt`, `MainActivity.kt`, and `AndroidPigeonBridge.kt`.

## Known Limitations
- Live 2-phone Bluetooth RFCOMM chat/voice tests require physical Android hardware (emulators do not include BT Classic radios).
- Real-time Bluetooth RFCOMM voice calling is currently implemented for Android only (Windows shows a clear status message).
- Legacy `SEC-01`/`SEC-02` Windows shell-invocation notes remain tracked in `docs/DEBUGGING_AND_SECURITY_AUDIT.md`.
