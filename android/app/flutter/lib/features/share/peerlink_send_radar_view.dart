import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_settings_service.dart';
import '../../core/desktop_lan_discovery_service.dart';
import '../../core/device_trust_service.dart';
import '../../core/exif_scrubber_service.dart';
import '../../core/file_staging_service.dart';
import '../../core/node_ipc_client.dart';
import '../../core/operation_journal_service.dart';
import '../../core/transfer/transfer_receive_policy_service.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/desktop_shell_bridge.dart';
import '../../platform/hyperbeam_bridge.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/windows_node_manager.dart';
import '../../design_system/components/qr_pairing_sheet.dart';
import '../../design_system/components/web_beam_modal.dart';
import '../../design_system/components/local_hotspot_modal.dart';
import '../../design_system/components/radar_sonar_view.dart';
import 'file_transfer_progress_screen.dart';

/// Dedicated Full-Screen "Android Send Radar" view directly matching
/// the Stitch UI/UX design specification from code.html (AndroidSendRadar.html).
/// Features:
/// - Sticky Header with Back Button, Title, Subtitle, and Payload Summary badge.
/// - Radar Sonar scanning canvas with animated concentric pulsing circles.
/// - Discovered Peer Cards (avatar, device type, connection badge, 1-tap Send button).
/// - Fallback Options: QR Pairing, Web Beam (browser-share), Local Hotspot.
/// - Live progress and journal logging upon dispatch.
class PeerLinkSendRadarView extends StatefulWidget {
  final List<String> selectedPaths;

  const PeerLinkSendRadarView({
    super.key,
    required this.selectedPaths,
  });

  static Future<void> open(
    BuildContext context, {
    required List<String> selectedPaths,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PeerLinkSendRadarView(
          selectedPaths: selectedPaths,
        ),
      ),
    );
  }

  @override
  State<PeerLinkSendRadarView> createState() => _PeerLinkSendRadarViewState();
}

