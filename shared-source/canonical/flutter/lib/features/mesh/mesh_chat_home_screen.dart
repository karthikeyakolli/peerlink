import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/mesh_chat_service.dart';
import '../../core/permission_preflight.dart';
import 'mesh_conversation_screen.dart';
import 'mesh_nearby_peers_screen.dart';
import 'mesh_radar_screen.dart';
import 'mesh_settings_screen.dart';

/// PeerLink Mesh Chat Home: unified inbox for PeerLink Native Mesh & Bitchat-compatible peers.
class MeshChatHomeScreen extends StatefulWidget {
  const MeshChatHomeScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const MeshChatHomeScreen()),
    );
  }

  @override
  State<MeshChatHomeScreen> createState() => _MeshChatHomeScreenState();
}

class _MeshChatHomeScreenState extends State<MeshChatHomeScreen> {
  final _service = MeshChatService.instance;
  String _filter = 'all'; // all, peerlink, bitchat
  MeshStatus _status = MeshChatService.instance.currentStatus;
  List<MeshConversation> _conversations = MeshChatService.instance.currentConversations;
  StreamSubscription<MeshStatus>? _statusSub;
  StreamSubscription<List<MeshConversation>>? _convSub;

  @override
  void initState() {
    super.initState();
    _statusSub = _service.statusStream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
    _convSub = _service.conversationsStream.listen((list) {
      if (mounted) setState(() => _conversations = list);
    });
    _service.refreshAll();
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _convSub?.cancel();
    super.dispose();
  }

  List<MeshConversation> get _filteredConversations {
    if (_filter == 'peerlink') {
      return _conversations
          .where((c) => c.protocol == MeshProtocolFamily.peerlinkNative)
          .toList();
    }
    if (_filter == 'bitchat') {
      return _conversations
          .where((c) => c.protocol == MeshProtocolFamily.bitchatCompat)
          .toList();
    }
    return _conversations;
  }

  @override
  Widget build(BuildContext context) {
    final convs = _filteredConversations;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Mesh Chat', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Mesh Radar',
            icon: const Icon(Icons.radar_rounded),
            onPressed: () => MeshRadarScreen.open(context),
          ),
          IconButton(
            tooltip: 'Nearby Peers',
            icon: const Icon(Icons.bluetooth_searching_rounded),
            onPressed: () => MeshNearbyPeersScreen.open(context),
          ),
          IconButton(
            tooltip: 'Mesh Settings',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => MeshSettingsScreen.open(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _service.refreshAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildStatusCard(),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildFilterChip('all', 'All'),
                const SizedBox(width: 8),
                _buildFilterChip('peerlink', 'PeerLink'),
                const SizedBox(width: 8),
                _buildFilterChip('bitchat', 'Bitchat'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildPublicChannelButton(
                    title: 'PeerLink Mesh',
                    subtitle: 'Native public',
                    color: const Color(0xFF1D4ED8),
                    icon: Icons.hub_rounded,
                    onTap: () => MeshConversationScreen.open(
                      context,
                      conversationId: 'peerlink:public',
                      title: 'PeerLink Public Mesh',
                      peerId: '',
                      protocol: MeshProtocolFamily.peerlinkNative,
                      isPublic: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildPublicChannelButton(
                    title: 'Bitchat Mesh',
                    subtitle: 'Interop public',
                    color: const Color(0xFF0F766E),
                    icon: Icons.podcasts_rounded,
                    onTap: () => MeshConversationScreen.open(
                      context,
                      conversationId: 'bitchat:public',
                      title: 'Bitchat Public Mesh',
                      peerId: '',
                      protocol: MeshProtocolFamily.bitchatCompat,
                      isPublic: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Conversations',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF64748B)),
            ),
            const SizedBox(height: 8),
            if (convs.isEmpty)
              _buildEmptyState()
            else
              ...convs.map(_buildConversationTile),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    final active = _status.isRunning;
    final statusText = switch (_status.state) {
      'running' => 'Mesh active · ${_status.discoveredPeerCount} nearby · ${_status.connectedPeerCount} connected',
      'bluetooth_off' => 'Bluetooth is turned off',
      'permission_denied' => 'Bluetooth permissions required',
      'unsupported' => 'BLE mesh available on Android devices',
      _ => 'Mesh stopped — tap Start to discover peers',
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EAF1)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: active ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
              shape: BoxShape.circle,
            ),
            child: Icon(
              active ? Icons.bluetooth_connected_rounded : Icons.bluetooth_disabled_rounded,
              color: active ? const Color(0xFF059669) : const Color(0xFF64748B),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  active ? 'Dual-Protocol BLE Mesh' : 'Offline Mesh Chat',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
          if (_service.isSupported)
            FilledButton(
              onPressed: () async {
                if (active) {
                  await _service.stopMesh();
                  return;
                }
                final ok = await PermissionPreflight.ensureForBluetoothChat(context);
                if (ok) {
                  await _service.startMesh();
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: active ? const Color(0xFFDC2626) : const Color(0xFF1D4ED8),
                visualDensity: VisualDensity.compact,
                shape: const StadiumBorder(),
              ),
              child: Text(active ? 'Stop' : 'Start'),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String id, String label) {
    final selected = _filter == id;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = id),
      selectedColor: const Color(0xFFECF2FC),
      side: BorderSide(color: selected ? const Color(0xFF2B66BD) : const Color(0xFFE2E8F0)),
    );
  }

  Widget _buildPublicChannelButton({
    required String title,
    required String subtitle,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5EAF1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            Text(subtitle, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
          ],
        ),
      ),
    );
  }

  Widget _buildConversationTile(MeshConversation c) {
    final isBitchat = c.protocol == MeshProtocolFamily.bitchatCompat;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE5EAF1)),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isBitchat ? const Color(0xFFCCFBF1) : const Color(0xFFDBEAFE),
          child: Icon(
            c.isPublic ? Icons.public_rounded : Icons.person_rounded,
            color: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
            size: 20,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isBitchat ? const Color(0xFFCCFBF1) : const Color(0xFFDBEAFE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                c.protocol.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          c.lastMessagePreview,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: c.unreadCount > 0
            ? CircleAvatar(
                radius: 10,
                backgroundColor: const Color(0xFF1D4ED8),
                child: Text('${c.unreadCount}', style: const TextStyle(fontSize: 10, color: Colors.white)),
              )
            : null,
        onTap: () => MeshConversationScreen.open(
          context,
          conversationId: c.conversationId,
          title: c.title,
          peerId: c.peerId,
          protocol: c.protocol,
          isPublic: c.isPublic,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EAF1)),
      ),
      child: Column(
        children: [
          const Icon(Icons.forum_outlined, size: 36, color: Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          const Text('No mesh conversations yet', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text(
            'Start the mesh or open Nearby Peers to connect with PeerLink or Bitchat devices.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => MeshNearbyPeersScreen.open(context),
            icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
            label: const Text('Find Nearby Peers'),
          ),
        ],
      ),
    );
  }
}
