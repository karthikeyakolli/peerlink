import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/mesh_chat_service.dart';
import 'mesh_conversation_screen.dart';

/// Displays only real BLE-discovered PeerLink Native and Bitchat-compatible peers.
class MeshNearbyPeersScreen extends StatefulWidget {
  const MeshNearbyPeersScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MeshNearbyPeersScreen()),
    );
  }

  @override
  State<MeshNearbyPeersScreen> createState() => _MeshNearbyPeersScreenState();
}

class _MeshNearbyPeersScreenState extends State<MeshNearbyPeersScreen> {
  final _service = MeshChatService.instance;
  List<MeshPeerRecord> _peers = MeshChatService.instance.currentPeers;
  StreamSubscription<List<MeshPeerRecord>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _service.peersStream.listen((list) {
      if (mounted) setState(() => _peers = list);
    });
    _service.refreshAll();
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
        title: const Text('Nearby Mesh Peers', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Refresh peers',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _service.refreshAll,
          ),
        ],
      ),
      body: _peers.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bluetooth_searching_rounded, size: 42, color: Color(0xFF94A3B8)),
                    SizedBox(height: 10),
                    Text('No nearby mesh peers detected', style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text(
                      'Start Mesh Chat on two Android devices within BLE range. Only real discovered devices appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _peers.length,
              itemBuilder: (_, i) => _buildPeerCard(_peers[i]),
            ),
    );
  }

  Widget _buildPeerCard(MeshPeerRecord p) {
    final isBitchat = p.protocol == MeshProtocolFamily.bitchatCompat;
    final trustLabel = p.isVerified
        ? 'Fingerprint verified'
        : p.isAuthenticated
            ? 'Authenticated (unverified)'
            : p.isConnected
                ? 'Connected (not authenticated)'
                : 'Discovered only';
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF1)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: isBitchat ? const Color(0xFFCCFBF1) : const Color(0xFFDBEAFE),
                  child: Icon(
                    Icons.devices_other_rounded,
                    color: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        '${p.protocol.label} · ${p.signalLabel} (${p.rssi} dBm) · $trustLabel',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (p.noiseFingerprint != null && p.noiseFingerprint!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Fingerprint: ${p.noiseFingerprint}',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Color(0xFF475569)),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () async {
                    if (!p.isConnected) {
                      await _service.connectPeer(p.address);
                      await Future<void>.delayed(const Duration(milliseconds: 500));
                    }
                    if (isBitchat && !p.isAuthenticated) {
                      await _service.startNoiseHandshake(p.id);
                    }
                    if (!context.mounted) return;
                    MeshConversationScreen.open(
                      context,
                      conversationId: '${p.protocol.wireName.toLowerCase()}:${p.id}',
                      title: p.name,
                      peerId: p.id,
                      protocol: p.protocol,
                      isPublic: false,
                    );
                  },
                  icon: Icon(p.isConnected ? Icons.chat_rounded : Icons.bolt_rounded, size: 16),
                  style: FilledButton.styleFrom(
                    backgroundColor: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
                  ),
                  label: Text(p.isConnected ? 'Open Chat' : 'Connect & Chat'),
                ),
                if (p.isConnected)
                  OutlinedButton(
                    onPressed: () => _service.disconnectPeer(p.address),
                    child: const Text('Disconnect'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
