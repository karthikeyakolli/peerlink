import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'app_settings_service.dart';
import 'bluetooth_service.dart';
import 'network_utils.dart';
import 'node_ipc_client.dart';
import '../platform/desktop_shell_bridge.dart';
import '../platform/windows_node_manager.dart';

class DesktopPeerRecord {
  final String id;
  final String name;
  final String host;
  final int port;
  final String technology; // 'LAN Beacon', 'LAN TCP:8765', 'Bluetooth'
  final String deviceType; // 'phone' | 'desktop'
  final int? rttMs;
  final DateTime lastSeenAt;

  const DesktopPeerRecord({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.technology,
    this.deviceType = 'phone',
    this.rttMs,
    required this.lastSeenAt,
  });

  bool get isLan => technology.toUpperCase().contains('LAN');
  bool get isBluetooth => technology.toUpperCase().contains('BLUETOOTH');
}

class DesktopDiscoverySnapshot {
  final bool isScanning;
  final bool isSubnetProbing;
  final String localIp;
  final WindowsNetworkAdapter? recommendedAdapter;
  final WindowsNodeProcessState nodeState;
  final bool ipcConnected;
  final String? lastError;
  final DateTime? lastScanAt;
  final List<DesktopPeerRecord> peers;

  const DesktopDiscoverySnapshot({
    this.isScanning = false,
    this.isSubnetProbing = false,
    this.localIp = '',
    this.recommendedAdapter,
    this.nodeState = WindowsNodeProcessState.stopped,
    this.ipcConnected = false,
    this.lastError,
    this.lastScanAt,
    this.peers = const [],
  });
}

/// Real-time peer discovery service for Windows Desktop (zero fake/mock peers).
/// Combines:
///  1. UDP broadcast/listen beacons on port 45824 (`PEERLINK_PEER`)
///  2. Fast bounded-concurrency LAN subnet probe on PeerLink's TCP port 8765
///  3. Native Win32 Bluetooth paired/nearby devices via [BluetoothService]
/// Also surfaces live [WindowsNodeManager] and [NodeIpcClient] verification states.
class DesktopLanDiscoveryService {
  DesktopLanDiscoveryService._();
  static final DesktopLanDiscoveryService instance = DesktopLanDiscoveryService._();

  static const int beaconPort = 45824;
  static const int peerlinkTcpPort = 8765;
  static const Duration beaconInterval = Duration(seconds: 3);
  static const Duration stalePeerTimeout = Duration(seconds: 18);

  RawDatagramSocket? _udpSocket;
  Timer? _beaconTimer;
  Timer? _pruneTimer;
  StreamSubscription<WindowsNodeProcessState>? _nodeSub;
  StreamSubscription<IpcConnectionState>? _ipcSub;
  StreamSubscription<List<BluetoothDeviceRecord>>? _btSub;

  final Map<String, DesktopPeerRecord> _lanPeers = {};
  List<DesktopPeerRecord> _btPeers = const [];

  bool _started = false;
  bool _isSubnetProbing = false;
  String _localIp = '';
  List<String> _activeLocalIps = const [];
  WindowsNetworkAdapter? _recommendedAdapter;
  String _localName = 'Windows Desktop';
  String _localId = '';
  String? _lastError;
  DateTime? _lastScanAt;

  final StreamController<DesktopDiscoverySnapshot> _snapshotController =
      StreamController<DesktopDiscoverySnapshot>.broadcast();

  Stream<DesktopDiscoverySnapshot> get snapshotStream => _snapshotController.stream;

  DesktopDiscoverySnapshot get currentSnapshot => _buildSnapshot();

