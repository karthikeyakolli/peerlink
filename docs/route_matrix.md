# PeerLink Unified Application — Route Matrix

**Document:** `docs/route_matrix.md`  
**Branch:** `feature/unified-mobile-shell`  
**Architecture:** Unified Single Navigation Shell with 5 Primary Destinations, Global Action App Bar, and Four Connected Functional Domains.

---

## 1. Top-Level Shell Navigation Destinations

| Destination ID | Display Label | Shell Index | Destination Widget | Arguments / State | State Preservation Strategy | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `DEST_HOME` | Home | 0 | `HomeDashboardScreen` | `onNavigate: (index)` | `IndexedStack` + `PageStorageKey('tab_home_scroll')` | Interactive home telemetry, quick action launcher, recent files carousel | `widget_test.dart`, `four_modes_and_dedicated_flows_test.dart` |
| `DEST_BROWSE` | Browse | 1 | `FileManagerHomeScreen` | `onNavigate: (index)`, `showBottomNav: false` | `IndexedStack` + `PageStorageKey('tab_browse_scroll')` | Unified browser hosting File Manager (Vault & Device), Media Hub, and Document Studio | `widget_test.dart`, `files_ecosystem_and_document_studio_test.dart` |
| `DEST_SPACES` | Spaces | 2 | `SpacesScreen` | `onNavigate: (index)` | `IndexedStack` + `PageStorageKey('tab_spaces_scroll')` | Real-time space sync status, snapshot tree, backup scheduler | `spaces_real_sync_backup_test.dart`, `spaces_sidebar_and_cinematic_experience_test.dart` |
| `DEST_ACTIVITY`| Activity | 3 | `ActivityScreen` | Subsumes Transfers, History, and Live Telemetry | `IndexedStack` + `PageStorageKey('tab_activity_scroll')` | Real-time transfer speedometers, resumable session controllers, and audit journal | `activity_journal_recovery_test.dart`, `transfer_speedometer_telemetry_test.dart` |
| `DEST_DEVICES` | Devices | 4 | `DevicesScreen` | `onNavigate: (index)` | `IndexedStack` + `PageStorageKey('tab_devices_scroll')` | Discovered peers, trust state, pairing manager, remote access authorizations | `devices_trust_access_test.dart`, `qr_pairing_authenticated_sheet_test.dart` |

---

## 2. Global Actions & Overlays

| Action ID | Trigger | Target Component | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `ACTION_SEARCH` | Top AppBar Search Button or `Ctrl+F` | `SearchScreen` | `initialQuery?: String`, `initialScope?: SearchScope` | Omni-search across files, spaces, transfers, settings with highlight matches | `search_settings_files_real_test.dart`, `search_versioning_and_cleaner_test.dart` |
| `ACTION_SHARE` | Top AppBar Share Button or Floating Dock | `ContextualShareSheet` | `initialPaths?: List<String>` | Staged files ready for PeerBeam, Web Beam, or Burner Share generation | `simplified_sharing_flow_test.dart`, `end_to_end_send_and_consent_test.dart` |
| `ACTION_SETTINGS`| Top AppBar Settings / Avatar Button | `SettingsScreen` | `targetSection?: String` | Modifies `AppSettingsService` with immediate persistence to disk | `app_settings_service_test.dart`, `search_settings_files_real_test.dart` |
| `ACTION_CANARY` | Top AppBar Shield Icon | `CanaryGuardDialog` | System integrity status | Displays ransomware detection status, audit hash, and quarantine status | `quarantine_vault_test.dart` |

---

## 3. Four-Domain Cross-Navigation Route Matrix

### Domain 1: File Manager (inside Browse)

