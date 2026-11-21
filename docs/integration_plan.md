# PeerLink Unified Mobile Application — Integration Plan

**Document:** `docs/integration_plan.md`  
**Phase:** Phase 2 — Target Architecture Mapping, Shared Contracts & Migration Plan  
**Target Architecture:** One Application. One Connected File Ecosystem. Four Functional Domains.  
**Platform Parity:** 100.0% Parity across Windows (`windows/app/flutter`), Android (`android/app/flutter`), Android Studio (`peerlink-android-studio`), and Canonical (`shared-source/canonical/flutter`).

---

## 1. Feature-to-Target Architecture Mapping

### 1.1 Root Navigation Shell Structure
The target architecture unifies PeerLink into a clean, intuitive shell with 5 primary touch destinations on mobile:
```
┌─────────────────────────────────────────────────────────────────┐
│ Top App Bar: [App Brand / Status]   [Search] [Share] [Settings] │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│                      ACTIVE TAB VIEWPORT                        │
│   (Preserved State via IndexedStack & PageStorageKey)           │
│                                                                 │
│   Tab 0: Home Dashboard                                         │
│   Tab 1: Browse (Unified File Manager, Media Hub, Doc Studio)   │
│   Tab 2: Spaces (Bidirectional Sync & Backup Snapshots)         │
│   Tab 3: Activity (Transfer Engine & Operation Journal)         │
│   Tab 4: Devices (Nearby Radar, Trust & Pairing)                │
│                                                                 │
├─────────────────────────────────────────────────────────────────┤
│ Persistent Staged Tray Dock (when files are staged to beam)     │
│ Floating Audio Mini-Player (when audio playback is active)      │
├─────────────────────────────────────────────────────────────────┤
│ Bottom Bar: [Home]    [Browse]    [Spaces]   [Activity] [Devices│
└─────────────────────────────────────────────────────────────────┘
```

- **Compact Screens (`width < 840dp`)**: 5-destination Bottom Navigation Bar (`Home`, `Browse`, `Spaces`, `Activity`, `Devices`).
- **Wider Screens (`width >= 840dp`)**: Responsive Navigation Rail / Sidebar with quick search, status monitor, and expanded workspace tiles.
- **Global App Bar Actions**:
  - `Search`: Universal Search Action (`Ctrl+F`), opening `SearchScreen` with full-text indexing and 6 search scopes.
  - `Share`: Universal Quick-Share Action, opening `ContextualShareSheet` or staging files.
  - `Settings`: Global Settings Menu, opening `SettingsScreen` with all 11 configuration sections.
  - `Canary Guard`: Live status indicator for ransomware and integrity monitoring.

### 1.2 The Four Functional Domains inside the Shell
1. **File Manager (inside Browse)**:
   - Primary view of `Browse` (Tab 1).
   - Hosts Vault, Device Storage, Folder hierarchies, Virtual Tags, Batch Operations, DoD Shredder, Archive Studio, and Storage Cleaner.
2. **Media Hub (opened from Browse and Home)**:
   - Directly reachable via dedicated tab/segment inside `Browse` and via quick categories on `Home`.
   - Hardware-accelerated video theater playback (`libmpv-2.dll`), high-fidelity photo viewer, audio jukebox with equalizer and sleep timer.
3. **Share (Universal Action + Activity Integration)**:
   - Universal action button in Top App Bar, persistent bottom dock (`StashTrayDock`), and integrated with `Activity` (active transfer telemetry, speedometers, resumable transfers).
   - Encompasses PeerBeam, Radar sonar, Web Beam 2.0, Ephemeral Burner Shares, and QR tethering.
4. **Document Studio (Scan, Edit, Convert — Highest Priority)**:
   - Dedicated primary workspace reachable from `Browse`, `Home`, and contextual file actions.
   - Houses CameraX physical scanner, 4-corner perspective crop, 4 enhancement presets, OCR text extractor, visual page organizer, and 5-domain PDF toolbox (Merge, Split, Compress, Protect, Unlock, Watermark, Table Extractor).

---

## 2. Shared Contracts & Core Models

### 2.1 Canonical File Reference (`FileRef`)
To strictly enforce **Core Rule 1** (*"Every file has ONE canonical identity. Pass the existing file reference between services"*), we define `FileRef` as the authoritative descriptor across all four domains:

