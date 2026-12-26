import 'dart:async';
import 'package:flutter/services.dart';
import '../platform/platform_capabilities.dart';

enum MeshProtocolFamily {
  peerlinkNative,
  bitchatCompat;

  String get wireName =>
      this == MeshProtocolFamily.bitchatCompat ? 'BITCHAT_COMPAT' : 'PEERLINK_NATIVE';

  String get label =>
      this == MeshProtocolFamily.bitchatCompat ? 'Bitchat' : 'PeerLink';

  static MeshProtocolFamily fromWire(String? raw) {
    if (raw != null && raw.toUpperCase().contains('BITCHAT')) {
      return MeshProtocolFamily.bitchatCompat;
    }
    return MeshProtocolFamily.peerlinkNative;
  }
}

class MeshStatus {
  final String state; // running, stopped, bluetooth_off, permission_denied, unsupported
  final bool isRunning;
  final bool isBluetoothSupported;
  final bool isBluetoothEnabled;
  final bool hasPermissions;
  final bool isVisible;
  final bool isRelayEnabled;
  final bool isBitchatInteropEnabled;
  final String localDisplayName;
  final String bitchatPeerId;
  final String noiseFingerprint;
  final int discoveredPeerCount;
  final int connectedPeerCount;
  final int outboxCount;
  final bool canAdvertise;

  const MeshStatus({
    this.state = 'stopped',
    this.isRunning = false,
    this.isBluetoothSupported = false,
    this.isBluetoothEnabled = false,
    this.hasPermissions = false,
    this.isVisible = true,
    this.isRelayEnabled = true,
    this.isBitchatInteropEnabled = true,
    this.localDisplayName = '',
    this.bitchatPeerId = '',
    this.noiseFingerprint = '',
    this.discoveredPeerCount = 0,
    this.connectedPeerCount = 0,
    this.outboxCount = 0,
    this.canAdvertise = false,
  });

  factory MeshStatus.fromMap(Map<dynamic, dynamic> m) {
    return MeshStatus(
      state: (m['state'] ?? 'stopped').toString(),
      isRunning: m['isRunning'] == true,
      isBluetoothSupported: m['isBluetoothSupported'] == true,
      isBluetoothEnabled: m['isBluetoothEnabled'] == true,
      hasPermissions: m['hasPermissions'] == true,
      isVisible: m['isVisible'] != false,
      isRelayEnabled: m['isRelayEnabled'] != false,
      isBitchatInteropEnabled: m['isBitchatInteropEnabled'] != false,
      localDisplayName: (m['localDisplayName'] ?? '').toString(),
      bitchatPeerId: (m['bitchatPeerId'] ?? '').toString(),
      noiseFingerprint: (m['noiseFingerprint'] ?? '').toString(),
      discoveredPeerCount: (m['discoveredPeerCount'] as num?)?.toInt() ?? 0,
      connectedPeerCount: (m['connectedPeerCount'] as num?)?.toInt() ?? 0,
      outboxCount: (m['outboxCount'] as num?)?.toInt() ?? 0,
      canAdvertise: m['canAdvertise'] == true,
    );
  }
}

class MeshPeerRecord {
  final String id;
  final String address;
  final String name;
  final MeshProtocolFamily protocol;
  final int rssi;
  final bool isConnected;
  final bool isAuthenticated;
  final bool isVerified;
  final int lastSeenMs;
  final String? noiseFingerprint;

  const MeshPeerRecord({
    required this.id,
    required this.address,
    required this.name,
    required this.protocol,
    required this.rssi,
    required this.isConnected,
    required this.isAuthenticated,
    required this.isVerified,
    required this.lastSeenMs,
    this.noiseFingerprint,
  });

  String get signalLabel {
    if (rssi >= -60) return 'Strong';
    if (rssi >= -75) return 'Medium';
    return 'Weak';
  }

  factory MeshPeerRecord.fromMap(Map<dynamic, dynamic> m) {
    return MeshPeerRecord(
      id: (m['id'] ?? '').toString(),
      address: (m['address'] ?? '').toString(),
      name: (m['name'] ?? 'Nearby Peer').toString(),
      protocol: MeshProtocolFamily.fromWire(m['protocol']?.toString()),
      rssi: (m['rssi'] as num?)?.toInt() ?? -100,
      isConnected: m['isConnected'] == true,
      isAuthenticated: m['isAuthenticated'] == true,
      isVerified: m['isVerified'] == true,
      lastSeenMs: (m['lastSeenMs'] as num?)?.toInt() ?? 0,
      noiseFingerprint: m['noiseFingerprint']?.toString(),
    );
  }
}

