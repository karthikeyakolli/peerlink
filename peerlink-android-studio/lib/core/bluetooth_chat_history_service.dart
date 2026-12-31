import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'received_files_service.dart';

enum ChatRetentionMode {
  sevenDays,
  untilCleared,
}

class SavedChatMessage {
  final String id;
  final String peerKey;
  final String peerName;
  final String text;
  final bool isMe;
  final String status;
  final DateTime timestamp;
  final String? attachmentName;
  final int? attachmentSizeBytes;
  final String? attachmentMime;
  final String? localPath;
  final String? transferId;

  const SavedChatMessage({
    required this.id,
    required this.peerKey,
    required this.peerName,
    required this.text,
    required this.isMe,
    required this.status,
    required this.timestamp,
    this.attachmentName,
    this.attachmentSizeBytes,
    this.attachmentMime,
    this.localPath,
    this.transferId,
  });

  bool get hasAttachment =>
      (attachmentName != null && attachmentName!.isNotEmpty) ||
      (localPath != null && localPath!.isNotEmpty);

  SavedChatMessage copyWith({
    String? status,
    String? localPath,
    String? transferId,
  }) =>
      SavedChatMessage(
        id: id,
        peerKey: peerKey,
        peerName: peerName,
        text: text,
        isMe: isMe,
        status: status ?? this.status,
        timestamp: timestamp,
        attachmentName: attachmentName,
        attachmentSizeBytes: attachmentSizeBytes,
        attachmentMime: attachmentMime,
        localPath: localPath ?? this.localPath,
        transferId: transferId ?? this.transferId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'peerKey': peerKey,
        'peerName': peerName,
        'text': text,
        'isMe': isMe,
        'status': status,
        'timestampMs': timestamp.millisecondsSinceEpoch,
        if (attachmentName != null) 'attachmentName': attachmentName,
        if (attachmentSizeBytes != null) 'attachmentSizeBytes': attachmentSizeBytes,
        if (attachmentMime != null) 'attachmentMime': attachmentMime,
        if (localPath != null) 'localPath': localPath,
        if (transferId != null) 'transferId': transferId,
      };

