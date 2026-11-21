import 'dart:io';
import '../received_files_service.dart';
import 'file_item.dart';
import '../media/media_source_models.dart';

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

/// Canonical File Reference for PeerLink One Flawless Application.
/// Strictly enforces Core Rule 1: Every file has ONE canonical identity.
/// Passes the existing file reference between services without duplicate repositories.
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

  String get formattedSize {
    if (isDirectory) {
      return '$childCount ${childCount == 1 ? "item" : "items"}';
    }
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    if (sizeBytes < 1024 * 1024 * 1024) return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Factory from a local File instance
  factory FileRef.fromFile(File file, {FileCategory? category, FileOrigin origin = FileOrigin.vault}) {
    final name = file.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    int size = 0;
    DateTime modified = DateTime.now();
    try {
      if (file.existsSync()) {
        size = file.lengthSync();
        modified = file.lastModifiedSync();
      }
    } catch (_) {}

    return FileRef(
      path: file.path,
      name: name,
      sizeBytes: size,
      lastModified: modified,
      category: category ?? _categoryFromExtension(ext),
      extension: ext,
      origin: origin,
    );
  }

  /// Conversion Adapter to legacy ReceivedFileItem
  ReceivedFileItem toReceivedFileItem() {
    return ReceivedFileItem(
      path: path,
      name: name,
      sizeBytes: sizeBytes,
      lastModified: lastModified,
      category: _toReceivedCategory(category),
      extension: extension,
      isDirectory: isDirectory,
      childCount: childCount,
    );
  }

  /// Factory from ReceivedFileItem
  factory FileRef.fromReceivedFileItem(ReceivedFileItem item, {FileOrigin origin = FileOrigin.vault}) {
    return FileRef(
      path: item.path,
      name: item.name,
      sizeBytes: item.sizeBytes,
      lastModified: item.lastModified,
      category: _fromReceivedCategory(item.category),
      extension: item.extension,
      origin: origin,
      isDirectory: item.isDirectory,
      childCount: item.childCount,
    );
  }

  /// Conversion Adapter to legacy FileItem
  FileItem toFileItem() {
    return FileItem(
      name: name,
      path: path,
      size: sizeBytes,
      modified: lastModified,
    );
  }

  /// Conversion Adapter to MediaItem
  MediaItem toMediaItem() {
    MediaKind kind = MediaKind.photo;
    if (category == FileCategory.videos) kind = MediaKind.video;
    if (category == FileCategory.audio) kind = MediaKind.audio;

    return MediaItem(
      id: path,
      name: name,
      path: path,
      origin: origin == FileOrigin.deviceStorage ? MediaOrigin.deviceStorage : MediaOrigin.vaultStorage,
      kind: kind,
      sizeBytes: sizeBytes,
      lastModified: lastModified,
      dateTaken: lastModified,
    );
  }

  static FileCategory _categoryFromExtension(String ext) {
    switch (ext) {
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'webp':
      case 'bmp':
      case 'heic':
        return FileCategory.photos;
      case 'mp4':
      case 'mkv':
      case 'mov':
      case 'avi':
      case 'webm':
        return FileCategory.videos;
      case 'mp3':
      case 'wav':
      case 'flac':
      case 'aac':
      case 'm4a':
      case 'ogg':
        return FileCategory.audio;
      case 'pdf':
      case 'doc':
      case 'docx':
      case 'txt':
      case 'epub':
        return FileCategory.documents;
      case 'apk':
        return FileCategory.apps;
      case 'zip':
      case 'tar':
      case 'gz':
      case '7z':
      case 'rar':
        return FileCategory.archives;
      default:
        return FileCategory.other;
    }
  }

  static ReceivedFileCategory _toReceivedCategory(FileCategory cat) {
    switch (cat) {
      case FileCategory.photos:
        return ReceivedFileCategory.photos;
      case FileCategory.videos:
        return ReceivedFileCategory.videos;
      case FileCategory.audio:
        return ReceivedFileCategory.audio;
      case FileCategory.documents:
        return ReceivedFileCategory.documents;
      case FileCategory.apps:
        return ReceivedFileCategory.apps;
      case FileCategory.archives:
        return ReceivedFileCategory.archives;
      case FileCategory.other:
        return ReceivedFileCategory.other;
    }
  }

  static FileCategory _fromReceivedCategory(ReceivedFileCategory cat) {
    switch (cat) {
      case ReceivedFileCategory.photos:
        return FileCategory.photos;
      case ReceivedFileCategory.videos:
        return FileCategory.videos;
      case ReceivedFileCategory.audio:
        return FileCategory.audio;
      case ReceivedFileCategory.documents:
        return FileCategory.documents;
      case ReceivedFileCategory.apps:
        return FileCategory.apps;
      case ReceivedFileCategory.archives:
        return FileCategory.archives;
      case ReceivedFileCategory.other:
        return FileCategory.other;
    }
  }
}
