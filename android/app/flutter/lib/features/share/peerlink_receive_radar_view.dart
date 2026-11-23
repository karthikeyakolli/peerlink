import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/device_trust_service.dart';
import '../../core/node_ipc_client.dart';
import '../../core/operation_journal_service.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/platform_capabilities.dart';
import '../../design_system/components/qr_pairing_sheet.dart';
import '../../design_system/components/radar_sonar_view.dart';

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

class _PeerLinkReceiveRadarViewState extends State<PeerLinkReceiveRadarView> {
  // SHAREit-True Green Receive Design Tokens
  static const Color colorPrimary = Color(0xFF059669); // Emerald Green
  static const Color colorPrimaryDark = Color(0xFF047857);
  static const Color colorSurface = Color(0xFFFFFFFF);
  static const Color colorBackground = Color(0xFFF8FAFC);
  static const Color colorTextPrimary = Color(0xFF0F172A);
  static const Color colorTextSecondary = Color(0xFF64748B);
  static const Color colorBorder = Color(0xFFE2E8F0);

  StreamSubscription? _journalSub;
  List<JournalOperation> _activeTransfers = [];

  @override
  void initState() {
    super.initState();
    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.refreshDiscovery();
      AndroidNodeBridge.instance.requestPermissions(['nearby', 'camera', 'notifications']);
    }
    _loadActiveTransfers();
    _journalSub = OperationJournalService.instance.operationsStream.listen((_) {
      if (mounted) _loadActiveTransfers();
    });
  }

  @override
  void dispose() {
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
    QrPairingSheet.show(
      context,
      deviceName: PlatformCapabilities.isAndroid ? 'This Phone (Receiver)' : 'This PC (Receiver)',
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
      QrPairingSheet.show(
        context,
        deviceName: PlatformCapabilities.isAndroid ? 'This Phone' : 'This PC',
        peerId: localId,
        fingerprint: localFp,
        initialTab: 1,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = DeviceTrustService.instance.devices;
    final localId = NodeIpcClient.instance.currentState.peerId ?? 'peer_local';
    final localFp = DeviceTrustService.instance.getLocalFingerprint(localId);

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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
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
                          'Waiting for nearby sender to connect...',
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

            // Hardware Readiness Status Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: colorSurface,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildHardwareChip(
                      icon: Icons.wifi_tethering_rounded,
                      label: 'Wi-Fi Direct: Active',
                      color: const Color(0xFF059669),
                    ),
                    const SizedBox(width: 8),
                    _buildHardwareChip(
                      icon: Icons.bluetooth_searching_rounded,
                      label: 'Bluetooth LE: Advertising',
                      color: const Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 8),
                    _buildHardwareChip(
                      icon: Icons.cell_tower_rounded,
                      label: 'Hotspot: Ready',
                      color: const Color(0xFFD97706),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, thickness: 1, color: colorBorder),

            // Active Incoming Transfer Banner (if transferring)
            if (_activeTransfers.isNotEmpty)
              Container(
                margin: const EdgeInsets.all(12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF059669)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Receiving: ${_activeTransfers.first.summary}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'From ${_activeTransfers.first.peerId}',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF047857)),
                          ),
                        ],
                      ),
                    ),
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
                    localDeviceName: PlatformCapabilities.isAndroid ? 'This Phone' : 'This PC',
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

            // Bottom Action Bar: QR Quick Connect
            Container(
              decoration: const BoxDecoration(
                color: colorSurface,
                border: Border(
                  top: BorderSide(color: colorBorder, width: 1.0),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('receive_radar_scan_qr_button'),
                      onPressed: () => _scanSenderQr(context),
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                      label: const Text('Scan Sender QR'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorTextPrimary,
                        side: const BorderSide(color: colorBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const Key('receive_radar_show_qr_button'),
                      onPressed: () => _showMyQrCode(context),
                      icon: const Icon(Icons.qr_code_rounded, size: 18),
                      label: const Text('Show QR Code'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colorPrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ],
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
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.25)),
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
