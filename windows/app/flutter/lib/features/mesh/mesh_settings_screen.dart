import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/mesh_chat_service.dart';
import '../../platform/desktop_shell_bridge.dart';
import '../../platform/platform_capabilities.dart';

/// Mesh Chat Settings & Identity Diagnostics.
class MeshSettingsScreen extends StatefulWidget {
  const MeshSettingsScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MeshSettingsScreen()),
    );
  }

  @override
  State<MeshSettingsScreen> createState() => _MeshSettingsScreenState();
}

class _MeshSettingsScreenState extends State<MeshSettingsScreen> {
  final _service = MeshChatService.instance;
  MeshStatus _status = MeshChatService.instance.currentStatus;
  StreamSubscription<MeshStatus>? _sub;
  bool _batteryExempt = false;
  bool _runAtStartup = false;
  bool _explorerMenu = false;

  @override
  void initState() {
    super.initState();
    _sub = _service.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _service.getStatus();
    _checkBatteryExemption();
    _loadWindowsDesktopSettings();
  }

  Future<void> _loadWindowsDesktopSettings() async {
    if (!PlatformCapabilities.isWindows) return;
    final startup = await DesktopShellBridge.instance.isRunAtStartupEnabled();
    final ctx = await DesktopShellBridge.instance.isExplorerContextMenuEnabled();
    if (mounted) {
      setState(() {
        _runAtStartup = startup;
        _explorerMenu = ctx;
      });
    }
  }

  Future<void> _checkBatteryExemption() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      final exempt = await const MethodChannel('org.peerlink/chat_deeplink')
          .invokeMethod<bool>('isIgnoringBatteryOptimizations');
      if (mounted) setState(() => _batteryExempt = exempt == true);
    } catch (_) {}
  }

  Future<void> _requestBatteryExemption() async {
    if (!PlatformCapabilities.isAndroid) return;
    try {
      await const MethodChannel('org.peerlink/chat_deeplink')
          .invokeMethod<bool>('requestIgnoreBatteryOptimizations');
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await _checkBatteryExemption();
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Mesh Settings', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!PlatformCapabilities.isAndroid) ...[
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFBFDBFE)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: Color(0xFF1D4ED8), size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Windows uses native Wi-Fi LAN, PeerRoom Watch, and Bluetooth Classic RFCOMM chat. Multi-hop BLE Mesh GATT & Bitchat interop currently require Android.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF1E3A8A)),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (PlatformCapabilities.isWindows) ...[
            _sectionCard([
              SwitchListTile(
                title: const Text('Run at Windows Startup'),
                subtitle: const Text('Keep PeerLink ready in the system tray on sign-in'),
                value: _runAtStartup,
                onChanged: (v) async {
                  final ok = await DesktopShellBridge.instance.setRunAtStartupEnabled(v);
                  if (mounted && ok) setState(() => _runAtStartup = v);
                },
              ),
              SwitchListTile(
                title: const Text('Explorer "Send with PeerLink"'),
                subtitle: const Text('Add right-click menu entry for any file in Windows Explorer'),
                value: _explorerMenu,
                onChanged: (v) async {
                  final ok = await DesktopShellBridge.instance.setExplorerContextMenuEnabled(v);
                  if (mounted && ok) setState(() => _explorerMenu = v);
                },
              ),
              const ListTile(
                leading: Icon(Icons.keyboard_rounded, color: Color(0xFF1D4ED8)),
                title: Text('Global Quick-Send Hotkey'),
                subtitle: Text('Press Ctrl + Shift + S anytime to open Quick-Send'),
              ),
              const ListTile(
                leading: Icon(Icons.minimize_rounded, color: Color(0xFF059669)),
                title: Text('Minimize to Tray on Close'),
                subtitle: Text('Closing the window keeps PeerLink running in the tray (use tray Exit to quit)'),
              ),
              ListTile(
                leading: const Icon(Icons.security_rounded, color: Color(0xFF0F766E)),
                title: const Text('Windows Firewall & Private LAN'),
                subtitle: const Text('Open network settings to allow PeerRoom (45821/45822) on Private Wi-Fi'),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                onTap: () => DesktopShellBridge.instance.openFirewallSettings(),
              ),
            ]),
            const SizedBox(height: 12),
          ],
          _sectionCard([
            SwitchListTile(
              title: const Text('BLE Mesh Active'),
              subtitle: Text('State: ${_status.state}'),
              value: _status.isRunning,
              onChanged: _service.isSupported
                  ? (v) => v ? _service.startMesh() : _service.stopMesh()
                  : null,
            ),
            SwitchListTile(
              title: const Text('Device Visibility'),
              subtitle: const Text('Advertise BLE mesh service to nearby devices'),
              value: _status.isVisible,
              onChanged: _service.isSupported ? (v) => _service.setVisibility(v) : null,
            ),
            SwitchListTile(
              title: const Text('Multi-Hop Relay'),
              subtitle: const Text('Forward opaque TTL packets for nearby peers'),
              value: _status.isRelayEnabled,
              onChanged: _service.isSupported ? (v) => _service.setRelayEnabled(v) : null,
            ),
            SwitchListTile(
              title: const Text('Bitchat Interoperability'),
              subtitle: const Text('Host Profile A GATT (F47B5E2D-…) & Noise XX'),
              value: _status.isBitchatInteropEnabled,
              onChanged: _service.isSupported
                  ? (v) => _service.setBitchatInteropEnabled(v)
                  : null,
            ),
            if (PlatformCapabilities.isAndroid)
              ListTile(
                key: const Key('mesh_battery_exemption_tile'),
                leading: Icon(
                  _batteryExempt
                      ? Icons.battery_charging_full_rounded
                      : Icons.battery_saver_rounded,
                  color: _batteryExempt
                      ? const Color(0xFF059669)
                      : const Color(0xFF1D4ED8),
                ),
                title: const Text('Keep messages active in background'),
                subtitle: Text(
                  _batteryExempt
                      ? 'Battery optimization disabled for reliable real-time notifications'
                      : 'Prevents Android / HyperOS from freezing Bluetooth notifications',
                ),
                trailing: _batteryExempt
                    ? const Icon(Icons.check_circle_rounded, color: Color(0xFF059669))
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _batteryExempt ? null : _requestBatteryExemption,
              ),
          ]),
          const SizedBox(height: 12),
          _sectionCard([
            ListTile(
              title: const Text('Local Display Name'),
              subtitle: Text(_status.localDisplayName.isEmpty ? 'Unavailable' : _status.localDisplayName),
            ),
            ListTile(
              title: const Text('Bitchat Wire Peer ID (8-byte SHA-256)'),
              subtitle: Text(
                _status.bitchatPeerId.isEmpty ? 'Starts on Android runtime' : _status.bitchatPeerId,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ),
            ListTile(
              title: const Text('Noise Static Fingerprint'),
              subtitle: Text(
                _status.noiseFingerprint.isEmpty ? 'Starts on Android runtime' : _status.noiseFingerprint,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ),
            ListTile(
              title: const Text('Pending Outbox Queue'),
              subtitle: Text('${_status.outboxCount} message(s) waiting for delivery'),
            ),
          ]),
        ],
      ),
    );
  }

  Widget _sectionCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EAF1)),
      ),
      child: Column(children: children),
    );
  }
}
