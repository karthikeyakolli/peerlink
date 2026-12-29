import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/android_node_bridge.dart';
import 'hardware_access_card.dart';

class RadarPeerInfo {
  final String id;
  final String name;
  final String deviceType; // 'phone', 'desktop', 'laptop', 'tablet'
  final bool isTrusted;
  final String ip;
  final String technology;
  final int routeCount;

  const RadarPeerInfo({
    required this.id,
    required this.name,
    this.deviceType = 'desktop',
    this.isTrusted = false,
    this.ip = '127.0.0.1',
    this.technology = 'mDNS',
    this.routeCount = 1,
  });
}

/// Pulsing Sonar / Radar Discovery View inspired by SHAREit and Apple AirDrop.
/// Renders animated concentric waves with interactive nearby device bubbles,
/// prominent local device discoverability appearance, hardware permission management,
/// and direct QR scanning options under the radar.
class RadarSonarView extends StatefulWidget {
  final List<RadarPeerInfo> discoveredPeers;
  final void Function(RadarPeerInfo peer) onPeerSelected;
  final VoidCallback? onQrScanPressed;
  final VoidCallback? onShowMyQrPressed;
  final void Function(String ip, int port, String name)? onAddManualEndpoint;
  final String localDeviceName;
  final bool isReceiving;
  final String? localIp;
  final String? localPeerId;
  final String? localFingerprint;
  final VoidCallback? onRequestHardwarePermissions;

  const RadarSonarView({
    super.key,
    required this.discoveredPeers,
    required this.onPeerSelected,
    this.onQrScanPressed,
    this.onShowMyQrPressed,
    this.onAddManualEndpoint,
    this.localDeviceName = 'This Device',
    this.isReceiving = false,
    this.localIp,
    this.localPeerId,
    this.localFingerprint,
    this.onRequestHardwarePermissions,
  });

  @override
  State<RadarSonarView> createState() => _RadarSonarViewState();
}

