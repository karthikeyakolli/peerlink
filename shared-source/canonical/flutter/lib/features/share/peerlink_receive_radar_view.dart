import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/device_trust_service.dart';
import '../../core/node_ipc_client.dart';
import '../../core/operation_journal_service.dart';
import '../../core/permission_preflight.dart';
import '../../core/transfer/transfer_receive_policy_service.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/platform_capabilities.dart';
import '../../design_system/components/qr_pairing_sheet.dart';
import '../../design_system/components/radar_sonar_view.dart';
import 'file_transfer_progress_screen.dart';

/// Dedicated Full-Screen "Android Receive Radar" view replicating
/// SHAREit's ReceiveActivity.
///
/// Features:
/// - Contextual top navigation bar with back arrow, title, subtitle, and QR toggle.
/// - Concentric animated sonar radar canvas with pulsing emerald waves and local device avatar.
/// - Live hardware readiness chips (Wi-Fi Direct, Bluetooth LE Beacon, Hotspot Ready).
/// - Real-time incoming transfers display from OperationJournalService.
/// - 1-Tap QR Code pairing (Show QR for Sender / Scan Sender QR).
class PeerLinkReceiveRadarView extends StatefulWidget {
  const PeerLinkReceiveRadarView({super.key});

  static Future<void> open(BuildContext context) {
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.refreshDiscovery();
      AndroidNodeBridge.instance.requestPermissions(['nearby', 'camera', 'notifications']);
    }
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => const PeerLinkReceiveRadarView(),
      ),
    );
  }

  @override
  State<PeerLinkReceiveRadarView> createState() => _PeerLinkReceiveRadarViewState();
}

