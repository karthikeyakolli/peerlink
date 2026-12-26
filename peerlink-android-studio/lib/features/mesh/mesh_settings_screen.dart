import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/mesh_chat_service.dart';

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

  @override
  void initState() {
    super.initState();
    _sub = _service.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _service.getStatus();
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