  factory SavedChatMessage.fromJson(Map<String, dynamic> j) => SavedChatMessage(
        id: (j['id'] ?? '').toString(),
        peerKey: (j['peerKey'] ?? '').toString(),
        peerName: (j['peerName'] ?? '').toString(),
        text: (j['text'] ?? '').toString(),
        isMe: j['isMe'] == true,
        status: (j['status'] ?? 'SENT').toString(),
        timestamp: DateTime.fromMillisecondsSinceEpoch(
          (j['timestampMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        ),
        attachmentName: j['attachmentName']?.toString(),
        attachmentSizeBytes: (j['attachmentSizeBytes'] as num?)?.toInt(),
        attachmentMime: j['attachmentMime']?.toString(),
        localPath: j['localPath']?.toString(),
        transferId: j['transferId']?.toString(),
      );
}

/// Local-only persistence for Bluetooth/Unified chats.
/// Supports 7-day auto-expiry (default) or keeping history until manually cleared.
class BluetoothChatHistoryService extends ChangeNotifier {
  BluetoothChatHistoryService._();
  static final BluetoothChatHistoryService instance = BluetoothChatHistoryService._();

  static const Duration sevenDayRetention = Duration(days: 7);
  static const String _fileName = 'peerlink_bt_chat_history.json';

  ChatRetentionMode _retentionMode = ChatRetentionMode.sevenDays;
  final Map<String, List<SavedChatMessage>> _byPeer = {};
  bool _loaded = false;
  Directory? _overrideDir;
  DateTime Function() _clock = DateTime.now;

  ChatRetentionMode get retentionMode => _retentionMode;
  bool get isLoaded => _loaded;

  @visibleForTesting
  void configureForTesting({Directory? dir, DateTime Function()? clock}) {
    _overrideDir = dir;
    _clock = clock ?? DateTime.now;
    _loaded = false;
    _byPeer.clear();
    _retentionMode = ChatRetentionMode.sevenDays;
  }

  Future<File?> _resolveFile() async {
    try {
      final dir = _overrideDir ?? ReceivedFilesService.instance.saveDirectory;
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final file = await _resolveFile();
    if (file != null && file.existsSync()) {
      try {
        final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final modeStr = raw['retentionMode']?.toString() ?? 'sevenDays';
        _retentionMode = modeStr == 'untilCleared'
            ? ChatRetentionMode.untilCleared
            : ChatRetentionMode.sevenDays;
        final convs = raw['conversations'];
        if (convs is Map) {
          _byPeer.clear();
          convs.forEach((k, v) {
            if (v is List) {
              _byPeer[k.toString()] = v
                  .whereType<Map>()
                  .map((e) => SavedChatMessage.fromJson(Map<String, dynamic>.from(e)))
                  .toList();
            }
          });
        }
      } catch (_) {}
    }
    final removed = pruneExpired();
    if (removed > 0) {
      unawaited(_persist());
    }
  }

  Future<void> _persist() async {
    final file = await _resolveFile();
    if (file == null) return;
    try {
      final payload = {
        'retentionMode': _retentionMode.name,
        'conversations': _byPeer.map(
          (k, v) => MapEntry(k, v.map((m) => m.toJson()).toList()),
        ),
      };
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {}
  }

  /// Removes messages older than 7 days when retentionMode == sevenDays.
  int pruneExpired() {
    if (_retentionMode != ChatRetentionMode.sevenDays) return 0;
    final cutoff = _clock().subtract(sevenDayRetention);
    var removed = 0;
    final emptyKeys = <String>[];
    _byPeer.forEach((key, list) {
      final before = list.length;
      list.removeWhere((m) => m.timestamp.isBefore(cutoff));
      removed += before - list.length;
      if (list.isEmpty) emptyKeys.add(key);
    });
    for (final k in emptyKeys) {
      _byPeer.remove(k);
    }
    if (removed > 0) notifyListeners();
    return removed;
  }

  Future<void> setRetentionMode(ChatRetentionMode mode) async {
    await ensureLoaded();
    if (_retentionMode == mode) return;
    _retentionMode = mode;
    if (mode == ChatRetentionMode.sevenDays) {
      pruneExpired();
    }
    await _persist();
    notifyListeners();
  }

  List<SavedChatMessage> getMessages(String peerKey) {
    final list = _byPeer[peerKey.trim().toLowerCase()];
    if (list == null) return const [];
    return List.unmodifiable(list);
  }

  Future<void> appendMessage(SavedChatMessage msg) async {
    await ensureLoaded();
    final key = msg.peerKey.trim().toLowerCase();
    final list = _byPeer.putIfAbsent(key, () => []);
    list.add(msg);
    pruneExpired();
    await _persist();
    notifyListeners();
  }

  Future<void> updateMessageStatus(String peerKey, String id, String status) async {
    await ensureLoaded();
    final key = peerKey.trim().toLowerCase();
    final list = _byPeer[key];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == id);
    if (idx == -1) return;
    list[idx] = list[idx].copyWith(status: status);
    await _persist();
    notifyListeners();
  }

  Future<void> updateMessageAttachment(
    String peerKey,
    String id, {
    String? status,
    String? localPath,
    String? transferId,
  }) async {
    await ensureLoaded();
    final key = peerKey.trim().toLowerCase();
    final list = _byPeer[key];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == id);
    if (idx == -1) return;
    list[idx] = list[idx].copyWith(
      status: status,
      localPath: localPath,
      transferId: transferId,
    );
    await _persist();
    notifyListeners();
  }

  int messageCountForPeer(String peerKey) => getMessages(peerKey).length;

  Future<void> clearConversation(String peerKey) async {
    await ensureLoaded();
    _byPeer.remove(peerKey.trim().toLowerCase());
    await _persist();
    notifyListeners();
  }

  Future<void> clearAll() async {
    await ensureLoaded();
    _byPeer.clear();
    await _persist();
    notifyListeners();
  }
}