class MeshConversation {
  final String conversationId;
  final String title;
  final String peerId;
  final MeshProtocolFamily protocol;
  final bool isGroup;
  final bool isPublic;
  final bool isVerified;
  final String lastMessagePreview;
  final int updatedAtMs;
  final int unreadCount;

  const MeshConversation({
    required this.conversationId,
    required this.title,
    required this.peerId,
    required this.protocol,
    required this.isGroup,
    required this.isPublic,
    required this.isVerified,
    required this.lastMessagePreview,
    required this.updatedAtMs,
    required this.unreadCount,
  });

  factory MeshConversation.fromMap(Map<dynamic, dynamic> m) {
    return MeshConversation(
      conversationId: (m['conversationId'] ?? '').toString(),
      title: (m['title'] ?? 'Mesh Chat').toString(),
      peerId: (m['peerId'] ?? '').toString(),
      protocol: MeshProtocolFamily.fromWire(m['protocol']?.toString()),
      isGroup: m['isGroup'] == true,
      isPublic: m['isPublic'] == true,
      isVerified: m['isVerified'] == true,
      lastMessagePreview: (m['lastMessagePreview'] ?? '').toString(),
      updatedAtMs: (m['updatedAtMs'] as num?)?.toInt() ?? 0,
      unreadCount: (m['unreadCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class MeshMessageRecord {
  final String messageId;
  final String conversationId;
  final String senderPeerId;
  final String senderName;
  final String text;
  final bool isOutgoing;
  final MeshProtocolFamily protocol;
  final String deliveryState; // QUEUED, SENT, DELIVERED, READ, FAILED
  final int timestampMs;
  final int hopCount;

  const MeshMessageRecord({
    required this.messageId,
    required this.conversationId,
    required this.senderPeerId,
    required this.senderName,
    required this.text,
    required this.isOutgoing,
    required this.protocol,
    required this.deliveryState,
    required this.timestampMs,
    required this.hopCount,
  });

  factory MeshMessageRecord.fromMap(Map<dynamic, dynamic> m) {
    return MeshMessageRecord(
      messageId: (m['messageId'] ?? '').toString(),
      conversationId: (m['conversationId'] ?? '').toString(),
      senderPeerId: (m['senderPeerId'] ?? '').toString(),
      senderName: (m['senderName'] ?? '').toString(),
      text: (m['text'] ?? '').toString(),
      isOutgoing: m['isOutgoing'] == true,
      protocol: MeshProtocolFamily.fromWire(m['protocol']?.toString()),
      deliveryState: (m['deliveryState'] ?? 'QUEUED').toString(),
      timestampMs: (m['timestampMs'] as num?)?.toInt() ?? 0,
      hopCount: (m['hopCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Real client bridge for PeerLink's unified dual-protocol BLE Mesh Runtime
/// (`org.peerlink/mesh` + `org.peerlink/mesh_events`).
/// Never generates fake peers or simulated delivery acknowledgements.
class MeshChatService {
  MeshChatService._();
  static final MeshChatService instance = MeshChatService._();

  static const MethodChannel _method = MethodChannel('org.peerlink/mesh');
  static const EventChannel _events = EventChannel('org.peerlink/mesh_events');

  bool _attached = false;
  StreamSubscription<dynamic>? _eventSub;

  MeshStatus _status = const MeshStatus();
  List<MeshPeerRecord> _peers = const [];
  List<MeshConversation> _conversations = const [];

  final _statusController = StreamController<MeshStatus>.broadcast();
  final _peersController = StreamController<List<MeshPeerRecord>>.broadcast();
  final _conversationsController = StreamController<List<MeshConversation>>.broadcast();
  final _messageEventsController = StreamController<String>.broadcast();

  Stream<MeshStatus> get statusStream => _statusController.stream;
  Stream<List<MeshPeerRecord>> get peersStream => _peersController.stream;
  Stream<List<MeshConversation>> get conversationsStream => _conversationsController.stream;
  Stream<String> get messageUpdatedStream => _messageEventsController.stream;

  MeshStatus get currentStatus => _status;
  List<MeshPeerRecord> get currentPeers => _peers;
  List<MeshConversation> get currentConversations => _conversations;

  bool get isSupported => PlatformCapabilities.isAndroid;

  void ensureAttached() {
    if (_attached || !isSupported) return;
    _attached = true;
    _eventSub = _events.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is! Map) return;
        final type = event['type']?.toString() ?? '';
        if (type == 'meshStatus' && event['status'] is Map) {
          _status = MeshStatus.fromMap(event['status'] as Map);
          _statusController.add(_status);
        } else if (type == 'meshPeers' && event['peers'] is List) {
          _peers = (event['peers'] as List)
              .whereType<Map>()
              .map(MeshPeerRecord.fromMap)
              .toList();
          _peersController.add(_peers);
        } else if (type == 'meshConversations' && event['conversations'] is List) {
          _conversations = (event['conversations'] as List)
              .whereType<Map>()
              .map(MeshConversation.fromMap)
              .toList();
          _conversationsController.add(_conversations);
        } else if (type == 'meshMessage') {
          final convId = event['conversationId']?.toString() ?? '';
          if (convId.isNotEmpty) _messageEventsController.add(convId);
        }
      },
      onError: (_) {},
    );
  }

  Future<void> refreshAll() async {
    ensureAttached();
    if (!isSupported) return;
    await Future.wait([getStatus(), getPeers(), getConversations()]);
  }

  Future<MeshStatus> getStatus() async {
    if (!isSupported) return _status;
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>('getStatus');
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
    return _status;
  }

  Future<MeshStatus> startMesh() async {
    if (!isSupported) return _status;
    ensureAttached();
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>('startMesh');
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
    return _status;
  }

  Future<MeshStatus> stopMesh() async {
    if (!isSupported) return _status;
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>('stopMesh');
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
    return _status;
  }

  Future<void> setVisibility(bool visible) async {
    if (!isSupported) return;
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'setVisibility',
        {'visible': visible},
      );
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
  }

  Future<void> setRelayEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'setRelayEnabled',
        {'enabled': enabled},
      );
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
  }

  Future<void> setBitchatInteropEnabled(bool enabled) async {
    if (!isSupported) return;
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'setBitchatInteropEnabled',
        {'enabled': enabled},
      );
      if (res != null) {
        _status = MeshStatus.fromMap(res);
        _statusController.add(_status);
      }
    } catch (_) {}
  }

  Future<List<MeshPeerRecord>> getPeers() async {
    if (!isSupported) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('getPeers');
      _peers = (raw ?? const [])
          .whereType<Map>()
          .map(MeshPeerRecord.fromMap)
          .toList();
      _peersController.add(_peers);
    } catch (_) {}
    return _peers;
  }