| Source Action | Target Route / Screen | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- |
| Tap File (PDF) | `DocumentStudioRoute` → `DocumentReaderView` | `pdfPath: file.path` | Full-screen reader at 60fps with SHA-256 integrity seal | `files_ecosystem_and_document_studio_test.dart` |
| Tap File (Audio) | `FloatingAudioMiniPlayer` & Audio Jukebox | `mediaItem: file.toMediaItem()` | Plays audio via `AudioPlayerService` with equalizer and notification controls | `audio_player_and_archive_studio_test.dart` |
| Tap File (Video) | `MediaHubRoute` → `VideoTheaterPlayer` | `videoPath: file.path` | Hardware-accelerated native playback via `libmpv-2.dll` | `video_engine_gestures_and_player_test.dart` |
| Tap File (Photo) | `MediaHubRoute` → `PhotoDetailViewer` | `imagePath: file.path` | Zoomable photo viewer with EXIF metadata inspector | `universal_viewer_and_visibility_test.dart` |
| Tap File (Archive) | `ArchiveStudioScreen` | `archivePath: file.path` | Lists archive tree and extracts to target directory without shell freeze | `archive_extractor_service_test.dart` |
| Multi-Select > "Beam Send" | `ContextualShareSheet` | `paths: selectedPaths` | Stages files into `FileStagingService` and opens radar | `directory_transfer_staging_test.dart` |
| Multi-Select > "Compile to PDF" | `DocumentStudioRoute` → `PageOrganizerView` | `imagePaths: selectedPaths` | Assembles multi-page PDF document saved to storage | `document_studio_2_1_workflow_consolidation_test.dart` |
| Context Menu > "Safe Folder" | `SafeFolderService.moveToSafeFolder` | `path: file.path`, `pin: userPin` | Encrypted AES-256 payload moved to quarantine/safe vault | `quarantine_vault_test.dart` |
| Context Menu > "DoD Shred" | `DodShredderDialog` | `path: file.path`, `passes: 3` | Overwritten 3 passes and unlinked from filesystem | `storage_cleaner_and_batch_renamer_test.dart` |
| Context Menu > "Tag File" | `VirtualTagPicker` | `path: file.path`, `tagId: String` | Metadata index updated with virtual color tag | `received_vault_batch_actions_test.dart` |
| Context Menu > "Batch Rename" | `BatchRenameDialog` | `paths: selectedPaths`, `pattern: String` | Renamed on disk and updated in metadata store | `storage_cleaner_and_batch_renamer_test.dart` |
| Storage Scope Toggle | `FileManagerHomeScreen` scope switcher | `scope: Vault | Device` | Filters view to received vault directory or full device storage | `received_vault_view_test.dart` |

---

### Domain 2: Media Hub (opened from Browse and Home)

| Source Action | Target Route / Screen | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- |
| Mode 1 Switcher | `MediaHubFlowView` | `initialTab: all | photos | videos | audio | docs` | Shows categorized media grid with fast thumbnails | `four_modes_and_dedicated_flows_test.dart` |
| Tap Video Clip | `VideoTheaterPlayer` | `videoItem: item` | Native playback; never simulated fallback in production | `video_engine_gestures_and_player_test.dart` |
| Tap Audio Track | `AudioPlayerService` | `audioItem: item` | Plays audio with equalizer preset and sleep timer | `audio_player_and_archive_studio_test.dart` |
| Video Controls > Trim | `MediaTrimmerDialog` | `videoPath: path`, `startMs: int`, `endMs: int` | Generates trimmed media clip saved to output directory | `video_pip_and_media_trimmer_test.dart` |
| Video Controls > Extract Audio | `AudioExtractorService` | `videoPath: path` | Extracted `.m4a` saved to audio storage and indexed | `video_engine_and_file_converter_test.dart` |
| Video Controls > Frame Grab | `FrameCaptureService` | `videoPath: path`, `positionMs: int` | High-res PNG snapshot saved to pictures directory | `video_engine_and_file_converter_test.dart` |
| Media Hub > "Share Media" | `ContextualShareSheet` | `paths: [item.path]` | Stages media item into `FileStashTrayService` | `simplified_sharing_flow_test.dart` |

---

### Domain 3: Share (Universal Action + Activity Integration)

| Source Action | Target Route / Screen | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- |
| Tap "Beam Send" | `ContextualShareSheet` | `initialPaths: paths` | Discovers nearby peers via mDNS/BLE radar and beams payload | `real_send_workflow_test.dart` |
| Tap "Web Beam" | `WebBeamServerDialog` | `paths: paths`, `pinAuth: bool` | Spins up local HTTP server on port 8080/random with QR code | `web_beam_server_service_test.dart` |
| Tap "Burner Share" | `EphemeralBurnerDialog` | `paths: paths`, `ttlSeconds: int`, `maxDownloads: int` | Expiring download link that self-destructs after limits | `ephemeral_burner_and_web_upload_test.dart` |
| Tap "PeerRoom" | `PeerRoomScreen` | `roomId: String`, `isHost: bool` | Collaborative room for group sharing and WatchTogether | `webdav_turbo_peerroom_watchtogether_test.dart` |
| Tap "Hotspot Tether" | `HotspotQrDialog` | `ssid: String`, `password: String` | Displays Wi-Fi Direct / Hotspot QR for zero-network pairing | `auto_accept_and_convenience_features_test.dart` |
| Incoming Beam Request | `IncomingConsentBanner` | `transferId: String`, `sender: PeerInfo` | User accepts or declines; upon accept, streams to disk | `end_to_end_send_and_consent_test.dart` |
| Active Transfer Pill | `ActivityScreen` (Transfers Tab) | `transferId: String` | Real-time speedometer, pause/resume, cancel controls | `transfer_speedometer_telemetry_test.dart` |
| Share Completion Notification | `ActivityScreen` (History Tab) | `journalId: String` | Verifies SHA-256 seal and opens file location in Browse | `activity_journal_recovery_test.dart` |

---

### Domain 4: Document Studio (Scan, Edit, Convert — Highest Priority)

