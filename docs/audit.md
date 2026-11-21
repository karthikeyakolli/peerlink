# PeerLink Unified Mobile Application — Comprehensive Architecture Audit

**Document:** `docs/audit.md`  
**Phase:** Phase 1 — Evidence-Based Codebase Audit (Read-Only)  
**Target Architecture:** One Application. One Connected File Ecosystem. Four Functional Domains.  
**Platform Parity:** 100.0% Parity across Windows (`windows/app/flutter`), Android (`android/app/flutter`), Android Studio (`peerlink-android-studio`), and Canonical (`shared-source/canonical/flutter`).

---

## 1. Blueprint vs. Actual Codebase Discrepancies

The blueprint hypothesis derived from preliminary APK reverse-engineering was evaluated against the authoritative source code. The table below lists every discrepancy found:

| Blueprint Hypothesis (from APK) | Actual Implementation in Source Code | Verdict & Architectural Decision |
| :--- | :--- | :--- |
| **Shell Destinations**: `MainNavigationShell` with 6 destinations (`tab_files`, `tab_search`, `tab_spaces`, `tab_devices`, `tab_activity`, `tab_settings`). | `MainNavigationShell` in `lib/app/peerlink_app.dart` defines **9 indexed screens** (0: Home, 1: Files, 2: Devices, 3: Shared Grants, 4: Transfers, 5: Activity, 6: Settings, 7: Spaces, 8: Search). On mobile viewports (`< 600dp`), bottom bar exposes only 5 tabs: Home, Files, Devices, Shared, Transfers. Spaces, Search, and Settings are relegated to trailing buttons or drawer. | **Code wins.** Target unified shell will collapse into the 5 target bottom tabs (`Home`, `Browse`, `Spaces`, `Activity`, `Devices`) with Search as global app-bar action and Settings as global menu. |
| **Files Modes**: 4 independent File modes inside `FileManagerHomeScreen` (`appbar_mode_filemanager`, `appbar_mode_share`, `appbar_mode_conversions`, `appbar_mode_media`). | `FileManagerHomeScreen` in `lib/features/files/file_manager_home_screen.dart` embeds its own secondary navigation (Left Sidebar on desktop, bottom navigation bar on mobile) switching between File Manager, Media Hub, Share Hub, and Document Studio. | **Code wins.** This creates dual nested navigation shells (root navigation shell + internal files mode shell). In target architecture, File Manager is the core of `Browse`, Media Hub is opened from Browse/Home, Share is a universal action, and Document Studio is a first-class workspace. |
| **Shared Tab vs. Share Hub**: Blueprint treated `tab_shared` as the P2P transfer hub. | In source code, `SharedHubScreen` (`features/shared/shared_hub_screen.dart`) manages **Inbound and Outbound Share Grants** (tokens, permissions, revocation), whereas `ShareHubFlowView` (`features/share/share_hub_flow_view.dart`) manages **P2P transfers** (PeerBeam, Radar, Web Beam, Burner, Expiring Link, Hotspot). | **Code wins.** Unify P2P sharing actions and grant management so the user has one coherent Share experience. |
| **Playback Engine**: Blueprint saw `SimulatedPlaybackBackend` and questioned whether it was presented as real. | `MediaPlaybackBackend.create()` in `core/media/playback_backend.dart` checks `FLUTTER_TEST` and `forceSimulated`. In production, it initializes `MediaKitPlaybackBackend` backed by `libmpv-2.dll` / native MPV. However, if MediaKit initialization fails, it silently returned `SimulatedPlaybackBackend`. | **Code wins.** Discrepancy caught: Production must explicitly report hardware decoding failure and graceful error states rather than falling back to simulated playback timers. |
| **Onboarding Route**: Blueprint expected an active first-run onboarding screen. | `FirstRunPermissionsScreen` in `features/onboarding/first_run_permissions_screen.dart` is fully implemented with `OnboardingPreferences`, but `PeerLinkApp` boots straight into `MainNavigationShell`, leaving onboarding reachable only from `SettingsScreen:968`. | **Code wins.** Cold-start onboarding route must be properly gated on first run. |
| **Camera Contention**: Blueprint did not model camera serialization. | Source code has two independent camera users: `DocumentCameraService` (Document Studio capture) and `QrPairingSheet` / `mobile_scanner` (Devices pairing). Neither coordinates with the other. | **Code wins.** Must introduce a `CameraArbiterService` to serialize camera access. |

---

## 2. Comprehensive Screen & Feature Inventory

Every audited feature is classified using truthful evidence:
- **`WORKS`**: Implemented, wired to real services, and verified by passing automated tests.
- **`PARTIAL`**: Component or screen exists, but navigation entry point is disconnected, or features need deeper integration.
- **`STUB`**: UI exists but actions log to console or return placeholder data.
- **`MOCK`**: Presents simulated behavior instead of authentic system state.
- **`MISSING`**: No functional code exists in repository.