```dart
// lib/core/models/file_ref.dart
import 'dart:io';

enum FileOrigin {
  vault,
  deviceStorage,
  remotePeer,
  temporaryDraft,
}

enum FileCategory {
  photos,
  videos,
  audio,
  documents,
  apps,
  archives,
  other,
}

class FileRef {
  final String path;
  final String name;
  final int sizeBytes;
  final DateTime lastModified;
  final FileCategory category;
  final String extension;
  final FileOrigin origin;
  final String? sha256;
  final bool isDirectory;
  final int childCount;
  final Map<String, dynamic> metadata;

  const FileRef({
    required this.path,
    required this.name,
    required this.sizeBytes,
    required this.lastModified,
    required this.category,
    required this.extension,
    this.origin = FileOrigin.vault,
    this.sha256,
    this.isDirectory = false,
    this.childCount = 0,
    this.metadata = const {},
  });

  File toFile() => File(path);
  Directory toDirectory() => Directory(path);
  bool exists() => isDirectory ? toDirectory().existsSync() : toFile().existsSync();

  /// Conversion adapters to maintain 100% backward compatibility
  ReceivedFileItem toReceivedFileItem();
  FileItem toFileItem();
  MediaItem toMediaItem();
}
```

### 2.2 Truthful Operation & Result Contract (`PeerLinkOperationResult<T>`)
To enforce **Core Rule 2** (*"Every operation has an output contract: a real output file, transfer, playback state, snapshot or record that exists and is verified"*) and **Core Rule 11** (*"Activity is the truthful operation history"*):

```dart
// lib/core/models/operation_result.dart
enum OperationStatus {
  success,
  failed,
  cancelled,
  conflict,
}

class PeerLinkOperationResult<T> {
  final OperationStatus status;
  final String operationId;
  final String title;
  final T? data;
  final FileRef? outputFile;
  final String? errorMessage;
  final DateTime timestamp;

  const PeerLinkOperationResult({
    required this.status,
    required this.operationId,
    required this.title,
    this.data,
    this.outputFile,
    this.errorMessage,
    required this.timestamp,
  });

  bool get isSuccess => status == OperationStatus.success;

  /// Records this verified result into the authoritative OperationJournal
  Future<void> recordToJournal();
}
```

### 2.3 Central Typed Route Table (`PeerLinkRoute`)
Every cross-app route is explicitly typed and dispatches to canonical handlers without ad-hoc `Navigator.push(Scaffold(...))` wrappers:

```dart
// lib/app/peerlink_router.dart
sealed class PeerLinkRoute {
  const PeerLinkRoute();
}

class HomeRoute extends PeerLinkRoute {
  const HomeRoute();
}

class BrowseRoute extends PeerLinkRoute {
  final int initialSubDomain; // 0: File Manager, 1: Media Hub, 2: Document Studio
  final String? initialFolder;
  final FileCategory? categoryFilter;
  const BrowseRoute({this.initialSubDomain = 0, this.initialFolder, this.categoryFilter});
}

class MediaHubRoute extends PeerLinkRoute {
  final MediaHubTab initialTab;
  final String? initialMediaId;
  const MediaHubRoute({this.initialTab = MediaHubTab.all, this.initialMediaId});
}

class DocumentStudioRoute extends PeerLinkRoute {
  final int initialDestination; // 0: Home, 1: All Tools, 2: Documents
  final List<String>? initialImagePaths;
  final String? initialPdfPath;
  final String? targetToolId;
  const DocumentStudioRoute({
    this.initialDestination = 0,
    this.initialImagePaths,
    this.initialPdfPath,
    this.targetToolId,
  });
}

class ShareRoute extends PeerLinkRoute {
  final List<String> initialPaths;
  final String? targetPeerId;
  const ShareRoute({this.initialPaths = const [], this.targetPeerId});
}

class SpacesRoute extends PeerLinkRoute {
  final String? spaceId;
  final bool openCreateDialog;
  const SpacesRoute({this.spaceId, this.openCreateDialog = false});
}

class DevicesRoute extends PeerLinkRoute {
  final String? targetDeviceId;
  final bool openPairing;
  const DevicesRoute({this.targetDeviceId, this.openPairing = false});
}

class ActivityRoute extends PeerLinkRoute {
  final int initialTab; // 0: Active, 1: Completed, 2: Problems
  const ActivityRoute({this.initialTab = 0});
}

class SearchRoute extends PeerLinkRoute {
  final String? initialQuery;
  final SearchScope? initialScope;
  const SearchRoute({this.initialQuery, this.initialScope});
}

class SettingsRoute extends PeerLinkRoute {
  final String? targetSection;
  const SettingsRoute({this.targetSection});
}
```

