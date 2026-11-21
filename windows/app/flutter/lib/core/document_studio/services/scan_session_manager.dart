import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../received_files_service.dart';

class ScanSession {
  final String id;
  final Directory directory;
  final DateTime createdAt;

  ScanSession({
    required this.id,
    required this.directory,
    required this.createdAt,
  });

  String get path => directory.path;
}

/// Manages temporary document scanning sessions, preventing storage leaks and orphaned files.
/// Guarantees that:
/// 1. Every in-progress scan operates in an isolated, traceable session directory.
/// 2. Cancelled or discarded scans immediately purge all temporary capture files.
/// 3. Successfully finalized scans preserve the final document in the user's Vault
///    and cleanly remove intermediate temporary images.
/// 4. Orphaned temporary sessions from application crashes are safely reconciled on startup.
/// 5. Never touches or deletes user-owned documents in the Vault.
class ScanSessionManager {
  ScanSessionManager._();
  static final ScanSessionManager instance = ScanSessionManager._();

  static Directory get _baseTempDir {
    final base = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}peerlink_scan_sessions');
    if (!base.existsSync()) {
      base.createSync(recursive: true);
    }
    return base;
  }

  /// Creates a fresh, isolated scanning session directory.
  ScanSession createSession() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final sessionId = 'scan_session_$timestamp';
    final dir = Directory('${_baseTempDir.path}${Platform.pathSeparator}$sessionId');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return ScanSession(
      id: sessionId,
      directory: dir,
      createdAt: DateTime.now(),
    );
  }

  /// Lists all active, unfinalized scanning sessions stored in the temporary workspace.
  List<ScanSession> listActiveSessions() {
    try {
      if (!_baseTempDir.existsSync()) return [];
      return _baseTempDir
          .listSync()
          .whereType<Directory>()
          .map((dir) {
            final id = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
            return ScanSession(
              id: id,
              directory: dir,
              createdAt: dir.statSync().modified,
            );
          })
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return [];
    }
  }

  /// Cancels a scanning session, immediately deleting all temporary files in its directory.
  Future<void> cancelSession(String sessionId) async {
    try {
      final dir = Directory('${_baseTempDir.path}${Platform.pathSeparator}$sessionId');
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
        debugPrint('Cleanly purged cancelled scan session: $sessionId');
      }
    } catch (e) {
      debugPrint('Error purging scan session $sessionId: $e');
    }
  }

  /// Finalizes a scanning session after the final PDF has been exported.
  /// Cleans up intermediate temporary captures and informs the ReceivedFilesService
  /// so the new document immediately appears in File Manager and Vault.
  Future<void> finalizeSession({
    required String sessionId,
    required File exportedPdf,
  }) async {
    // 1. Inform ReceivedFilesService to refresh its index so File Manager shows the new document
    try {
      ReceivedFilesService.instance.notifyChanged();
    } catch (_) {}

    // 2. Safely remove intermediate raw images in the session directory
    try {
      final dir = Directory('${_baseTempDir.path}${Platform.pathSeparator}$sessionId');
      if (dir.existsSync()) {
        final entries = dir.listSync();
        for (final entry in entries) {
          // Keep the exported PDF if it was saved here, otherwise delete temporary working files
          if (entry.path != exportedPdf.path) {
            try {
              entry.deleteSync(recursive: true);
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      debugPrint('Error cleaning up session intermediate files: $e');
    }
  }

  /// Reconciles storage by purging abandoned sessions older than [maxAge].
  /// Also scrubs legacy temporary loose scan files from systemTemp without touching any user data.
  Future<int> reconcileOrphanedSessions({
    Duration maxAge = const Duration(hours: 1),
  }) async {
    int purgedCount = 0;
    final now = DateTime.now();

    // 1. Scrub session directories
    try {
      if (_baseTempDir.existsSync()) {
        final sessions = _baseTempDir.listSync().whereType<Directory>();
        for (final s in sessions) {
          try {
            final stat = s.statSync();
            if (now.difference(stat.modified) > maxAge) {
              s.deleteSync(recursive: true);
              purgedCount++;
            }
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Error during session reconciliation: $e');
    }

    // 2. Scrub legacy unmanaged scan BMP files from systemTemp root
    try {
      final tempRoot = Directory.systemTemp;
      if (tempRoot.existsSync()) {
        final looseFiles = tempRoot.listSync().whereType<File>();
        for (final f in looseFiles) {
          final name = f.uri.pathSegments.isNotEmpty ? f.uri.pathSegments.last : '';
          if (name.startsWith('doc_scan_') ||
              name.startsWith('scan_capture_') ||
              name.startsWith('camera_scan_page_') ||
              name.startsWith('hero_cam_page_')) {
            try {
              final stat = f.statSync();
              if (now.difference(stat.modified) > maxAge) {
                f.deleteSync();
                purgedCount++;
              }
            } catch (_) {}
          }
        }
      }
    } catch (_) {}

    return purgedCount;
  }
}