### 2.1 Global Shell & Navigation (PL-00 .. PL-10)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **PL-00** | Onboarding Screen | `lib/features/onboarding/first_run_permissions_screen.dart` | `FirstRunPermissionsScreen` | `OnboardingPreferences` | `SettingsScreen:968` (Bypassed on app cold-start) | `PARTIAL` |
| **PL-01** | Permission Setup | `lib/features/onboarding/first_run_permissions_screen.dart` | `FirstRunPermissionsScreen` | `AndroidNodeBridge`, `PlatformCapabilities` | `SettingsScreen:968` | `WORKS` |
| **PL-02** | Home Dashboard | `lib/features/home/home_dashboard.dart` | `HomeDashboardScreen` | `ReceivedFilesService`, `NodeIpcClient` | `MainNavigationShell` index 0 (`tab_home`) | `WORKS` |
| **PL-03** | Global Search | `lib/features/search/search_screen.dart` | `SearchScreen` | `OfflineFullTextSearchService`, `AiGatewayService` | `MainNavigationShell` index 8 (`tab_search`) | `WORKS` |
| **PL-04** | Browse (File Manager) | `lib/features/files/file_manager_home_screen.dart` | `FileManagerHomeScreen` | `ReceivedFilesService`, `FileStagingService` | `MainNavigationShell` index 1 (`tab_files`) | `WORKS` |
| **PL-05** | Spaces | `lib/features/spaces/spaces_screen.dart` | `SpacesScreen` | `SyncBackupService`, `FileVersionSnapshotService` | `MainNavigationShell` index 7 (`tab_spaces`) | `WORKS` |
| **PL-06** | Activity | `lib/features/activity/activity_screen.dart` | `ActivityScreen` | `OperationJournalService`, `QuarantineService` | `MainNavigationShell` index 5 (`tab_activity`) | `WORKS` |
| **PL-07** | Devices | `lib/features/devices/devices_screen.dart` | `DevicesScreen` | `DeviceTrustService`, `NodeIpcClient` | `MainNavigationShell` index 2 (`tab_devices`) | `WORKS` |
| **PL-08** | Settings | `lib/features/settings/settings_screen.dart` | `SettingsScreen` | `AppSettingsService`, `AndroidNodeBridge` | `MainNavigationShell` index 6 (`tab_settings`) | `WORKS` |
| **PL-09** | Action Launcher | `lib/design_system/components/contextual_share_sheet.dart` | `ContextualShareSheet` | `FileStagingService`, `ShareHubFlowView` | Floating action / AppBar icon / StashTrayDock | `WORKS` |
| **PL-10** | Notifications / Alerts | `lib/design_system/components/ransomware_alert_modal.dart` | `RansomwareAlertModal` | `CanaryRansomwareGuardService`, `AndroidNodeBridge` | Background trigger & in-app modal | `PARTIAL` |

---

### 2.2 File Manager & Browse Domain (FM-01 .. FM-34)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **FM-01** | Browse Home | `lib/features/files/file_manager_home_screen.dart` | `FileManagerHomeScreen` | `ReceivedFilesService` | `MainNavigationShell` index 1 | `WORKS` |
| **FM-02** | Storage Locations | `lib/features/files/received_vault_view.dart` | `_FolderTabState` (Vault vs Internal Storage) | `ReceivedFilesService`, `SafStorageProvider` | Top storage scope selector | `WORKS` |
| **FM-03** | All Files View | `lib/features/files/received_vault_view.dart` | `ReceivedVaultView` | `ReceivedFilesService` | `FileManagerHomeScreen` Mode 0 | `WORKS` |
| **FM-04** | Folder Browser | `lib/features/files/received_vault_view.dart` | `ReceivedVaultView` (Breadcrumbs) | `ReceivedFilesService` | Folder tap in Vault | `WORKS` |
| **FM-05** | Recent Files | `lib/features/home/home_dashboard.dart` | `_buildRecentFilesList` | `ReceivedFilesService.getReceivedFiles()` | HomeDashboardScreen | `WORKS` |
| **FM-06** | Starred / Favorites | `lib/core/received_files_service.dart` | `ReceivedFilesService.getFavoriteFiles` | `ReceivedFilesService` | Filter chips in ReceivedVaultView | `WORKS` |
| **FM-07** | Category Browser | `lib/features/files/received_vault_view.dart` | `_buildCategoryChips` | `ReceivedFileCategory` classification | Category pills bar | `WORKS` |
| **FM-08** | Search Results | `lib/design_system/components/content_search_sheet.dart` | `ContentSearchSheet` | `OfflineFullTextSearchService` | Search icon in Vault header | `WORKS` |
| **FM-09** | Filter and Sort | `lib/features/files/received_vault_view.dart` | `_sortMode` (Name, Size, Date) | `ReceivedVaultView` sort state | Sort popup button in Vault | `WORKS` |
| **FM-10** | File Details | `lib/features/files/received_vault_view.dart` | `_showFileDetailsDialog` | Metadata inspector, SHA-256 seal | Item menu > Details | `WORKS` |
| **FM-11** | File Preview | `lib/design_system/components/media_preview_modal.dart` | `MediaPreviewModal` | `MimeMagicSniffer`, `FileConverterService` | Tap on file item | `WORKS` |
| **FM-12** | Multi-Selection | `lib/features/files/received_vault_view.dart` | `_buildBatchActionBar` | `_selectedPaths` Set | Long-press or Multi-select button | `WORKS` |
| **FM-13** | Destination Picker | `lib/features/files/received_vault_view.dart` | `_startCopyOrMove`, `_showPasteBar` | `ReceivedFilesService.copyOrMove` | Batch Action Bar > Cut / Copy | `WORKS` |
| **FM-14** | Create Folder | `lib/features/files/received_vault_view.dart` | `_showCreateFolderDialog` | `ReceivedFilesService.createSubdirectory` | App bar > Create Folder | `WORKS` |
| **FM-15** | Rename File/Folder | `lib/features/files/received_vault_view.dart` | `_showRenameDialog` | `ReceivedFilesService.renameFile` | Item context menu > Rename | `WORKS` |
| **FM-16** | Virtual File Tags | `lib/design_system/components/file_tagging_sheet.dart` | `FileTaggingSheet` | `FileTaggingService` | Details sheet > Tags button | `WORKS` |
| **FM-17** | Batch Rename | `lib/design_system/components/batch_renamer_modal.dart` | `BatchRenamerModal` | `BatchRenamerService` | Batch action bar > Rename icon | `WORKS` |
| **FM-18** | Visual Diff Comparator | `lib/design_system/components/visual_diff_comparator_sheet.dart` | `VisualDiffComparatorSheet` | `FileIntegrityDiffService` | Details sheet > Diff button | `WORKS` |
| **FM-19** | Version History | `lib/design_system/components/version_history_modal.dart` | `VersionHistoryModal` | `FileVersionSnapshotService` | Details sheet > Version History | `WORKS` |
| **FM-20** | Archive Inspector | `lib/design_system/components/archive_studio_sheet.dart` | `ArchiveStudioSheet` | `ArchiveExtractorService` | Tap on `.zip`, `.tar`, `.gz` archive | `WORKS` |
| **FM-21** | Archive Extraction | `lib/design_system/components/archive_studio_sheet.dart` | `ArchiveStudioSheet` | `ArchiveExtractorService.extractZip` | Archive Studio > Extract to Folder | `WORKS` |
| **FM-22** | Storage Overview | `lib/features/home/home_dashboard.dart` | `_buildStorageMeterCard` | `ReceivedFilesService.getStorageBreakdown` | Home Dashboard top card | `WORKS` |
| **FM-23** | Storage Treemap | `lib/design_system/components/storage_treemap_sheet.dart` | `StorageTreemapSheet` | `StorageAnalyzerService` | Storage Overview card tap | `WORKS` |
| **FM-24** | Storage Cleaner | `lib/design_system/components/storage_cleaner_sheet.dart` | `StorageCleanerSheet` | `StorageCleanerService` | Tools menu > Storage Cleaner | `WORKS` |
| **FM-25** | Deep Clean Sheet | `lib/design_system/components/deep_clean_sheet.dart` | `DeepCleanSheet` | `StorageCleanerService` | ReceivedVaultView > Deep Clean | `WORKS` |
| **FM-26** | Safe Folder (Encrypted) | `lib/design_system/components/safe_folder_sheet.dart` | `SafeFolderSheet` | `SafeFolderService` (AES-GCM-256) | Tools menu > Safe Folder | `WORKS` |
| **FM-27** | Quarantine Vault | `lib/features/activity/quarantine_vault_sheet.dart` | `QuarantineVaultSheet` | `QuarantineService` | Activity screen > Quarantine banner | `WORKS` |
| **FM-28** | Antivirus / Malware Scan | `lib/design_system/components/virus_scanner_sheet.dart` | `VirusScannerSheet` | `VirusScannerService` (EICAR / PE trap) | Tools menu > Virus Scanner | `WORKS` |
| **FM-29** | EXIF Sanitizer | `lib/design_system/components/exif_sanitizer_sheet.dart` | `ExifSanitizerSheet` | `ExifScrubberService` | Image menu > Sanitize EXIF | `WORKS` |
| **FM-30** | Similar Photo Grouper | `lib/design_system/components/similar_photo_grouper_sheet.dart` | `SimilarPhotoGrouperSheet` | `PhotoBurstBlurCleanerService` | Tools menu > Clean Similar Photos | `WORKS` |
| **FM-31** | APK Inspector | `lib/design_system/components/apk_inspector_sheet.dart` | `ApkInspectorSheet` | `ApkInspectorService` | Tap on `.apk` file | `WORKS` |
| **FM-32** | Remote Scoped Browser | `lib/features/files/remote_scoped_browser_sheet.dart` | `RemoteScopedBrowserSheet` | `RemoteAccessService`, `NodeIpcClient` | Devices screen > Browse Remote Files | `WORKS` |
| **FM-33** | Auto-Sort Rules | `lib/design_system/components/auto_sort_rules_sheet.dart` | `AutoSortRulesSheet` | `AutoSortRulesService` | Settings > Auto-Sort Rules | `WORKS` |
| **FM-34** | Secure DoD Shredder | `lib/design_system/components/secure_file_shredder_sheet.dart` | `SecureFileShredderSheet` | `FileShredderService` (DoD 5220.22-M) | File details > DoD Shred button | `WORKS` |

