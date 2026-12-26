import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/pairing_invitation.dart';
import '../../core/hotspot_tether_qr_service.dart';
import '../../core/device_trust_service.dart';
import '../../core/received_files_service.dart';
import 'media_preview_modal.dart';
import '../../core/network_utils.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../platform/android_node_bridge.dart';
import 'hardware_access_card.dart';

/// Real Authenticated QR Code Pairing Modal bottom sheet for PeerLink.
/// Enforces versioned JSON schemas, cryptographically secure nonces,
/// live countdown expiry, out-of-band SAS code confirmation, and optical camera scanning.
class QrPairingSheet extends StatefulWidget {
  final String deviceName;
  final String peerId;
  final String fingerprint;
  final String localIp;
  final int initialTab;
  final void Function(String qrPayload)? onQrScanned;

  const QrPairingSheet({
    super.key,
    required this.deviceName,
    required this.peerId,
    required this.fingerprint,
    this.localIp = '192.168.1.100',
    this.initialTab = 1,
    this.onQrScanned,
  });

  static Future<void> show(
    BuildContext context, {
    required String deviceName,
    required String peerId,
    required String fingerprint,
    String localIp = '192.168.1.100',
    int initialTab = 1,
    void Function(String qrPayload)? onQrScanned,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => QrPairingSheet(
        deviceName: deviceName,
        peerId: peerId,
        fingerprint: fingerprint,
        localIp: localIp,
        initialTab: initialTab,
        onQrScanned: onQrScanned,
      ),
    );
  }

  @override
  State<QrPairingSheet> createState() => _QrPairingSheetState();
}

class _QrPairingSheetState extends State<QrPairingSheet> {
  late int _activeTab;
  late PairingInvitation _currentInvitation;
  Timer? _countdownTimer;
  String? _effectiveIp;

  // Scanner state
  MobileScannerController? _scannerController;
  final TextEditingController _manualInputController = TextEditingController();
  String? _scanError;
  bool _isProcessingScan = false;
  bool _showManualInput = false;
  bool _cameraPermissionVerified = !PlatformCapabilities.isAndroid;
  bool _isRequestingCamera = false;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _effectiveIp = widget.localIp != '192.168.1.100' ? widget.localIp : null;
    _generateFreshInvitation();

    if (_effectiveIp == null) {
      NetworkUtils.getLocalIpAddress().then((resolved) {
        if (mounted && resolved != '127.0.0.1' && resolved != '192.168.1.100') {
          setState(() {
            _effectiveIp = resolved;
            _generateFreshInvitation();
          });
        }
      });
    }