  Future<void> start() async {
    if (_started) {
      unawaited(rescanNow());
      return;
    }
    _started = true;
    _localName = await AppSettingsService.instance.resolveDeviceName();
    _localIp = await NetworkUtils.getLocalIpAddress();
    await _refreshNetworkAdapters();
    _localId = 'win_${Platform.localHostname.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

    _nodeSub?.cancel();
    _nodeSub = WindowsNodeManager.instance.stateStream.listen((_) => _emit());

    _ipcSub?.cancel();
    _ipcSub = NodeIpcClient.instance.stateStream.listen((_) => _emit());

    _btSub?.cancel();
    _btSub = BluetoothService.instance.nearbyDevicesStream.listen((devices) {
      _btPeers = devices
          .map((d) => DesktopPeerRecord(
                id: d.id,
                name: d.name.isNotEmpty ? d.name : d.id,
                host: d.id,
                port: 0,
                technology: 'Bluetooth',
                deviceType: 'phone',
                lastSeenAt: DateTime.now(),
              ))
          .toList();
      _emit();
    });

    await _bindUdpSocket();

    _beaconTimer?.cancel();
    _beaconTimer = Timer.periodic(beaconInterval, (_) => _sendBeacon());
    _pruneTimer?.cancel();
    _pruneTimer = Timer.periodic(const Duration(seconds: 4), (_) => _pruneStale());

    _sendBeacon();
    _emit();

    unawaited(rescanNow());
  }

  Future<void> stop() async {
    _started = false;
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _nodeSub?.cancel();
    _ipcSub?.cancel();
    _btSub?.cancel();
    try {
      _udpSocket?.close();
    } catch (_) {}
    _udpSocket = null;
    _emit();
  }