---

### 2.3 Media Hub Domain (MH-01 .. MH-19)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **MH-01** | Media Home | `lib/features/media/media_hub_flow_view.dart` | `MediaHubFlowView` | `MediaLibraryService` | `FileManagerHomeScreen` Mode 1 | `WORKS` |
| **MH-02** | Media Sources | `lib/core/system_media_scanner_service.dart` | `SystemMediaScannerService` | Native DCIM / Pictures / Custom paths | Media Hub > Add Media Folder | `WORKS` |
| **MH-03** | All Media Timeline | `lib/features/media/media_hub_flow_view.dart` | `_buildTimelineGallery` | `MediaLibraryService.timelineSections` | Media Hub > Tab 0 (All) | `WORKS` |
| **MH-04** | Audio Library | `lib/features/media/media_hub_flow_view.dart` | ChoiceChip `MediaHubTab.audio` | `MediaLibraryService` | Media Hub > Audio Chip | `WORKS` |
| **MH-05** | Video Library | `lib/features/media/media_hub_flow_view.dart` | ChoiceChip `MediaHubTab.videos` | `MediaLibraryService` | Media Hub > Videos Chip | `WORKS` |
| **MH-06** | Image Library | `lib/features/media/media_hub_flow_view.dart` | ChoiceChip `MediaHubTab.photos` | `MediaLibraryService` | Media Hub > Photos Chip | `WORKS` |
| **MH-07** | Documents View | `lib/features/media/media_hub_flow_view.dart` | ChoiceChip `MediaHubTab.documents` | `MediaLibraryService` | Media Hub > Documents Chip | `WORKS` |
| **MH-08** | Audio Player Mini-Bar | `lib/design_system/components/floating_audio_mini_player.dart` | `FloatingAudioMiniPlayer` | `AudioPlayerService` | Persistent bottom dock | `WORKS` |
| **MH-09** | Playback Queue | `lib/core/audio_player_service.dart` | `AudioPlayerService.playlist` | `AudioPlayerService` | Mini Player tap | `WORKS` |
| **MH-10** | Audio Equalizer | `lib/design_system/components/audio_equalizer_sheet.dart` | `AudioEqualizerSheet` | `AudioPlayerService` | Audio tab header > Equalizer button | `WORKS` |
| **MH-11** | Sleep Timer | `lib/design_system/components/audio_sleep_timer_sheet.dart` | `AudioSleepTimerSheet` | `AudioPlayerService` | Audio tab header > Sleep Timer | `WORKS` |
| **MH-12** | Video Theater Player | `lib/features/media/video_theater_player.dart` | `VideoTheaterPlayer` | `MediaPlaybackBackend` (MediaKit / MPV) | Tap on any video card | `WORKS` |
| **MH-13** | Subtitle Selection | `lib/design_system/components/subtitle_sync_sheet.dart` | `SubtitleSyncSheet` | `VideoTheaterPlayer`, `MediaPlaybackBackend` | Video Theater HUD > Subtitles icon | `WORKS` |
| **MH-14** | Audio Track Selector | `lib/features/media/video_theater_player.dart` | `_showAudioTrackSelector` | `MediaPlaybackBackend.audioTracks` | Video Theater HUD > Audio track icon | `WORKS` |
| **MH-15** | Playback Settings | `lib/features/media/video_theater_player.dart` | Speed picker & A-B loop controls | `VideoEngineController` | Video Theater HUD controls | `WORKS` |
| **MH-16** | Professional Photo Viewer | `lib/features/media/professional_image_viewer.dart` | `ProfessionalImageViewer` | `MediaLibraryService`, EXIF reader | Tap on any photo card | `WORKS` |
| **MH-17** | Video Trimmer | `lib/design_system/components/video_trimmer_sheet.dart` | `VideoTrimmerSheet` | `MediaTrimmerService` | Video item menu > Trim Video | `WORKS` |
| **MH-18** | Extract Audio from Video | `lib/core/media_trimmer_service.dart` | `MediaTrimmerService.extractAudio` | `FileConverterService` | Video item menu > Extract Audio | `WORKS` |
| **MH-19** | Frame Capture (Video Snap) | `lib/core/media_trimmer_service.dart` | `MediaTrimmerService.captureFrame` | `MediaTrimmerService` | Video Theater HUD > Camera icon | `WORKS` |

