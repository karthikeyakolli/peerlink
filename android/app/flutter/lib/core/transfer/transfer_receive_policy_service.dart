import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Conflict resolution rule when an incoming file name already exists.
enum FileConflictPolicy {
  keepBoth,
  skip,
  replace,
}

/// Manages everyday sharing UX policies:
/// - Conflict handling (`Keep Both` / `Skip` / `Replace`)
/// - Auto-sort received files into subfolders by category (`Photos`, `Videos`, `Audio`, `Documents`, `Other`)
/// - Trusted peer auto-accept toggle
/// - Blocked peer ID list & pinned/favorite peer ID list
/// - Human-friendly error recovery translation
class TransferReceivePolicyService extends ChangeNotifier {
  TransferReceivePolicyService._();
  static final TransferReceivePolicyService instance = TransferReceivePolicyService._();

  FileConflictPolicy _conflictPolicy = FileConflictPolicy.keepBoth;
  bool _sortByFileType = false;
  bool _autoAcceptTrusted = false;
  final Set<String> _blockedPeerIds = {};
  final Set<String> _pinnedPeerIds = {};
  File? _autoPersistFile;

  FileConflictPolicy get conflictPolicy => _conflictPolicy;
  bool get sortByFileType => _sortByFileType;
  bool get autoAcceptTrusted => _autoAcceptTrusted;
  Set<String> get blockedPeerIds => Set.unmodifiable(_blockedPeerIds);
  Set<String> get pinnedPeerIds => Set.unmodifiable(_pinnedPeerIds);

  /// Binds a JSON file so every subsequent policy change saves automatically.
  void enableAutoPersistence(File file) {
    _autoPersistFile = file;
  }

  void _persistIfBound() {
    final file = _autoPersistFile;
    if (file == null) return;
    saveToFile(file).catchError((_) {});
  }

  void setConflictPolicy(FileConflictPolicy policy) {
    if (_conflictPolicy == policy) return;
    _conflictPolicy = policy;
    notifyListeners();
    _persistIfBound();
  }

  void setSortByFileType(bool enabled) {
    if (_sortByFileType == enabled) return;
    _sortByFileType = enabled;
    notifyListeners();
    _persistIfBound();
  }

  void setAutoAcceptTrusted(bool enabled) {
    if (_autoAcceptTrusted == enabled) return;
    _autoAcceptTrusted = enabled;
    notifyListeners();
    _persistIfBound();
  }

  void blockPeer(String peerId) {
    final id = peerId.trim();
    if (id.isEmpty) return;
    _pinnedPeerIds.remove(id);
    if (_blockedPeerIds.add(id)) {
      notifyListeners();
      _persistIfBound();
    }
  }

  void unblockPeer(String peerId) {
    if (_blockedPeerIds.remove(peerId.trim())) {
      notifyListeners();
      _persistIfBound();
    }
  }

  bool isBlocked(String peerId) => _blockedPeerIds.contains(peerId.trim());

  void togglePinnedPeer(String peerId) {
    final id = peerId.trim();
    if (id.isEmpty || _blockedPeerIds.contains(id)) return;
    if (!_pinnedPeerIds.remove(id)) {
      _pinnedPeerIds.add(id);
    }
    notifyListeners();
    _persistIfBound();
  }

  bool isPinned(String peerId) => _pinnedPeerIds.contains(peerId.trim());

  bool shouldAutoAccept({required String peerId, required bool isTrusted}) {
    if (isBlocked(peerId)) return false;
    return _autoAcceptTrusted && isTrusted;
  }

  /// Resolves the target save subfolder when category auto-sorting is enabled.
  String resolveCategorySubfolder(String fileName) {
    if (!_sortByFileType) return '';
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    const photos = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'gif', 'bmp', 'raw', 'dng'};
    const videos = {'mp4', 'mkv', 'mov', 'avi', 'webm', 'm4v', '3gp'};
    const audio = {'mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'opus'};
    const docs = {'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md', 'csv', 'rtf'};
    if (photos.contains(ext)) return 'Photos';
    if (videos.contains(ext)) return 'Videos';
    if (audio.contains(ext)) return 'Audio';
    if (docs.contains(ext)) return 'Documents';
    return 'Other';
  }

  /// Resolves the final non-null path (or null when policy is [FileConflictPolicy.skip] and file exists).
  File? resolveTargetFile(Directory baseDir, String rawFileName) {
    final safeName = _sanitizeName(rawFileName);
    final sub = resolveCategorySubfolder(safeName);
    final targetDir = sub.isEmpty
        ? baseDir
        : Directory('${baseDir.path}${Platform.pathSeparator}$sub');
    final initial = File('${targetDir.path}${Platform.pathSeparator}$safeName');

    if (!initial.existsSync()) return initial;
    switch (_conflictPolicy) {
      case FileConflictPolicy.replace:
        return initial;
      case FileConflictPolicy.skip:
        return null;
      case FileConflictPolicy.keepBoth:
        final dot = safeName.lastIndexOf('.');
        final stem = dot > 0 ? safeName.substring(0, dot) : safeName;
        final ext = dot > 0 ? safeName.substring(dot) : '';
        var idx = 1;
        while (idx <= 1000) {
          final candidate = File('${targetDir.path}${Platform.pathSeparator}$stem ($idx)$ext');
          if (!candidate.existsSync()) return candidate;
          idx++;
        }
        final ts = DateTime.now().microsecondsSinceEpoch;
        return File('${targetDir.path}${Platform.pathSeparator}$stem ($ts)$ext');
    }
  }