  Future<void> _bindUdpSocket() async {
    try {
      final sock = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        beaconPort,
        reuseAddress: true,
        reusePort: false,
      );
      sock.broadcastEnabled = true;
      sock.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final dg = sock.receive();
            if (dg != null) _handleDatagram(dg);
          }
        },
        onError: (e) {
          _lastError = 'LAN discovery socket error: $e';
          _emit();
        },
      );
      _udpSocket = sock;
      _lastError = null;
    } catch (e) {
      _lastError = 'UDP beacon port $beaconPort unavailable ($e). Using direct TCP probe.';
      _emit();
    }
  }

  void _sendBeacon() {
    final sock = _udpSocket;
    if (sock == null) return;
    final payload = jsonEncode({
      'type': 'PEERLINK_PEER',
      'id': _localId,
      'name': _localName,
      'platform': Platform.operatingSystem,
      'host': _localIp,
      'port': peerlinkTcpPort,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
    final bytes = utf8.encode(payload);
    try {
      sock.send(bytes, InternetAddress('255.255.255.255'), beaconPort);
    } catch (_) {}
    final sentBroadcasts = <String>{};
    for (final ip in _activeLocalIps) {
      final parts = ip.split('.');
      if (parts.length != 4) continue;
      final bcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
      if (sentBroadcasts.add(bcast)) {
        try {
          sock.send(bytes, InternetAddress(bcast), beaconPort);
        } catch (_) {}
      }
    }
  }

  void _handleDatagram(Datagram dg) {
    try {
      final decoded = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
      if (decoded['type'] != 'PEERLINK_PEER') return;
      final peerId = (decoded['id'] ?? '').toString().trim();
      final rawHost = dg.address.address.split('%').first.trim();
      final host = rawHost.toLowerCase().startsWith('::ffff:')
          ? rawHost.substring(7)
          : rawHost;
      if (peerId.isEmpty ||
          peerId == _localId ||
          host.isEmpty ||
          host == _localIp ||
          _activeLocalIps.contains(host) ||
          host == '127.0.0.1' ||
          host == '0.0.0.0' ||
          host == '::1') {
        return;
      }
      final name = (decoded['name'] ?? host).toString().trim();
      final rawPort = (decoded['port'] as num?)?.toInt();
      final port = (rawPort != null && rawPort > 0 && rawPort <= 65535)
          ? rawPort
          : peerlinkTcpPort;
      final platform = (decoded['platform'] ?? 'android').toString().toLowerCase();
      _lanPeers[host] = DesktopPeerRecord(
        id: peerId,
        name: name.isNotEmpty ? name : host,
        host: host,
        port: port,
        technology: 'LAN Beacon',
        deviceType: platform.contains('win') || platform.contains('mac') || platform.contains('linux')
            ? 'desktop'
            : 'phone',
        lastSeenAt: DateTime.now(),
      );
      _emit();
    } catch (_) {}
  }

  /// Triggers an immediate real-time refresh across local node, Bluetooth, UDP beacon, and TCP:8765 subnet.
  Future<void> rescanNow() async {
    _localIp = await NetworkUtils.getLocalIpAddress();
    await _refreshNetworkAdapters();
    _lastScanAt = DateTime.now();
    _emit();

    // Refresh Bluetooth paired/nearby devices natively on Windows
    if (Platform.isWindows) {
      unawaited(BluetoothService.instance.startScan());
    }

    // Re-send UDP discovery beacon
    _sendBeacon();

    // Probe ALL active local /24 subnets for devices listening on PeerLink TCP:8765 or PLHB:8766
    if (_isSubnetProbing) return;
    final prefixes = <String>{};
    final selfIps = <String>{};
    for (final ip in _activeLocalIps) {
      selfIps.add(ip);
      final parts = ip.split('.');
      if (parts.length == 4) {
        prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
      }
    }
    if (prefixes.isEmpty && _localIp.contains('.')) {
      selfIps.add(_localIp);
      final parts = _localIp.split('.');
      if (parts.length == 4) {
        prefixes.add('${parts[0]}.${parts[1]}.${parts[2]}');
      }
    }
    if (prefixes.isEmpty) return;

    _isSubnetProbing = true;
    _emit();

    try {
      final targets = <String>[];
      for (final prefix in prefixes) {
        for (var i = 1; i <= 254; i++) {
          final ip = '$prefix.$i';
          if (!selfIps.contains(ip)) targets.add(ip);
        }
      }

      const batchSize = 32;
      for (var i = 0; i < targets.length; i += batchSize) {
        if (!_started) break;
        final batch = targets.sublist(i, (i + batchSize).clamp(0, targets.length));
        await Future.wait(batch.map(_probeHost));
      }
      _lastScanAt = DateTime.now();
    } catch (e) {
      _lastError = 'Subnet scan error: $e';
    } finally {
      _isSubnetProbing = false;
      _emit();
    }
  }

  Future<void> _probeHost(String ip) async {
    for (final port in const [peerlinkTcpPort, 8766]) {
      final sw = Stopwatch()..start();
      try {
        final socket = await Socket.connect(
          ip,
          port,
          timeout: const Duration(milliseconds: 280),
        );
        sw.stop();
        socket.destroy();
        final existing = _lanPeers[ip];
        _lanPeers[ip] = DesktopPeerRecord(
          id: existing?.id ?? 'lan_${ip.replaceAll('.', '_')}',
          name: existing?.name ?? 'PeerLink Device ($ip)',
          host: ip,
          port: port,
          technology: port == 8766 ? 'HyperBeam :8766' : 'LAN TCP:8765',
          deviceType: existing?.deviceType ?? 'phone',
          rttMs: sw.elapsedMilliseconds,
          lastSeenAt: DateTime.now(),
        );
        _emit();
        return;
      } catch (_) {
        // Expected for hosts not listening on this port
      }
    }
  }

  void _pruneStale() {
    final now = DateTime.now();
    var removed = false;
    _lanPeers.removeWhere((_, p) {
      final stale = now.difference(p.lastSeenAt) > stalePeerTimeout;
      if (stale) removed = true;
      return stale;
    });
    if (removed) _emit();
  }

  /// Registers a direct IP peer on Windows and probes its TCP endpoint.
  Future<DesktopPeerRecord> addManualPeer({
    required String host,
    int port = peerlinkTcpPort,
    String? name,
  }) async {
    final cleanHost = host.trim();
    final displayName =
        (name != null && name.trim().isNotEmpty) ? name.trim() : 'PeerLink Device ($cleanHost)';
    final initial = DesktopPeerRecord(
      id: 'manual_${cleanHost.replaceAll('.', '_')}',
      name: displayName,
      host: cleanHost,
      port: port,
      technology: port == 8766 ? 'HyperBeam :8766' : 'Manual IP :$port',
      deviceType: 'phone',
      lastSeenAt: DateTime.now(),
    );
    _lanPeers[cleanHost] = initial;
    _emit();

    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        cleanHost,
        port,
        timeout: const Duration(milliseconds: 1200),
      );
      sw.stop();
      socket.destroy();
      final verified = DesktopPeerRecord(
        id: initial.id,
        name: displayName,
        host: cleanHost,
        port: port,
        technology: port == 8766 ? 'HyperBeam :8766' : 'LAN TCP:$port',
        deviceType: initial.deviceType,
        rttMs: sw.elapsedMilliseconds,
        lastSeenAt: DateTime.now(),
      );
      _lanPeers[cleanHost] = verified;
      _emit();
      return verified;
    } catch (_) {
      return initial;
    }
  }

  Future<void> _refreshNetworkAdapters() async {
    if (!Platform.isWindows) return;
    final adapters = await DesktopShellBridge.instance.getNetworkAdapters();
    final physicalAdapters = adapters
        .where((a) {
          final ip = a.ip.trim();
          if (ip.isEmpty || ip.startsWith('127.') || ip.startsWith('169.254.')) {
            return false;
          }
          if (NetworkUtils.isWindowsHotspotIp(ip)) return true;
          return !NetworkUtils.isVirtualOrVpnInterfaceName(a.name);
        })
        .toList();
    final ips = physicalAdapters.map((a) => a.ip.trim()).toSet().toList();
    if (_localIp.isNotEmpty &&
        !ips.contains(_localIp) &&
        !_localIp.startsWith('127.') &&
        !_localIp.startsWith('169.254.')) {
      ips.add(_localIp);
    }
    _activeLocalIps = ips;
    final pool = physicalAdapters.isNotEmpty ? physicalAdapters : adapters;
    if (pool.isEmpty) {
      _recommendedAdapter = null;
      return;
    }
    _recommendedAdapter = pool.firstWhere(
      (a) => a.isRecommendedFastPath,
      orElse: () => pool.firstWhere(
        (a) => a.isUsb && a.ip.isNotEmpty,
        orElse: () => pool.firstWhere(
          (a) => a.isWifi && a.ip.isNotEmpty,
          orElse: () => pool.firstWhere(
            (a) => a.ip.isNotEmpty,
            orElse: () => pool.first,
          ),
        ),
      ),
    );
  }

  DesktopDiscoverySnapshot _buildSnapshot() {
    final lanList = _lanPeers.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    // Strict LAN-first rule: hide Bluetooth options when at least one LAN peer is available.
    final combined = lanList.isNotEmpty ? lanList : _btPeers;
    return DesktopDiscoverySnapshot(
      isScanning: _started,
      isSubnetProbing: _isSubnetProbing,
      localIp: _localIp,
      recommendedAdapter: _recommendedAdapter,
      nodeState: WindowsNodeManager.instance.state,
      ipcConnected: NodeIpcClient.instance.isAuthenticated,
      lastError: _lastError ?? (WindowsNodeManager.instance.state == WindowsNodeProcessState.error
          ? WindowsNodeManager.instance.lastError
          : null),
      lastScanAt: _lastScanAt,
      peers: List.unmodifiable(combined),
    );
  }

  void _emit() {
    if (!_snapshotController.isClosed) {
      _snapshotController.add(_buildSnapshot());
    }
  }
}
