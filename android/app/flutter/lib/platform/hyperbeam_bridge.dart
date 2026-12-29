import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

class HyperBeamStatus {
  final bool running;
  final int port;
  final String saveDir;
  final int activeTransfers;
  final int bytesSent;
  final int bytesReceived;
  final String? lastError;

  const HyperBeamStatus({
    this.running = false,
    this.port = 8766,
    this.saveDir = '',
    this.activeTransfers = 0,
    this.bytesSent = 0,
    this.bytesReceived = 0,
    this.lastError,
  });

  factory HyperBeamStatus.fromMap(Map<dynamic, dynamic> map) {
    final err = map['lastError']?.toString();
    return HyperBeamStatus(
      running: map['running'] == true,
      port: (map['port'] as num?)?.toInt() ?? 8766,
      saveDir: map['saveDir']?.toString() ?? '',
      activeTransfers: (map['activeTransfers'] as num?)?.toInt() ?? 0,
      bytesSent: (map['bytesSent'] as num?)?.toInt() ?? 0,
      bytesReceived: (map['bytesReceived'] as num?)?.toInt() ?? 0,
      lastError: (err != null && err.isNotEmpty) ? err : null,
    );
  }
}

/// Dart bridge to the native Win32/Winsock2 PLHB/1 high-speed transfer engine
/// exposed on `org.peerlink/hyperbeam`.
class HyperBeamBridge {
  HyperBeamBridge._();
  static final HyperBeamBridge instance = HyperBeamBridge._();

  static const int defaultPort = 8766;
  static const MethodChannel _channel = MethodChannel('org.peerlink/hyperbeam');

  final StreamController<HyperBeamStatus> _statusController =
      StreamController<HyperBeamStatus>.broadcast();

  HyperBeamStatus _lastStatus = const HyperBeamStatus();

  HyperBeamStatus get lastStatus => _lastStatus;
  Stream<HyperBeamStatus> get statusStream => _statusController.stream;

  Future<HyperBeamStatus> getStatus() async {
    if (!Platform.isWindows) {
      return const HyperBeamStatus();
    }
    try {
      final raw = await _channel.invokeMethod<dynamic>('getStatus');
      if (raw is Map) {
        _lastStatus = HyperBeamStatus.fromMap(raw);
        _emit(_lastStatus);
        return _lastStatus;
      }
    } catch (e) {
      _lastStatus = HyperBeamStatus(lastError: 'HyperBeam unavailable: $e');
      _emit(_lastStatus);
    }
    return _lastStatus;
  }

  Future<bool> startServer({
    required String saveDir,
    int port = defaultPort,
  }) async {
    if (!Platform.isWindows || saveDir.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('startServer', {
        'port': port,
        'saveDir': saveDir,
      });
      unawaited(getStatus());
      return ok == true;
    } catch (e) {
      _lastStatus = HyperBeamStatus(port: port, saveDir: saveDir, lastError: '$e');
      _emit(_lastStatus);
      return false;
    }
  }

  Future<bool> stopServer() async {
    if (!Platform.isWindows) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('stopServer');
      unawaited(getStatus());
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> sendFile({
    required String host,
    required String filePath,
    int port = defaultPort,
  }) async {
    if (!Platform.isWindows || host.trim().isEmpty || filePath.trim().isEmpty) {
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>('sendFile', {
        'host': host.trim(),
        'port': port,
        'filePath': filePath,
      });
      unawaited(getStatus());
      return ok == true;
    } catch (e) {
      _lastStatus = HyperBeamStatus(
        running: _lastStatus.running,
        port: _lastStatus.port,
        saveDir: _lastStatus.saveDir,
        lastError: '$e',
      );
      _emit(_lastStatus);
      return false;
    }
  }

  void _emit(HyperBeamStatus status) {
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }
}