  /// Checks whether [freeBytes] satisfies [requiredBytes] plus an optional safety buffer.
  bool hasSufficientStorage({
    required int requiredBytes,
    required int freeBytes,
    int safetyReserveBytes = 64 * 1024 * 1024,
  }) {
    if (requiredBytes < 0 || freeBytes < 0) return false;
    return freeBytes >= requiredBytes + safetyReserveBytes;
  }

  String _sanitizeName(String raw) {
    final parts = raw.replaceAll('\x00', '').split(RegExp(r'[\\/]'));
    final last = parts.where((s) => s.isNotEmpty && s != '.' && s != '..').lastOrNull;
    final clean = (last ?? 'received_file').replaceAll(RegExp(r'[<>:"|?*\x00-\x1F]'), '_').trim();
    if (clean.isEmpty) return 'received_file';
    final dot = clean.indexOf('.');
    final stemUpper = (dot >= 0 ? clean.substring(0, dot) : clean).toUpperCase();
    const reserved = {
      'CON', 'PRN', 'AUX', 'NUL',
      'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
      'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
    };
    if (reserved.contains(stemUpper)) {
      return '_$clean';
    }
    return clean;
  }

  /// Persists policy state to a JSON file.
  Future<void> saveToFile(File file) async {
    final json = jsonEncode({
      'conflictPolicy': _conflictPolicy.name,
      'sortByFileType': _sortByFileType,
      'autoAcceptTrusted': _autoAcceptTrusted,
      'blockedPeerIds': _blockedPeerIds.toList(),
      'pinnedPeerIds': _pinnedPeerIds.toList(),
    });
    if (!file.parent.existsSync()) file.parent.createSync(recursive: true);
    await file.writeAsString(json);
  }

  /// Loads policy state from a JSON file if it exists.
  Future<void> loadFromFile(File file) async {
    if (!file.existsSync()) return;
    final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final polName = decoded['conflictPolicy']?.toString();
    _conflictPolicy = FileConflictPolicy.values.firstWhere(
      (e) => e.name == polName,
      orElse: () => FileConflictPolicy.keepBoth,
    );
    _sortByFileType = decoded['sortByFileType'] == true;
    _autoAcceptTrusted = decoded['autoAcceptTrusted'] == true;
    _blockedPeerIds
      ..clear()
      ..addAll((decoded['blockedPeerIds'] as List<dynamic>? ?? const []).map((e) => e.toString()));
    _pinnedPeerIds
      ..clear()
      ..addAll((decoded['pinnedPeerIds'] as List<dynamic>? ?? const []).map((e) => e.toString()));
    notifyListeners();
  }

  /// Resets in-memory state (used by unit tests).
  void resetForTesting() {
    _conflictPolicy = FileConflictPolicy.keepBoth;
    _sortByFileType = false;
    _autoAcceptTrusted = false;
    _blockedPeerIds.clear();
    _pinnedPeerIds.clear();
    _autoPersistFile = null;
    notifyListeners();
  }
}

/// Converts raw socket/platform errors into actionable, user-friendly recovery hints.
class TransferErrorTranslator {
  TransferErrorTranslator._();

  /// Returns a crisp, plain-English error hint (always 4 words or fewer).
  static String toFriendlyMessage(String rawError) {
    final lower = rawError.toLowerCase();
    if (lower.contains('wifi_direct_client_session_required')) {
      return 'Waiting for other phone';
    }
    if (lower.contains('connection refused') ||
        lower.contains('refused') ||
        lower.contains('10061') ||
        lower.contains('not open')) {
      return 'Other phone not open';
    }
    if (lower.contains('timed out') || lower.contains('timeout') || lower.contains('10060')) {
      return 'Connection timed out';
    }
    if (lower.contains('no space') || lower.contains('insufficient') || lower.contains('disk full')) {
      return 'Not enough storage';
    }
    if (lower.contains('sha-256') ||
        lower.contains('checksum') ||
        lower.contains('hash')) {
      return 'File check failed';
    }
    if (lower.contains('unreachable')) {
      return 'Not on same Wi-Fi';
    }
    if (lower.contains('permission denied') ||
        lower.contains('access is denied') ||
        lower.contains('access denied')) {
      return 'Storage access blocked';
    }
    return 'Transfer failed. Retry.';
  }
}