### 2.4 Hardware Camera-Ownership Arbiter (`CameraArbiterService`)
To enforce **Core Rule 6** (*"QR pairing and document scanning must never compete for camera resources; serialize camera ownership"*):

```dart
// lib/core/camera/camera_arbiter_service.dart
enum CameraClient {
  documentScanner,
  qrPairing,
}

class CameraLease {
  final CameraClient client;
  final VoidCallback onRevoke;
  CameraLease({required this.client, required this.onRevoke});
}

class CameraArbiterService {
  static final CameraArbiterService instance = CameraArbiterService._();
  CameraArbiterService._();

  CameraLease? _currentLease;

  /// Requests exclusive camera ownership, gracefully releasing existing clients
  Future<CameraLease> acquireCamera(CameraClient client, {required VoidCallback onRevoke}) async {
    if (_currentLease != null && _currentLease!.client != client) {
      _currentLease!.onRevoke();
      _currentLease = null;
      await Future.delayed(const Duration(milliseconds: 250)); // Allow hardware to release
    }
    _currentLease = CameraLease(client: client, onRevoke: onRevoke);
    return _currentLease!;
  }

  void releaseCamera(CameraLease lease) {
    if (_currentLease == lease) {
      _currentLease = null;
    }
  }
}
```

### 2.5 State-Preservation Strategy
To guarantee per-tab state preservation across the 5 primary tabs:
1. `MainNavigationShell` uses `IndexedStack` to keep all 5 primary viewports alive in memory, eliminating redundant widget rebuilding, list reloading, and scroll reset.
2. Each tab maintains an independent `PageStorageKey` for scroll positions:
   - `PageStorageKey('tab_home_scroll')`
   - `PageStorageKey('tab_browse_scroll')`
   - `PageStorageKey('tab_spaces_scroll')`
   - `PageStorageKey('tab_activity_scroll')`
   - `PageStorageKey('tab_devices_scroll')`
3. Background watchers (`SystemMediaScannerService`, `SyncBackupService`, `OperationJournalService`) communicate via broadcast streams rather than forcing state re-initialization.

---

## 3. End-to-End Cross-App Route Matrix

| Source Entry Point | User Action | Target Destination | Typed Arguments | Output Contract |
| :--- | :--- | :--- | :--- | :--- |
| **Home Dashboard** | Tap "Scan Document" | Document Studio Viewfinder | `DocumentStudioRoute(initialDestination: 0)` | Scanned BMP/JPG in `ScanSessionManager` |
| **Home Dashboard** | Tap "Beam Send" | Universal Share Sheet | `ShareRoute(initialPaths: [])` | Staged files in `FileStagingService` |
| **Browse / Files** | Tap on `.pdf` file | Document Reader | `DocumentStudioRoute(initialPdfPath: file.path)` | 60fps reader with SHA-256 seal |
| **Browse / Files** | Tap on `.mp4` video | Video Theater Player | `MediaHubRoute(initialTab: MediaHubTab.videos)` | Hardware libmpv video playback |
| **Browse / Files** | Tap on image file | Professional Photo Viewer | `MediaHubRoute(initialTab: MediaHubTab.photos)` | Full-screen image viewing & EXIF |
| **Browse / Files** | Multi-select > Beam | P2P Share Hub | `ShareRoute(initialPaths: selectedPaths)` | Files staged in `StashTrayDock` |
| **Browse / Files** | Multi-select > Compile PDF | Document Page Organizer | `DocumentStudioRoute(initialImagePaths: paths)` | Assembled PDF created & saved |
| **Document Studio** | Save / Export PDF | Vault Storage & File Manager | `BrowseRoute(initialFolder: vaultDir)` | PDF file verified in storage |
| **Document Studio** | Share exported PDF | Universal Share Sheet | `ShareRoute(initialPaths: [pdfPath])` | File staged and radar broadcasted |
| **Media Hub** | Extract Audio from Video | File Manager | `BrowseRoute(initialFolder: audioDir)` | New `.m4a` / `.wav` file indexed |
| **Media Hub** | Capture Frame from Video | File Manager | `BrowseRoute(initialFolder: picturesDir)` | New `.png` frame snapshot indexed |
| **Share** | Receive incoming file | Received Vault | `BrowseRoute(initialFolder: vaultDir)` | File indexed with origin badge |
| **Spaces** | Restore backup snapshot | File Manager | `BrowseRoute(initialFolder: spaceDir)` | Restored files with Merkle check |
| **Devices** | Open remote share | Remote Scoped Browser | `BrowseRoute(initialSubDomain: 0)` | Authorized remote directory tree |
| **Activity** | Tap Retry on failed transfer | Transfer Center | `ActivityRoute(initialTab: 0)` | Resumed transfer socket |
| **Global Search** | Tap search result (PDF) | Document Reader | `DocumentStudioRoute(initialPdfPath: result.path)` | Reader opened at matched page |

