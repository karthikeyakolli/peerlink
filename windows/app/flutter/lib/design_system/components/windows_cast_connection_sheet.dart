import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../platform/desktop_shell_bridge.dart';

/// Windows-native Connection, Parallel Transfer, and Screen Cast panel.
/// Displays real Win32 adapter states (USB, Wi-Fi, Hotspot, BT PAN, Internet),
/// recommended parallel stream count, token-protected LAN screen casting, and
/// 1-tap `ms-settings:` launchers (Miracast, Project, Nearby Sharing, Hotspot).
class WindowsCastConnectionSheet extends StatefulWidget {
  const WindowsCastConnectionSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const WindowsCastConnectionSheet(),
    );
  }

  @override
  State<WindowsCastConnectionSheet> createState() =>
      _WindowsCastConnectionSheetState();
}

class _WindowsCastConnectionSheetState
    extends State<WindowsCastConnectionSheet> {
  bool _loading = true;
  List<WindowsNetworkAdapter> _adapters = const [];
  Map<String, bool> _hardware = const {};
  String _networkCategory = 'unknown';
  WindowsScreenCastStatus _cast = const WindowsScreenCastStatus();

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final adapters = await DesktopShellBridge.instance.getNetworkAdapters();
      final state = await DesktopShellBridge.instance.getHardwareState();
      final cast = await DesktopShellBridge.instance.getScreenCastStatus();
      if (!mounted) return;
      setState(() {
        _adapters = adapters;
        _hardware = state?['hardware'] ?? const {};
        _networkCategory = DesktopShellBridge.instance.lastNetworkCategory;
        _cast = cast;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _toggleCast() async {
    if (_cast.running) {
      await DesktopShellBridge.instance.stopScreenCast();
      if (!mounted) return;
      setState(() => _cast = const WindowsScreenCastStatus());
    } else {
      final status = await DesktopShellBridge.instance.startScreenCast();
      if (!mounted) return;
      setState(() => _cast = status);
    }
  }

  Widget _pill(String label, bool active, IconData icon) {
    final bg = active ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9);
    final fg = active ? const Color(0xFF047857) : const Color(0xFF64748B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active ? const Color(0xFFA7F3D0) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  Widget _networkCategoryBadge(String category) {
    final isPublic = category == 'public';
    final bg = isPublic ? const Color(0xFFFFFBEB) : const Color(0xFFECFDF5);
    final border = isPublic ? const Color(0xFFFDE68A) : const Color(0xFFA7F3D0);
    final fg = isPublic ? const Color(0xFFB45309) : const Color(0xFF047857);
    final label = isPublic ? 'Public' : 'Private';
    final icon = isPublic ? Icons.public_rounded : Icons.lock_outline_rounded;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final best = _adapters.isNotEmpty ? _adapters.first : null;
    final streams = best?.recommendedStreamCount ?? 2;
    final hasInternet = _hardware['hasInternet'] == true;
    final hasWifi = _hardware['wifiEnabled'] == true;
    final hasUsb = _hardware['usbEnabled'] == true;
    final hasHotspot = _hardware['hotspotEnabled'] == true;
    final hasBtPan = _hardware['bluetoothPanEnabled'] == true;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Cast & Fast Link',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _pill('USB', hasUsb, Icons.usb_rounded),
                    _pill('Wi-Fi', hasWifi, Icons.wifi_rounded),
                    _pill('Hotspot', hasHotspot, Icons.wifi_tethering_rounded),
                    _pill('BT PAN', hasBtPan, Icons.bluetooth_connected_rounded),
                    _pill('Internet', hasInternet, Icons.public_rounded),
                    _pill('${streams}x Parallel', true, Icons.bolt_rounded),
                    if (_networkCategory == 'public' || _networkCategory == 'private')
                      _networkCategoryBadge(_networkCategory),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'LAN Screen Cast',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: const Text(
                              'HTTP',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF64748B),
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _cast.running
                            ? '${_cast.activeViewers} viewing · ${_cast.url}'
                            : 'Browser stream on Wi-Fi',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      if (_cast.lastError != null && _cast.lastError!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          _cast.lastError!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFDC2626),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      if (_cast.running && _cast.url.isNotEmpty) ...[
                        Center(
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: QrImageView(
                              data: _cast.url,
                              size: 136,
                              backgroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                      Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: _toggleCast,
                            icon: Icon(
                              _cast.running
                                  ? Icons.stop_rounded
                                  : Icons.cast_rounded,
                              size: 18,
                            ),
                            label: Text(_cast.running ? 'Stop Cast' : 'Start Cast'),
                          ),
                          if (_cast.running && _cast.url.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: _cast.url));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Cast link copied')),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('Copy URL'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.connected_tv_rounded, size: 16),
                      label: const Text('Wireless Display'),
                      onPressed: () =>
                          DesktopShellBridge.instance.openSettingsPage('cast'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.present_to_all_rounded, size: 16),
                      label: const Text('Project to PC'),
                      onPressed: () => DesktopShellBridge.instance
                          .openSettingsPage('projection'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.share_rounded, size: 16),
                      label: const Text('Nearby Share'),
                      onPressed: () =>
                          DesktopShellBridge.instance.openSettingsPage('nearby'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.wifi_tethering_rounded, size: 16),
                      label: const Text('Hotspot'),
                      onPressed: () =>
                          DesktopShellBridge.instance.openSettingsPage('hotspot'),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.security_rounded, size: 16),
                      label: const Text('Allow Firewall'),
                      onPressed: () async {
                        final ok = await DesktopShellBridge.instance
                            .runFirewallHelper();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok ? 'Firewall prompt opened' : 'Helper not found',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.bluetooth_rounded, size: 16),
                      label: const Text('BT Tether'),
                      onPressed: () => DesktopShellBridge.instance
                          .openSettingsPage('bttether'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
