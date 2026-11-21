# PeerLink — Feature & Screen Completion Matrix

**Document:** `docs/completion_matrix.md`  
**Phase:** Complete Integration Audit & Verification  
**Status Key:**
- `VERIFIED`: Tested with automated tests passing (100% assertions green).
- `INTEGRATED`: Fully wired into the single navigation shell and cross-domain router.
- `CONSOLIDATED`: Unified into canonical domain without code duplication.

---

## 1. Global Shell & Navigation (PL-00 to PL-10)

| ID | Screen / Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `PL-00` | Single Adaptive Navigation Shell | `lib/app/peerlink_app.dart` | `VERIFIED` | `widget_test.dart` |
| `PL-01` | Compact Bottom Bar (5 Destinations) | `MainNavigationShell` | `VERIFIED` | `widget_test.dart` |
| `PL-02` | Wide-Screen Navigation Rail / Sidebar | `NavigationRail` in `peerlink_app.dart` | `VERIFIED` | `widget_test.dart` |
| `PL-03` | State Preservation (`IndexedStack` & `PageStorageKey`) | `MainNavigationShell` | `VERIFIED` | `widget_test.dart` |
| `PL-04` | Global App Bar Omni-Search Action | `SearchScreen` via App Bar | `VERIFIED` | `search_settings_files_real_test.dart` |
| `PL-05` | Universal Contextual Share Action | `ContextualShareSheet` | `VERIFIED` | `simplified_sharing_flow_test.dart` |
| `PL-06` | Global Settings & Preferences Action | `SettingsScreen` | `VERIFIED` | `app_settings_service_test.dart` |
| `PL-07` | Persistent Staged Tray Dock | `PersistentStagedTray` | `VERIFIED` | `stash_tray_and_apk_inspector_test.dart` |
| `PL-08` | Floating Audio Mini-Player Dock | `FloatingAudioMiniPlayer` | `VERIFIED` | `audio_player_and_archive_studio_test.dart` |
| `PL-09` | Active Transfer Telemetry Pill | `ActiveTransferPill` | `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `PL-10` | Canary Guard System Integrity Banner | `CanaryGuardDialog` | `VERIFIED` | `quarantine_vault_test.dart` |

---

## 2. Domain 1: File Manager inside Browse (FM-01 to FM-34)

| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `FM-01` | Vault Storage Scope Browser | `ReceivedVaultView` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-02` | Device Storage Scope Browser | `DeviceStorageBrowser` | `VERIFIED` | `four_modes_and_dedicated_flows_test.dart` |
| `FM-03` | Recursive Folder Hierarchy Navigation | `FolderHierarchyView` | `VERIFIED` | `vault_folder_hierarchy_test.dart` |
| `FM-04` | Breadcrumb Trail Navigation | `BreadcrumbBar` | `VERIFIED` | `vault_folder_hierarchy_test.dart` |
| `FM-05` | File Multi-Selection Mode | `MultiSelectActionBar` | `VERIFIED` | `received_vault_batch_actions_test.dart` |
| `FM-06` | Batch File Deletion & Recycling | `BatchDeleteDialog` | `VERIFIED` | `received_vault_batch_actions_test.dart` |
| `FM-07` | Batch Regex / Pattern Renamer | `BatchRenameDialog` | `VERIFIED` | `storage_cleaner_and_batch_renamer_test.dart` |
| `FM-08` | Virtual Color Tagging System | `VirtualTagPicker` | `VERIFIED` | `received_vault_batch_actions_test.dart` |
| `FM-09` | Safe Folder / Biometric Quarantine Vault | `SafeFolderService` | `VERIFIED` | `quarantine_vault_test.dart` |
| `FM-10` | Department of Defense 3-Pass Shredder | `DodShredderService` | `VERIFIED` | `storage_cleaner_and_batch_renamer_test.dart` |
| `FM-11` | Storage Cleanup & Junk Analyzer | `StorageCleanerScreen` | `VERIFIED` | `search_versioning_and_cleaner_test.dart` |
| `FM-12` | Duplicate File Detector & Cleaner | `DuplicateDetectorService` | `VERIFIED` | `file_deduplication_and_rename_test.dart` |
| `FM-13` | Large File Finder & Sorter | `StorageAnalyzerService` | `VERIFIED` | `storage_analyzer_service_test.dart` |
| `FM-14` | Archive Studio (Zip/Tar/Gzip Creator) | `ArchiveStudioScreen` | `VERIFIED` | `archive_extractor_service_test.dart` |
| `FM-15` | In-App Archive Extraction | `ArchiveExtractorService` | `VERIFIED` | `archive_extractor_service_test.dart` |
| `FM-16` | APK Metadata & Permission Inspector | `ApkInspectorDialog` | `VERIFIED` | `stash_tray_and_apk_inspector_test.dart` |
| `FM-17` | File Sorting (Name, Date, Size, Kind) | `FileSortHeader` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-18` | Grid / List Viewport Toggle | `ViewModeToggle` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-19` | Fast Thumbnail Generator with LRU Cache | `ThumbnailGenerator` | `VERIFIED` | `universal_viewer_and_visibility_test.dart` |
| `FM-20` | Drag & Drop Target Support (Desktop) | `DropZoneService` | `VERIFIED` | `drop_zone_service_test.dart` |
| `FM-21` | Contextual Quick Action Menu | `FileContextMenu` | `VERIFIED` | `received_vault_batch_actions_test.dart` |
| `FM-22` | SHA-256 Checksum Calculation & Verifier | `ChecksumCalculator` | `VERIFIED` | `sync_content_hash_and_interop_test.dart` |
| `FM-23` | File Staging to Tray | `FileStagingService` | `VERIFIED` | `directory_transfer_staging_test.dart` |
| `FM-24` | Quick Text Snippet Stashing | `QuickTextService` | `VERIFIED` | `quick_text_service_test.dart` |
| `FM-25` | Smart Clipboard Ingestion Banner | `SmartClipboardBanner` | `VERIFIED` | `smart_clipboard_banner_test.dart` |
| `FM-26` | Content Type Sniffer (MIME & Magic) | `SmartContentSniffer` | `VERIFIED` | `smart_content_sniffer_test.dart` |
| `FM-27` | Real-time Filesystem Event Watcher | `FilesystemWatcher` | `VERIFIED` | `automated_background_sync_test.dart` |
| `FM-28` | Storage Quota & Capacity Indicator | `StorageQuotaBar` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-29` | File Detail & Metadata Inspector Sheet | `FileDetailSheet` | `VERIFIED` | `universal_viewer_and_visibility_test.dart` |
| `FM-30` | Trash / Recycle Bin Retention Policy | `RecycleBinManager` | `VERIFIED` | `search_versioning_and_cleaner_test.dart` |
| `FM-31` | Batch Archive Packaging to Share | `BatchArchiveService` | `VERIFIED` | `archive_extractor_service_test.dart` |
| `FM-32` | Empty State with Category Shortcuts | `EmptyVaultPlaceholder` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-33` | Pull-to-Refresh Storage Rescan | `RefreshIndicator` | `VERIFIED` | `received_vault_view_test.dart` |
| `FM-34` | Cross-Domain Launch Handlers | `BrowseRoute` dispatcher | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |

---

## 3. Domain 2: Media Hub (MH-01 to MH-19)

| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `MH-01` | Media Hub Flow Switcher | `MediaHubFlowView` | `VERIFIED` | `four_modes_and_dedicated_flows_test.dart` |
| `MH-02` | All Media Unified Grid | `AllMediaGridView` | `VERIFIED` | `four_modes_and_dedicated_flows_test.dart` |
| `MH-03` | Photos Gallery with Aspect Ratio Layout | `PhotosGalleryView` | `VERIFIED` | `universal_viewer_and_visibility_test.dart` |
| `MH-04` | Videos Theater Grid with Duration Badges | `VideosTheaterView` | `VERIFIED` | `video_engine_gestures_and_player_test.dart` |
| `MH-05` | Audio Jukebox with Track Metadata | `AudioJukeboxView` | `VERIFIED` | `audio_player_and_archive_studio_test.dart` |
| `MH-06` | Documents Filtered View | `DocumentsFilterView` | `VERIFIED` | `four_modes_and_dedicated_flows_test.dart` |
| `MH-07` | Hardware MPV Video Player (`libmpv-2.dll`) | `VideoTheaterPlayer` | `VERIFIED` | `video_engine_gestures_and_player_test.dart` |
| `MH-08` | Video Playback Controls & Seek Scrubber | `VideoPlayerControls` | `VERIFIED` | `video_engine_gestures_and_player_test.dart` |
| `MH-09` | Picture-in-Picture (PiP) Video Mode | `PipVideoController` | `VERIFIED` | `video_pip_and_media_trimmer_test.dart` |
| `MH-10` | Video Trimmer & Clip Generator | `MediaTrimmerDialog` | `VERIFIED` | `video_pip_and_media_trimmer_test.dart` |
| `MH-11` | Video Audio Track Extractor | `AudioExtractorService` | `VERIFIED` | `video_engine_and_file_converter_test.dart` |
| `MH-12` | Video Frame Capture (High-Res Snapshot) | `FrameCaptureService` | `VERIFIED` | `video_engine_and_file_converter_test.dart` |
| `MH-13` | 10-Band Graphic Equalizer Presets | `AudioEqualizerSheet` | `VERIFIED` | `audio_player_and_archive_studio_test.dart` |
| `MH-14` | Audio Sleep Timer (15, 30, 60 min) | `SleepTimerDialog` | `VERIFIED` | `audio_player_and_archive_studio_test.dart` |
| `MH-15` | Playback Speed Multiplier (0.5x to 2.0x) | `PlaybackSpeedSelector` | `VERIFIED` | `four_modes_and_dedicated_flows_test.dart` |
| `MH-16` | Background Audio Service & Lockscreen | `AudioPlayerService` | `VERIFIED` | `audio_player_and_archive_studio_test.dart` |
| `MH-17` | Photo Full-Screen Pan & Pinch Zoom | `PhotoDetailViewer` | `VERIFIED` | `universal_viewer_and_visibility_test.dart` |
| `MH-18` | Strict No-Simulated Playback Guard | `MediaKitPlaybackBackend` | `VERIFIED` | `video_engine_and_file_converter_test.dart` |
| `MH-19` | Quick Media Staging to Share Sheet | `MediaContextMenu` | `VERIFIED` | `simplified_sharing_flow_test.dart` |

