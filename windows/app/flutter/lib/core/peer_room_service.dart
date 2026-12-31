import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'network_utils.dart';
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

class PeerRoomStreamState {
  final String streamId;
  final String fileName;
  final String mimeType;
  final int fileSizeBytes;
  final String hostName;
  final String? subtitleName;
  final bool isPlaying;
  final int positionMs;
  final int updatedAtMs;

  const PeerRoomStreamState({
    required this.streamId,
    required this.fileName,
    required this.mimeType,
    required this.fileSizeBytes,
    required this.hostName,
    this.subtitleName,
    this.isPlaying = true,
    this.positionMs = 0,
    required this.updatedAtMs,
  });

  PeerRoomStreamState copyWith({
    String? subtitleName,
    bool? isPlaying,
    int? positionMs,
    int? updatedAtMs,
  }) =>
      PeerRoomStreamState(
        streamId: streamId,
        fileName: fileName,
        mimeType: mimeType,
        fileSizeBytes: fileSizeBytes,
        hostName: hostName,
        subtitleName: subtitleName ?? this.subtitleName,
        isPlaying: isPlaying ?? this.isPlaying,
        positionMs: positionMs ?? this.positionMs,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      );

  Map<String, dynamic> toJson() => {
        'streamId': streamId,
        'fileName': fileName,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
        'hostName': hostName,
        if (subtitleName != null) 'subtitleName': subtitleName,
        'isPlaying': isPlaying,
        'positionMs': positionMs,
        'updatedAtMs': updatedAtMs,
      };

