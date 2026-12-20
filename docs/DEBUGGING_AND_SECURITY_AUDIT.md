# PeerLink v1.1.1 — Debugging & Security Audit Report

**Audit Date:** 2026-12-20  
**Target Branch:** `feature/unified-mobile-shell`  
**Scope:** Flutter UI & services (`windows/app/flutter/lib`), `AndroidBluetoothBridge.kt`, `MainActivity.kt`, `AndroidPigeonBridge.kt`, `AndroidManifest.xml`, key test suites, and static security pattern scan.

---

## 0. v1.1.1 Security & Verification Delta

- **Hardened `SEC-BT-01` (Fixed):** `AndroidBluetoothBridge.kt` now immediately rejects unknown `frameType` values (accepting only `FRAME_JSON` and `FRAME_PCM`) and breaks out of the RFCOMM read loop on out-of-bounds lengths (`<= 0 || > 640 KB`) before allocating buffers.
- **Broadcast Receiver Safety:** `RECEIVER_EXPORTED` is used strictly for OS-originated `BluetoothDevice.ACTION_FOUND` / `ACTION_DISCOVERY_FINISHED` broadcasts and gated by `hasConnectPermission()`.
- **Secrets / Unsafe API Scan (new files):** `0` hardcoded secrets, `0` private keys, `0` `badCertificateCallback` bypasses, `0` `Process.run` / `Runtime.getRuntime` calls in `AndroidBluetoothBridge.kt`, `bluetooth_service.dart`, `bluetooth_voice_call_service.dart`, and `permission_preflight.dart`.
- **Android Manifest Permissions Verified:** `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS`, `BLUETOOTH` (`maxSdkVersion="30"`), `BLUETOOTH_ADMIN` (`maxSdkVersion="30"`), `BLUETOOTH_SCAN` (`neverForLocation`), `BLUETOOTH_CONNECT`, `BLUETOOTH_ADVERTISE` synced across both `android/app/flutter` and `peerlink-android-studio`.
- **Build & Test Verification:**
  - `check_cross_platform_parity.py`: **100.0%** (`340/340`).
  - `flutter analyze --no-pub` (12 changed Dart files): **No issues found!**
  - `flutter test test/permission_preflight_test.dart test/widget_test.dart test/bluetooth_calling_and_chat_test.dart`: **+9 passed**.
  - Android release APKs (`releases/v1.1.1/`): **all 4 built cleanly** (Kotlin verified).

---

## 1. Static Analysis & Bug Audit (`flutter analyze`)

Command executed:
```powershell
flutter analyze --no-pub lib test/widget_test.dart test/p2p_ux_components_test.dart test/peerlink_send_select_view_test.dart test/peerlink_send_radar_view_test.dart test/spaces_real_sync_backup_test.dart test/responsive_viewport_constraints_test.dart
```

| Severity | Count | Notes |
| :--- | :---: | :--- |
| **Errors** | **0** | Clean compilation across all analyzed targets. |
| **Warnings** | **115** | Primarily unused imports and unused local variables in legacy/secondary modules. |
| **Infos** | **118** | Primarily `prefer_const_constructors` and deprecated `withOpacity` → `withValues()` suggestions. |

### Bugs Fixed During This Pass
1. **`ExpansionTile` missing `Material` ancestor** (`settings_screen.dart`) — Caused test failures on all `SettingsScreen` responsive tests when wrapping `Advanced / Diagnostics`. Fixed by adding `Material(color: Colors.transparent)`.
2. **Wrong `ReceivedFileCategory` enum members** (`peerlink_send_select_view.dart`) — Replaced singular names (`photo`, `video`, `apk`, `document`) with plural enum members (`photos`, `videos`, `apps`, `documents`, `archives`, `other`).
3. **Header text wrapping & button height mismatch** (`peerlink_send_radar_view.dart`) — Split into a 2-row header and locked `QR Pair`, `Web Beam`, and `Hotspot` pills to single-line equal height.
4. **Top bar title truncation** (`home_dashboard.dart`, `peerlink_send_select_view.dart`) — Applied `MaterialTapTargetSize.shrinkWrap` on circular icon buttons in Home's pill bar and shortened `"Select items to send"` to `"Select files"`.
5. **Responsive overflow at `393dp`, font scale `2.0`** (`spaces_screen.dart`) — Raised the `New Sync Space` wrap threshold from `360dp` → `420dp` with `FittedBox`.
6. **Divergent empty file** (`windows/app/flutter/lib/design_system/components/send_receive_hero.dart`) — Restored from `android/app/flutter` and synced all 4 Flutter trees back to `100.0%` parity.
7. **Dead code cleanup** (`peerlink_app.dart`, `spaces_screen.dart`) — Removed unused imports (`active_transfer_pill.dart`, `persistent_staged_tray.dart`, `peerlink_send_select_view.dart`), unused fields/locals (`isTablet`, `_isSidebarExpanded`, `showExpanded`), and dead `_buildMediaCategoryCard` method.

---

## 2. Security Audit

### A. Secrets, Keys & TLS Scan
Scanned all `.dart` files under `windows/app/flutter/lib` for:
- `SUPABASE_KEY`, `service_role`, `BEGIN RSA`, `PRIVATE KEY`, hardcoded `password = "..."`, hardcoded `api_key = "..."`, `badCertificateCallback`.