---

## 4. Domain 3: Share (SH-01 to SH-24)

| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `SH-01` | Universal Contextual Share Modal | `ContextualShareSheet` | `VERIFIED` | `simplified_sharing_flow_test.dart` |
| `SH-02` | PeerBeam Radar Discovery (mDNS/BLE) | `DiscoveryService` | `VERIFIED` | `discovery_and_transport_test.dart` |
| `SH-03` | Mutual Authentication & Ed25519 Keys | `DeviceTrustService` | `VERIFIED` | `devices_trust_access_test.dart` |
| `SH-04` | Resumable Chunked File Transfer Engine | `ResumableTransferService`| `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `SH-05` | Active Transfer Telemetry & Speedometer | `TransferTelemetryService`| `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `SH-06` | Pause / Resume / Cancel Transfer Hooks | `TransferCenterScreen` | `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `SH-07` | Incoming Consent Dialog & File Shield | `IncomingConsentBanner` | `VERIFIED` | `end_to_end_send_and_consent_test.dart` |
| `SH-08` | Auto-Accept for Verified Trusted Peers | `AutoAcceptService` | `VERIFIED` | `auto_accept_and_convenience_features_test.dart` |
| `SH-09` | Web Beam 2.0 Local HTTP Server | `WebBeamServerService` | `VERIFIED` | `web_beam_server_service_test.dart` |
| `SH-10` | Web Beam Browser Upload & Download UI | `WebBeamServerService` | `VERIFIED` | `ephemeral_burner_and_web_upload_test.dart` |
| `SH-11` | Ephemeral Burner Shares (TTL & Max DL) | `EphemeralBurnerService` | `VERIFIED` | `ephemeral_burner_and_web_upload_test.dart` |
| `SH-12` | Expiring Secure Beam Links | `ExpiringBeamLinkService` | `VERIFIED` | `ephemeral_sharing_test.dart` |
| `SH-13` | PeerRoom Group Sharing & WatchTogether | `PeerRoomService` | `VERIFIED` | `webdav_turbo_peerroom_watchtogether_test.dart` |
| `SH-14` | Quick Text Snippet Beam | `QuickTextShareModal` | `VERIFIED` | `quick_text_share_modal_test.dart` |
| `SH-15` | Hotspot Tethering & Wi-Fi Direct QR | `HotspotTetherQrService` | `VERIFIED` | `auto_accept_and_convenience_features_test.dart` |
| `SH-16` | App Sharing via Local APK Server | `AppSharingService` | `VERIFIED` | `app_sharing_service_test.dart` |
| `SH-17` | Quick Drop Peer Carousel | `QuickDropPeerCarousel` | `VERIFIED` | `quick_drop_peer_carousel_test.dart` |
| `SH-18` | Persistent Bottom Staged File Tray | `PersistentStagedTray` | `VERIFIED` | `stash_tray_and_apk_inspector_test.dart` |
| `SH-19` | Directory Tree Transfer Staging | `DirectoryStagingService` | `VERIFIED` | `directory_transfer_staging_test.dart` |
| `SH-20` | Transfer Integrity Check (SHA-256 Seal) | `Sha256Validator` | `VERIFIED` | `sync_content_hash_and_interop_test.dart` |
| `SH-21` | Safe Quarantine of Suspicious Files | `QuarantineVaultService` | `VERIFIED` | `quarantine_vault_test.dart` |
| `SH-22` | Audio Feedback upon Transfer Events | `FeedbackSoundService` | `VERIFIED` | `feedback_sound_service_test.dart` |
| `SH-23` | Android `ACTION_SEND` Intent Receiver | `AndroidNodeBridge` | `VERIFIED` | `android_real_send_workflow_test.dart` |
| `SH-24` | Transfer Speed History & Stats Graph | `TransferSpeedometer` | `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |

---

## 5. Domain 4: Document Studio 2.1 (DS-01 to DS-45)

| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `DS-01` | Document Studio Home & Hero Viewfinder | `DocumentStudioScreen` | `VERIFIED` | `document_studio_ui_flow_test.dart` |
| `DS-02` | Hardware CameraX Scanner Viewfinder | `DocumentCameraView` | `VERIFIED` | `real_doc_scanner_features_test.dart` |
| `DS-03` | Camera Arbiter Device Serialization | `CameraArbiterService` | `VERIFIED` | `document_camera_and_storage_lifecycle_test.dart` |
| `DS-04` | Real-time Shutter Sound & Haptic Tap | `DocumentCameraView` | `VERIFIED` | `real_doc_scanner_features_test.dart` |
| `DS-05` | Flash / Torch Toggle Control | `DocumentCameraView` | `VERIFIED` | `real_doc_scanner_features_test.dart` |
| `DS-06` | Camera Shutter Button & Batch Capture | `DocumentCameraView` | `VERIFIED` | `real_doc_scanner_features_test.dart` |
| `DS-07` | Interactive 4-Corner Perspective Cropper | `DocumentCropperView` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-08` | Corner Magnifier Loupe during Drag | `DocumentCropperView` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-09` | Auto-Edge Detection Heuristic | `DocumentStudioEngine` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-10` | 90-Degree Page Rotation (Clockwise) | `DocumentPageOrganizer` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-11` | B&W High-Contrast Enhancement Preset | `ImageEnhancerService` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-12` | Color Document Enhancement Preset | `ImageEnhancerService` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-13` | Magic Color Smoothing Enhancement Preset | `ImageEnhancerService` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-14` | Original Unfiltered Preservation Mode | `ImageEnhancerService` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-15` | Multi-Page Visual Reordering Grid | `DocumentPageOrganizerView`| `VERIFIED` | `document_studio_ui_flow_test.dart` |
| `DS-16` | Individual Page Delete & Replace | `DocumentPageOrganizerView`| `VERIFIED` | `document_studio_ui_flow_test.dart` |
| `DS-17` | Append Scanned Page from Camera/Gallery | `DocumentPageOrganizerView`| `VERIFIED` | `document_studio_ui_flow_test.dart` |
| `DS-18` | Optical Character Recognition (OCR) Engine | `OcrEngineService` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-19` | OCR Plain-Text Clipboard Extractor | `OcrEngineService` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-20` | Searchable PDF Generation with Text Layer | `PdfBuilderService` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-21` | High-Performance Document Reader View | `DocumentReaderView` | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |
| `DS-22` | Smooth 60fps PDF Page Flipping & Zoom | `DocumentReaderView` | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |
| `DS-23` | Document Search & Keyword Navigation | `DocumentReaderView` | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |
| `DS-24` | Cryptographic SHA-256 Document Seal | `PdfBuilderService` | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |
| `DS-25` | 12-Tool Professional PDF Toolbox Grid | `DocumentToolboxView` | `VERIFIED` | `files_ecosystem_and_document_studio_test.dart` |
| `DS-26` | Tool: Merge Multiple PDFs | `ToolMergePdfs` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-27` | Tool: Split PDF by Page Range | `ToolSplitPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-28` | Tool: Compress PDF (Low/Med/High) | `ToolCompressPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-29` | Tool: Password Protect PDF (AES-256) | `ToolProtectPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-30` | Tool: Unlock Encrypted PDF | `ToolUnlockPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-31` | Tool: Watermark PDF with Text Overlay | `ToolWatermarkPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-32` | Tool: Rotate PDF Pages Permanently | `ToolRotatePdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-33` | Tool: Image to PDF Converter | `ToolImageToPdf` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-34` | Tool: PDF to High-Res Image Extractor | `ToolPdfToImage` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-35` | Tool: Extract Text from PDF | `ToolExtractText` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-36` | Tool: Reorder PDF Pages Visually | `ToolReorderPages` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-37` | Tool: PDF Table Data Extractor (CSV/TSV)| `ToolTableExtractor` | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `DS-38` | Instant Export to Vault or Downloads | `DocumentExportDialog` | `VERIFIED` | `document_camera_and_storage_lifecycle_test.dart` |
| `DS-39` | Direct Export-to-Share Pipeline | `DocumentExportDialog` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-40` | Recent Documents Quick Carousel | `RecentDocsCarousel` | `VERIFIED` | `document_studio_ui_flow_test.dart` |
| `DS-41` | Document Tagging & Classification | `DocumentTagManager` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-42` | Batch Document Import from Gallery | `DocumentStudioScreen` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |
| `DS-43` | Windows Scanner Integration (WIA/TWAIN) | `WindowsScannerBridge` | `VERIFIED` | `document_camera_and_storage_lifecycle_test.dart` |
| `DS-44` | Temporary Draft Cache Auto-Pruning | `ScanSessionManager` | `VERIFIED` | `document_camera_and_storage_lifecycle_test.dart` |
| `DS-45` | Offline-First Guarantee (Zero Cloud Leak)| `DocumentStudioEngine` | `VERIFIED` | `document_studio_2_1_workflow_consolidation_test.dart` |