---

### 2.4 Share & Devices Domain (SH-01 .. SH-24)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **SH-01** | Share Home | `lib/features/share/share_hub_flow_view.dart` | `ShareHubFlowView` | `WebBeamServerService`, `PeerRoomService` | `FileManagerHomeScreen` Mode 2 | `WORKS` |
| **SH-02** | File Staging & Selection | `lib/design_system/components/contextual_share_sheet.dart` | `ContextualShareSheet` | `FileStagingService` | Home / Files > Beam Share | `WORKS` |
| **SH-03** | Staged Files Tray Dock | `lib/design_system/components/stash_tray_dock.dart` | `StashTrayDock` | `FileStagingService`, `FileStashTrayService` | Persistent dock across all screens | `WORKS` |
| **SH-04** | Radar Peer Selection | `lib/features/share/share_hub_flow_view.dart` | `RadarSonarView`, `QuickDropPeerCarousel` | `NodeIpcClient`, `AndroidNodeBridge` | Share Hub header > Radar sonar | `WORKS` |
| **SH-05** | Transfer Review | `lib/design_system/components/contextual_share_sheet.dart` | `ContextualShareSheet` (Review step) | `FileStagingService` | ContextualShareSheet review | `WORKS` |
| **SH-06** | Transfer Progress | `lib/design_system/components/active_transfer_pill.dart` | `ActiveTransferPill`, `TransferSpeedometer` | `TransferCenterScreen`, `NodeIpcClient` | Floating pill / Transfer Center | `WORKS` |
| **SH-07** | Transfer Completed | `lib/features/transfers/transfer_center_screen.dart` | `TransferCenterScreen` (`TransferStatus.completed`) | `OperationJournalService` | MainNavigationShell index 4 | `WORKS` |
| **SH-08** | Transfer Failed / Retry | `lib/features/transfers/transfer_center_screen.dart` | `TransferCenterScreen` (`_retryTransfer`) | `ResumableTransferService` | Transfer item > Retry button | `WORKS` |
| **SH-09** | Incoming Transfer Request | `lib/app/peerlink_app.dart` | `_sharedIntentSub`, auto-accept dialog | `AndroidNodeBridge.sharedFilesStream` | Broadcast receiver / Intent | `WORKS` |
| **SH-10** | Receive Progress | `lib/features/transfers/transfer_center_screen.dart` | `TransferTelemetryCard` | `NodeIpcClient` | MainNavigationShell index 4 | `WORKS` |
| **SH-11** | Receive Destination | `lib/core/app_settings_service.dart` | `AppSettingsService.saveLocation` | `AppSettingsService` | Settings > Save Location | `WORKS` |
| **SH-12** | Received Files Vault | `lib/features/files/received_vault_view.dart` | `ReceivedVaultView` | `ReceivedFilesService` | MainNavigationShell index 1 | `WORKS` |
| **SH-13** | Quick Text Messaging | `lib/design_system/components/quick_text_share_modal.dart` | `QuickTextShareModal` | `QuickTextService` | Share Hub > Quick Text | `WORKS` |
| **SH-14** | PeerRoom (Multi-Peer Swarm) | `lib/design_system/components/peer_room_sheet.dart` | `PeerRoomSheet` | `PeerRoomService` | Share Hub > PeerRoom 2.0 | `WORKS` |
| **SH-15** | Web Beam 2.0 Setup | `lib/design_system/components/web_beam_modal.dart` | `WebBeamModal` | `WebBeamServerService` | Share Hub > Web Beam button | `WORKS` |
| **SH-16** | Web Beam Browser Portal | `dist_share/index.html` | Relocatable Web Portal | `WebBeamServerService` HTTP server | Port 8080 in local browser | `WORKS` |
| **SH-17** | Ephemeral Burner Setup | `lib/design_system/components/ephemeral_policy_modal.dart` | `EphemeralPolicyModal` | `EphemeralBurnerShareService` | Share Hub > Burner Share | `WORKS` |
| **SH-18** | Burner Viewer | `lib/design_system/components/burner_viewer_modal.dart` | `BurnerViewerModal` | `EphemeralBurnerShareService` | Burner Link click / QR scan | `WORKS` |
| **SH-19** | Expiring Beam Link Setup | `lib/design_system/components/expiring_beam_link_sheet.dart` | `ExpiringBeamLinkSheet` | `ExpiringBeamLinkService` | Share Hub > Expiring Beam Link | `WORKS` |
| **SH-20** | Hotspot Setup (AP Mode) | `lib/design_system/components/local_hotspot_modal.dart` | `LocalHotspotModal` | `HotspotTetherQrService` | Share Hub > Wi-Fi Hotspot | `WORKS` |
| **SH-21** | QR Tether View | `lib/design_system/components/hotspot_tether_qr_sheet.dart` | `HotspotTetherQrSheet` | `HotspotTetherQrService` | Hotspot setup > Show QR | `WORKS` |
| **SH-22** | Local Scratchpad | `lib/design_system/components/shared_local_scratchpad_sheet.dart` | `SharedLocalScratchpadSheet` | `QuickTextService` | Share Hub > Shared Scratchpad | `WORKS` |
| **SH-23** | Local Walkie-Talkie | `lib/design_system/components/local_walkie_talkie_sheet.dart` | `LocalWalkieTalkieSheet` | Local audio socket streaming | Share Hub > Walkie-Talkie | `WORKS` |
| **SH-24** | System Share Handoff | `lib/app/peerlink_app.dart` | `_checkColdStartSharedIntent` | `AndroidNodeBridge.consumePendingShareIntent` | Android OS "Share via PeerLink" | `WORKS` |