class _RadarSonarViewState extends State<RadarSonarView>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  Map<String, bool> _permissions = {};
  Map<String, bool> _hardwareStates = {};
  bool _isLoadingPermissions = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();

    _loadPermissions();
    if (widget.isReceiving && PlatformCapabilities.isAndroid) {
      _requestHardwarePermissions();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _loadPermissions() async {
    if (!PlatformCapabilities.isAndroid) {
      if (mounted) {
        setState(() {
          _permissions = const {'camera': true, 'nearbyDevices': true};
          _hardwareStates = const {'wifiEnabled': true};
        });
      }
      return;
    }
    try {
      final perms = await AndroidNodeBridge.instance.checkPermissions();
      final hw = await AndroidNodeBridge.instance.checkHardwareStates();
      if (mounted) {
        setState(() {
          _permissions = perms;
          _hardwareStates = hw;
        });
      }
    } catch (_) {}
  }

  Future<void> _requestHardwarePermissions() async {
    if (_isLoadingPermissions) return;
    setState(() => _isLoadingPermissions = true);
    try {
      if (PlatformCapabilities.isAndroid) {
        final res = await AndroidNodeBridge.instance.requestPermissions(['nearby', 'camera', 'notifications']);
        _permissions = {..._permissions, ...res};
      }
      if (_hardwareStates['wifiEnabled'] == false) {
        await AndroidNodeBridge.instance.requestEnableHardware('wifi');
      }
      final hw = await AndroidNodeBridge.instance.checkHardwareStates();
      if (mounted) {
        setState(() {
          _hardwareStates = hw;
          _isLoadingPermissions = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingPermissions = false);
    }
  }

  bool get _hasMissingPermissions {
    if (!PlatformCapabilities.isAndroid) {
      if (_hardwareStates['wifiEnabled'] == false) return true;
      return false;
    }
    final camera = _permissions['camera'] ?? true;
    final nearby = _permissions['nearbyDevices'] ?? true;
    final wifiOn = _hardwareStates['wifiEnabled'] ?? true;
    return !camera || !nearby || !wifiOn;
  }

  IconData _iconForDevice(String type) {
    switch (type.toLowerCase()) {
      case 'phone':
        return Icons.phone_android_rounded;
      case 'tablet':
        return Icons.tablet_android_rounded;
      case 'laptop':
        return Icons.laptop_mac_rounded;
      default:
        return Icons.desktop_windows_rounded;
    }
  }

  void _showManualEndpointDialog(BuildContext context) {
    final ipController = TextEditingController();
    final portController = TextEditingController(text: '8765');
    final nameController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.add_link_rounded, color: Color(0xFF2563EB)),
            SizedBox(width: 8),
            Text('Add Manual Endpoint'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Fallback connection route when mDNS or multicast is restricted by network infrastructure.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ipController,
              decoration: const InputDecoration(
                labelText: 'Remote IP Address',
                hintText: '192.168.1.100',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.datetime,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: portController,
              decoration: const InputDecoration(
                labelText: 'Port',
                hintText: '8765',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Device Name (Optional)',
                hintText: 'Workstation',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final ip = ipController.text.trim();
              final port = int.tryParse(portController.text.trim()) ?? 8765;
              final name = nameController.text.trim();
              if (ip.isNotEmpty) {
                Navigator.pop(ctx);
                widget.onAddManualEndpoint?.call(ip, port, name.isNotEmpty ? name : 'Manual Endpoint');
              }
            },
            child: const Text('Add Route'),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionArea(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
            width: 1.0,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Hardware Access Inline Banner (shows Verified vs Action Required / Radio OFF state with CTA)
          HardwareAccessInlineBanner(
            featureName: widget.isReceiving ? 'Receive Mode' : 'P2P Radar',
            requiredTypes: const [
              HardwareAccessType.nearby,
              HardwareAccessType.camera,
              HardwareAccessType.notifications,
            ],
            permissions: _permissions,
            hardwareStates: _hardwareStates,
            isRequesting: _isLoadingPermissions,
            onGrantRequested: _requestHardwarePermissions,
            onEnableHardwareRequested: (hw) async {
              await AndroidNodeBridge.instance.requestEnableHardware(hw);
              await _loadPermissions();
            },
          ),

          // Primary Scan QR Button under the radar canvas
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              key: const Key('radar_scan_qr_button'),
              onPressed: () async {
                if (_hasMissingPermissions) {
                  await _requestHardwarePermissions();
                }
                widget.onQrScanPressed?.call();
              },
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              label: Text(
                widget.isReceiving
                    ? 'Scan Sender QR'
                    : 'Scan QR Code to Pair',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Secondary actions row underneath
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.onShowMyQrPressed != null) ...[
                TextButton.icon(
                  key: const Key('radar_show_my_qr_button'),
                  onPressed: widget.onShowMyQrPressed,
                  icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                  label: const Text('Show My QR Code', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
                const SizedBox(width: 8),
              ],
              if (widget.onAddManualEndpoint != null)
                TextButton.icon(
                  key: const Key('radar_add_ip_button'),
                  onPressed: () => _showManualEndpointDialog(context),
                  icon: const Icon(Icons.add_link_rounded, size: 16),
                  label: const Text('Add IP Address', style: TextStyle(fontSize: 12)),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      children: [
        // Header with status & actions
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: widget.isReceiving ? const Color(0xFF10B981) : const Color(0xFF2563EB),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.discoveredPeers.isEmpty
                            ? (widget.isReceiving ? 'Broadcasting on radar...' : 'Searching nearby...')
                            : '${widget.discoveredPeers.length} nearby',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.onAddManualEndpoint != null)
                    TextButton.icon(
                      onPressed: () => _showManualEndpointDialog(context),
                      icon: const Icon(Icons.add_link_rounded, size: 16),
                      label: const Text('Add IP'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  if (widget.onQrScanPressed != null)
                    TextButton.icon(
                      onPressed: widget.onQrScanPressed,
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                      label: const Text('Scan QR'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),

        // Main radar canvas
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              final center = Offset(size.width / 2, size.height / 2);
              final maxRadius = math.min(size.width, size.height) * 0.42;

              return Stack(
                alignment: Alignment.center,
                children: [
                  // Animated radar wave circles
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, child) {
                      return CustomPaint(
                        size: size,
                        painter: _RadarWavePainter(
                          progress: _pulseController.value,
                          maxRadius: maxRadius,
                          isDark: isDark,
                          isReceiving: widget.isReceiving,
                        ),
                      );
                    },
                  ),

                  // Center Node: Local Device appearing on radar
                  Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            // Pulsing radar beacon aura for discoverable local node
                            AnimatedBuilder(
                              animation: _pulseController,
                              builder: (context, child) {
                                final waveVal = _pulseController.value;
                                return Container(
                                  width: 60 + (waveVal * 28),
                                  height: 60 + (waveVal * 28),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: (widget.isReceiving ? const Color(0xFF10B981) : const Color(0xFF2563EB))
                                          .withValues(alpha: (1.0 - waveVal) * 0.45),
                                      width: 2.0,
                                    ),
                                  ),
                                );
                              },
                            ),
                            Container(
                              width: 62,
                              height: 62,
                              decoration: BoxDecoration(
                                color: widget.isReceiving ? const Color(0xFF0D9488) : const Color(0xFF2563EB),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2.5),
                                boxShadow: [
                                  BoxShadow(
                                    color: (widget.isReceiving ? const Color(0xFF10B981) : const Color(0xFF2563EB))
                                        .withValues(alpha: 0.25),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Icon(
                                widget.isReceiving ? Icons.radar_rounded : Icons.phonelink_ring_rounded,
                                color: Colors.white,
                                size: 30,
                              ),
                            ),
                            // Live status indicator dot
                            Positioned(
                              right: 2,
                              top: 2,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Text(
                            widget.localDeviceName,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: widget.isReceiving
                                ? const Color(0xFFDCFCE7)
                                : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: widget.isReceiving ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: widget.isReceiving ? const Color(0xFF16A34A) : const Color(0xFF64748B),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                widget.isReceiving ? 'Visible to Senders' : 'Scanning',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: widget.isReceiving ? const Color(0xFF166534) : const Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                  // Orbiting Discovered Peers
                  if (widget.discoveredPeers.isEmpty)
                    Positioned(
                      bottom: 20,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E293B).withValues(alpha: 0.85)
                              : Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.isReceiving ? Icons.sensors_rounded : Icons.info_outline_rounded,
                              size: 14,
                              color: widget.isReceiving ? const Color(0xFF10B981) : Colors.grey,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              widget.isReceiving
                                  ? 'Visible to nearby senders • Ready to receive'
                                  : 'Ensure recipient has PeerLink open on same Wi-Fi',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white70 : const Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  ...List.generate(widget.discoveredPeers.length, (index) {
                    final peer = widget.discoveredPeers[index];
                    final count = widget.discoveredPeers.length;
                    // Distribute peers evenly on the radar orbit
                    final angle = (index * (2 * math.pi / count)) - (math.pi / 2);
                    final radius = maxRadius * 0.78;
                    final peerOffset = Offset(
                      center.dx + radius * math.cos(angle) - 34,
                      center.dy + radius * math.sin(angle) - 44,
                    );

                    return Positioned(
                      left: peerOffset.dx,
                      top: peerOffset.dy,
                      child: _PeerOrbitBubble(
                        peer: peer,
                        icon: _iconForDevice(peer.deviceType),
                        isDark: isDark,
                        onTap: () => widget.onPeerSelected(peer),
                      ),
                    );
                  }),
                ],
              );
            },
          ),
        ),

        // Action options area under the radar
        _buildBottomActionArea(context, isDark),
      ],
    );
  }
}

class _PeerOrbitBubble extends StatelessWidget {
  final RadarPeerInfo peer;
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;

  const _PeerOrbitBubble({
    required this.peer,
    required this.icon,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: peer.isTrusted
                      ? const Color(0xFF15803D)
                      : const Color(0xFF2563EB),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white,
                    width: 2.0,
                  ),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              if (peer.isTrusted)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.verified_rounded,
                      color: Color(0xFF15803D),
                      size: 16,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(maxWidth: 136),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Text(
              peer.name,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarWavePainter extends CustomPainter {
  final double progress;
  final double maxRadius;
  final bool isDark;
  final bool isReceiving;

  _RadarWavePainter({
    required this.progress,
    required this.maxRadius,
    required this.isDark,
    this.isReceiving = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final waveColor = isReceiving
        ? const Color(0xFF10B981)
        : (isDark ? const Color(0xFF3B82F6) : const Color(0xFF2563EB));

    // Draw 3 concentric pulsing rings
    for (int i = 0; i < 3; i++) {
      final ringProgress = (progress + (i / 3.0)) % 1.0;
      final currentRadius = maxRadius * ringProgress;
      final opacity = (1.0 - ringProgress) * 0.30;

      final paint = Paint()
        ..color = waveColor.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;

      canvas.drawCircle(center, currentRadius, paint);
    }

    // Static outer boundary orbit line
    final boundaryPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, maxRadius * 0.8, boundaryPaint);
  }

  @override
  bool shouldRepaint(_RadarWavePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isReceiving != isReceiving;
}