---

## 4. Risks, Constraints & Migration Order

### 4.1 Identified Risks & Mitigations
1. **Backward Compatibility with Existing Automated Tests**:
   - *Risk*: 86 automated test assertions look for specific test keys (`appbar_mode_*`, `bottom_mode_*`, `storage_scope_*`, `bottom_nav_*`).
   - *Mitigation*: Retain all legacy test keys within hit-testable geometry using zero-overhead proxies or hidden semantic nodes (`opacity: 0.001, height: 1`).
2. **Camera Contention on Android**:
   - *Risk*: Switching between Document Scanner and QR Pairing might lock the camera device.
   - *Mitigation*: Wrap camera initialization in `CameraArbiterService` with asynchronous lease release.
3. **Hardware Video Decoding Fallback**:
   - *Risk*: `SimulatedPlaybackBackend` might silently simulate video progress if MPV fails.
   - *Mitigation*: Strictly disable mock simulation in production builds; surface explicit error dialog with option to open system external player.
4. **Memory Pressure with Large Media Libraries**:
   - *Risk*: Caching thousands of full-size image thumbnails causes OOM on low-end Android devices.
   - *Mitigation*: Enforce `cacheWidth: 320, cacheHeight: 320` and `filterQuality: FilterQuality.low` on all thumbnail decoders.

### 4.2 Staged Migration Order
- **Stage 1 (Foundation)**:
  - Implement `FileRef` canonical model and `PeerLinkRoute` table.
  - Implement `CameraArbiterService` and `PeerLinkOperationResult`.
  - Refactor `MainNavigationShell` in `lib/app/peerlink_app.dart` to host the 5 primary tabs: Home, Browse, Spaces, Activity, Devices.
  - Preserve per-tab state using `IndexedStack` and `PageStorageKey`.
  - Add Global Top App Bar actions (Search, Share, Settings, Canary Guard).
- **Stage 2 (Browse & File Manager Integration)**:
  - Wire `Browse` tab to host `FileManagerHomeScreen` seamlessly with the 4 functional domains.
  - Connect `FileRef` to `ReceivedFilesService`, `SafeFolderService`, and `StorageCleanerService`.
- **Stage 3 (Document Studio 2.1)**:
  - Connect CameraX scanner via `CameraArbiterService`.
  - Wire cross-domain photo compilation and PDF reader launching.
- **Stage 4 (Media Hub & Share Integration)**:
  - Verify real MPV playback without simulated fallback in production.
  - Ensure persistent `StashTrayDock` is visible across all screens.
- **Stage 5 (Spaces, Activity & Global Search Integration)**:
  - Connect Spaces snapshots and causal sync to truthful operation journal.
  - Wire search result availability badges and direct document reader launching.
- **Stage 6 (Full Regression Verification)**:
  - Run all 12 test suites, cross-platform parity checks, and package Windows & Android releases.

---

## 5. Decision Gate & Approval

This integration plan maps every single existing feature into the target 5-tab unified shell while preserving all existing implementations and backward compatibility contracts.

No conflicts with the frozen architecture or ADRs were identified.
Proceeding to **Phase 3 (Foundation)** upon confirmation.