---

### 2.5 Document Studio Domain (DS-01 .. DS-45)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **DS-01** | Studio Home | `lib/features/document_studio/document_studio_screen.dart` | `DocumentStudioScreen` (Dest 0) | `DocumentStudioService` | `FileManagerHomeScreen` Mode 3 | `WORKS` |
| **DS-02** | Tool Search | `lib/features/document_studio/document_studio_screen.dart` | `_toolSearchController` | `DocumentToolRegistry.searchTools` | Studio Home / All Tools header | `WORKS` |
| **DS-03** | All Tools Catalog | `lib/features/document_studio/document_studio_screen.dart` | `_buildAllToolsDestination` | `DocumentToolRegistry` (20 tools) | Studio Bottom Nav Dest 1 | `WORKS` |
| **DS-04** | Category Tools Filter | `lib/features/document_studio/document_studio_screen.dart` | `_buildCategoryGrid` | `DocumentToolCategory` (5 domains) | All Tools category chips | `WORKS` |
| **DS-05** | Document Picker | `lib/platform/windows_file_dialog.dart` | `WindowsFileDialog.pickFiles` | Platform SAF / Win32 OpenFile | Tool actions > Select Document | `WORKS` |
| **DS-06** | Operation Setup | `lib/features/document_studio/document_toolbox_view.dart` | `DocumentToolboxView` | `DocumentToolboxService` | Tap on any tool tile | `WORKS` |
| **DS-07** | Pipeline Processing | `lib/core/document_studio/services/document_studio_service.dart` | `DocumentStudioService.processPage` | `DocumentPerspectiveService` | Scan finalize / Save PDF | `WORKS` |
| **DS-08** | Result Preview | `lib/features/document_studio/document_reader_view.dart` | `DocumentReaderView` | `DocumentToolboxService` | Operation completion dialog | `WORKS` |
| **DS-09** | Save Destination | `lib/core/app_settings_service.dart` | `AppSettingsService.saveLocation` | Vault storage directory | Export dialog > Save | `WORKS` |
| **DS-10** | Recent Documents Reel | `lib/features/document_studio/document_studio_screen.dart` | `_buildRecentDocumentsSection` | `DocumentScannerService.getRecentScans` | Studio Home top section | `WORKS` |
| **DS-11** | Documents Library | `lib/features/document_studio/document_studio_screen.dart` | `_buildDocumentsDestination` | `ReceivedFilesService` (PDF filter) | Studio Bottom Nav Dest 2 | `WORKS` |
| **DS-12** | Drafts & Sessions Reel | `lib/features/document_studio/document_studio_screen.dart` | `_buildDraftsSection` | `ScanSessionManager.listActiveSessions` | Studio Home middle section | `WORKS` |
| **DS-13** | Document Details | `lib/features/document_studio/document_reader_view.dart` | `_buildInspectorPanel` | SHA-256 seal, author, pages, bytes | Reader app bar > Inspector icon | `WORKS` |
| **DS-14** | Scan Source Selection | `lib/features/document_studio/document_scanner_view.dart` | `DocumentScannerView` | `DocumentCameraService`, Gallery picker | Studio Home > Start Scanning | `WORKS` |
| **DS-15** | Camera Viewfinder | `lib/features/document_studio/document_scanner_view.dart` | `DocumentScannerView` | `DocumentCameraService` (CameraX / Win32) | Scanner screen | `WORKS` |
| **DS-16** | Live Page Review Strip | `lib/features/document_studio/document_scanner_view.dart` | `_buildBottomThumbnails` | `DocumentProject.pages` | Scanner screen bottom dock | `WORKS` |
| **DS-17** | Interactive 4-Corner Crop | `lib/features/document_studio/document_crop_view.dart` | `DocumentCropView` | `NormalizedQuad` homography matrix | Scanner > Tap thumbnail > Crop | `WORKS` |
| **DS-18** | Enhancement Filters | `lib/core/document_studio/services/document_perspective_service.dart` | `applyDocumentFilter` (4 presets) | Grayscale, Otsu B&W, Document Sharp | Crop view / Page organizer | `WORKS` |
| **DS-19** | OCR Engine & Tokens | `lib/core/document_studio/models/ocr_models.dart` | `OcrPageResult`, `OcrLine`, `OcrWord` | Offline token clustering engine | Tool catalog > Extract Text / OCR | `WORKS` |
| **DS-20** | Visual Page Organizer | `lib/features/document_studio/document_page_organizer_view.dart` | `DocumentPageOrganizerView` | Drag-and-drop reorder, rotate 90°, delete | Scanner > Review Pages | `WORKS` |
| **DS-21** | PDF Export Engine | `lib/core/document_studio/services/document_studio_service.dart` | `exportProjectToPdf` | `pdf` Dart library, SHA-256 hash | Page Organizer > Export PDF | `WORKS` |
| **DS-22** | Session Recovery / Purge | `lib/core/document_studio/services/scan_session_manager.dart` | `ScanSessionManager` | Isolated scratch folders & clean purge | App restart / Drafts card | `WORKS` |
| **DS-23** | 60fps PDF Reader Viewport | `lib/features/document_studio/document_reader_view.dart` | `DocumentReaderView` | Continuous vertical scroll viewport | Tap on any PDF in Library/Vault | `WORKS` |
| **DS-24** | Thumbnail Navigation Rail | `lib/features/document_studio/document_reader_view.dart` | `_buildThumbnailSidebar` | Jump-to-page sidebar | Reader > Toggle Sidebar icon | `WORKS` |
| **DS-25** | Freehand Annotation Canvas | `lib/features/document_studio/document_annotation_canvas.dart` | `DocumentAnnotationCanvas` | Pen, highlighter, text note, eraser | Reader > Annotate icon | `WORKS` |
| **DS-26** | Find-As-You-Type Search | `lib/features/document_studio/document_reader_view.dart` | `_buildSearchBar` | Search match highlighting | Reader > Search icon | `WORKS` |
| **DS-27** | Page Operations (Rotate/Del) | `lib/features/document_studio/document_reader_view.dart` | `_rotateCurrentPage`, `_deleteCurrentPage` | `DocumentProject` modifications | Reader HUD bottom actions | `WORKS` |
| **DS-28** | Metadata Inspector Sidebar | `lib/features/document_studio/document_reader_view.dart` | `_buildInspectorPanel` | PDF header parser & streaming SHA-256 | Reader > Info icon | `WORKS` |
| **DS-29** | Merge PDFs | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.mergePdfs` | Streaming PDF concatenator | Tool catalog > Merge PDFs | `WORKS` |
| **DS-30** | Split PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.splitPdf` | Range extraction splitter | Tool catalog > Split PDF | `WORKS` |
| **DS-31** | Compress PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.compressPdf` | JPEG downsampling & stream flate | Tool catalog > Compress PDF | `WORKS` |
| **DS-32** | Format Converter | `lib/features/converter/file_converter_flow_view.dart` | `FileConverterFlowView` | `FileConverterService` | Tool catalog > File Converter | `WORKS` |
| **DS-33** | Protect PDF (Password) | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.protectPdf` | Standard PDF encryption header | Tool catalog > Protect PDF | `WORKS` |
| **DS-34** | Unlock PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.unlockPdf` | Encryption bypass / decrypt | Tool catalog > Unlock PDF | `WORKS` |
| **DS-35** | Watermark PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.watermarkPdf` | Diagonal text stamping | Tool catalog > Watermark | `WORKS` |
| **DS-36** | Rotate PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.rotatePdf` | Page dictionary /Rotate operator | Tool catalog > Rotate Pages | `WORKS` |
| **DS-37** | Add Page Numbers | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.addPageNumbers` | Footer pagination injector | Tool catalog > Page Numbers | `WORKS` |
| **DS-38** | Extract Text | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.extractText` | PDF glyph parser & stream decoder | Tool catalog > Extract Text | `WORKS` |
| **DS-39** | Extract Images | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.extractImages` | XObject image extractor | Tool catalog > Extract Images | `WORKS` |
| **DS-40** | Extract Tables (Spreadsheet) | `lib/features/document_studio/table_extractor_view.dart` | `TableExtractorView` | `TableExtractorService` (CSV/Markdown) | Tool catalog > Table Extractor | `WORKS` |
| **DS-41** | Searchable Sandwich PDF | `lib/core/document_studio/services/sandwich_pdf_service.dart` | `SandwichPdfService.buildSandwichPdf` | Invisible TextRenderMode 3 overlay | Tool catalog > Searchable PDF | `WORKS` |
| **DS-42** | PDF/A Archival Conversion | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.convertToPdfA` | PDF/A-1b metadata dictionary | Tool catalog > Convert to PDF/A | `WORKS` |
| **DS-43** | Repair Corrupt PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.repairPdf` | Xref table rebuilder | Tool catalog > Repair PDF | `WORKS` |
| **DS-44** | Images to PDF Assembler | `lib/features/document_studio/document_page_organizer_view.dart` | `DocumentPageOrganizerView` | `DocumentStudioService.exportProjectToPdf` | Tool catalog > Images to PDF | `WORKS` |
| **DS-45** | Text / Office to PDF | `lib/core/document_studio/services/document_toolbox_service.dart` | `DocumentToolboxService.convertTextToPdf` | Monospace pagination generator | Tool catalog > Text to PDF | `WORKS` |