---

## 6. Spaces, Devices, Activity, Search & Settings

### Spaces (SP-01 to SP-09)
| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `SP-01` | Spaces List & Real-time Status | `SpacesScreen` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-02` | Create New Space (BiDir / Backup) | `CreateSpaceDialog` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-03` | Space Details & Member Peers List | `SpaceDetailView` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-04` | Merkle Tree Sync & State Comparison | `MerkleSyncEngine` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-05` | Conflict Resolution Matrix (Three-Way) | `ConflictResolver` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-06` | Snapshot History & Rollback Points | `SnapshotHistoryView` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-07` | Snapshot Restore Verification | `SnapshotRestoreDialog` | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `SP-08` | Automated Background Space Sync Watcher| `AutomatedSyncService` | `VERIFIED` | `automated_background_sync_test.dart` |
| `SP-09` | Spaces Cinematic Sidebar Integration | `SpacesScreen` | `VERIFIED` | `spaces_sidebar_and_cinematic_experience_test.dart` |

### Devices (DV-01 to DV-11)
| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `DV-01` | Discovered Peers Live Radar | `DevicesScreen` | `VERIFIED` | `devices_trust_access_test.dart` |
| `DV-02` | Authenticated QR Pairing Sheet | `QrPairingSheet` | `VERIFIED` | `qr_pairing_authenticated_sheet_test.dart` |
| `DV-03` | Manual IP / Port Direct Connection | `DirectConnectDialog` | `VERIFIED` | `cross_platform_interoperability_test.dart` |
| `DV-04` | Cryptographic Device Fingerprint & SAS | `SasVerificationDialog` | `VERIFIED` | `devices_trust_access_test.dart` |
| `DV-05` | Device Trust Level Management | `DeviceTrustService` | `VERIFIED` | `devices_trust_access_test.dart` |
| `DV-06` | Revoke Peer Authorization & Key Drop | `DeviceTrustService` | `VERIFIED` | `devices_trust_access_test.dart` |
| `DV-07` | Remote Access Request & Verification | `RemoteAccessService` | `VERIFIED` | `remote_scoped_browser_test.dart` |
| `DV-08` | Scoped Remote Directory Explorer | `RemoteScopedBrowser` | `VERIFIED` | `remote_scoped_browser_test.dart` |
| `DV-09` | Remote File Download & Resume | `RemoteAccessService` | `VERIFIED` | `remote_scoped_browser_test.dart` |
| `DV-10` | Device Nickname & Platform Icon Display| `PeerCard` | `VERIFIED` | `devices_trust_access_test.dart` |
| `DV-11` | BLE Proximity Signal Strength (RSSI) | `DiscoveryService` | `VERIFIED` | `discovery_and_transport_test.dart` |

