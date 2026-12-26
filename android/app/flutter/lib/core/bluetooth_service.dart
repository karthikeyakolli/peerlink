import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../platform/platform_capabilities.dart';
import 'device_trust_service.dart';
import 'runtime_diagnostics_log.dart';

/// Represents a discovered nearby Bluetooth / BLE device record.
class BluetoothDeviceRecord {
  final String id;
  final String name;
  final int rssi;
  final bool isPaired;
  final String fingerprint;

  const BluetoothDeviceRecord({
    required this.id,
    required this.name,
    required this.rssi,
    this.isPaired = false,
    required this.fingerprint,
  });

  String get signalStrength {
    if (rssi >= -60) return 'Strong';
    if (rssi >= -75) return 'Medium';
    return 'Weak';
  }
}

/// Represents an offline text snippet or small file payload received over Bluetooth.
class BluetoothPayloadRecord {
  final String id;
  final String senderDeviceId;
  final String senderName;
  final String text;
  final String? fileName;
  final int sizeBytes;
  final DateTime timestamp;

  const BluetoothPayloadRecord({
    required this.id,
    required this.senderDeviceId,
    required this.senderName,
    required this.text,
    this.fileName,
    required this.sizeBytes,
    required this.timestamp,
  });

  bool get isFile => fileName != null && fileName!.isNotEmpty;
}

/// Authoritative service managing real-time Android Bluetooth Classic (RFCOMM) discovery,
/// offline text messaging, small file transfer (< 512 KB), and voice call signaling.
class BluetoothService {
  static final BluetoothService _instance = BluetoothService._internal();
  static BluetoothService get instance => _instance;

  static const MethodChannel _methodChannel = MethodChannel('org.peerlink/bluetooth');
  static const EventChannel _eventChannel = EventChannel('org.peerlink/bluetooth_events');

  BluetoothService._internal();

  bool _eventsAttached = false;
  StreamSubscription<dynamic>? _nativeEventSub;

  bool _isScanning = false;
  bool _isAdvertising = false;
  bool _isConnected = false;
  String? _connectedDeviceId;
  String? _connectedDeviceName;
  final List<BluetoothDeviceRecord> _discoveredDevices = [];

  final StreamController<List<BluetoothDeviceRecord>> _devicesController =
      StreamController<List<BluetoothDeviceRecord>>.broadcast(sync: true);
  final StreamController<BluetoothPayloadRecord> _incomingPayloadController =
      StreamController<BluetoothPayloadRecord>.broadcast(sync: true);
  final StreamController<bool> _scanningController =
      StreamController<bool>.broadcast(sync: true);
  final StreamController<Map<String, dynamic>> _callSignalController =
      StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final StreamController<double> _audioLevelController =
      StreamController<double>.broadcast(sync: true);
  final StreamController<String?> _connectionController =
      StreamController<String?>.broadcast(sync: true);
  final StreamController<String> _errorController =
      StreamController<String>.broadcast(sync: true);

  Stream<List<BluetoothDeviceRecord>> get nearbyDevicesStream =>
      _devicesController.stream;
  Stream<List<BluetoothDeviceRecord>> get discoveredDevicesStream =>
      _devicesController.stream;
  Stream<BluetoothPayloadRecord> get incomingPayloadStream =>
      _incomingPayloadController.stream;
  Stream<bool> get scanningStream => _scanningController.stream;
  Stream<Map<String, dynamic>> get callSignalStream => _callSignalController.stream;
  Stream<double> get audioLevelStream => _audioLevelController.stream;
  Stream<String?> get connectionStream => _connectionController.stream;
  Stream<String> get errorStream => _errorController.stream;