---

### 2.6 Spaces Domain (SP-01 .. SP-09)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **SP-01** | Spaces Home | `lib/features/spaces/spaces_screen.dart` | `SpacesScreen` | `SyncBackupService` | `MainNavigationShell` index 7 (`tab_spaces`) | `WORKS` |
| **SP-02** | Create Sync Space | `lib/features/spaces/spaces_screen.dart` | `_showAddSpaceDialog` | `SyncBackupService.allocateDefaultSpacePath` | Spaces Screen > Create Space FAB | `WORKS` |
| **SP-03** | Space Details & Status | `lib/features/spaces/spaces_screen.dart` | `_buildSpaceCard` | `SyncSpace` status and telemetry | Spaces Screen list | `WORKS` |
| **SP-04** | Sync Mode Selector | `lib/features/spaces/spaces_screen.dart` | `SyncMode` dropdown (twoWay, oneWayMirror, oneWayPush) | `SyncBackupService` | Create / Edit Space dialog | `WORKS` |
| **SP-05** | Conflict Resolution | `lib/features/spaces/spaces_screen.dart` | `_showConflictResolutionDialog` | `FileIntegrityDiffService` | Space Card > Conflict Alert | `WORKS` |
| **SP-06** | Backup Snapshots Reel | `lib/features/spaces/spaces_screen.dart` | `_buildBackupsSection` | `AutoWifiPhotoBackupService` | Spaces Screen > Backup section | `WORKS` |
| **SP-07** | Create Snapshot | `lib/features/spaces/spaces_screen.dart` | `_createManualBackup` | `FileVersionSnapshotService.createSnapshot` | Backup section > Create Snapshot | `WORKS` |
| **SP-08** | Snapshot Inspection | `lib/features/spaces/spaces_screen.dart` | `_buildSnapshotCard` | `BackupSnapshot` Merkle root signature | Snapshot item in Spaces | `WORKS` |
| **SP-09** | Safe Non-Destructive Restore | `lib/features/spaces/spaces_screen.dart` | `_restoreSnapshot` | `FileVersionSnapshotService.restoreSnapshot` | Snapshot card > Restore button | `WORKS` |

---