class _PeerLinkReceiveRadarViewState extends State<PeerLinkReceiveRadarView>
    with WidgetsBindingObserver {
  // SHAREit-True Green Receive Design Tokens
  static const Color colorPrimary = Color(0xFF059669); // Emerald Green
  static const Color colorPrimaryDark = Color(0xFF047857);
  static const Color colorSurface = Color(0xFFFFFFFF);
  static const Color colorBackground = Color(0xFFF6F8FB);
  static const Color colorTextPrimary = Color(0xFF202B3C);
  static const Color colorTextSecondary = Color(0xFF55647A);
  static const Color colorBorder = Color(0xFFE5EAF1);

  StreamSubscription? _journalSub;
  StreamSubscription<Map<dynamic, dynamic>>? _nodeEventSub;
  List<JournalOperation> _activeTransfers = [];
  PermissionSnapshot? _liveSnapshot;
  String _localDeviceName = '';
  String? _lastReceivedLabel;
  int _liveRxPercent = 0;
  DateTime? _rxStartTime;
  double _rxSpeedMbPerSec = 0.0;
  bool _isReceivingNow = false;
  bool _lastRxSuccess = false;
  String? _activeOfferTransferId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshReadiness();
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.refreshDiscovery();
      AndroidNodeBridge.instance.requestPermissions(['nearby', 'camera', 'notifications']);
      _nodeEventSub = AndroidNodeBridge.instance.events.listen((event) {
        if (!mounted) return;
        final type = event['type']?.toString();
        if (type == 'incomingTransferOffer') {
          final offerTxId = event['transferId']?.toString() ?? '';
          final offerPeerId = event['peerId']?.toString() ?? '';
          final offerPeerName = event['peerName']?.toString() ?? 'Nearby Peer';
          final offerFileName = event['fileName']?.toString() ?? 'Incoming file';
          setState(() {
            _isReceivingNow = true;
            _lastRxSuccess = false;
            _liveRxPercent = 0;
            _rxSpeedMbPerSec = 0.0;
            _rxStartTime = DateTime.now();
            _lastReceivedLabel = offerFileName;
          });
          if (offerTxId.isNotEmpty && mounted && offerTxId != _activeOfferTransferId) {
            _activeOfferTransferId = offerTxId;
            FileTransferProgressScreen.openForIncoming(
              context,
              transferId: offerTxId,
              peerId: offerPeerId,
              peerName: offerPeerName,
              fileName: offerFileName,
            ).whenComplete(() {
              if (_activeOfferTransferId == offerTxId) {
                _activeOfferTransferId = null;
              }
            });
          }
        } else if (type == 'transferProgress') {
          final pct = (event['percent'] as num?)?.toInt() ?? 0;
          final done = (event['transferredBytes'] as num?)?.toInt() ?? 0;
          final started = _rxStartTime ?? DateTime.now();
          final elapsedSec = DateTime.now().difference(started).inMilliseconds / 1000.0;
          final instSpeed = elapsedSec > 0.2 ? (done / (1024 * 1024)) / elapsedSec : 0.0;
          final smoothed = _rxSpeedMbPerSec > 0 ? (_rxSpeedMbPerSec * 0.7 + instSpeed * 0.3) : instSpeed;
          setState(() {
            _isReceivingNow = true;
            _liveRxPercent = pct.clamp(0, 100);
            _rxSpeedMbPerSec = smoothed;
          });
        } else if (type == 'transferCompleted') {
          final ok = event['success'] == true;
          setState(() {
            _isReceivingNow = false;
            _lastRxSuccess = ok;
            _liveRxPercent = ok ? 100 : _liveRxPercent;
            if (!ok) {
              final err = event['errorMessage']?.toString() ?? '';
              _lastReceivedLabel = err.isNotEmpty
                  ? TransferErrorTranslator.toFriendlyMessage(err)
                  : 'Transfer failed. Retry.';
            }
          });
        }
      });
    }
    _loadActiveTransfers();
    _journalSub = OperationJournalService.instance.operationsStream.listen((_) {
      if (mounted) _loadActiveTransfers();
    });
  }

  Future<void> _refreshReadiness() async {
    final name = await AppSettingsService.instance.resolveDeviceName();
    final snap = await PermissionPreflight.checkLive();
    if (!mounted) return;
    setState(() {
      _localDeviceName = name;
      _liveSnapshot = snap;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshReadiness();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nodeEventSub?.cancel();
    _journalSub?.cancel();
    super.dispose();
  }

  void _loadActiveTransfers() {
    final ops = OperationJournalService.instance.activeOperations
        .where((op) => op.type == OperationType.receive)
        .toList();
    setState(() => _activeTransfers = ops);
  }

  void _showMyQrCode(BuildContext context) {
    HapticFeedback.selectionClick();
    final localId = NodeIpcClient.instance.currentState.peerId ??
        (PlatformCapabilities.isAndroid ? 'peer_android_node' : 'peer_local');
    final localFp = DeviceTrustService.instance.getLocalFingerprint(localId);
    final localName = _localDeviceName.isNotEmpty
        ? _localDeviceName
        : AppSettingsService.instance.deviceName;
    QrPairingSheet.show(
      context,
      deviceName: localName,
      peerId: localId,
      fingerprint: localFp,
      initialTab: 0,
    );
  }

  void _scanSenderQr(BuildContext context) async {
    HapticFeedback.selectionClick();
    if (PlatformCapabilities.isAndroid) {
      await AndroidNodeBridge.instance.requestPermissions(['camera', 'nearby', 'notifications']);
    }
    if (context.mounted) {
      final localId = NodeIpcClient.instance.currentState.peerId ?? 'peer_local';
      final localFp = DeviceTrustService.instance.getLocalFingerprint(localId);
      final localName = _localDeviceName.isNotEmpty
          ? _localDeviceName
          : await AppSettingsService.instance.resolveDeviceName();
      if (!context.mounted) return;
      QrPairingSheet.show(
        context,
        deviceName: localName,
        peerId: localId,
        fingerprint: localFp,
        initialTab: 1,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = DeviceTrustService.instance.devices;

    return Scaffold(
      backgroundColor: colorBackground,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              decoration: const BoxDecoration(
                color: colorSurface,
                border: Border(
                  bottom: BorderSide(color: colorBorder, width: 1.0),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
              child: Row(
                children: [
                  InkWell(
                    key: const Key('receive_radar_back_button'),
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        size: 22,
                        color: colorTextPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Receive Files',
                          key: Key('receive_radar_title'),
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: colorTextPrimary,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        SizedBox(height: 1),
                        Text(
                          'Waiting for sender…',
                          key: Key('receive_radar_subtitle'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: colorTextSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('receive_radar_qr_toggle'),
                    icon: const Icon(Icons.qr_code_rounded, color: colorPrimary, size: 22),
                    tooltip: 'Show QR Code',
                    onPressed: () => _showMyQrCode(context),
                  ),
                ],
              ),
            ),

            // Live Hardware Readiness Status Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: colorSurface,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildHardwareChip(
                      icon: Icons.wifi_rounded,
                      label: _liveSnapshot == null
                          ? 'Wi-Fi'
                          : (_liveSnapshot!.wifiEnabled ? 'Wi-Fi ON' : 'Wi-Fi OFF'),
                      color: _liveSnapshot?.wifiEnabled == true
                          ? const Color(0xFF059669)
                          : const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 8),
                    _buildHardwareChip(
                      icon: Icons.bluetooth_rounded,
                      label: _liveSnapshot == null
                          ? 'Bluetooth'
                          : (_liveSnapshot!.bluetoothEnabled ? 'BT ON' : 'BT OFF'),
                      color: _liveSnapshot?.bluetoothEnabled == true
                          ? const Color(0xFF2B66BD)
                          : const Color(0xFFD97706),
                    ),
                    const SizedBox(width: 8),
                    _buildHardwareChip(
                      icon: Icons.wifi_tethering_rounded,
                      label: _liveSnapshot == null
                          ? 'Hotspot'
                          : (_liveSnapshot!.hotspotEnabled ? 'Hotspot ON' : 'Hotspot OFF'),
                      color: _liveSnapshot?.hotspotEnabled == true
                          ? const Color(0xFF059669)
                          : const Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, thickness: 1, color: colorBorder),

            // Active / Completed Incoming Transfer Banner
            if (_isReceivingNow || _lastReceivedLabel != null || _activeTransfers.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _lastRxSuccess
                      ? const Color(0xFFECFDF5)
                      : (_isReceivingNow || _activeTransfers.isNotEmpty
                          ? const Color(0xFFECF2FC)
                          : const Color(0xFFFEF2F2)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _lastRxSuccess
                        ? const Color(0xFFA7F3D0)
                        : (_isReceivingNow || _activeTransfers.isNotEmpty
                            ? const Color(0xFFD6E4FA)
                            : const Color(0xFFFECACA)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (_isReceivingNow || _activeTransfers.isNotEmpty)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2B66BD)),
                            ),
                          )
                        else
                          Icon(
                            _lastRxSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                            size: 20,
                            color: _lastRxSuccess ? const Color(0xFF059669) : const Color(0xFFDC2626),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isReceivingNow
                                ? 'Receiving ${_lastReceivedLabel ?? 'file'} · $_liveRxPercent%${_rxSpeedMbPerSec > 0.05 ? ' · ${_rxSpeedMbPerSec.toStringAsFixed(1)} MB/s' : ''}'
                                : (_lastRxSuccess
                                    ? 'Received: ${_lastReceivedLabel ?? 'File saved to Downloads/PeerLink'}'
                                    : (_activeTransfers.isNotEmpty
                                        ? 'Receiving: ${_activeTransfers.first.summary}'
                                        : (_lastReceivedLabel ?? 'Receive failed'))),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _lastRxSuccess
                                  ? const Color(0xFF065F46)
                                  : const Color(0xFF202B3C),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (_isReceivingNow) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: _liveRxPercent > 0 ? (_liveRxPercent / 100.0) : null,
                          minHeight: 5,
                          backgroundColor: Colors.white,
                          color: const Color(0xFF2B66BD),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

            // Central Pulsing Radar View
            Expanded(
              child: StreamBuilder<List<DiscoveredPeer>>(
                stream: AndroidNodeBridge.instance.discoveredPeersStream,
                initialData: AndroidNodeBridge.instance.activeDiscoveredPeers,
                builder: (context, snapshot) {
                  final livePeers = snapshot.data ?? [];
                  final peerInfos = PlatformCapabilities.isAndroid
                      ? livePeers
                          .map((p) => RadarPeerInfo(
                                id: p.peerId,
                                name: p.name.isNotEmpty ? p.name : p.peerId,
                                deviceType: p.technology.contains('WIFI_DIRECT') ? 'phone' : 'desktop',
                                isTrusted: DeviceTrustService.instance.devices.any((d) => d.id == p.peerId),
                                ip: p.host,
                                technology: p.technology,
                                routeCount: p.routes.isNotEmpty ? p.routes.length : 1,
                              ))
                          .toList()
                      : devices
                          .map((d) => RadarPeerInfo(
                                id: d.id,
                                name: d.name,
                                deviceType: d.deviceType,
                                isTrusted: d.trustLevel == DeviceTrustLevel.trustedPeer,
                                ip: '127.0.0.1',
                                technology: 'Paired',
                                routeCount: 1,
                              ))
                          .toList();

                  return RadarSonarView(
                    isReceiving: true,
                    localDeviceName: _localDeviceName.isNotEmpty
                        ? _localDeviceName
                        : AppSettingsService.instance.deviceName,
                    discoveredPeers: peerInfos,
                    onPeerSelected: (_) {},
                    onQrScanPressed: () => _scanSenderQr(context),
                    onShowMyQrPressed: () => _showMyQrCode(context),
                    onAddManualEndpoint: (ip, port, name) async {
                      if (PlatformCapabilities.isAndroid) {
                        await AndroidNodeBridge.instance.addManualPeer(
                          peerId: 'manual-$ip',
                          name: name,
                          host: ip,
                          port: port,
                        );
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHardwareChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