**Result:** **0 hardcoded secrets, 0 private keys, 0 TLS `badCertificateCallback` bypasses.**  
*(The only matches were a regex sanitizer inside `ai_gateway_service.dart` that **strips** private keys/hex hashes, a docstring in `node_watchdog_service.dart` documenting diagnostics scrubbing, and empty initializers `String _password = ''`.)*

### B. Findings & Recommended Hardening (Non-Blocking for v1.1.0)

| ID | Severity | Area | Finding | Recommendation |
| :--- | :---: | :--- | :--- | :--- |
| SEC-01 | **Medium** | `received_files_service.dart:818`, `smart_content_sniffer.dart:225`, `files_screen.dart:1183` | Uses `Process.run('cmd', ['/c', 'start', '', path])` / `url` on Windows to open files/URLs. Crafted filenames or URLs containing shell metacharacters could be misinterpreted by `cmd.exe`. | Replace with a validated native `ShellExecuteW` call or strict allow-listed URI scheme check before invoking `start`. Never auto-open received files. |
| SEC-02 | **Medium** | `archive_extractor_service.dart:184`, `windows_node_manager.dart:353` | Invokes `powershell.exe` / `tar.exe` for archive extraction and Windows node helpers. | Verify archive paths against Zip-Slip (`../` path traversal) before extraction and avoid string-interpolated shell commands. |
| SEC-03 | **Low / Info** | `AndroidManifest.xml` | Declares `MANAGE_EXTERNAL_STORAGE` and `android:requestLegacyExternalStorage="true"`. | Appropriate for sideloaded full-access local transfer testing, but Play Store distribution would require scoping down to SAF / MediaStore permissions. |
| SEC-04 | **Low / Info** | `AndroidManifest.xml` | `PeerLinkTileService` is `exported="true"` with `BIND_QUICK_SETTINGS_TILE` permission (correct for Android QS tiles); `MainActivity` is `exported="true"` with launcher + `SEND`/`SEND_MULTIPLE` filters (required for share targets). | No unguarded exported services or receivers found (`PeerLinkForegroundService`, `PairingConfirmationActivity`, `InboundTransferActionReceiver`, and `FileProvider` are all `exported="false"`). |
| SEC-05 | **Fixed** | `AndroidManifest.xml` | Missing `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `BLUETOOTH_ADVERTISE`, legacy `BLUETOOTH`/`BLUETOOTH_ADMIN`, and `REQUEST_INSTALL_PACKAGES`. | Added in v1.1.0 with `usesPermissionFlags="neverForLocation"` on `BLUETOOTH_SCAN` and `maxSdkVersion="30"` on legacy Bluetooth permissions. |

### C. `AGENTS.md` Mandatory Rules Check
- No normal user file content placed in Supabase.
- Discovery is not treated as trust (`DeviceTrustService` & explicit pairing verification retained).
- Non-destructive `Keep Both` conflict resolution and mass-deletion safety holds retained in `SyncBackupService`.
- Received APK files show an explicit confirmation dialog before invoking install.

---

## 3. Runtime & Test Verification Summary

- **Automated Tests:**
  - Full 9-suite pass before final polish: **128/128 passed**.
  - Post-polish verification:
    - `widget_test.dart`, `peerlink_send_select_view_test.dart`, `responsive_viewport_constraints_test.dart`: **93/93 passed**.
    - `widget_test.dart`, `spaces_real_sync_backup_test.dart`: **6/6 passed**.
- **Cross-Platform Parity:** `check_cross_platform_parity.py` → **100.0%** (`334/334` identical across `windows_flutter`, `android_flutter`, `canonical_flutter`, `peerlink-android-studio`).
- **Live Android 17 Emulator (`emulator-5554`, `app-x86_64-release.apk`):**
  - Streamed install: `Success`.
  - Cold launch + tab navigation (`Home`, `Sync`, `Devices`, `Activity`, `Settings`): **0 crashes / 0 `AndroidRuntime:E` / 0 `flutter:E`**.
  - Media discovery: detected `mdn_cc0_flower.mp4` (`1.1 MB`) and `peerlink_test_tone.wav` (`0.3 MB`).
  - `media_kit` / `libmpv` playback: decoded `mdn_cc0_flower.mp4` (`960×540`, `00:02/00:05`) and `peerlink_test_tone.wav` (`00:01/00:03`, Stitch light Now Playing card).
- **Builds Produced:**
  - Android: `app-arm64-v8a-release.apk`, `app-armeabi-v7a-release.apk`, `app-x86_64-release.apk`, `app-release.apk` (universal).
  - Windows: `peerlink.exe` (`58.1s`) packaged into `peerlink-windows-x64-release.zip` (`32.0 MB`).

---

## 4. Untested / Open Items
- **No 2-device real transfer test** was performed in this session (Android ↔ Windows LAN, Hotspot, Direct IP, WebShare, PeerRoom, Phone Clone).
- **No physical Bluetooth radio test** was possible on the emulator.
- **No interactive Windows UI run** was performed after the latest `peerlink.exe` rebuild.
- **Remaining technical debt:** 115 `flutter analyze` warnings (unused imports/locals in untouched secondary modules) and 118 info hints (`withOpacity` deprecation, `prefer_const_constructors`).