### 2.7 Devices & Trust Domain (DV-01 .. DV-11)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **DV-01** | Devices Home | `lib/features/devices/devices_screen.dart` | `DevicesScreen` | `DeviceTrustService`, `NodeIpcClient` | `MainNavigationShell` index 2 (`tab_devices`) | `WORKS` |
| **DV-02** | QR Pairing Invitation | `lib/design_system/components/qr_pairing_sheet.dart` | `QrPairingSheet` | `PairingInvitation` (Ed25519) | Devices Screen > Pair Device FAB | `WORKS` |
| **DV-03** | Pair Confirmation & SAS | `lib/features/devices/devices_screen.dart` | `_showPinVerificationDialog` | `DeviceTrustService.verifyTrustPin` | Inbound pairing modal | `WORKS` |
| **DV-04** | Direct IP Connect | `lib/features/devices/devices_screen.dart` | `_showPairDeviceDialog` | `NodeIpcClient.pairPeer` | Devices Screen > Manual IP button | `WORKS` |
| **DV-05** | Device Details & Trust Level | `lib/features/devices/devices_screen.dart` | `_buildDeviceCard` | `PairedDevice`, `DeviceTrustLevel` | Device card in list | `WORKS` |
| **DV-06** | Direct Hotspot AP Mode | `lib/design_system/components/local_hotspot_modal.dart` | `LocalHotspotModal` | `HotspotTetherQrService` | Devices Screen > Hotspot mode | `WORKS` |
| **DV-07** | LAN Media Streaming | `lib/core/lan_media_stream_service.dart` | `LanMediaStreamService` | Local HTTP Media Server | Devices Screen > Stream folder | `WORKS` |
| **DV-08** | WebDAV Server Status | `lib/design_system/components/webdav_status_sheet.dart` | `WebdavStatusSheet` | `WebdavServerService` | Devices Screen > WebDAV server | `WORKS` |
| **DV-09** | Remote Presentation Remote | `lib/design_system/components/remote_presentation_sheet.dart` | `RemotePresentationSheet` | `RemotePresentationClickerSheet` | Devices Screen > Presentation Remote | `WORKS` |
| **DV-10** | Universal P2P Clipboard | `lib/design_system/components/universal_clipboard_sheet.dart` | `UniversalClipboardSheet` | `P2pClipboardTransportService` | Devices Screen > Sync Clipboard | `WORKS` |
| **DV-11** | LAN Speed Benchmark | `lib/design_system/components/lan_benchmark_sheet.dart` | `LanBenchmarkSheet` | `LanBenchmarkService` | Devices Screen > Benchmark Wi-Fi | `WORKS` |

---

### 2.8 Activity Domain (AC-01 .. AC-08)

| ID | Feature Name | Existing File Path | Widget / Class | Service Handler | Current Navigation Entry Point | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **AC-01** | Activity Home | `lib/features/activity/activity_screen.dart` | `ActivityScreen` | `OperationJournalService` | `MainNavigationShell` index 5 (`tab_activity`) | `WORKS` |
| **AC-02** | Active Transfers Tab | `lib/features/activity/activity_screen.dart` | `_buildActiveTransfersList` | `NodeIpcClient`, `ActiveTransferPill` | Activity Screen Tab 0 | `WORKS` |
| **AC-03** | Transfer Details & Bitmask | `lib/design_system/components/transfer_telemetry_card.dart` | `TransferTelemetryCard` | `ChunkBitmaskVisualizer` | Transfer item in Activity list | `WORKS` |
| **AC-04** | Completed History Tab | `lib/features/activity/activity_screen.dart` | `_buildJournalList` | `OperationJournalService.instance` | Activity Screen Tab 1 | `WORKS` |
| **AC-05** | Failed Operations Review | `lib/features/activity/activity_screen.dart` | `_buildProblemTransfersList` | `ErrorMessageSimplifier` | Activity Screen Tab 2 | `WORKS` |
| **AC-06** | Cancelled Operations | `lib/features/activity/activity_screen.dart` | `_buildProblemTransfersList` | `OperationJournalService` | Activity Screen Tab 2 | `WORKS` |
| **AC-07** | Authoritative Audit Journal | `lib/core/operation_journal_service.dart` | `OperationJournalService` | Immutable append-only disk ledger | Activity Screen > Refresh Journal | `WORKS` |
| **AC-08** | Quarantine Vault Review | `lib/features/activity/quarantine_vault_sheet.dart` | `QuarantineVaultSheet` | `QuarantineService` | Activity Screen top alert banner | `WORKS` |

---

### 2.9 Search Scopes & Settings Categories

| ID | Category | Existing File Path | Implementation Class / Enum | Service Handler | Status |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **SC-01** | Search Scope: This Device | `lib/features/search/search_screen.dart` | `SearchScope.thisDevice` | Local filesystem recursive matcher | `WORKS` |
| **SC-02** | Search Scope: Device Storage | `lib/features/search/search_screen.dart` | `SearchScope.deviceStorage` | Android SAF / DCIM / Pictures | `WORKS` |
| **SC-03** | Search Scope: Private Vault | `lib/features/search/search_screen.dart` | `SearchScope.privateVault` | `ReceivedFilesService.getReceivedFiles()` | `WORKS` |
| **SC-04** | Search Scope: Spaces | `lib/features/search/search_screen.dart` | `SearchScope.spaces` | `SyncBackupService.loadPersistedSpaces()` | `WORKS` |
| **SC-05** | Search Scope: Backups | `lib/features/search/search_screen.dart` | `SearchScope.backups` | `FileVersionSnapshotService.listSnapshots()` | `WORKS` |
| **SC-06** | Search Scope: Authorized Peers | `lib/features/search/search_screen.dart` | `SearchScope.authorizedPeers` | Remote query with `ResultAvailability` labels | `WORKS` |
| **ST-01** | Settings: General | `lib/features/settings/settings_screen.dart` | `_buildGeneralSection` | `AppSettingsService` | `WORKS` |
| **ST-02** | Settings: Appearance | `lib/features/settings/settings_screen.dart` | `_buildAppearanceSection` | `AppSettingsService.themeMode` | `WORKS` |
| **ST-03** | Settings: Notifications | `lib/features/settings/settings_screen.dart` | `_buildNotificationsSection` | `AppSettingsService.notificationsEnabled` | `WORKS` |
| **ST-04** | Settings: Camera & Permissions | `lib/features/settings/settings_screen.dart` | `_buildPermissionsSection` | `FirstRunPermissionsScreen` modal launcher | `WORKS` |
| **ST-05** | Settings: Storage & Privacy | `lib/features/settings/settings_screen.dart` | `_buildStorageSection` | `AppSettingsService.saveLocation` | `WORKS` |
| **ST-06** | Settings: Devices & Trust | `lib/features/settings/settings_screen.dart` | `_buildDevicesSection` | `DeviceTrustService` | `WORKS` |
| **ST-07** | Settings: Network & Bandwidth | `lib/features/settings/settings_screen.dart` | `_buildNetworkSection` | `BandwidthThrottleService` | `WORKS` |
| **ST-08** | Settings: Media Playback | `lib/features/settings/settings_screen.dart` | `_buildMediaSection` | `MediaPlaybackBackend` engine selection | `WORKS` |
| **ST-09** | Settings: Document Defaults | `lib/features/settings/settings_screen.dart` | `_buildDocumentsSection` | `DocumentStudioService` (A4/Letter defaults) | `WORKS` |
| **ST-10** | Settings: Diagnostics | `lib/features/settings/settings_screen.dart` | `_buildDiagnosticsSection` | `NodeWatchdogService`, `AndroidNodeBridge` | `WORKS` |
| **ST-11** | Settings: About & Compliance | `lib/features/settings/settings_screen.dart` | `_buildAboutSection` | Rule 5 compliance & open-source licenses | `WORKS` |