  Future<bool> connectPeer(String address) async {
    if (!isSupported) return false;
    try {
      return await _method.invokeMethod<bool>('connectPeer', {'address': address}) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> disconnectPeer(String address) async {
    if (!isSupported) return;
    try {
      await _method.invokeMethod<void>('disconnectPeer', {'address': address});
    } catch (_) {}
  }

  Future<bool> startNoiseHandshake(String peerId) async {
    if (!isSupported) return false;
    try {
      return await _method.invokeMethod<bool>(
            'startNoiseHandshake',
            {'peerId': peerId},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<List<MeshConversation>> getConversations() async {
    if (!isSupported) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>('getConversations');
      _conversations = (raw ?? const [])
          .whereType<Map>()
          .map(MeshConversation.fromMap)
          .toList();
      _conversationsController.add(_conversations);
    } catch (_) {}
    return _conversations;
  }

  Future<List<MeshMessageRecord>> getMessages(String conversationId) async {
    if (!isSupported) return const [];
    try {
      final raw = await _method.invokeMethod<List<dynamic>>(
        'getMessages',
        {'conversationId': conversationId},
      );
      return (raw ?? const [])
          .whereType<Map>()
          .map(MeshMessageRecord.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> markConversationRead(String conversationId) async {
    if (!isSupported) return;
    try {
      await _method.invokeMethod<void>('markConversationRead', {
        'conversationId': conversationId,
      });
    } catch (_) {}
  }

  Future<Map<dynamic, dynamic>> sendPublicMessage(
    String text,
    MeshProtocolFamily protocol,
  ) async {
    if (!isSupported) {
      return {'deliveryState': 'FAILED', 'error': 'ANDROID_ONLY_BLE_MESH'};
    }
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'sendPublicMessage',
        {'text': text, 'protocol': protocol.wireName},
      );
      return res ?? {'deliveryState': 'FAILED'};
    } catch (e) {
      return {'deliveryState': 'FAILED', 'error': e.toString()};
    }
  }

  Future<Map<dynamic, dynamic>> sendPrivateMessage(
    String peerId,
    String text,
    MeshProtocolFamily protocol,
  ) async {
    if (!isSupported) {
      return {'deliveryState': 'FAILED', 'error': 'ANDROID_ONLY_BLE_MESH'};
    }
    try {
      final res = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'sendPrivateMessage',
        {'peerId': peerId, 'text': text, 'protocol': protocol.wireName},
      );
      return res ?? {'deliveryState': 'FAILED'};
    } catch (e) {
      return {'deliveryState': 'FAILED', 'error': e.toString()};
    }
  }

  void dispose() {
    _eventSub?.cancel();
  }
}
