import 'dart:io';
import 'package:flutter/material.dart';
import 'media/media_source_models.dart';
import 'media/playback_backend.dart';
import 'received_files_service.dart';
import '../design_system/components/media_preview_modal.dart';
import '../features/media/professional_image_viewer.dart';
import '../features/media/video_theater_player.dart';
import '../platform/android_node_bridge.dart';

/// Central Dispatcher for opening files in PeerLink.
///
/// Ensures clean, intuitive, modern behaviors:
/// - Videos: Direct in-app hardware/theater playback (no intermediate modal).
/// - Images: Direct in-app matrix pinch-to-zoom viewer (no intermediate modal).
/// - APKs: Clean, simple prompt ("Do you want to install [name]?") calling package installer.
/// - Documents & Spreadsheets (PDF, XLSX, CSV, DOCX, TXT, etc.): Universal Rich Document Viewer.
class FileOpenDispatcher {
  static const Set<String> videoExtensions = {
    'mp4', 'mkv', 'mov', 'avi', 'webm', 'flv', 'wmv', '3gp', 'ts', 'm4v', 'mpeg', 'mpg'
  };

  static const Set<String> photoExtensions = {
    'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'heic', 'heif', 'ico', 'dng', 'raw', 'cr2', 'nef'
  };

  static bool isVideo(ReceivedFileItem file) {
    return file.isVideo || videoExtensions.contains(file.extension.toLowerCase());
  }

  static bool isPhoto(ReceivedFileItem file) {
    return file.isPhoto || photoExtensions.contains(file.extension.toLowerCase());
  }

  static bool isApk(ReceivedFileItem file) {
    return file.isApk || file.extension.toLowerCase() == 'apk';
  }

  /// Opens the file directly according to its type.
  static Future<void> open(
    BuildContext context,
    ReceivedFileItem file, {
    List<ReceivedFileItem>? playlist,
    VoidCallback? onDeleted,
    bool openInEditMode = false,
  }) async {
    // If edit mode requested explicitly, open directly in text editor
    if (openInEditMode) {
      await MediaPreviewModal.show(
        context,
        file,
        onDeleted: onDeleted,
        playlist: playlist,
        openInEditMode: true,
      );
      return;
    }

    // 1. Video files -> Play directly in-app
    if (isVideo(file)) {
      await VideoTheaterPlayer.open(
        context,
        source: MediaSourceDescriptor.fromFilePath(file.path, title: file.name),
      );
      return;
    }

    // 2. Photo/Image files -> View directly in-app
    if (isPhoto(file)) {
      final photoItems = (playlist ?? [file])
          .where((f) => !f.isDirectory && isPhoto(f))
          .toList();
      final targetList = photoItems.isNotEmpty ? photoItems : [file];
      final photoIndex = targetList.indexWhere((f) => f.path == file.path);

      final mediaPlaylist = targetList.map((f) => MediaItem(
        id: f.path,
        name: f.name,
        path: f.path,
        origin: MediaOrigin.vaultStorage,
        kind: MediaKind.photo,
        sizeBytes: f.sizeBytes,
        lastModified: f.lastModified,
        dateTaken: f.lastModified,
      )).toList();

      await ProfessionalImageViewer.open(
        context,
        playlist: mediaPlaylist,
        initialIndex: photoIndex >= 0 ? photoIndex : 0,
        onMediaChanged: onDeleted,
      );
      return;
    }

    // 3. APK files -> Clean prompt: "Do you want to install [name]?"
    if (isApk(file)) {
      await promptInstallApk(context, file);
      return;
    }

    // 4. Documents, Spreadsheets (PDF, XLSX, CSV, DOCX, etc.) & other files -> Rich Universal Document Viewer
    await MediaPreviewModal.show(
      context,
      file,
      onDeleted: onDeleted,
      playlist: playlist,
      openInEditMode: openInEditMode,
    );
  }

  /// Clean APK Installation confirmation dialog
  static Future<void> promptInstallApk(BuildContext context, ReceivedFileItem file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.android_rounded, color: Color(0xFF10B981), size: 22),
            SizedBox(width: 8),
            Text('Install Application', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF191B23))),
          ],
        ),
        content: Text(
          'Do you want to install ${file.name}?',
          style: const TextStyle(fontSize: 14, color: Color(0xFF334155)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF003FA3),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Install', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await AndroidNodeBridge.instance.openFile(file.path);
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Installation failed: $e')),
          );
        }
      }
    }
  }
}