    // Start 1-second countdown timer for invitation expiry UI
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() {});
    });

    if (_activeTab == 1) {
      _initScanner();
    }
  }

  void _generateFreshInvitation() {
    final ipToUse = _effectiveIp ?? (widget.localIp != '192.168.1.100' ? widget.localIp : '127.0.0.1');
    _currentInvitation = PairingInvitation.create(
      peerId: widget.peerId,
      name: widget.deviceName,
      fingerprint: widget.fingerprint,
      connectionHints: [ipToUse],
      securityLevel: 'STRONGBOX',
    );
  }

  Future<void> _initScanner() async {
    if (PlatformCapabilities.isAndroid) {
      final perms = await AndroidNodeBridge.instance.checkPermissions();
      final hasCam = perms['camera'] == true;
      if (mounted) {
        setState(() {
          _cameraPermissionVerified = hasCam;
        });
      }
      if (!hasCam) {
        _requestCamera();
        return;
      }
    } else {
      _cameraPermissionVerified = true;
    }
    _ensureScannerController();
  }

  void _ensureScannerController() {
    _scannerController ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  Future<void> _requestCamera() async {
    if (!PlatformCapabilities.isAndroid) {
      if (mounted) setState(() => _cameraPermissionVerified = true);
      _ensureScannerController();
      return;
    }
    setState(() => _isRequestingCamera = true);
    final res = await AndroidNodeBridge.instance.requestPermissions(['camera']);
    final granted = res['camera'] == true;
    if (mounted) {
      setState(() {
        _cameraPermissionVerified = granted;
        _isRequestingCamera = false;
      });
      if (granted) {
        _ensureScannerController();
      }
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _scannerController?.dispose();
    _manualInputController.dispose();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    if (duration.isNegative) return '00:00';
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  HotspotTetherPayload _getHotspotPayload() {
    final cleanName = widget.deviceName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ssid = 'PeerLink-${cleanName.isNotEmpty ? cleanName : "Direct"}';
    final pass = 'PL_${widget.fingerprint.length >= 8 ? widget.fingerprint.substring(0, 8) : "direct5g"}';
    final ip = _effectiveIp ?? '192.168.49.1';
    return HotspotTetherQrService.instance.createPayload(
      ssid: ssid,
      passphrase: pass,
      ipAddress: ip,
      port: 8765,
      nodeId: widget.peerId,
      publicKey: widget.fingerprint,
    );
  }

  void _handleScannedRaw(String rawValue) {
    if (_isProcessingScan) return;
    final trimmed = rawValue.trim();

    // 1. Direct Video QR Playback interceptor
    final lower = trimmed.toLowerCase();
    final isVideo = lower.endsWith('.mp4') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.flv') ||
        lower.startsWith('peerlink-video://') ||
        (lower.startsWith('http') && (lower.contains('/stream/') || lower.contains('.mp4') || lower.contains('.mkv')));

    if (isVideo) {
      _handleVideoQrScanned(trimmed);
      return;
    }

    setState(() {
      _isProcessingScan = true;
      _scanError = null;
    });

    try {
      final invitation = PairingInvitation.parse(rawValue);
      _showPairingCandidateConfirmation(invitation, rawValue);
    } catch (e) {
      setState(() {
        _isProcessingScan = false;
        _scanError = e.toString().replaceFirst(RegExp(r'^[a-zA-Z]+Exception: '), '');
      });
    }
  }

  void _handleVideoQrScanned(String pathOrUrl) {
    setState(() => _isProcessingScan = false);
    Navigator.pop(context);

    final cleanUrl = pathOrUrl.startsWith('peerlink-video://')
        ? pathOrUrl.replaceFirst('peerlink-video://', 'http://')
        : pathOrUrl;

    final uri = Uri.tryParse(cleanUrl);
    final fileName = uri != null && uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last
        : cleanUrl.split(RegExp(r'[\\/]')).last;
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'mp4';

    final item = ReceivedFileItem(
      path: cleanUrl,
      name: fileName.isNotEmpty ? fileName : 'Scanned Video Stream',
      sizeBytes: 0,
      lastModified: DateTime.now(),
      category: ReceivedFileCategory.videos,
      extension: ext,
    );

    MediaPreviewModal.show(
      context,
      item,
    );
  }

  void _showPairingCandidateConfirmation(PairingInvitation candidate, String rawPayload) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Color(0xFF10B981), size: 28),
              SizedBox(width: 10),
              Text('Verify Pairing Candidate', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Confirm the out-of-band security PIN matches the other device:',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 14),

                // Prominent SAS PIN code box
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF10B981), width: 1.5),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'SECURITY SAS PIN',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        candidate.sasCode,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 6,
                          color: Color(0xFF047857),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                _buildCandidateInfoRow('Device Name:', candidate.name, isDark),
                _buildCandidateInfoRow('Peer ID:', candidate.peerId, isDark),
                _buildCandidateInfoRow(
                  'Fingerprint:',
                  candidate.fingerprint.length > 24
                      ? '${candidate.fingerprint.substring(0, 24)}...'
                      : candidate.fingerprint,
                  isDark,
                ),
                _buildCandidateInfoRow('Security Tier:', candidate.securityLevel, isDark),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                setState(() => _isProcessingScan = false);
              },
              child: const Text('Reject', style: TextStyle(color: Colors.red)),
            ),
            FilledButton.icon(
              onPressed: () {
                // 1. Mark invitation consumed against replays
                candidate.markConsumed();

                String? hintHost;
                int hintPort = 8765;
                if (candidate.connectionHints.isNotEmpty) {
                  final hint = candidate.connectionHints.first;
                  if (hint.contains(':')) {
                    final parts = hint.split(':');
                    hintHost = parts[0];
                    hintPort = int.tryParse(parts[1]) ?? 8765;
                  } else {
                    hintHost = hint;
                  }
                }

                // 2. Persist device to authoritative trust service
                DeviceTrustService.instance.pairDevice(
                  PairedDevice(
                    id: candidate.peerId,
                    name: candidate.name,
                    deviceType: 'phone',
                    fingerprint: candidate.fingerprint,
                    trustLevel: DeviceTrustLevel.trustedPeer,
                    isOnline: true,
                    lastSeen: 'Active now',
                  ),
                  host: hintHost,
                  port: hintPort,
                );

                // 3. Confirm with Android native node facade if on Android
                if (PlatformCapabilities.isAndroid) {
                  AndroidNodeBridge.instance.confirmPairing(
                    sessionId: candidate.sessionId,
                    accept: true,
                  );
                  if (hintHost != null && hintHost.isNotEmpty) {
                    AndroidNodeBridge.instance.addTrustedPeer(
                      peerId: candidate.peerId,
                      fingerprint: candidate.fingerprint,
                      host: hintHost,
                      port: hintPort,
                      name: candidate.name,
                    );
                  }
                }

                // 4. Fire callback with raw payload (callers like devices_screen/files_screen parse invitation.peerId)
                widget.onQrScanned?.call(rawPayload);

                Navigator.pop(ctx); // close dialog
                if (Navigator.canPop(context)) {
                  Navigator.pop(context); // close sheet
                }

                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Successfully authenticated & paired with ${candidate.name}!'),
                      backgroundColor: const Color(0xFF10B981),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Trust & Pair'),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCandidateInfoRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // 3-Segment Switch: [Show QR] | [Scan QR] | [Hotspot Direct]
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.black.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                Expanded(
                  child: _SegmentTab(
                    title: 'Show QR',
                    icon: Icons.qr_code_rounded,
                    isActive: _activeTab == 0,
                    onTap: () {
                      setState(() => _activeTab = 0);
                    },
                  ),
                ),
                Expanded(
                  child: _SegmentTab(
                    title: 'Scan QR',
                    icon: Icons.camera_alt_outlined,
                    isActive: _activeTab == 1,
                    onTap: () {
                      setState(() => _activeTab = 1);
                      _initScanner();
                    },
                  ),
                ),
                Expanded(
                  child: _SegmentTab(
                    title: 'Hotspot P2P',
                    icon: Icons.wifi_tethering_rounded,
                    isActive: _activeTab == 2,
                    onTap: () {
                      setState(() => _activeTab = 2);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // TAB 0: SHOW REAL QR CODE VIEW
          if (_activeTab == 0) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE5E7EB), width: 1.0),
              ),
              child: _currentInvitation.isExpired
                  ? SizedBox(
                      width: 190,
                      height: 190,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.timer_off_rounded, size: 48, color: Colors.amber.shade800),
                          const SizedBox(height: 8),
                          const Text('Invitation Expired', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87)),
                          const SizedBox(height: 8),
                          FilledButton.tonal(
                            onPressed: () => setState(() => _generateFreshInvitation()),
                            child: const Text('Generate Fresh QR'),
                          ),
                        ],
                      ),
                    )
                  : QrImageView(
                      data: _currentInvitation.toJsonString(),
                      version: QrVersions.auto,
                      size: 190,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                      padding: const EdgeInsets.all(6),
                    ),
            ),
            const SizedBox(height: 14),

            // SAS Verification PIN Chip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF10B981), width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shield_rounded, size: 16, color: Color(0xFF059669)),
                  const SizedBox(width: 6),
                  Text(
                    'SAS PIN: ${_currentInvitation.sasCode}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                      color: Color(0xFF047857),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            Text(
              widget.deviceName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),

            // Expiry countdown & refresh
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: _currentInvitation.remainingTime.inSeconds < 60
                      ? Colors.red
                      : (isDark ? Colors.white60 : Colors.black54),
                ),
                const SizedBox(width: 4),
                Text(
                  _currentInvitation.isExpired
                      ? 'Expired'
                      : 'Expires in ${_formatDuration(_currentInvitation.remainingTime)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _currentInvitation.remainingTime.inSeconds < 60
                        ? Colors.red
                        : (isDark ? Colors.white60 : Colors.black54),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    setState(() => _generateFreshInvitation());
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Generated fresh pairing invitation.'), duration: Duration(seconds: 1)),
                    );
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(4.0),
                    child: Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF2563EB)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Have the other device scan this code to establish an authenticated direct connection.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black45),
            ),
          ]

          // TAB 1: SCAN QR CODE VIEW
          else if (_activeTab == 1) ...[
            // Option above to switch between camera scan and manual entry
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF3F3FE),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFC3C6D7)),
              ),
              padding: const EdgeInsets.all(3),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _showManualInput = false;
                        });
                        _initScanner();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        decoration: BoxDecoration(
                          color: !_showManualInput
                              ? const Color(0xFF003FA3)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.camera_alt_rounded,
                                size: 16,
                                color: !_showManualInput ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF424654)),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Scan Camera',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: !_showManualInput ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF424654)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 7,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _showManualInput = true;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        decoration: BoxDecoration(
                          color: _showManualInput
                              ? const Color(0xFF003FA3)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.keyboard_alt_rounded,
                                size: 16,
                                color: _showManualInput ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF424654)),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Enter Invitation Manually / Paste',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _showManualInput ? Colors.white : (isDark ? Colors.white70 : const Color(0xFF424654)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (!_showManualInput) ...[
              if (!_cameraPermissionVerified && PlatformCapabilities.isAndroid)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: HardwareAccessGate(
                    type: HardwareAccessType.camera,
                    featureName: 'Optical QR Scanner',
                    onAllowPressed: _requestCamera,
                    onSecondaryAction: () => setState(() => _showManualInput = true),
                    secondaryActionLabel: 'Switch to Manual Pairing Code Entry',
                  ),
                )
              else ...[
                // Status readiness badge
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Center(
                    child: HardwareAccessStatusBadge(
                      type: HardwareAccessType.camera,
                      isVerified: _cameraPermissionVerified,
                      isRequesting: _isRequestingCamera,
                      onTap: _requestCamera,
                    ),
                  ),
                ),
                // Open camera centered in middle for scan
              Center(
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFF003FA3), width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF003FA3).withValues(alpha: 0.12),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      MobileScanner(
                        controller: _scannerController,
                        onDetect: (capture) {
                          for (final barcode in capture.barcodes) {
                            if (barcode.rawValue != null && barcode.rawValue!.isNotEmpty) {
                              _handleScannedRaw(barcode.rawValue!);
                              break;
                            }
                          }
                        },
                        errorBuilder: (context, error) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.videocam_off_rounded, size: 40, color: Colors.grey),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Camera scanner unavailable\n(${error.errorDetails?.message ?? "Device/emulator limitation"})',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: () => setState(() => _showManualInput = true),
                                    child: const Text('Switch to Manual Entry'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      // Targeting scanner reticle overlay
                      Center(
                        child: Container(
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Center(
                child: Text(
                  'Point camera at PeerLink QR code on other device',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFF424654)),
                ),
              ),
            ],
          ] else ...[
              // Manual Code Entry View
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFC3C6D7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Enter Pairing Invitation or IP',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                          onPressed: () async {
                            final data = await Clipboard.getData(Clipboard.kTextPlain);
                            if (data != null && data.text != null && data.text!.isNotEmpty) {
                              setState(() {
                                _manualInputController.text = data.text!.trim();
                              });
                            }
                          },
                          icon: const Icon(Icons.content_paste_rounded, size: 14, color: Color(0xFF003FA3)),
                          label: const Text('Paste', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF003FA3))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _manualInputController,
                      decoration: const InputDecoration(
                        hintText: 'Paste Invitation JSON, Code or 192.168.x.x:8765',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        final text = _manualInputController.text.trim();
                        if (text.isNotEmpty) {
                          _handleScannedRaw(text);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF003FA3),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                      label: const Text('Verify & Pair', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),

            if (_scanError != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline_rounded, color: Colors.red.shade800, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _scanError!,
                        style: TextStyle(fontSize: 11, color: Colors.red.shade900, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
          ]

          // TAB 2: WI-FI HOTSPOT DIRECT TETHER MODE
          else if (_activeTab == 2) ...[
            Builder(
              builder: (context) {
                final payload = _getHotspotPayload();
                final wifiQrString = 'WIFI:T:WPA;S:${payload.ssid};P:${payload.passphrase};;';

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.amber.shade700.withValues(alpha: 0.5),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.wifi_tethering_off_rounded,
                                color: Colors.amber,
                                size: 22,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Direct Wi-Fi Hotspot',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'PLANNED / OS API PENDING',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Live QR Code Box
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE5E7EB)),
                        ),
                        child: Column(
                          children: [
                            QrImageView(
                              data: wifiQrString,
                              version: QrVersions.auto,
                              size: 170,
                              backgroundColor: Colors.white,
                              errorCorrectionLevel: QrErrorCorrectLevel.M,
                              padding: const EdgeInsets.all(4),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Direct Tether QR • Scan with Camera or Wi-Fi Settings',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      _buildHotspotDetailRow(
                        Icons.wifi_tethering_rounded,
                        'Recommended Direct Mode:',
                        'Wi-Fi Direct (P2P Group)',
                        context,
                      ),
                      const SizedBox(height: 8),
                      _buildHotspotDetailRow(
                        Icons.wifi_rounded,
                        'Hotspot SSID:',
                        payload.ssid,
                        context,
                      ),
                      const SizedBox(height: 8),
                      _buildHotspotDetailRow(
                        Icons.key_rounded,
                        'WPA2 Passphrase:',
                        payload.passphrase,
                        context,
                      ),
                      const SizedBox(height: 8),
                      _buildHotspotDetailRow(
                        Icons.lan_rounded,
                        'Direct Port:',
                        '8765 (TLS / Ed25519)',
                        context,
                      ),
                      const SizedBox(height: 8),
                      _buildHotspotDetailRow(
                        Icons.shield_outlined,
                        'Security Requirement:',
                        'Zero Router Dependency via P2P',
                        context,
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.wifi_tethering_off_rounded, size: 18),
                        label: const Text('Direct Hotspot (Planned — Use Wi-Fi Direct)'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}

  Widget _buildHotspotDetailRow(IconData icon, String label, String value, BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(icon, size: 15, color: isDark ? Colors.white60 : Colors.black54),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black87),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.bold),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        InkWell(
          onTap: () {
            Clipboard.setData(ClipboardData(text: value));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Copied $value'), duration: const Duration(seconds: 1)),
            );
          },
          borderRadius: BorderRadius.circular(4),
          child: const Padding(
            padding: EdgeInsets.all(4.0),
            child: Icon(Icons.copy_rounded, size: 14, color: Colors.blueAccent),
          ),
        ),
      ],
    );
  }
}

class _SegmentTab extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.title,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isActive ? Border.all(color: const Color(0xFFE5E7EB)) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: isActive
                  ? const Color(0xFF2563EB)
                  : (isDark ? Colors.white54 : Colors.black45),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                  color: isActive
                      ? (isDark ? Colors.white : Colors.black87)
                      : (isDark ? Colors.white54 : Colors.black45),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension StringTakeExtension on String {
  String take(int n) => length <= n ? this : substring(0, n);
}