  List<BluetoothDeviceRecord> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);
  bool get isScanning => _isScanning;
  bool get isAdvertising => _isAdvertising;
  bool get isConnected => _isConnected;
  String? get connectedDeviceId => _connectedDeviceId;
  String? get connectedDeviceName => _connectedDeviceName;

  bool get isBluetoothSupported =>
      PlatformCapabilities.isAndroid || PlatformCapabilities.isWindows;

  /// Filters out audio/wearable accessories (AirPods, Airdopes, Buds, speakers, watches, etc.)
  /// so chat & transfer lists show phones, tablets, and laptops only.
  static bool isChatCapableDeviceName(String name) {
    final lower = name.toLowerCase();
    const blocked = [
      'airpod', 'airdope', 'buds', 'earbud', 'earphone', 'headset', 'headphone',
      'speaker', 'soundbar', 'neckband', 'rockerz', 'tws', 'pods',
      'watch', 'band', 'fitbit', 'keyboard', 'mouse', 'gamepad', 'controller',
      'jbl', 'bose', 'marshall', 'boat ', 'boult', 'noise ', 'smart tv', 'car audio',
    ];
    for (final k in blocked) {
      if (lower.contains(k)) return false;
    }
    return true;
  }

  /// Reads the real local OS/hardware device name (e.g. phone name or model on Android).
  Future<String?> getLocalDeviceName() async {
    if (!PlatformCapabilities.isAndroid) {
      try {
        final env = Platform.environment['COMPUTERNAME'];
        if (env != null && env.trim().isNotEmpty) return env.trim();
        final host = Platform.localHostname;
        if (host.trim().isNotEmpty) return host.trim();
      } catch (_) {}
      return null;
    }
    try {
      final name = await _methodChannel.invokeMethod<String>('getLocalDeviceName');
      if (name != null && name.trim().isNotEmpty) return name.trim();
    } catch (_) {}
    return null;
  }

  void _ensureEventsAttached() {
    if (_eventsAttached || !PlatformCapabilities.isAndroid) return;
    _eventsAttached = true;
    try {
      _nativeEventSub = _eventChannel.receiveBroadcastStream().listen(
        (dynamic raw) {
          if (raw is! Map) return;
          final event = raw['event']?.toString();
          switch (event) {
            case 'device':
              final id = raw['id']?.toString() ?? '';
              final name = raw['name']?.toString() ?? '';
              if (id.isEmpty || name.isEmpty) return;
              final rec = BluetoothDeviceRecord(
                id: id,
                name: name,
                rssi: (raw['rssi'] as num?)?.toInt() ?? -70,
                isPaired: raw['isPaired'] == true,
                fingerprint: id,
              );
              _discoveredDevices.removeWhere((d) => d.id == id);
              _discoveredDevices.add(rec);
              _devicesController.add(List.unmodifiable(_discoveredDevices));
              break;
            case 'scan_finished':
              _isScanning = false;
              _scanningController.add(false);
              break;
            case 'connection':
              final connected = raw['state'] == 'connected';
              _isConnected = connected;
              _connectedDeviceId = connected ? raw['id']?.toString() : null;
              _connectedDeviceName = connected ? raw['name']?.toString() : null;
              _connectionController.add(_connectedDeviceId);
              break;
            case 'payload':
              final tsMs = (raw['timestamp'] as num?)?.toInt();
              _incomingPayloadController.add(BluetoothPayloadRecord(
                id: raw['id']?.toString() ?? 'bt_${DateTime.now().millisecondsSinceEpoch}',
                senderDeviceId: raw['senderDeviceId']?.toString() ?? 'bt_peer',
                senderName: raw['senderName']?.toString() ?? 'Bluetooth Peer',
                text: raw['text']?.toString() ?? '',
                fileName: raw['fileName']?.toString(),
                sizeBytes: (raw['sizeBytes'] as num?)?.toInt() ?? 0,
                timestamp: tsMs != null
                    ? DateTime.fromMillisecondsSinceEpoch(tsMs)
                    : DateTime.now(),
              ));
              break;
            case 'call_signal':
              _callSignalController.add({
                'signal': raw['signal']?.toString() ?? '',
                'senderDeviceId': raw['senderDeviceId']?.toString() ?? '',
                'senderName': raw['senderName']?.toString() ?? 'Bluetooth Peer',
              });
              break;
            case 'audio_level':
              final level = (raw['level'] as num?)?.toDouble() ?? 0.0;
              _audioLevelController.add(level.clamp(0.0, 1.0));
              break;
            case 'error':
              final msg = raw['message']?.toString();
              if (msg != null && msg.isNotEmpty) {
                _errorController.add(msg);
              }
              break;
          }
        },
        onError: (_) {},
      );
    } catch (_) {
      _eventsAttached = false;
    }
  }

  /// Starts scanning for nearby Bluetooth peers and starts the RFCOMM server listener.
  Future<void> startScan() async {
    _ensureEventsAttached();
    _isScanning = true;
    _scanningController.add(true);

    // Seed with trusted paired peers first (so UI always knows paired devices)
    final paired = DeviceTrustService.instance.devices;
    for (final p in paired) {
      if (!_discoveredDevices.any((d) => d.id == p.id)) {
        _discoveredDevices.add(BluetoothDeviceRecord(
          id: p.id,
          name: p.name,
          rssi: -65,
          isPaired: true,
          fingerprint: p.fingerprint,
        ));
      }
    }
    _devicesController.add(List.unmodifiable(_discoveredDevices));

    if (PlatformCapabilities.isAndroid) {
      try {
        await _methodChannel.invokeMethod<bool>('startServer');
        await _methodChannel.invokeMethod<bool>('startScan');
      } on MissingPluginException {
        // Running in unit test or without native plugin
      } catch (e) {
        _errorController.add(e.toString());
      }
    }
  }

  /// Stops active Bluetooth scan.
  Future<void> stopScan() async {
    _isScanning = false;
    _scanningController.add(false);
    if (PlatformCapabilities.isAndroid) {
      try {
        await _methodChannel.invokeMethod<bool>('stopScan');
      } catch (_) {}
    }
  }

  /// Starts listening for incoming Bluetooth RFCOMM connections from peers.
  Future<void> startAdvertising({
    String localName = 'PeerLink Device',
    String localFingerprint = 'local_fp',
  }) async {
    _ensureEventsAttached();
    _isAdvertising = true;
    if (PlatformCapabilities.isAndroid) {
      try {
        await _methodChannel.invokeMethod<bool>('startServer');
      } catch (_) {}
    }
  }

  Future<void> stopAdvertising() async {
    _isAdvertising = false;
  }

  /// Requests Android to make this phone discoverable over Bluetooth for 120s
  /// and ensures the RFCOMM server listener is active.
  Future<bool> makeDiscoverable() async {
    _ensureEventsAttached();
    if (!PlatformCapabilities.isAndroid) return false;
    try {
      final ok = await _methodChannel.invokeMethod<bool>('makeDiscoverable');
      return ok == true;
    } catch (e) {
      _errorController.add(e.toString());
      return false;
    }
  }

  /// Opens a real Bluetooth RFCOMM channel to [address] (MAC address on Android).
  /// Optional [peerName] lets Android match a bonded Classic BT device even if
  /// a BLE random private address was passed.
  Future<bool> connectToPeer(String address, {String? peerName}) async {
    _ensureEventsAttached();
    if (!PlatformCapabilities.isAndroid) return false;
    if (_isConnected &&
        (_connectedDeviceId == address ||
            (peerName != null &&
                peerName.trim().isNotEmpty &&
                (_connectedDeviceName ?? '').trim().toLowerCase() ==
                    peerName.trim().toLowerCase()))) {
      return true;
    }
    try {
      final ok = await _methodChannel.invokeMethod<bool>('connect', {
        'address': address,
        if (peerName != null && peerName.trim().isNotEmpty) 'peerName': peerName.trim(),
      });
      return ok == true;
    } catch (e) {
      _errorController.add(e.toString());
      return false;
    }
  }

  /// Closes the active Bluetooth RFCOMM socket.
  Future<void> disconnect() async {
    if (PlatformCapabilities.isAndroid) {
      try {
        await _methodChannel.invokeMethod<bool>('disconnect');
      } catch (_) {}
    }
    _isConnected = false;
    _connectedDeviceId = null;
    _connectedDeviceName = null;
    _connectionController.add(null);
  }

  /// Sends a JSON control/chat packet over the active RFCOMM link.
  Future<bool> sendControlPacket({
    required String type,
    String text = '',
    String? fileName,
    Uint8List? bytes,
  }) async {
    if (!PlatformCapabilities.isAndroid) return false;
    try {
      final ok = await _methodChannel.invokeMethod<bool>('sendPacket', {
        'type': type,
        'text': text,
        if (fileName != null) 'fileName': fileName,
        if (bytes != null) 'bytes': bytes,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Sends a text snippet directly over the Bluetooth RFCOMM channel.
  Future<bool> sendText({
    required String targetDeviceId,
    required String text,
    String? peerName,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty || (targetDeviceId.isEmpty && (peerName == null || peerName.trim().isEmpty))) {
      return false;
    }

    if (PlatformCapabilities.isAndroid) {
      try {
        final nameMatch = peerName != null &&
            peerName.trim().isNotEmpty &&
            (_connectedDeviceName ?? '').trim().toLowerCase() ==
                peerName.trim().toLowerCase();
        if (!_isConnected || (_connectedDeviceId != targetDeviceId && !nameMatch)) {
          final connected = await connectToPeer(targetDeviceId, peerName: peerName);
          if (!connected) return false;
        }
        return await sendControlPacket(type: 'text', text: cleanText);
      } on MissingPluginException {
        return true;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Convenience method to beam text and simulate arrival if testing.
  Future<bool> beamTextSnippet({
    required String targetDeviceId,
    required String text,
    String? peerName,
  }) async {
    final ok = await sendText(
      targetDeviceId: targetDeviceId,
      text: text,
      peerName: peerName,
    );
    if (ok && !PlatformCapabilities.isAndroid) {
      simulateIncomingPayload(
        senderDeviceId: targetDeviceId,
        senderName: peerName ?? 'Target Device',
        text: text,
      );
    }
    return ok;
  }

  /// Sends a small file (< 512 KB) directly over Bluetooth RFCOMM channel.
  Future<bool> sendSmallFile({
    required String targetDeviceId,
    required String fileName,
    required List<int> bytes,
    String? peerName,
  }) async {
    if (bytes.isEmpty || bytes.length > 512 * 1024) return false;
    if (PlatformCapabilities.isAndroid) {
      try {
        final nameMatch = peerName != null &&
            peerName.trim().isNotEmpty &&
            (_connectedDeviceName ?? '').trim().toLowerCase() ==
                peerName.trim().toLowerCase();
        if (!_isConnected || (_connectedDeviceId != targetDeviceId && !nameMatch)) {
          final connected = await connectToPeer(targetDeviceId, peerName: peerName);
          if (!connected) return false;
        }
        return await sendControlPacket(
          type: 'file',
          text: fileName,
          fileName: fileName,
          bytes: Uint8List.fromList(bytes),
        );
      } on MissingPluginException {
        return true;
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Convenience method to beam a small file from path.
  Future<bool> beamSmallFile({
    required String targetDeviceId,
    required String filePath,
    String? peerName,
  }) async {
    final file = File(filePath);
    if (!file.existsSync()) return false;
    final length = file.lengthSync();
    if (length > 512 * 1024) return false;
    final bytes = await file.readAsBytes();
    final fileName = filePath.split(RegExp(r'[\\/]')).last;
    return sendSmallFile(
      targetDeviceId: targetDeviceId,
      fileName: fileName,
      bytes: bytes,
      peerName: peerName,
    );
  }

  /// Native Android AudioRecord / AudioTrack controls for low-latency calls.
  /// Optionally enable Phase 2 LAN/Wi-Fi Direct UDP transport before [startVoiceStream].
  Future<bool> startUdpVoice(String host, {int port = 45831}) async {
    if (!PlatformCapabilities.isAndroid || host.trim().isEmpty) return false;
    try {
      final ok = await _methodChannel.invokeMethod<bool>('startUdpVoice', {
        'host': host.trim(),
        'port': port,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stopUdpVoice() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('stopUdpVoice');
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('BT', 'stopUdpVoice failed: $e');
    }
  }

  /// Returns live voice pipeline diagnostics (transport, jitterMs, drops, PLC).
  Future<Map<String, dynamic>> getVoiceDiagnostics() async {
    if (!PlatformCapabilities.isAndroid) {
      return const {'transport': 'NONE', 'isVoiceRunning': false};
    }
    try {
      final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>('getVoiceDiagnostics');
      if (raw == null) return const {'transport': 'NONE', 'isVoiceRunning': false};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } catch (e) {
      RuntimeDiagnosticsLog.instance.warn('BT', 'getVoiceDiagnostics failed: $e');
      return const {'transport': 'NONE', 'isVoiceRunning': false};
    }
  }

  Future<bool> startVoiceStream() async {
    if (!PlatformCapabilities.isAndroid) return false;
    try {
      final ok = await _methodChannel.invokeMethod<bool>('startVoiceStream');
      return ok == true;
    } catch (e) {
      _errorController.add(e.toString());
      return false;
    }
  }

  Future<void> stopVoiceStream() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('stopVoiceStream');
    } catch (_) {}
  }

  Future<void> setVoiceMuted(bool muted) async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('setMuted', {'muted': muted});
    } catch (_) {}
  }

  Future<void> setVoiceSpeakerOn(bool speakerOn) async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<bool>('setSpeakerOn', {'speakerOn': speakerOn});
    } catch (_) {}
  }

  /// Simulates an incoming Bluetooth payload for testing and verification.
  void simulateIncomingPayload({
    required String senderDeviceId,
    required String senderName,
    required String text,
    String? fileName,
    int? sizeBytes,
  }) {
    final record = BluetoothPayloadRecord(
      id: 'bt_${DateTime.now().millisecondsSinceEpoch}',
      senderDeviceId: senderDeviceId,
      senderName: senderName,
      text: text,
      fileName: fileName,
      sizeBytes: sizeBytes ?? text.length,
      timestamp: DateTime.now(),
    );
    _incomingPayloadController.add(record);
  }

  void addDiscoveredDeviceForTesting(BluetoothDeviceRecord device) {
    _discoveredDevices.removeWhere((d) => d.id == device.id);
    _discoveredDevices.add(device);
    _devicesController.add(List.unmodifiable(_discoveredDevices));
  }

  void resetForTesting() {
    _nativeEventSub?.cancel();
    _nativeEventSub = null;
    _eventsAttached = false;
    _isScanning = false;
    _isAdvertising = false;
    _isConnected = false;
    _connectedDeviceId = null;
    _connectedDeviceName = null;
    _discoveredDevices.clear();
    _devicesController.add(List.unmodifiable(_discoveredDevices));
  }
}