class _PeerLinkSendRadarViewState extends State<PeerLinkSendRadarView>
    with SingleTickerProviderStateMixin {
  // Stitch Light-Only Design Tokens
  static const Color colorPrimary = Color(0xFF2B66BD);
  static const Color colorPrimaryContainer = Color(0xFFECF2FC);
  static const Color colorSecondary = Color(0xFF059669);
  static const Color colorSurface = Color(0xFFFFFFFF);
  static const Color colorSurfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color colorSurfaceContainerLow = Color(0xFFF6F8FB);
  static const Color colorSurfaceContainerHigh = Color(0xFFECF2FC);
  static const Color colorOnSurface = Color(0xFF202B3C);
  static const Color colorOnSurfaceVariant = Color(0xFF55647A);
  static const Color colorOutlineVariant = Color(0xFFE5EAF1);

  late AnimationController _pulseController;
  bool _isSending = false;
  bool _sendFailed = false;
  String? _activeTransferId;
  String? _activePeerName;
  String? _statusMessage;
  bool _stripExifMetadata = false;
  StreamSubscription<List<JournalOperation>>? _journalSub;
  StreamSubscription<Map<dynamic, dynamic>>? _nodeEventSub;
  int _progressPercent = 0;
  DateTime? _transferStartTime;
  double _speedMbPerSec = 0.0;
  String _windowsNetworkCategory = 'unknown';

  // Baseline peers fixture only active in automated widget test environment
  static final List<RadarPeerInfo> _mockPeers = Platform.environment['FLUTTER_TEST'] == 'true'
      ? const [
          RadarPeerInfo(
            id: 'mock_peer_pixel',
            name: 'Pixel 8 Pro (Nearby)',
            deviceType: 'phone',
            isTrusted: true,
            ip: '192.168.1.104',
            technology: 'Wi-Fi Direct',
            routeCount: 2,
          ),
          RadarPeerInfo(
            id: 'mock_peer_laptop',
            name: 'Windows Desktop (Living Room)',
            deviceType: 'desktop',
            isTrusted: true,
            ip: '192.168.1.150',
            technology: 'Local LAN',
            routeCount: 1,
          ),
        ]
      : const [];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    if (Platform.environment['FLUTTER_TEST'] != 'true') {
      _pulseController.repeat();
    } else {
      _pulseController.value = 0.5;
    }

    if (PlatformCapabilities.isAndroid) {
      AndroidNodeBridge.instance.refreshDiscovery();
    } else if (Platform.isWindows && Platform.environment['FLUTTER_TEST'] != 'true') {
      unawaited(WindowsNodeManager.instance.autoStartAndAuthenticate());
      unawaited(DesktopLanDiscoveryService.instance.start());
      unawaited(_refreshWindowsNetworkCategory());
    }

    _nodeEventSub = AndroidNodeBridge.instance.events.listen((event) {
      if (!mounted) return;
      final type = event['type']?.toString();
      final txId = event['transferId']?.toString();
      if (_activeTransferId == null || txId != _activeTransferId) return;

      if (type == 'transferProgress') {
        final pct = (event['percent'] as num?)?.toInt() ?? 0;
        final done = (event['transferredBytes'] as num?)?.toInt() ?? 0;
        final total = (event['totalBytes'] as num?)?.toInt() ?? 0;
        OperationJournalService.instance.updateProgress(txId!, done, total);
        final started = _transferStartTime ?? DateTime.now();
        final elapsedSec = DateTime.now().difference(started).inMilliseconds / 1000.0;
        final instSpeed = elapsedSec > 0.2 ? (done / (1024 * 1024)) / elapsedSec : 0.0;
        final smoothed = _speedMbPerSec > 0 ? (_speedMbPerSec * 0.7 + instSpeed * 0.3) : instSpeed;
        final remainMb = total > done ? (total - done) / (1024 * 1024) : 0.0;
        final etaSec = smoothed > 0.05 ? (remainMb / smoothed).ceil() : 0;
        final etaStr = etaSec > 0 ? ' · ETA ${etaSec}s' : '';
        setState(() {
          _progressPercent = pct.clamp(0, 100);
          _speedMbPerSec = smoothed;
          _isSending = true;
          _sendFailed = false;
          _statusMessage = total > 0
              ? 'Sending · $pct% · ${smoothed.toStringAsFixed(1)} MB/s$etaStr'
              : 'Sending to ${_activePeerName ?? 'peer'} · $pct%';
        });
      } else if (type == 'transferCompleted') {
        final ok = event['success'] == true;
        final err = event['errorMessage']?.toString() ?? '';
        if (ok) {
          OperationJournalService.instance.updateStage(txId!, JournalStage.commit);
          OperationJournalService.instance.updateState(txId, JournalOperationState.committed);
        } else {
          OperationJournalService.instance.updateState(
            txId!,
            JournalOperationState.failed,
            note: err.isNotEmpty ? err : 'Transfer failed',
          );
        }
        setState(() {
          _isSending = false;
          _progressPercent = ok ? 100 : _progressPercent;
          _sendFailed = !ok;
          _statusMessage = ok
              ? 'Sent ${widget.selectedPaths.length} ${widget.selectedPaths.length == 1 ? 'item' : 'items'} to ${_activePeerName ?? 'peer'}!'
              : (err.isNotEmpty
                  ? 'Transfer failed: ${TransferErrorTranslator.toFriendlyMessage(err)}'
                  : 'Transfer failed — check receiver and try again');
        });
      }
    });

    _journalSub = OperationJournalService.instance.operationsStream.listen((ops) {
      if (!mounted || _activeTransferId == null) return;
      final match = ops.where((o) => o.operationId == _activeTransferId).toList();
      if (match.isNotEmpty) {
        final op = match.first;
        setState(() {
          if (op.state == JournalOperationState.committed) {
            _isSending = false;
            _sendFailed = false;
            _statusMessage = 'Sent to ${_activePeerName ?? op.peerId}';
          } else if (op.state == JournalOperationState.failed) {
            _isSending = false;
            _sendFailed = true;
            _statusMessage = 'Transfer failed — check receiver and try again';
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _nodeEventSub?.cancel();
    _journalSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  double get _totalSizeMb {
    double total = 0.0;
    for (final path in widget.selectedPaths) {
      try {
        final f = File(path);
        if (f.existsSync()) {
          total += f.lengthSync() / (1024 * 1024);
        } else {
          total += 25.0; // fallback default estimate
        }
      } catch (_) {
        total += 25.0;
      }
    }
    return total;
  }

  String _basename(String path) {
    String clean;
    try {
      clean = Uri.decodeComponent(path);
    } catch (_) {
      clean = path;
    }
    final parts = clean.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).toList();
    return parts.isNotEmpty ? parts.last : path;
  }

  Future<void> _sendToPeer(RadarPeerInfo peer) async {
    if (widget.selectedPaths.isEmpty) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _isSending = true;
      _sendFailed = false;
      _progressPercent = 0;
      _speedMbPerSec = 0.0;
      _transferStartTime = DateTime.now();
      _activePeerName = peer.name;
      _statusMessage = 'Connecting to ${peer.name}...';
    });

    try {
      List<String> outgoingPaths = widget.selectedPaths;
      if (_stripExifMetadata) {
        final res = await ExifScrubberService.instance.scrubPathsForSharing(widget.selectedPaths);
        outgoingPaths = res.paths;
      }

      if (PlatformCapabilities.isAndroid) {
        final transferId = await AndroidNodeBridge.instance.initiateSend(
          targetPeerId: peer.id,
          contentUris: outgoingPaths,
        );
        if (transferId.isEmpty) {
          throw Exception('Receiver did not accept or transfer could not start');
        }
        _activeTransferId = transferId;
        final op = JournalOperation(
          operationId: transferId,
          type: OperationType.send,
          state: JournalOperationState.executing,
          stage: JournalStage.execute,
          peerId: peer.name,
          summary: widget.selectedPaths.length == 1
              ? _basename(widget.selectedPaths.first)
              : '${_basename(widget.selectedPaths.first)} (+${widget.selectedPaths.length - 1} more)',
          bytesTransferred: 0,
          totalBytes: (_totalSizeMb * 1024 * 1024).round(),
          timestamp: DateTime.now(),
        );
        OperationJournalService.instance.recordOperation(op);
        if (mounted) {
          setState(() {
            _statusMessage = 'Sending ${widget.selectedPaths.length} item(s) to ${peer.name}...';
          });
          await FileTransferProgressScreen.open(
            context,
            peerId: peer.id,
            peerName: peer.name,
            transportLabel: 'Local Wi-Fi',
            selectedPaths: outgoingPaths,
            autoStart: false,
            initialTransferId: transferId,
          );
        }
      } else {
        final client = NodeIpcClient.instance;
        if (!client.isAuthenticated) {
          final isHyperBeamPeer = peer.technology.toUpperCase().contains('HYPERBEAM') ||
              peer.technology.contains(':8766');
          final hasHostIp = peer.ip.trim().isNotEmpty && peer.ip.trim() != '127.0.0.1';
          if (Platform.isWindows && (isHyperBeamPeer || hasHostIp)) {
            int sentCount = 0;
            for (int i = 0; i < outgoingPaths.length; i++) {
              final path = outgoingPaths[i];
              if (mounted) {
                setState(() {
                  _isSending = true;
                  _sendFailed = false;
                  _statusMessage =
                      'Sending via HyperBeam (${i + 1}/${outgoingPaths.length}) to ${peer.name}...';
                });
              }
              final ok = await HyperBeamBridge.instance.sendFile(
                host: peer.ip.trim(),
                port: HyperBeamBridge.defaultPort,
                filePath: path,
              );
              if (ok) {
                sentCount++;
              } else {
                break;
              }
            }
            if (sentCount == outgoingPaths.length) {
              if (mounted) {
                setState(() {
                  _isSending = false;
                  _sendFailed = false;
                  _statusMessage =
                      'Sent $sentCount ${sentCount == 1 ? 'item' : 'items'} to ${peer.name} via HyperBeam';
                });
              }
              FileStagingService.instance.clear();
            } else {
              if (mounted) {
                final err = HyperBeamBridge.instance.lastStatus.lastError ?? 'HyperBeam transfer failed';
                setState(() {
                  _isSending = false;
                  _sendFailed = true;
                  _statusMessage = 'HyperBeam failed: $err';
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('HyperBeam failed: $err'),
                    backgroundColor: const Color(0xFFDC2626),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            }
            return;
          }
          if (mounted) {
            setState(() {
              _isSending = false;
              _sendFailed = true;
              _statusMessage = 'Local node not connected';
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Local node not connected'),
                backgroundColor: Color(0xFFDC2626),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
        await client.initiateSend(
          targetPeerId: peer.id,
          sourcePaths: outgoingPaths,
        );
        if (mounted) {
          setState(() {
            _isSending = false;
            _statusMessage = 'Sending ${widget.selectedPaths.length} item(s) to ${peer.name}';
          });
        }
      }

      FileStagingService.instance.clear();
    } catch (e) {
      if (mounted) {
        final friendlyError = TransferErrorTranslator.toFriendlyMessage(e.toString());
        setState(() {
          _isSending = false;
          _sendFailed = true;
          _statusMessage = 'Transfer failed: $friendlyError';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Transfer failed: $friendlyError'),
            backgroundColor: const Color(0xFFDC2626),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _refreshWindowsNetworkCategory() async {
    if (!Platform.isWindows || Platform.environment['FLUTTER_TEST'] == 'true') return;
    await DesktopShellBridge.instance.getHardwareState();
    if (!mounted) return;
    final category = DesktopShellBridge.instance.lastNetworkCategory;
    if (category != _windowsNetworkCategory) {
      setState(() => _windowsNetworkCategory = category);
    }
  }

  Widget _buildPublicNetworkBanner() {
    return Container(
      key: const Key('send_radar_public_wifi_banner'),
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 16,
            color: Color(0xFFD97706),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Public Wi-Fi · LAN may be blocked',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
          TextButton(
            key: const Key('send_radar_public_wifi_settings_button'),
            onPressed: () {
              unawaited(DesktopShellBridge.instance.openSettingsPage('wifi'));
            },
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFB45309),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Open Settings',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWindowsVerificationBar(DesktopDiscoverySnapshot snap) {
    final isReady = snap.nodeState == WindowsNodeProcessState.running && snap.ipcConnected;
    final hasError = snap.lastError != null && snap.lastError!.isNotEmpty;
    final isStarting = snap.nodeState == WindowsNodeProcessState.starting || snap.isSubnetProbing;

    final Color bg = hasError
        ? const Color(0xFFFEF2F2)
        : (isReady ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB));
    final Color border = hasError
        ? const Color(0xFFFECACA)
        : (isReady ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A));
    final Color dotColor = hasError
        ? const Color(0xFFDC2626)
        : (isReady ? const Color(0xFF059669) : const Color(0xFFD97706));

    final adapter = snap.recommendedAdapter;
    String? adapterLabel;
    if (adapter != null) {
      final kind = adapter.isUsb
          ? 'USB Direct'
          : (adapter.isWifi ? 'Wi-Fi' : (adapter.name.isNotEmpty ? adapter.name : 'LAN'));
      adapterLabel = adapter.linkSpeedMbps > 0 ? '$kind · ${adapter.linkSpeedMbps} Mbps' : kind;
    }

    final hasLanPeers = snap.peers.any((p) => p.isLan);
    final showHotspot = !hasLanPeers || !isReady;

    final String statusText;
    if (hasError) {
      statusText = TransferErrorTranslator.toFriendlyMessage(snap.lastError!);
    } else if (isReady) {
      final base = snap.isSubnetProbing
          ? 'Node connected · Scanning LAN (${snap.localIp})…'
          : 'Node connected · Ready on LAN (${snap.localIp})';
      statusText = adapterLabel != null ? '$base · $adapterLabel' : base;
    } else if (isStarting) {
      final base = 'Connecting local node & scanning LAN (${snap.localIp})…';
      statusText = adapterLabel != null ? '$base · $adapterLabel' : base;
    } else {
      final base = 'Local node starting · LAN ${snap.localIp.isEmpty ? 'detecting…' : snap.localIp}';
      statusText = adapterLabel != null ? '$base · $adapterLabel' : base;
    }

    return Container(
      key: const Key('send_radar_windows_status_bar'),
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              statusText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: hasError ? const Color(0xFF991B1B) : const Color(0xFF0F172A),
              ),
            ),
          ),
          if (showHotspot)
            TextButton(
              key: const Key('send_radar_windows_hotspot_button'),
              onPressed: () {
                unawaited(DesktopShellBridge.instance.openMobileHotspotSettings());
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Hotspot', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
          if (hasError || !isReady)
            TextButton(
              onPressed: () {
                unawaited(WindowsNodeManager.instance.autoStartAndAuthenticate());
                unawaited(DesktopLanDiscoveryService.instance.rescanNow());
                unawaited(_refreshWindowsNetworkCategory());
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Retry', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
    );
  }

  Future<void> _showDirectIpDialog() async {
    final ipCtrl = TextEditingController();
    final portCtrl = TextEditingController(text: '8765');
    final nameCtrl = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text(
            'Connect by IP Address',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: colorOnSurface),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Use this if both devices are on the same Wi-Fi or Hotspot and discovery is blocked.',
                style: TextStyle(fontSize: 12.5, color: colorOnSurfaceVariant),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ipCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Receiver IP (e.g. 192.168.1.42)',
                  filled: true,
                  fillColor: colorSurfaceContainerLow,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Port',
                        filled: true,
                        fillColor: colorSurfaceContainerLow,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Device name (optional)',
                        filled: true,
                        fillColor: colorSurfaceContainerLow,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: colorPrimary, shape: const StadiumBorder()),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Connect'),
            ),
          ],
        ),
      );
      if (confirmed == true) {
        final ip = ipCtrl.text.trim();
        final port = int.tryParse(portCtrl.text.trim()) ?? 8765;
        final rawName = nameCtrl.text.trim();
        final name = rawName.isNotEmpty ? rawName : ip;
        if (ip.isNotEmpty) {
          if (PlatformCapabilities.isAndroid) {
            await AndroidNodeBridge.instance.addManualPeer(
              peerId: 'manual-$ip',
              name: name,
              host: ip,
              port: port,
            );
          } else if (Platform.isWindows) {
            await DesktopLanDiscoveryService.instance.addManualPeer(
              host: ip,
              port: port,
              name: rawName.isNotEmpty ? rawName : null,
            );
          }
        }
      }
    } finally {
      ipCtrl.dispose();
      portCtrl.dispose();
      nameCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorSurface,
      body: SafeArea(
        child: Column(
          children: [
            // Contextual Header
            Container(
              decoration: const BoxDecoration(
                color: colorSurface,
                border: Border(
                  bottom: BorderSide(color: colorOutlineVariant, width: 1.0),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(12.0, 10.0, 16.0, 12.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      InkWell(
                        key: const Key('send_radar_back_button'),
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => Navigator.of(context).maybePop(),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            size: 22,
                            color: colorOnSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Choose recipient peer',
                          key: Key('send_radar_title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: colorOnSurface,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        key: const Key('send_radar_rescan_button'),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          if (PlatformCapabilities.isAndroid) {
                            AndroidNodeBridge.instance.refreshDiscovery();
                          } else if (Platform.isWindows && Platform.environment['FLUTTER_TEST'] != 'true') {
                            unawaited(WindowsNodeManager.instance.autoStartAndAuthenticate());
                            unawaited(DesktopLanDiscoveryService.instance.rescanNow());
                            unawaited(_refreshWindowsNetworkCategory());
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Scanning local Wi-Fi and Bluetooth for nearby PeerLink devices...'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 15, color: colorPrimary),
                        label: const Text('Rescan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colorPrimary)),
                        style: TextButton.styleFrom(
                          backgroundColor: colorSurfaceContainerHigh,
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          minimumSize: const Size(0, 34),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const SizedBox(width: 2),
                      PopupMenuButton<String>(
                        key: const Key('send_radar_more_options_button'),
                        tooltip: 'More options',
                        icon: const Icon(Icons.more_vert_rounded, color: colorOnSurface, size: 22),
                        color: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        onSelected: (value) async {
                          if (value == 'exif') {
                            setState(() => _stripExifMetadata = !_stripExifMetadata);
                          } else if (value == 'qr') {
                            final localName = await AppSettingsService.instance.resolveDeviceName();
                            if (!context.mounted) return;
                            final localId = NodeIpcClient.instance.currentState.peerId ?? 'peer_local';
                            QrPairingSheet.show(
                              context,
                              deviceName: localName,
                              peerId: localId,
                              fingerprint: DeviceTrustService.instance.getLocalFingerprint(localId),
                            );
                          } else if (value == 'web_beam') {
                            WebBeamModal.showLive(context, initialPaths: widget.selectedPaths);
                          } else if (value == 'hotspot') {
                            LocalHotspotModal.show(context);
                          } else if (value == 'direct_ip') {
                            _showDirectIpDialog();
                          }
                        },
                        itemBuilder: (ctx) => [
                          PopupMenuItem(
                            value: 'qr',
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.qr_code_rounded, size: 19, color: colorPrimary),
                              title: Text('QR Pair', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'web_beam',
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.language_rounded, size: 19, color: colorPrimary),
                              title: Text('Web Beam (Browser)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'hotspot',
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.wifi_tethering_rounded, size: 19, color: colorPrimary),
                              title: Text('Local Hotspot', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'direct_ip',
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.lan_rounded, size: 19, color: colorPrimary),
                              title: Text('Connect by IP Address', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                            ),
                          ),
                          const PopupMenuDivider(),
                          CheckedPopupMenuItem<String>(
                            value: 'exif',
                            checked: _stripExifMetadata,
                            child: const Text(
                              'Scrub photo EXIF metadata',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.only(left: 46.0),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Scanning nearby…',
                          key: Key('send_radar_subtitle'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colorOnSurfaceVariant,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: colorSurfaceContainerHigh,
                            borderRadius: BorderRadius.circular(9999),
                            border: Border.all(color: colorOutlineVariant, width: 1.0),
                          ),
                          child: Text(
                            '${widget.selectedPaths.length} ${widget.selectedPaths.length == 1 ? 'item' : 'items'} · ${_totalSizeMb.toStringAsFixed(1)} MB',
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              fontFamily: 'monospace',
                              color: colorPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Radar-First Scanning Canvas + Discovered Peers
            Expanded(
              child: StreamBuilder<DesktopDiscoverySnapshot>(
                stream: (!PlatformCapabilities.isAndroid &&
                        Platform.isWindows &&
                        Platform.environment['FLUTTER_TEST'] != 'true')
                    ? DesktopLanDiscoveryService.instance.snapshotStream
                    : const Stream.empty(),
                initialData: DesktopLanDiscoveryService.instance.currentSnapshot,
                builder: (context, winSnap) {
                  return StreamBuilder<List<DiscoveredPeer>>(
                    stream: AndroidNodeBridge.instance.discoveredPeersStream,
                    initialData: AndroidNodeBridge.instance.activeDiscoveredPeers,
                    builder: (context, snapshot) {
                  final live = snapshot.data ?? [];
                  final isRealWindows = !PlatformCapabilities.isAndroid &&
                      Platform.isWindows &&
                      Platform.environment['FLUTTER_TEST'] != 'true';
                  final desktopSnapshot = winSnap.data ?? DesktopLanDiscoveryService.instance.currentSnapshot;
                  List<RadarPeerInfo> peers = [];

                  if (PlatformCapabilities.isAndroid) {
                    final mapped = live
                        .map((p) => RadarPeerInfo(
                              id: p.peerId,
                              name: p.name.isNotEmpty ? p.name : p.peerId,
                              deviceType: p.technology.contains('WIFI_DIRECT') ? 'phone' : 'desktop',
                              isTrusted: DeviceTrustService.instance.devices.any((d) => d.id == p.peerId),
                              ip: p.host,
                              technology: p.technology,
                              routeCount: p.routes.isNotEmpty ? p.routes.length : 1,
                            ))
                        .toList();

                    bool isLanTech(String t) {
                      final u = t.toUpperCase();
                      return u.contains('WIFI') || u.contains('LAN') || u.contains('NSD') || u.contains('MDNS');
                    }

                    bool isBtTech(String t) {
                      final u = t.toUpperCase();
                      return u.contains('BLE') || u.contains('BLUETOOTH') || u == 'BT';
                    }

                    // Strict rule: if LAN is available, never show Bluetooth sharing options.
                    final hasLanPeer = mapped.any((p) => isLanTech(p.technology));
                    final filtered = hasLanPeer
                        ? mapped.where((p) => !isBtTech(p.technology)).toList()
                        : mapped;

                    // Deduplicate same physical device name, preferring LAN routes.
                    final byName = <String, RadarPeerInfo>{};
                    for (final p in filtered) {
                      final key = p.name.trim().toLowerCase();
                      final existing = byName[key];
                      if (existing == null ||
                          (!isLanTech(existing.technology) && isLanTech(p.technology))) {
                        byName[key] = p;
                      }
                    }
                    peers = byName.values.toList();
                  } else if (isRealWindows) {
                    peers = desktopSnapshot.peers
                        .map((p) => RadarPeerInfo(
                              id: p.id,
                              name: p.name,
                              deviceType: p.deviceType,
                              isTrusted: DeviceTrustService.instance.devices.any((d) => d.id == p.id),
                              ip: p.host,
                              technology: p.rttMs != null ? '${p.technology} · ${p.rttMs} ms' : p.technology,
                              routeCount: 1,
                            ))
                        .toList();
                  } else {
                    final trusted = DeviceTrustService.instance.devices;
                    if (trusted.isNotEmpty) {
                      peers = trusted
                          .map((d) => RadarPeerInfo(
                                id: d.id,
                                name: d.name,
                                deviceType: d.deviceType,
                                isTrusted: d.trustLevel == DeviceTrustLevel.trustedPeer,
                                ip: '127.0.0.1',
                                technology: 'Paired Mesh',
                                routeCount: 1,
                              ))
                          .toList();
                    } else {
                      peers = _mockPeers;
                    }
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Primary Animated Radar Sonar Canvas with Clickable Peer Avatar Nodes
                      _buildRadarCanvas(peers),
                      if (isRealWindows) _buildWindowsVerificationBar(desktopSnapshot),
                      if (isRealWindows && _windowsNetworkCategory == 'public')
                        _buildPublicNetworkBanner(),
                      if (_statusMessage != null)
                        Container(
                          margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _sendFailed
                                ? const Color(0xFFFEF2F2)
                                : (_isSending ? const Color(0xFFECF2FC) : const Color(0xFFECFDF5)),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: _sendFailed
                                  ? const Color(0xFFFECACA)
                                  : (_isSending ? const Color(0xFFD6E4FA) : const Color(0xFFA7F3D0)),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _sendFailed
                                        ? Icons.error_outline_rounded
                                        : (_isSending ? Icons.upload_rounded : Icons.check_circle_rounded),
                                    size: 18,
                                    color: _sendFailed
                                        ? const Color(0xFFDC2626)
                                        : (_isSending ? colorPrimary : colorSecondary),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _statusMessage!,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: _sendFailed
                                            ? const Color(0xFF991B1B)
                                            : (_isSending ? colorOnSurface : const Color(0xFF065F46)),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_isSending) ...[
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: _progressPercent > 0
                                        ? (_progressPercent / 100.0).clamp(0.0, 1.0)
                                        : null,
                                    minHeight: 5,
                                    backgroundColor: Colors.white,
                                    color: colorPrimary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Discovered peers',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: colorOnSurface,
                              ),
                            ),
                            Text(
                              '${peers.length} active',
                              key: const Key('send_radar_peers_count'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                fontFamily: 'monospace',
                                color: colorOnSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: peers.isEmpty
                            ? Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'No devices found',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: colorOnSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton.icon(
                                        key: const Key('send_radar_direct_ip_button'),
                                        onPressed: _showDirectIpDialog,
                                        icon: const Icon(Icons.lan_rounded, size: 16),
                                        label: const Text('Enter IP Address'),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: colorPrimary,
                                          side: const BorderSide(color: Color(0xFFD6E4FA)),
                                          shape: const StadiumBorder(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                itemCount: peers.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (context, idx) {
                                  final peer = peers[idx];
                                  return _buildPeerCard(peer);
                                },
                              ),
                      ),
                    ],
                  );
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

  IconData _deviceIcon(String deviceType) {
    switch (deviceType.toLowerCase()) {
      case 'phone':
        return Icons.phone_android_rounded;
      case 'tablet':
        return Icons.tablet_android_rounded;
      case 'desktop':
      case 'laptop':
        return Icons.computer_rounded;
      default:
        return Icons.devices_rounded;
    }
  }

  String _shortPeerName(String name) {
    final cleaned = name.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();
    if (cleaned.length <= 12) return cleaned;
    return '${cleaned.substring(0, 11)}…';
  }

  Widget _buildRadarCanvas(List<RadarPeerInfo> peers) {
    const double radarHeight = 290;
    const double centerY = 134;
    const double nodeHalfW = 36;
    const double nodeHalfH = 32;
    final visiblePeers = peers.take(6).toList();

    return Container(
      key: const Key('send_radar_canvas'),
      height: radarHeight,
      width: double.infinity,
      color: colorSurfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centerX = constraints.maxWidth / 2;
          return Stack(
            alignment: Alignment.center,
            children: [
              // Animated concentric ripples
              Positioned(
                left: centerX - 135,
                top: centerY - 135,
                child: AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, _) {
                    return CustomPaint(
                      size: const Size(270, 270),
                      painter: _RadarWavePainter(
                        progress: _pulseController.value,
                        color: colorPrimary,
                      ),
                    );
                  },
                ),
              ),
              // Central device icon
              Positioned(
                left: centerX - 30,
                top: centerY - 30,
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: colorPrimary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: colorPrimary.withValues(alpha: 0.28),
                        blurRadius: 18,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.wifi_tethering_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
              // Clickable peer avatar nodes plotted directly on the radar rings
              for (int i = 0; i < visiblePeers.length; i++)
                () {
                  final peer = visiblePeers[i];
                  final angle = (-math.pi / 4) +
                      (2 * math.pi * i / visiblePeers.length);
                  final ringRadius = i.isEven ? 94.0 : 110.0;
                  final dx = centerX + math.cos(angle) * ringRadius - nodeHalfW;
                  final dy = centerY + math.sin(angle) * ringRadius - nodeHalfH;
                  return Positioned(
                    left: dx,
                    top: dy,
                    child: _buildRadarPeerNode(peer),
                  );
                }(),
              // Compact scanning status pill
              Positioned(
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colorOutlineVariant),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorPrimary,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Scanning nearby…',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colorOnSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRadarPeerNode(RadarPeerInfo peer) {
    final icon = _deviceIcon(peer.deviceType);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('send_radar_node_${peer.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: _isSending ? null : () => _sendToPeer(peer),
        child: SizedBox(
          width: 72,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: colorPrimary, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: colorPrimary.withValues(alpha: 0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, color: colorPrimary, size: 22),
                  ),
                  Positioned(
                    right: 1,
                    bottom: 1,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: colorSecondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colorOutlineVariant),
                ),
                child: Text(
                  _shortPeerName(peer.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: colorOnSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPeerCard(RadarPeerInfo peer) {
    final icon = _deviceIcon(peer.deviceType);

    return Container(
      key: Key('send_radar_peer_${peer.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorSurfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorOutlineVariant, width: 1.0),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: colorSurfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: colorPrimary, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  peer.name,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colorOnSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFBBF7D0)),
                      ),
                      child: Text(
                        peer.technology,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        peer.ip,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: colorOnSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('send_radar_beam_button_${peer.id}'),
              borderRadius: BorderRadius.circular(9999),
              onTap: _isSending ? null : () => _sendToPeer(peer),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: colorPrimary,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      peer.isTrusted ? 'Send now' : 'Verify & send',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarWavePainter extends CustomPainter {
  final double progress;
  final Color color;

  _RadarWavePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    for (int i = 0; i < 3; i++) {
      final currentProgress = (progress + (i / 3.0)) % 1.0;
      final radius = currentProgress * maxRadius;
      final opacity = (1.0 - currentProgress).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = color.withValues(alpha: opacity * 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;

      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarWavePainter oldDelegate) => true;
}