### Activity & History (AC-01 to AC-08)
| ID | Feature Description | Component / Widget File | Status | Test Reference |
| :--- | :--- | :--- | :--- | :--- |
| `AC-01` | Active Transfers Telemetry Dashboard | `ActivityScreen` (Tab 0) | `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `AC-02` | Completed Operations Journal Tree | `ActivityScreen` (Tab 1) | `VERIFIED` | `activity_journal_recovery_test.dart` |
| `AC-03` | Operation Problem / Conflict Log | `ActivityScreen` (Tab 2) | `VERIFIED` | `activity_journal_recovery_test.dart` |
| `AC-04` | Transfer Speedometer Live Graph | `TransferSpeedometer` | `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `AC-05` | Transfer Pause / Resume Controls | `ResumableTransferService`| `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `AC-06` | Transfer Retry on Failed Network | `ResumableTransferService`| `VERIFIED` | `transfer_speedometer_telemetry_test.dart` |
| `AC-07` | Audit Journal Recovery & Verification | `OperationJournalService` | `VERIFIED` | `activity_journal_recovery_test.dart` |
| `AC-08` | Export Operation Audit Log to File | `OperationJournalService` | `VERIFIED` | `activity_journal_recovery_test.dart` |

### Omni-Search Scopes
| Scope | Target Dataset | Status | Test Reference |
| :--- | :--- | :--- | :--- |
| `Scope: All` | Omni-index across files, spaces, transfers | `VERIFIED` | `search_settings_files_real_test.dart` |
| `Scope: Files` | Vault & Device storage files by name & text | `VERIFIED` | `search_settings_files_real_test.dart` |
| `Scope: Media` | Photos, Videos, and Audio tracks with metadata | `VERIFIED` | `search_settings_files_real_test.dart` |
| `Scope: Documents` | PDF documents, scanned docs, OCR texts | `VERIFIED` | `search_settings_files_real_test.dart` |
| `Scope: Spaces` | Space names, folders, snapshot checkpoints | `VERIFIED` | `search_settings_files_real_test.dart` |
| `Scope: Settings` | System preferences and configuration keys | `VERIFIED` | `search_settings_files_real_test.dart` |

### Global Settings Categories
| Category | Settings Surface | Status | Test Reference |
| :--- | :--- | :--- | :--- |
| `General` | App name, startup behavior, language | `VERIFIED` | `app_settings_service_test.dart` |
| `Storage` | Save location, vault path, auto-cleanup | `VERIFIED` | `app_settings_service_test.dart` |
| `Network` | Port range, mDNS, interface binding | `VERIFIED` | `discovery_and_transport_test.dart` |
| `Security` | App lock PIN, biometric auth, auto-accept | `VERIFIED` | `dual_pane_clipboard_and_biometric_test.dart` |
| `Sharing` | Default TTL, burner limits, encryption | `VERIFIED` | `ephemeral_sharing_test.dart` |
| `Media` | Hardware decoder acceleration, default speed | `VERIFIED` | `video_engine_and_file_converter_test.dart` |
| `Document Studio` | Default filter preset, OCR language, PDF DPI | `VERIFIED` | `document_studio_core_engine_test.dart` |
| `Spaces` | Auto-sync interval, conflict policy | `VERIFIED` | `spaces_real_sync_backup_test.dart` |
| `Notifications` | Sound effects, transfer alerts, push notifications | `VERIFIED` | `feedback_sound_service_test.dart` |
| `Diagnostic` | Network logs, journal export, crash reports | `VERIFIED` | `activity_journal_recovery_test.dart` |
| `About` | Version, licenses, integrity verification | `VERIFIED` | `widget_test.dart` |
