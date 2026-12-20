# PeerLink v1.1.0+2 — Release Notes

**Release Date:** 2026-12-20  
**Branch:** `feature/unified-mobile-shell`  
**Cross-Platform Parity:** `100.0%` (`334/334` identical files across all 4 Flutter trees)

---

## What's New in v1.1.0

### UI/UX Redesign (Stitch Light-Only)
- Enforced strict **light-mode-only** palette (`#F6F8FB` canvas, `#FFFFFF` cards, `#E5EAF1` 1px hairline borders, `#2B66BD` cobalt blue primary, `#ECF2FC` selected container, semantic green/amber/red status pills).
- Replaced cluttered button grids on **Home** (9-button grid) and **Devices** (7-button strip) with clean divided hairline rows and focused bottom sheets.
- Added **floating circular pill top bar** on `Home` and **floating circular pill bottom navigation bar** on mobile (`Home`, `Sync`, `Devices`, `Activity`, `Settings`) with animated `#ECF2FC` active indicators.
- Switched primary and outlined buttons globally to full-pill (`StadiumBorder`).
- Enabled edge-to-edge transparent Android status and gesture navigation bars.

### File Selection & Media Playback
- Renamed `Spaces` → **`Sync`** with plain user-facing wording (`Automatic Folder Sync`, `Check changes`, `Sync Now`, `Safe Backup Snapshots`, `PeerLink / <Space Name>`, `Device: Any paired device`).
- Simplified **`Settings`** and **`Activity`** copy, moving `PORT`, `VERSION`, `HEARTBEATS`, and `TRUST STORE` inside a collapsed **`Advanced / Diagnostics`** section.
- Upgraded **`Select files`** (`PeerLinkSendSelectView`) with:
  - **Curved-square file cards** (`16px` radius) showing **Name**, **Size**, and **Date**.
  - **Grid / Row layout toggle** (`Key('send_select_layout_toggle')`).
  - **Sort pill** (`Newest` → `Name` → `Size`, `Key('send_select_sort_button')`).
  - Contextual photo-location privacy notice shown only on the `Photos` tab.
  - Singular/plural item count fixes (`1 item` vs `2 items`).
- Fixed **`Choose recipient peer`** (`PeerLinkSendRadarView`) header wrapping and locked bottom pills (`QR Pair`, `Web Beam`, `Hotspot`) to single-line equal height.
- Wired direct **Play** buttons in `Videos` and `Audio` tabs to `VideoTheaterPlayer` (`media_kit` / `libmpv`).
- Added a dedicated **Stitch light Now Playing card** and light top/bottom chrome for audio-only tracks (`.mp3`, `.wav`, `.m4a`, `.aac`, `.flac`, `.ogg`, `.opus`, `.wma`), plus restored `FloatingAudioMiniPlayer` (shown *only* while audio is actively playing).

### Android Platform Fixes
- Added missing Bluetooth runtime permissions (`BLUETOOTH`, `BLUETOOTH_ADMIN` `maxSdkVersion="30"`, `BLUETOOTH_SCAN` `neverForLocation`, `BLUETOOTH_CONNECT`, `BLUETOOTH_ADVERTISE`) for Android 12–17 offline BT features.
- Added `REQUEST_INSTALL_PACKAGES` for explicit user-confirmed APK installs.

### Bug / Lint Cleanup
- Removed unused imports and dead variables in `peerlink_app.dart` (`active_transfer_pill.dart`, `persistent_staged_tray.dart`, `isTablet`, `_isSidebarExpanded`, `showExpanded`).
- Removed unused `_buildMediaCategoryCard` helper and `peerlink_send_select_view.dart` import from `spaces_screen.dart`.

---

## Consolidated Release Artifacts (`releases/v1.1.0/`)

| File | Platform | Size | SHA-256 |
| :--- | :--- | :---: | :--- |
| `app-arm64-v8a-release.apk` | Android ARM64 (recommended) | `42.6 MB` | `3259f4a59c36965370dc554e6cf0da946d6b6c94a90ec367c23166a9bf2df6da` |
| `app-armeabi-v7a-release.apk` | Android ARMv7 | `38.2 MB` | `855d5306822cc87272940423c72ce3058e3c6f9ed7f63dcf77be089a46057a6a` |
| `app-x86_64-release.apk` | Android x86_64 / Emulator | `48.4 MB` | `2a235e844ec28dc287d86f7676988973c4b036094d61e021411ed627cf1762df` |
| `app-release.apk` | Android Universal | `116.5 MB` | `64be8c50f328144009c489132d742166ae560347eb9b94d210f378a2a58fc924` |
| `peerlink-windows-x64-release.zip` | Windows x64 Desktop | `32.0 MB` | `b5ebea749bfee587205e76f56dab7693301dd1746fcf0d5bac0936cfa48517a7` |

*(Checksums verified in `releases/v1.1.0/SHA256SUMS.txt`.)*

---

## Known Limitations / Pending Hardware Tests
- Live 2-device transfers (Android ↔ Windows over Wi-Fi, Hotspot, Direct IP, WebShare, PeerRoom, Phone Clone) were not run in this automated pass.
- Physical Bluetooth hardware radios (`BT Share`, `BT Chat`, `BT Call`) require real devices to verify end-to-end.
- Video frame previews inside `Select files → Videos` currently use a play-icon placeholder (no thumbnail extractor package installed).
- Visual GPU surface rendering of video frames should be confirmed on a physical ARM64 phone (emulator enforces `media_kit` software rendering).
- Windows `peerlink.exe` was freshly compiled (`58.1s`) but not interactively UI-tested after this pass.