| Source Action | Target Route / Screen | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- |
| Tap "Scan Document" | `DocumentStudioScreen` → `DocumentCameraView` | `CameraLease` from `CameraArbiterService` | Captures high-res photos into active `ScanSession` | `real_doc_scanner_features_test.dart` |
| Post-Capture | `DocumentCropperView` | `imagePath: path`, `corners: QuadCorners` | Applies perspective transform and auto-crops boundary | `document_studio_core_engine_test.dart` |
| Filter Selection | `DocumentEnhancerView` | `preset: B&W | Color | Magic | Contrast` | Generates enhanced image preview with real pixel pipeline | `document_studio_core_engine_test.dart` |
| OCR Extraction | `DocumentOcrView` | `imagePath: path` | Extracts text into clipboard or creates searchable PDF | `document_studio_2_1_workflow_consolidation_test.dart` |
| Page Management | `DocumentPageOrganizerView` | `session: ScanSession` | Reorders, rotates, deletes, or appends pages | `document_studio_ui_flow_test.dart` |
| Save / Export | `DocumentExportDialog` | `format: PDF | JPG | TXT`, `quality: High | Web` | Writes final verified document to Vault or storage | `document_camera_and_storage_lifecycle_test.dart` |
| Tap "All Tools" | `DocumentToolboxView` | Category filter (Organize, Security, Edit, etc.) | Interactive grid of all 12 professional PDF tools | `files_ecosystem_and_document_studio_test.dart` |
| Tool: Merge PDFs | `ToolMergePdfsDialog` | `pdfPaths: List<String>` | Concatenates PDFs into a single new verified PDF file | `document_studio_core_engine_test.dart` |
| Tool: Split PDF | `ToolSplitPdfDialog` | `pdfPath: String`, `range: PageRange` | Extracts requested pages into separate PDF file | `document_studio_core_engine_test.dart` |
| Tool: Compress PDF | `ToolCompressPdfDialog` | `pdfPath: String`, `level: Low | Med | High` | Compresses raster streams and reduces file size | `document_studio_core_engine_test.dart` |
| Tool: Password Protect | `ToolProtectPdfDialog` | `pdfPath: String`, `password: String` | Encrypts PDF with AES-256 user password | `document_studio_core_engine_test.dart` |
| Tool: Unlock PDF | `ToolUnlockPdfDialog` | `pdfPath: String`, `password: String` | Removes encryption given correct password | `document_studio_core_engine_test.dart` |
| Tool: Watermark | `ToolWatermarkPdfDialog` | `pdfPath: String`, `text: String`, `opacity: double` | Stamps text watermark onto each page | `document_studio_core_engine_test.dart` |
| Document Studio > Share | `ContextualShareSheet` | `paths: [exportedPdfPath]` | Stages exported PDF for instant PeerBeam transmission | `document_studio_2_1_workflow_consolidation_test.dart` |

---

## 4. Spaces, Devices & Settings Routes

| Source Action | Target Route / Screen | Arguments | Output Contract | Verification Test |
| :--- | :--- | :--- | :--- | :--- |
| Spaces > "Create Space" | `CreateSpaceDialog` | `name: String`, `folderPath: String`, `mode: BiDir | Backup` | Initializes Merkle sync state and starts background watcher | `spaces_real_sync_backup_test.dart` |
| Spaces > "Restore Snapshot"| `SnapshotRestoreDialog` | `spaceId: String`, `snapshotId: String` | Restores files to target directory with integrity verification | `spaces_real_sync_backup_test.dart` |
| Devices > "Pair via QR" | `QrPairingSheet` | `CameraLease` from `CameraArbiterService` | Mutually authenticates cryptographic keys via Ed25519 | `qr_pairing_authenticated_sheet_test.dart` |
| Devices > "Remote Access" | `RemoteScopedBrowser` | `deviceId: String`, `remoteRoot: String` | Scoped directory browser of remote device files | `remote_scoped_browser_test.dart` |
| Settings > Storage Config | `StorageSettingsSection` | `newVaultPath: String` | Migrates vault pointer and verifies write permissions | `app_settings_service_test.dart` |
| Settings > Security & Trust| `SecuritySettingsSection`| `pin: String`, `biometricEnabled: bool` | Configures app lock and Safe Folder security | `dual_pane_clipboard_and_biometric_test.dart` |

---

## 5. Intent, Deep-Link & Cold-Start Routes

| Entry Vector | Handler | Target Route | Output Contract |
| :--- | :--- | :--- | :--- |
| Android `ACTION_SEND` (File) | `AndroidNodeBridge.sharedFilesStream` | `ContextualShareSheet.show` | Stages received URI(s) into `FileStagingService` without resetting active tab |
| Android `ACTION_SEND` (Text) | `AndroidNodeBridge.consumePendingShareIntent` | `QuickTextService.addSnippet` | Preserves snippet in text history and offers quick transmission |
| Cold-Start Launch | `MainNavigationShell.initState` | `FirstRunPermissionsScreen` (if unconfigured) or Tab 0 | Normalizes database indices and verifies platform permissions |
| App Resumed from Background | `MainNavigationShell` lifecycle listener | Refreshes active tab streams | Syncs live transfer telemetry and background sync states |