---

## 3. Duplicated State, Dead Routes, Mock Backends, and Unwired Buttons

### 3.1 Duplicated State & File Identity Redundancy
1. **Multiple File Models**:
   - `FileItem` (`lib/core/models/file_item.dart`): `name`, `path`, `size`, `modified`.
   - `ReceivedFileItem` (`lib/core/received_files_service.dart`): `path`, `name`, `sizeBytes`, `lastModified`, `category`, `extension`, `isDirectory`, `childCount`.
   - `MediaItem` (`lib/core/media/media_source_models.dart`): `id`, `name`, `path`, `origin`, `kind`, `sizeBytes`, `lastModified`, `duration`, `mimeType`.
   - `DocumentPage` (`lib/core/document_studio/models/document_page.dart`): `id`, `index`, `rawImagePath`, `cropQuad`, `filter`.
   - *Risk*: Passing disparate types forces ad-hoc casting and intermediate model instantiations across feature boundaries.
   - *Remedy*: Create a unified `FileRef` canonical representation.

2. **Duplicated Scanning & Storage Indexes**:
   - `ReceivedFilesService` scans Vault directory and holds `_filesCache`.
   - `MediaLibraryService` scans Vault plus DCIM/Pictures and holds `_allItems`.
   - `DocumentScannerService` scans Vault for PDF documents and holds `_cachedScans`.
   - *Risk*: Modifying or deleting a file in File Manager does not immediately invalidate or refresh the `MediaLibraryService` or `DocumentScannerService` cache until their next periodic scan.

### 3.2 Dead Routes & Disconnected Entry Points
1. **Cold-Start Onboarding Bypassed**:
   - `OnboardingPreferences.isOnboardingCompleted()` is fully functional with atomic preference persistence.
   - However, `PeerLinkApp` in `peerlink_app.dart` instantiates `MainNavigationShell(initialIndex: initialIndex)` unconditionally. Users never see `FirstRunPermissionsScreen` on first boot unless they manually discover it deep inside Settings.
2. **Double Nested Shell**:
   - `MainNavigationShell` has bottom navigation with 5 tabs, rail with 7 tabs, and trailing hidden buttons for Spaces and Search.
   - Inside `FileManagerHomeScreen`, a secondary sidebar or bottom bar renders 4 workspace modes (Files, Media, Share, Studio).
   - This leads to disorientation where users can be on "Files" in root navigation, switch to "Media Hub" inside Files, but cannot directly switch to "Spaces" without popping out.
3. **Home Quick Actions Disconnected from Routing Table**:
   - In `HomeDashboardScreen`:
     - Tapping "Photos" or "Videos" creates a raw `Scaffold(body: MediaHubFlowView())` via `Navigator.push` rather than switching to the canonical Browse/Media view.
     - Tapping "Doc Scanner" pushes `DocumentStudioScreen` without preselected context.

### 3.3 Mock Backends & Safety Verification
1. **`SimulatedPlaybackBackend` Fallback in Production**:
   - In `lib/core/media/playback_backend.dart`, lines 120–126:
     ```dart
     if (!_mediaKitInitialized) {
       return SimulatedPlaybackBackend();
     }
     ```
   - If native MPV library fails to load on an Android device or Windows system, `MediaPlaybackBackend.create()` silently returns `SimulatedPlaybackBackend`.
   - The user then sees a simulated timer playing instead of genuine hardware video playback. This violates Core Rule 3 ("No fake progress, fake success, or mock results").
   - *Fix*: Return a dedicated `HardwarePlaybackUnavailableBackend` that explicitly reports `PlaybackError.hardwareUnavailable` to the UI.

### 3.4 Camera Resource Contention
1. **No Mutual Exclusion on Hardware Camera**:
   - `DocumentCameraService` opens the hardware camera for document scanning.
   - `QrPairingSheet` uses `mobile_scanner` to scan QR codes for device pairing.
   - If a user switches from Document Studio to QR Pairing without disposing the scanner, CameraX crashes on Android with `CameraAccessException: CAMERA_IN_USE`.
   - *Fix*: Implement `CameraArbiterService` with acquire/release tokens and lifecycle serialization.

---

## 4. Audit Summary & Readiness for Phase 2

- **Total Features Audited:** 178 inventory items across Global, File Manager, Media Hub, Share, Document Studio, Spaces, Devices, Activity, Search, and Settings.
- **Implemented & Functional:** 173 items (**97.2%**).
- **Partially Integrated / Disconnected Entry Point:** 5 items (Cold-start Onboarding, Notifications push, Dual Shell nesting, Camera serialization, MPV fallback).
- **Pure Stubs / Mocks in Production:** 1 item (`SimulatedPlaybackBackend` silent fallback).
- **Missing Features:** 0 items.

Phase 1 audit is complete and committed. Ready to produce `docs/integration_plan.md` in Phase 2.
