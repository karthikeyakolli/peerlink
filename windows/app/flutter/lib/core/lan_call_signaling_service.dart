import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'runtime_diagnostics_log.dart';

class LanCallSignalEvent {
  final String signal; // call_offer, call_accept, call_decline, call_end, call_busy, switch_offer, switch_accept
  final String fromPeerId;
  final String fromPeerName;
  final String fromIp;
  final String? targetTransport; // lanUdp | bluetoothRfcomm
  final DateTime timestamp;

  const LanCallSignalEvent({
    required this.signal,
    required this.fromPeerId,
    required this.fromPeerName,
    required this.fromIp,
    this.targetTransport,
    required this.timestamp,
  });
}

/// Lightweight local Wi-Fi / Hotspot call signaling endpoint (`:45832`).
/// Allows instant ringing, busy/missed states, and user-approved transport
/// switch negotiations even when Bluetooth is OFF (Android <-> Android / Windows).
class LanCallSignalingService {
  LanCallSignalingService._();
  static final LanCallSignalingService instance = LanCallSignalingService._();

  static const int defaultSignalingPort = 45832;

  HttpServer? _server;
  int _boundPort = defaultSignalingPort;
  final StreamController<LanCallSignalEvent> _signalController =
      StreamController<LanCallSignalEvent>.broadcast();

  Stream<LanCallSignalEvent> get signalStream => _signalController.stream;
  bool get isListening => _server != null;
  int get boundPort => _boundPort;

  Future<bool> ensureListening({int port = defaultSignalingPort}) async {
    if (_server != null) return true;
    try {
      try {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
      } catch (_) {
        _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      }
      _boundPort = _server!.port;
      _server!.listen(_handleRequest);
      RuntimeDiagnosticsLog.instance.info('LAN_CALL', 'Signaling listening on :$_boundPort');
      return true;
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('LAN_CALL', 'Signaling bind failed: $e');
      return false;
    }
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      if (req.method == 'POST' && req.uri.path == '/call/signal') {
        final raw = await utf8.decoder.bind(req).join();
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final evt = LanCallSignalEvent(
          signal: (map['signal'] ?? '').toString(),
          fromPeerId: (map['fromPeerId'] ?? '').toString(),
          fromPeerName: (map['fromPeerName'] ?? 'Nearby Peer').toString(),
          fromIp: req.connectionInfo?.remoteAddress.address ?? '',
          targetTransport: map['targetTransport']?.toString(),
          timestamp: DateTime.now(),
        );
        if (evt.signal.isNotEmpty) {
          _signalController.add(evt);
        }
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'ok': true}));
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('LAN_CALL', 'Inbound signal error: $e');
      try {
        req.response.statusCode = HttpStatus.badRequest;
        await req.response.close();
      } catch (_) {}
    }
  }

  Future<bool> sendSignal({
    required String host,
    int port = defaultSignalingPort,
    required String signal,
    required String fromPeerId,
    required String fromPeerName,
    String? targetTransport,
  }) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) return false;
    HttpClient? client;
    try {
      client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
      final uri = Uri.parse('http://$cleanHost:$port/call/signal');
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({
        'signal': signal,
        'fromPeerId': fromPeerId,
        'fromPeerName': fromPeerName,
        if (targetTransport != null) 'targetTransport': targetTransport,
      }));
      final resp = await req.close().timeout(const Duration(seconds: 3));
      await resp.drain();
      return resp.statusCode == HttpStatus.ok;
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('LAN_CALL', 'Send $signal to $cleanHost failed: $e');
      return false;
    } finally {
      client?.close();
    }
  }

  @visibleForTesting
  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