  factory PeerRoomStreamState.fromJson(Map<String, dynamic> j) => PeerRoomStreamState(
        streamId: (j['streamId'] ?? '').toString(),
        fileName: (j['fileName'] ?? 'video.mp4').toString(),
        mimeType: (j['mimeType'] ?? 'video/mp4').toString(),
        fileSizeBytes: (j['fileSizeBytes'] as num?)?.toInt() ?? 0,
        hostName: (j['hostName'] ?? 'Host').toString(),
        subtitleName: j['subtitleName']?.toString(),
        isPlaying: j['isPlaying'] != false,
        positionMs: (j['positionMs'] as num?)?.toInt() ?? 0,
        updatedAtMs: (j['updatedAtMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      );
}

class PeerRoomSession {
  final String pin;
  final String roomName;
  final String hostDeviceId;
  final String? streamToken;
  final List<PeerRoomMember> members;
  final List<PeerRoomMessage> messages;
  final List<PeerRoomSharedFile> sharedFiles;
  PeerRoomStreamState? activeStream;
  final DateTime createdAt;

  PeerRoomSession({
    required this.pin,
    required this.roomName,
    required this.hostDeviceId,
    this.streamToken,
    List<PeerRoomMember>? members,
    List<PeerRoomMessage>? messages,
    List<PeerRoomSharedFile>? sharedFiles,
    this.activeStream,
    DateTime? createdAt,
  })  : members = members ?? [],
        messages = messages ?? [],
        sharedFiles = sharedFiles ?? [],
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'pin': pin,
        'roomName': roomName,
        'hostDeviceId': hostDeviceId,
        if (streamToken != null) 'streamToken': streamToken,
        'members': members.map((m) => m.toJson()).toList(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'sharedFiles': sharedFiles.map((f) => f.toJson()).toList(),
        if (activeStream != null) 'activeStream': activeStream!.toJson(),
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  factory PeerRoomSession.fromJson(Map<String, dynamic> j) => PeerRoomSession(
        pin: (j['pin'] ?? '').toString(),
        roomName: (j['roomName'] ?? 'PeerLink Room').toString(),
        hostDeviceId: (j['hostDeviceId'] ?? 'host').toString(),
        streamToken: j['streamToken']?.toString(),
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
        activeStream: j['activeStream'] is Map
            ? PeerRoomStreamState.fromJson(Map<String, dynamic>.from(j['activeStream'] as Map))
            : null,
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
  final Map<String, String> _localStreamFilesByPin = {};
  final Map<String, String> _localSubtitleFilesByPin = {};

  HttpServer? _hostServer;
  RawDatagramSocket? _beaconSocket;
  Timer? _beaconTimer;
  final Map<String, Timer> _pollTimersByPin = {};
  int _boundPort = defaultHttpPort;

  int get boundPort => _boundPort;

  PeerRoomSession createRoom({
    required String roomName,
    required String hostDeviceId,
  }) {
    final rng = Random.secure();
    String pin;
    do {
      pin = (1000 + rng.nextInt(9000)).toString();
    } while (_activeRooms.containsKey(pin));
    final tokenBytes = List<int>.generate(12, (_) => rng.nextInt(256));
    final streamToken = tokenBytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    final session = PeerRoomSession(
      pin: pin,
      roomName: roomName,
      hostDeviceId: hostDeviceId,
      streamToken: streamToken,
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
          final ip = addr.address;
          if (ip.startsWith('169.254.')) continue;
          if (!NetworkUtils.isWindowsHotspotIp(ip) &&
              NetworkUtils.isVirtualOrVpnInterfaceName(iface.name)) {
            continue;
          }
          hints.add('$ip:$_boundPort');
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
      _hostServer!.listen(
        _handleHttpRequest,
        onError: (Object err) {
          RuntimeDiagnosticsLog.instance.warn('ROOM', 'Host HTTP server error: $err');
        },
      );
    }

    if (_beaconSocket == null) {
      try {
        _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, discoveryUdpPort, reuseAddress: true, reusePort: false);
        _beaconSocket!.broadcastEnabled = true;
        // Respond unicast directly to active PEERLINK_ROOM_QUERY probes from joiners
        _beaconSocket!.listen(
          (event) {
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
          },
          onError: (Object err) {
            RuntimeDiagnosticsLog.instance.warn('ROOM', 'Beacon socket error: $err');
          },
        );
      } catch (e) {
        RuntimeDiagnosticsLog.instance.warn(
          'ROOM',
          'Host UDP discovery port $discoveryUdpPort unavailable ($e); falling back to ephemeral port 0. Room LAN beacons may not be discoverable.',
        );
        try {
          _beaconSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
          _beaconSocket!.broadcastEnabled = true;
        } catch (fallbackErr) {
          RuntimeDiagnosticsLog.instance.warn(
            'ROOM',
            'Host UDP discovery fallback bind on port 0 failed: $fallbackErr',
          );
        }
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
      req.response.headers.set('X-Content-Type-Options', 'nosniff');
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
          final payload = session.toJson()..remove('streamToken');
          req.response.write(jsonEncode(payload));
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
        if (req.method == 'GET' && segs.length == 3 && segs[2] == 'watch') {
          if (!_isValidStreamToken(req, session)) {
            req.response.statusCode = HttpStatus.forbidden;
            req.response.write('Invalid or missing room stream token');
            await req.response.close();
            return;
          }
          await _serveWatchPage(req, session);
          return;
        }
        if (req.method == 'GET' && segs.length == 4 && segs[2] == 'stream') {
          if (!_isValidStreamToken(req, session)) {
            req.response.statusCode = HttpStatus.forbidden;
            req.response.write(jsonEncode({'error': 'INVALID_TOKEN'}));
            await req.response.close();
            return;
          }
          await _serveVideoRangeStream(req, session, segs[3]);
          return;
        }
        if (req.method == 'POST' && segs.length == 4 && segs[2] == 'stream' && segs[3] == 'state') {
          if (!_isValidStreamToken(req, session)) {
            req.response.statusCode = HttpStatus.forbidden;
            req.response.write(jsonEncode({'error': 'INVALID_TOKEN'}));
            await req.response.close();
            return;
          }
          final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
          updateStreamPlayback(
            pin: pin,
            isPlaying: body['isPlaying'] != false,
            positionMs: (body['positionMs'] as num?)?.toInt() ?? 0,
            propagateRemote: false,
          );
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode(session.toJson()));
          await req.response.close();
          return;
        }
        if (req.method == 'GET' && segs.length == 3 && segs[2] == 'subtitles') {
          if (!_isValidStreamToken(req, session)) {
            req.response.statusCode = HttpStatus.forbidden;
            await req.response.close();
            return;
          }
          await _serveSubtitleFile(req, session);
          return;
        }
        if (req.method == 'DELETE' && segs.length == 3 && segs[2] == 'stream') {
          if (!_isValidStreamToken(req, session)) {
            req.response.statusCode = HttpStatus.forbidden;
            req.response.write(jsonEncode({'error': 'INVALID_TOKEN'}));
            await req.response.close();
            return;
          }
          stopVideoStream(pin: pin, propagateRemote: false);
          req.response.headers.contentType = ContentType.json;
          req.response.write(jsonEncode({'ok': true}));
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

  static String _mimeTypeForVideo(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.mkv')) return 'video/x-matroska';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    if (lower.endsWith('.m4v')) return 'video/x-m4v';
    if (lower.endsWith('.avi')) return 'video/x-msvideo';
    return 'video/mp4';
  }

  static String _htmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  Future<void> _serveWatchPage(HttpRequest req, PeerRoomSession session) async {
    final stream = session.activeStream;
    req.response.headers.contentType = ContentType.html;
    if (stream == null) {
      req.response.statusCode = HttpStatus.ok;
      req.response.write(
        '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
        '<title>${_htmlEscape(session.roomName)}</title></head>'
        '<body style="background:#0f172a;color:#f8fafc;font-family:system-ui;padding:32px;text-align:center">'
        '<h2>${_htmlEscape(session.roomName)}</h2><p>No video is streaming right now. Refresh once the host starts one.</p>'
        '</body></html>',
      );
      await req.response.close();
      return;
    }
    final token = session.streamToken;
    final tokenQuery = (token != null && token.isNotEmpty) ? '?token=$token' : '';
    final src = '/room/${session.pin}/stream/${stream.streamId}$tokenQuery';
    final trackTag = stream.subtitleName != null
        ? '<track kind="subtitles" src="/room/${session.pin}/subtitles$tokenQuery" label="${_htmlEscape(stream.subtitleName!)}" default>'
        : '';
    req.response.write(
      '<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">'
      '<title>${_htmlEscape(stream.fileName)} · PeerRoom Watch</title></head>'
      '<body style="margin:0;background:#0b1120;color:#f8fafc;font-family:system-ui;display:flex;flex-direction:column;min-height:100vh">'
      '<div style="padding:14px 18px;border-bottom:1px solid #1e293b;display:flex;justify-content:space-between;align-items:center">'
      '<div><strong>${_htmlEscape(stream.fileName)}</strong><div style="font-size:12px;color:#94a3b8">Room ${session.pin} · Hosted by ${_htmlEscape(stream.hostName)}</div></div>'
      '<span style="font-size:11px;background:#059669;padding:4px 10px;border-radius:999px;font-weight:700">LIVE LAN</span></div>'
      '<div style="flex:1;display:flex;align-items:center;justify-content:center;padding:12px">'
      '<video controls autoplay playsinline src="$src" style="width:100%;max-width:1100px;max-height:78vh;border-radius:12px;background:#000">$trackTag</video>'
      '</div></body></html>',
    );
    await req.response.close();
  }

  Future<void> _serveVideoRangeStream(HttpRequest req, PeerRoomSession session, String requestedStreamId) async {
    final active = session.activeStream;
    final filePath = _localStreamFilesByPin[session.pin];
    if (active == null || active.streamId != requestedStreamId || filePath == null) {
      req.response.statusCode = HttpStatus.notFound;
      req.response.write(jsonEncode({'error': 'STREAM_NOT_FOUND'}));
      await req.response.close();
      return;
    }
    final file = File(filePath);
    if (!await file.exists()) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final total = await file.length();
    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    req.response.headers.set(HttpHeaders.contentTypeHeader, active.mimeType);
    req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    req.response.headers.set('Cache-Control', 'no-store');

    int start = 0;
    int end = total - 1;
    bool isPartial = false;
    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final match = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(rangeHeader);
      if (match != null) {
        final sStr = match.group(1) ?? '';
        final eStr = match.group(2) ?? '';
        if (sStr.isEmpty && eStr.isNotEmpty) {
          final suffix = int.tryParse(eStr) ?? 0;
          start = (total - suffix).clamp(0, total);
          end = total - 1;
        } else {
          start = int.tryParse(sStr) ?? 0;
          end = eStr.isNotEmpty ? (int.tryParse(eStr) ?? (total - 1)) : (total - 1);
        }
        if (start >= total || start < 0 || end < start) {
          req.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$total');
          await req.response.close();
          return;
        }
        end = end.clamp(start, total - 1);
        isPartial = true;
      }
    }

    final chunkLen = (end - start) + 1;
    req.response.statusCode = isPartial ? HttpStatus.partialContent : HttpStatus.ok;
    req.response.headers.set(HttpHeaders.contentLengthHeader, chunkLen.toString());
    if (isPartial) {
      req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
    }
    try {
      await file.openRead(start, end + 1).pipe(req.response);
    } catch (_) {
      try {
        await req.response.close();
      } catch (_) {}
    }
  }

  /// Registers a local video file for LAN Watch Party streaming in this room.
  /// Returns the updated [PeerRoomStreamState] or null if the room/file does not exist.
  Future<PeerRoomStreamState?> shareVideoStream({
    required String pin,
    required String filePath,
    String hostName = 'Host',
  }) async {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null) return null;
    final file = File(filePath);
    if (!await file.exists()) return null;

    await _ensureHostServerAndBeacon();
    final size = await file.length();
    final fileName = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : filePath.split(Platform.pathSeparator).last;
    final streamId = 'vid_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';
    final state = PeerRoomStreamState(
      streamId: streamId,
      fileName: fileName,
      mimeType: _mimeTypeForVideo(fileName),
      fileSizeBytes: size,
      hostName: hostName,
      isPlaying: true,
      positionMs: 0,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _localStreamFilesByPin[cleanPin] = filePath;
    session.activeStream = state;
    notifyListeners();
    return state;
  }

  /// Updates synced play/pause/position state for the active room stream.
  void updateStreamPlayback({
    required String pin,
    required bool isPlaying,
    required int positionMs,
    bool propagateRemote = true,
  }) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    final active = session?.activeStream;
    if (session == null || active == null) return;
    session.activeStream = active.copyWith(
      isPlaying: isPlaying,
      positionMs: positionMs,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();
    final remoteHost = _remoteHostByPin[cleanPin];
    if (propagateRemote && remoteHost != null) {
      unawaited(() async {
        try {
          final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
          final tok = session.streamToken;
          final uri = remoteHost.replace(
            path: '/room/$cleanPin/stream/state',
            queryParameters: (tok != null && tok.isNotEmpty) ? {'token': tok} : null,
          );
          final req = await client.postUrl(uri);
          req.headers.contentType = ContentType.json;
          req.write(jsonEncode({'isPlaying': isPlaying, 'positionMs': positionMs}));
          final resp = await req.close();
          await resp.drain();
          client.close();
        } catch (_) {}
      }());
    }
  }

  /// Stops the active LAN video stream for this room.
  void stopVideoStream({required String pin, bool propagateRemote = true}) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null) return;
    session.activeStream = null;
    _localStreamFilesByPin.remove(cleanPin);
    _localSubtitleFilesByPin.remove(cleanPin);
    notifyListeners();
    final remoteHost = _remoteHostByPin[cleanPin];
    if (propagateRemote && remoteHost != null) {
      unawaited(() async {
        try {
          final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
          final tok = session.streamToken;
          final uri = remoteHost.replace(
            path: '/room/$cleanPin/stream',
            queryParameters: (tok != null && tok.isNotEmpty) ? {'token': tok} : null,
          );
          final req = await client.deleteUrl(uri);
          final resp = await req.close();
          await resp.drain();
          client.close();
        } catch (_) {}
      }());
    }
  }

  Future<void> _serveSubtitleFile(HttpRequest req, PeerRoomSession session) async {
    final subPath = _localSubtitleFilesByPin[session.pin];
    if (subPath == null) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final file = File(subPath);
    if (!await file.exists()) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final lower = subPath.toLowerCase();
    req.response.headers.set(
      HttpHeaders.contentTypeHeader,
      lower.endsWith('.vtt') ? 'text/vtt; charset=utf-8' : 'application/x-subrip; charset=utf-8',
    );
    await file.openRead().pipe(req.response);
  }

  Future<bool> shareSubtitle({required String pin, required String filePath}) async {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    final active = session?.activeStream;
    if (session == null || active == null) return false;
    final file = File(filePath);
    if (!await file.exists()) return false;
    final name = file.uri.pathSegments.isNotEmpty
        ? file.uri.pathSegments.last
        : filePath.split(Platform.pathSeparator).last;
    _localSubtitleFilesByPin[cleanPin] = filePath;
    session.activeStream = active.copyWith(
      subtitleName: name,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();
    return true;
  }

  bool _isValidStreamToken(HttpRequest req, PeerRoomSession session) {
    final expected = session.streamToken;
    if (expected == null || expected.isEmpty) return false;
    final provided = req.uri.queryParameters['token'] ?? '';
    final a = utf8.encode(provided);
    final b = utf8.encode(expected);
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  String _tokenQuery(PeerRoomSession session) {
    final token = session.streamToken;
    return (token != null && token.isNotEmpty) ? '?token=$token' : '';
  }

  String? getSubtitleUrl(String pin, {String? hostHint}) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null || session.activeStream?.subtitleName == null) return null;
    final q = _tokenQuery(session);
    final remoteHost = _remoteHostByPin[cleanPin];
    if (remoteHost != null) {
      return '${remoteHost.replace(path: '/room/$cleanPin/subtitles')}$q';
    }
    final base = (hostHint != null && hostHint.isNotEmpty) ? hostHint : '127.0.0.1:$_boundPort';
    return 'http://$base/room/$cleanPin/subtitles$q';
  }

  String? getLocalStreamPath(String pin) => _localStreamFilesByPin[pin.trim()];

  /// Returns the direct HTTP Range stream URL for peers (or host IP fallback).
  String? getStreamPlaybackUrl(String pin, {String? hostHint}) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    final stream = session?.activeStream;
    if (session == null || stream == null) return null;
    final q = _tokenQuery(session);
    final remoteHost = _remoteHostByPin[cleanPin];
    if (remoteHost != null) {
      return '${remoteHost.replace(path: '/room/$cleanPin/stream/${stream.streamId}')}$q';
    }
    final base = (hostHint != null && hostHint.isNotEmpty) ? hostHint : '127.0.0.1:$_boundPort';
    return 'http://$base/room/$cleanPin/stream/${stream.streamId}$q';
  }

  /// Returns the browser-friendly HTML5 Watch Party URL on LAN.
  String? getWatchPageUrl(String pin, {String? hostHint}) {
    final cleanPin = pin.trim();
    final session = _activeRooms[cleanPin];
    if (session == null) return null;
    final q = _tokenQuery(session);
    final remoteHost = _remoteHostByPin[cleanPin];
    if (remoteHost != null) {
      return '${remoteHost.replace(path: '/room/$cleanPin/watch')}$q';
    }
    final base = (hostHint != null && hostHint.isNotEmpty) ? hostHint : '127.0.0.1:$_boundPort';
    return 'http://$base/room/$cleanPin/watch$q';
  }

  void _startRemotePolling(String pin, Uri hostUri) {
    _pollTimersByPin[pin]?.cancel();
    _pollTimersByPin[pin] = Timer.periodic(const Duration(seconds: 2), (_) async {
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
    _localStreamFilesByPin.remove(cleanPin);
    _localSubtitleFilesByPin.remove(cleanPin);
    _pollTimersByPin.remove(cleanPin)?.cancel();
    if (_activeRooms.isEmpty) {
      _beaconTimer?.cancel();
      _beaconSocket?.close();
      _beaconSocket = null;
      _hostServer?.close(force: true);
      _hostServer = null;
      for (final t in _pollTimersByPin.values) {
        t.cancel();
      }
      _pollTimersByPin.clear();
    }
    notifyListeners();
  }
}
