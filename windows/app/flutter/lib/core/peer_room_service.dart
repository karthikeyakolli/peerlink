import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'runtime_diagnostics_log.dart';

class PeerRoomMember {
  final String deviceId;
  final String deviceName;
  final DateTime joinedAt;
  final bool isHost;

  const PeerRoomMember({
    required this.deviceId,
    required this.deviceName,
    required this.joinedAt,
    this.isHost = false,
  });

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'deviceName': deviceName,
        'joinedAt': joinedAt.millisecondsSinceEpoch,
        'isHost': isHost,
      };

  factory PeerRoomMember.fromJson(Map<String, dynamic> j) => PeerRoomMember(
        deviceId: (j['deviceId'] ?? '').toString(),
        deviceName: (j['deviceName'] ?? 'Device').toString(),
        joinedAt: DateTime.fromMillisecondsSinceEpoch(
            (j['joinedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
        isHost: j['isHost'] == true,
      );
}

class PeerRoomMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime timestamp;
  final bool isHost;

  const PeerRoomMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.timestamp,
    this.isHost = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'text': text,
        'timestamp': timestamp.millisecondsSinceEpoch,
        'isHost': isHost,
      };

  factory PeerRoomMessage.fromJson(Map<String, dynamic> j) => PeerRoomMessage(
        id: (j['id'] ?? '').toString(),
        senderId: (j['senderId'] ?? '').toString(),
        senderName: (j['senderName'] ?? 'Peer').toString(),
        text: (j['text'] ?? '').toString(),
        timestamp: DateTime.fromMillisecondsSinceEpoch(
            (j['timestamp'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
        isHost: j['isHost'] == true,
      );
}

class PeerRoomSharedFile {
  final String id;
  final String fileName;
  final int fileSizeBytes;
  final String senderName;
  final String path;
  final DateTime sharedAt;

  const PeerRoomSharedFile({
    required this.id,
    required this.fileName,
    required this.fileSizeBytes,
    required this.senderName,
    required this.path,
    required this.sharedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'fileSizeBytes': fileSizeBytes,
        'senderName': senderName,
        'path': path,
        'sharedAt': sharedAt.millisecondsSinceEpoch,
      };

  factory PeerRoomSharedFile.fromJson(Map<String, dynamic> j) => PeerRoomSharedFile(
        id: (j['id'] ?? '').toString(),
        fileName: (j['fileName'] ?? 'file').toString(),
        fileSizeBytes: (j['fileSizeBytes'] as num?)?.toInt() ?? 0,
        senderName: (j['senderName'] ?? 'Peer').toString(),
        path: (j['path'] ?? '').toString(),
        sharedAt: DateTime.fromMillisecondsSinceEpoch(
            (j['sharedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
      );
}

class PeerRoomSession {
  final String pin;
  final String roomName;
  final String hostDeviceId;
  final List<PeerRoomMember> members;
  final List<PeerRoomMessage> messages;
  final List<PeerRoomSharedFile> sharedFiles;
  final DateTime createdAt;

  PeerRoomSession({
    required this.pin,
    required this.roomName,
    required this.hostDeviceId,
    List<PeerRoomMember>? members,
    List<PeerRoomMessage>? messages,
    List<PeerRoomSharedFile>? sharedFiles,
    DateTime? createdAt,
  })  : members = members ?? [],
        messages = messages ?? [],
        sharedFiles = sharedFiles ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'roomName': roomName,
        'hostDeviceId': hostDeviceId,
        'members': members.map((m) => m.toJson()).toList(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'sharedFiles': sharedFiles.map((f) => f.toJson()).toList(),
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory PeerRoomSession.fromJson(Map<String, dynamic> j) => PeerRoomSession(
        pin: (j['pin'] ?? '').toString(),
        roomName: (j['roomName'] ?? 'PeerLink Room').toString(),
        hostDeviceId: (j['hostDeviceId'] ?? 'host').toString(),
        members: ((j['members'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => PeerRoomMember.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        messages: ((j['messages'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => PeerRoomMessage.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        sharedFiles: ((j['sharedFiles'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => PeerRoomSharedFile.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(
            (j['createdAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch),
      );
}

/// Real local Wi-Fi P2P Group Share room service.
///
/// Hosts an HTTP endpoint (`0.0.0.0:45821`) and broadcasts a UDP discovery beacon (`:45822`)
/// so nearby phones on the same Wi-Fi/Hotspot can join by 4-digit PIN with zero cloud servers.
class PeerRoomService extends ChangeNotifier {
  PeerRoomService._();
  static final PeerRoomService instance = PeerRoomService._();

  static const int defaultHttpPort = 45821;
  static const int discoveryUdpPort = 45822;

  final Map<String, PeerRoomSession> _activeRooms = {};
  final Map<String, Uri> _remoteHostByPin = {};

  HttpServer? _hostServer;
  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;
  Timer? _pollTimer;
  int _boundPort = defaultHttpPort;

  PeerRoomSession createRoom({
    required String roomName,
    required String hostDeviceId,
  }) {
    final rng = Random();
    String pin;
    do {
      pin = (1000 + rng.nextInt(9000)).toString();
    } while (_activeRooms.containsKey(pin));

    final session = PeerRoomSession(
      pin: pin,
      roomName: roomName,
      hostDeviceId: hostDeviceId,
    );
    _activeRooms[pin] = session;
    unawaited(_ensureHostServerAndBeacon());
    notifyListeners();
    return session;
  }

  PeerRoomSession? joinRoom({
    required String pin,
    required String deviceId,
    required String deviceName,
  }) {
    final session = _activeRooms[pin.trim()];
    if (session == null) return null;

    final existingIdx = session.members.indexWhere((m) => m.deviceId == deviceId);
    if (existingIdx != -1) {
      session.members[existingIdx] = PeerRoomMember(
        deviceId: deviceId,
        deviceName: deviceName,
        joinedAt: DateTime.now(),
      );
    } else {
      session.members.add(PeerRoomMember(
        deviceId: deviceId,
        deviceName: deviceName,
        joinedAt: DateTime.now(),
      ));
    }

    notifyListeners();
    return session;
  }

  /// Discovers a room hosted by another phone/PC on the same Wi-Fi/Hotspot via UDP beacon
  /// and joins over HTTP POST `/room/<pin>/join`.
  Future<PeerRoomSession?> joinRoomRemote({
    required String pin,
    required String deviceId,
    required String deviceName,
    String? hostHintIp,
  }) async {
    final cleanPin = pin.trim();
    final local = joinRoom(pin: cleanPin, deviceId: deviceId, deviceName: deviceName);
    if (local != null) return local;

    Uri? hostUri;
    if (hostHintIp != null && hostHintIp.trim().isNotEmpty) {
      final raw = hostHintIp.trim();
      final parts = raw.split(':');
      final port = parts.length == 2 ? (int.tryParse(parts[1]) ?? defaultHttpPort) : defaultHttpPort;
      hostUri = Uri.parse('http://${parts[0]}:$port');
    } else {
      hostUri = await _discoverRoomHostOnLan(cleanPin, timeout: const Duration(seconds: 4));
    }

    if (hostUri == null) return null;
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
      final req = await client.postUrl(hostUri.replace(path: '/room/$cleanPin/join'));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'deviceId': deviceId, 'deviceName': deviceName}));
      final resp = await req.close().timeout(const Duration(seconds: 4));
      final body = await resp.transform(utf8.decoder).join();
      client.close();
      if (resp.statusCode != 200) return null;

      final session = PeerRoomSession.fromJson(jsonDecode(body) as Map<String, dynamic>);
      _activeRooms[cleanPin] = session;
      _remoteHostByPin[cleanPin] = hostUri;
      _startRemotePolling(cleanPin, hostUri);
      notifyListeners();
      return session;
    } catch (_) {
      return null;
    }
  }

  /// Returns real LAN IPv4 `ip:port` hints for joining this host manually when
  /// a strict hotspot or router blocks UDP broadcast discovery.
  Future<List<String>> getLocalJoinHints() async {
    final hints = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          if (!addr.address.startsWith('169.254.')) {
            hints.add('${addr.address}:$_boundPort');
          }
        }
      }
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('ROOM', 'getLocalJoinHints failed: $e');
    }
    return hints;
  }

  Future<List<InternetAddress>> _getBroadcastTargets() async {
    final targets = <String, InternetAddress>{
      '255.255.255.255': InternetAddress('255.255.255.255'),
    };
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final parts = addr.address.split('.');
          if (parts.length == 4) {
            final subnet = '${parts[0]}.${parts[1]}.${parts[2]}.255';
            targets[subnet] = InternetAddress(subnet);
          }
        }
      }
    } catch (_) {}
    return targets.values.toList();
  }

  Future<Uri?> _discoverRoomHostOnLan(String pin, {required Duration timeout}) async {
    RawDatagramSocket? sock;
    Timer? probeTimer;
    Timer? timeoutTimer;
    try {
      try {
        sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryUdpPort, reuseAddress: true, reusePort: false);
      } catch (_) {
        // Fallback to ephemeral port; host replies unicast to dg.address:dg.port
        sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      }
      sock.broadcastEnabled = true;
      final targets = await _getBroadcastTargets();
      final completer = Completer<Uri?>();
      timeoutTimer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete(null);
      });
      final sub = sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock?.receive();
        if (dg == null) return;
        try {
          final map = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
          if (map['type'] == 'PEERLINK_ROOM' && map['pin']?.toString() == pin) {
            final port = (map['port'] as num?)?.toInt() ?? defaultHttpPort;
            if (!completer.isCompleted) {
              completer.complete(Uri.parse('http://${dg.address.address}:$port'));
            }
          }
        } catch (_) {}
      });
      void sendProbe() {
        final probe = utf8.encode(jsonEncode({'type': 'PEERLINK_ROOM_QUERY', 'pin': pin}));
        for (final t in targets) {
          try {
            sock?.send(probe, t, discoveryUdpPort);
          } catch (_) {}
        }
      }
      // Actively probe immediately and every 500 ms so we never depend solely on passive beacons
      sendProbe();
      probeTimer = Timer.periodic(const Duration(milliseconds: 500), (_) => sendProbe());
      final found = await completer.future;
      await sub.cancel();
      return found;
    } catch (_) {
      return null;
    } finally {
      probeTimer?.cancel();
      timeoutTimer?.cancel();
      sock?.close();
    }
  }

  Future<void> _ensureHostServerAndBeacon() async {
    if (_hostServer == null) {
      try {
        _hostServer = await HttpServer.bind(InternetAddress.anyIPv4, defaultHttpPort, shared: true);
        _boundPort = _hostServer!.port;
      } catch (_) {
        try {
          _hostServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
          _boundPort = _hostServer!.port;
        } catch (_) {
          return;
        }
      }
      _hostServer!.listen(_handleHttpRequest);
    }

    if (_beaconSocket == null) {
      try {
        _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryUdpPort, reuseAddress: true, reusePort: false);
        _beaconSocket!.broadcastEnabled = true;
        // Respond unicast directly to active PEERLINK_ROOM_QUERY probes from joiners
        _beaconSocket!.listen((event) {
          if (event != RawSocketEvent.read) return;
          final dg = _beaconSocket?.receive();
          if (dg == null) return;
          try {
            final map = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
            if (map['type'] == 'PEERLINK_ROOM_QUERY') {
              final wantedPin = map['pin']?.toString() ?? '';
              final session = _activeRooms[wantedPin];
              if (session != null && !_remoteHostByPin.containsKey(session.pin)) {
                final reply = utf8.encode(jsonEncode({
                  'type': 'PEERLINK_ROOM',
                  'pin': session.pin,
                  'roomName': session.roomName,
                  'port': _boundPort,
                }));
                _beaconSocket?.send(reply, dg.address, dg.port);
              }
            }
          } catch (_) {}
        });
      } catch (_) {
        try {
          _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
          _beaconSocket!.broadcastEnabled = true;
        } catch (_) {}
      }
    }

    _beaconTimer?.cancel();
    _beaconTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      final sock = _beaconSocket;
      if (sock == null || _activeRooms.isEmpty) return;
      final targets = await _getBroadcastTargets();
      for (final session in _activeRooms.values) {
        if (_remoteHostByPin.containsKey(session.pin)) continue;
        final bytes = utf8.encode(jsonEncode({
          'type': 'PEERLINK_ROOM',
          'pin': session.pin,
          'roomName': session.roomName,
          'port': _boundPort,
        }));
        for (final t in targets) {
          try {
            sock.send(bytes, t, discoveryUdpPort);
          } catch (_) {}
        }
      }
    });
  }

  Future<void> _handleHttpRequest(HttpRequest req) async {
    try {
      final segs = req.uri.pathSegments;
      if (segs.length >= 2 && segs[0] == 'room') {
        final pin = segs[1];
        final session = _activeRooms[pin];
        if (session == null) {
          req.response.statusCode = HttpStatus.notFound;
          req.response.write(jsonEncode({'error': 'ROOM_NOT_FOUND'}));
          await req.response.close();
          return;
        }
        if (req.method == 'GET' && segs.length == 2) {
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(session.toJson()));
          await req.response.close();
          return;
        }
        if (req.method == 'POST' && segs.length == 3 && segs[2] == 'join') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          joinRoom(
            pin: pin,
            deviceId: (body['deviceId'] ?? 'peer').toString(),
            deviceName: (body['deviceName'] ?? 'Nearby Device').toString(),
          );
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(session.toJson()));
          await req.response.close();
          return;
        }
        if (req.method == 'POST' && segs.length == 3 && segs[2] == 'message') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          sendRoomMessage(
            pin: pin,
            senderId: (body['senderId'] ?? 'peer').toString(),
            senderName: (body['senderName'] ?? 'Peer').toString(),
            text: (body['text'] ?? '').toString(),
            isHost: body['isHost'] == true,
          );
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(session.toJson()));
          await req.response.close();
          return;
        }
        if (req.method == 'POST' && segs.length == 3 && segs[2] == 'file') {
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          broadcastFileToRoom(
            pin: pin,
            senderName: (body['senderName'] ?? 'Peer').toString(),
            fileName: (body['fileName'] ?? 'file').toString(),
            fileSizeBytes: (body['fileSizeBytes'] as num?)?.toInt() ?? 0,
            filePath: (body['filePath'] ?? '').toString(),
            propagateRemote: false,
          );
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(session.toJson()));
          await req.response.close();
          return;
        }
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = HttpStatus.internalServerError;
        await req.response.close();
      } catch (_) {}
    }
  }

  void _startRemotePolling(String pin, Uri hostUri) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
        final req = await client.getUrl(hostUri.replace(path: '/room/$pin'));
        final resp = await req.close().timeout(const Duration(seconds: 2));
        final body = await resp.transform(utf8.decoder).join();
        client.close();
        if (resp.statusCode == 200) {
          _activeRooms[pin] = PeerRoomSession.fromJson(jsonDecode(body) as Map<String, dynamic>);
          notifyListeners();
        }
      } catch (_) {}
    });
  }

  PeerRoomSession? getRoom(String pin) => _activeRooms[pin.trim()];

  Map<String, dynamic> createBroadcastPayload({
    required PeerRoomSession session,
    required String fileName,
    required int fileSizeBytes,
  }) {
    return {
      'type': 'PEERROOM_BROADCAST',
      'pin': session.pin,
      'roomName': session.roomName,
      'fileName': fileName,
      'fileSizeBytes': fileSizeBytes,
      'recipientCount': session.members.length,
      'recipients': session.members.map((m) => m.deviceId).toList(),
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
  }

  PeerRoomMessage? sendRoomMessage({
    required String pin,
    required String senderId,
    required String senderName,
    required String text,
    bool isHost = false,
  }) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null) return null;
    final msg = PeerRoomMessage(
      id: 'msg-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
      senderId: senderId,
      senderName: senderName,
      text: text,
      timestamp: DateTime.now(),
      isHost: isHost,
    );
    session.messages.add(msg);
    notifyListeners();

    final remoteHost = _remoteHostByPin[cleanPin];
    if (remoteHost != null) {
      unawaited(() async {
        try {
          final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
          final req = await client.postUrl(remoteHost.replace(path: '/room/$cleanPin/message'));
          req.headers.contentType = ContentType.json;
          req.write(jsonEncode({
            'senderId': senderId,
            'senderName': senderName,
            'text': text,
            'isHost': isHost,
          }));
          final resp = await req.close();
          await resp.drain();
          client.close();
        } catch (_) {}
      }());
    }
    return msg;
  }

  PeerRoomSharedFile? broadcastFileToRoom({
    required String pin,
    required String senderName,
    required String fileName,
    required int fileSizeBytes,
    required String filePath,
    bool propagateRemote = true,
  }) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null) return null;
    final shared = PeerRoomSharedFile(
      id: 'file-${DateTime.now().millisecondsSinceEpoch}',
      fileName: fileName,
      fileSizeBytes: fileSizeBytes,
      senderName: senderName,
      path: filePath,
      sharedAt: DateTime.now(),
    );
    session.sharedFiles.add(shared);
    notifyListeners();

    final remoteHost = _remoteHostByPin[cleanPin];
    if (propagateRemote && remoteHost != null) {
      unawaited(() async {
        try {
          final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
          final req = await client.postUrl(remoteHost.replace(path: '/room/$cleanPin/file'));
          req.headers.contentType = ContentType.json;
          req.write(jsonEncode({
            'senderName': senderName,
            'fileName': fileName,
            'fileSizeBytes': fileSizeBytes,
            'filePath': filePath,
          }));
          final resp = await req.close();
          await resp.drain();
          client.close();
        } catch (e) {
          RuntimeDiagnosticsLog.instance.warn('ROOM', 'Failed to sync room file: $e');
        }
      }());
    }
    return shared;
  }

  void closeRoom(String pin) {
    final cleanPin = pin.trim();
    _activeRooms.remove(cleanPin);
    _remoteHostByPin.remove(cleanPin);
    if (_activeRooms.isEmpty) {
      _beaconTimer?.cancel();
      _beaconSocket?.close();
      _beaconSocket = null;
      _hostServer?.close(force: true);
      _hostServer = null;
      _pollTimer?.cancel();
    }
    notifyListeners();
  }
}
