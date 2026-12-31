import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/bluetooth_chat_history_service.dart';
import '../../core/bluetooth_service.dart';
import '../../core/error_message_simplifier.dart';
import '../../core/mesh_chat_service.dart';
import '../../platform/desktop_shell_bridge.dart';
import '../../core/permission_preflight.dart';
import '../../design_system/components/bluetooth_calling_modal.dart';
import '../../design_system/components/local_walkie_talkie_sheet.dart';
import '../../design_system/components/peer_room_sheet.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/windows_file_dialog.dart';
import 'mesh_conversation_screen.dart';
import 'mesh_radar_screen.dart';
import 'mesh_settings_screen.dart';
import '../share/file_transfer_progress_screen.dart';

/// Unified contact model combining BLE Mesh (PeerLink + Bitchat) and
/// phone/laptop Bluetooth devices into one clean WhatsApp-style chat list.
class UnifiedChatContact {
  final String id;
  final String name;
  final String subtitle;
  final bool isOnline;
  final bool isMesh;
  final bool isBitchat;
  final String? btAddress;
  final MeshProtocolFamily? meshProtocol;
  final int unreadCount;

  const UnifiedChatContact({
    required this.id,
    required this.name,
    required this.subtitle,
    this.isOnline = false,
    this.isMesh = false,
    this.isBitchat = false,
    this.btAddress,
    this.meshProtocol,
    this.unreadCount = 0,
  });
}

/// WhatsApp-style unified hub combining Mesh Chat, Bitchat Interop,
/// Bluetooth Chat, Bluetooth Voice Calls, and File Sharing in one place.
///
/// Zero manual protocol switching: tap any phone/laptop to chat, call, or send files.
/// Audio accessories (earbuds, speakers, watches) are automatically filtered out.
class UnifiedChatHubScreen extends StatefulWidget {
  const UnifiedChatHubScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UnifiedChatHubScreen()),
    );
  }

  @override
  State<UnifiedChatHubScreen> createState() => _UnifiedChatHubScreenState();
}

class _UnifiedChatHubScreenState extends State<UnifiedChatHubScreen> {
  final _mesh = MeshChatService.instance;
  final _bt = BluetoothService.instance;
  final _searchCtrl = TextEditingController();

  List<MeshPeerRecord> _meshPeers = MeshChatService.instance.currentPeers;
  List<MeshConversation> _meshConvs = MeshChatService.instance.currentConversations;
  List<BluetoothDeviceRecord> _btDevices = BluetoothService.instance.discoveredDevices;
  MeshStatus _meshStatus = MeshChatService.instance.currentStatus;
  String _query = '';

  StreamSubscription<List<MeshPeerRecord>>? _peersSub;
  StreamSubscription<List<MeshConversation>>? _convsSub;
  StreamSubscription<List<BluetoothDeviceRecord>>? _btSub;
  StreamSubscription<MeshStatus>? _statusSub;

  @override
  void initState() {
    super.initState();
    _peersSub = _mesh.peersStream.listen((v) {
      if (mounted) setState(() => _meshPeers = v);
    });
    _convsSub = _mesh.conversationsStream.listen((v) {
      if (mounted) setState(() => _meshConvs = v);
    });
    _btSub = _bt.discoveredDevicesStream.listen((v) {
      if (mounted) setState(() => _btDevices = v);
    });
    _statusSub = _mesh.statusStream.listen((v) {
      if (mounted) setState(() => _meshStatus = v);
    });
    _autoStartAndRefresh();
  }

  Future<void> _autoStartAndRefresh() async {
    await _mesh.refreshAll();
    if (!mounted) return;
    if (_mesh.isSupported) {
      final ok = await PermissionPreflight.ensureForBluetoothChat(context);
      if (!ok || !mounted) return;
      if (!_mesh.currentStatus.isRunning && _mesh.currentStatus.isBluetoothEnabled) {
        await _mesh.startMesh();
      }
      // Always start RFCOMM server so incoming private chats & calls arrive immediately
      await _bt.startAdvertising();
      await _bt.startScan();
    }
  }

  @override
  void dispose() {
    _peersSub?.cancel();
    _convsSub?.cancel();
    _btSub?.cancel();
    _statusSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<UnifiedChatContact> _buildContacts() {
    final map = <String, UnifiedChatContact>{};

    // 1. Real BLE Mesh peers (PeerLink Native + Bitchat)
    for (final p in _meshPeers) {
      final key = p.name.toLowerCase();
      final matchingConv = _meshConvs.where((c) => c.peerId == p.id).toList();
      final unread = matchingConv.isNotEmpty ? matchingConv.first.unreadCount : 0;
      map[key] = UnifiedChatContact(
        id: p.id,
        name: p.name,
        subtitle: matchingConv.isNotEmpty && matchingConv.first.lastMessagePreview.isNotEmpty
            ? matchingConv.first.lastMessagePreview
            : p.isConnected
                ? 'Connected · Nearby Mesh'
                : p.isAuthenticated
                    ? 'Encrypted · Ready'
                    : 'Nearby · Tap to connect',
        isOnline: p.isConnected,
        isMesh: true,
        isBitchat: p.protocol == MeshProtocolFamily.bitchatCompat,
        btAddress: p.address,
        meshProtocol: p.protocol,
        unreadCount: unread,
      );
    }

    // 2. Real phone & laptop Bluetooth devices (strictly excluding earbuds/speakers/wearables)
    for (final d in _btDevices) {
      if (!BluetoothService.isChatCapableDeviceName(d.name)) continue;
      final key = d.name.toLowerCase();
      if (map.containsKey(key)) {
        // Preserve the real Classic BT paired MAC address instead of letting a
        // rotated BLE random private address shadow it!
        final existing = map[key]!;
        if (d.isPaired || existing.btAddress == null || existing.btAddress!.isEmpty) {
          map[key] = UnifiedChatContact(
            id: existing.id,
            name: existing.name,
            subtitle: existing.subtitle,
            isOnline: existing.isOnline || d.isPaired,
            isMesh: existing.isMesh,
            isBitchat: existing.isBitchat,
            btAddress: d.id,
            meshProtocol: existing.meshProtocol,
            unreadCount: existing.unreadCount,
          );
        }
        continue;
      }
      map[key] = UnifiedChatContact(
        id: d.id,
        name: d.name,
        subtitle: d.isPaired ? 'Paired · Chat, Call & Share' : 'Nearby · Tap to chat',
        isOnline: d.isPaired,
        isMesh: false,
        btAddress: d.id,
      );
    }

    // 3. Apply search query
    final q = _query.trim().toLowerCase();
    final list = map.values.where((c) {
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q);
    }).toList();

    // Sort: online/connected first, then alphabetical
    list.sort((a, b) {
      if (a.isOnline != b.isOnline) return a.isOnline ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  void _openContact(UnifiedChatContact c) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UnifiedConversationScreen(contact: c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final contacts = _buildContacts();
    final meshOnline = _meshStatus.isRunning;
    final connectedCount = contacts.where((c) => c.isOnline).length;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chats', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22)),
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: meshOnline ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  meshOnline
                      ? 'Mesh active · $connectedCount connected'
                      : (_meshStatus.state == 'bluetooth_off'
                          ? 'Turn on Bluetooth to chat'
                          : 'Offline chat ready'),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Nearby Radar',
            icon: const Icon(Icons.radar_rounded),
            onPressed: () => MeshRadarScreen.open(context),
          ),
          IconButton(
            tooltip: 'Mesh Settings',
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => MeshSettingsScreen.open(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _autoStartAndRefresh,
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Search phones & laptops…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            // Pinned public mesh rooms (clean single rows like pinned WhatsApp groups)
            _buildPinnedGroupRow(
              title: 'Nearby Public Chat',
              subtitle: 'Broadcast to nearby PeerLink devices',
              icon: Icons.public_rounded,
              color: const Color(0xFF1D4ED8),
              onTap: () => MeshConversationScreen.open(
                context,
                conversationId: 'peerlink:public',
                title: 'Nearby Public Chat',
                peerId: '',
                protocol: MeshProtocolFamily.peerlinkNative,
                isPublic: true,
              ),
            ),
            _buildPinnedGroupRow(
              title: 'Bitchat Public Mesh',
              subtitle: 'Interoperable with Bitchat app users',
              icon: Icons.podcasts_rounded,
              color: const Color(0xFF0F766E),
              onTap: () => MeshConversationScreen.open(
                context,
                conversationId: 'bitchat:public',
                title: 'Bitchat Public Mesh',
                peerId: '',
                protocol: MeshProtocolFamily.bitchatCompat,
                isPublic: true,
              ),
            ),
            const Divider(height: 1, indent: 72, color: Color(0xFFF1F5F9)),
            if (contacts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    const Icon(Icons.devices_rounded, size: 42, color: Color(0xFFCBD5E1)),
                    const SizedBox(height: 12),
                    const Text(
                      'No nearby phones or laptops yet',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Turn on Bluetooth on both devices. Earbuds and speakers are automatically hidden.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _autoStartAndRefresh,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Scan Nearby Devices'),
                    ),
                  ],
                ),
              )
            else
              ...contacts.map(_buildContactRow),
          ],
        ),
      ),
    );
  }

  Widget _buildPinnedGroupRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: CircleAvatar(
        radius: 23,
        backgroundColor: color.withValues(alpha: 0.12),
        child: Icon(icon, color: color, size: 22),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
      trailing: const Icon(Icons.push_pin_outlined, size: 16, color: Color(0xFF94A3B8)),
      onTap: onTap,
    );
  }

  Widget _buildContactRow(UnifiedChatContact c) {
    final accent = c.isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8);
    final isLaptop = c.name.toLowerCase().contains('laptop') ||
        c.name.toLowerCase().contains('desktop') ||
        c.name.toLowerCase().contains('pc');
    return ListTile(
      leading: Stack(
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: accent.withValues(alpha: 0.12),
            child: Icon(
              isLaptop ? Icons.laptop_rounded : Icons.smartphone_rounded,
              color: accent,
              size: 22,
            ),
          ),
          if (c.isOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
      title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      subtitle: Text(c.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${c.unreadCount}',
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          IconButton(
            tooltip: 'Voice Call',
            icon: Icon(Icons.call_outlined, color: accent, size: 21),
            onPressed: () {
              BluetoothCallingModal.show(
                context,
                peerId: c.btAddress ?? c.id,
                peerName: c.name,
                isIncoming: false,
              );
            },
          ),
        ],
      ),
      onTap: () => _openContact(c),
    );
  }
}

/// Unified WhatsApp-style conversation screen combining text chat,
/// one-tap voice calling, and file attachment sharing seamlessly.
class UnifiedConversationScreen extends StatefulWidget {
  final UnifiedChatContact contact;

  const UnifiedConversationScreen({super.key, required this.contact});

  @override
  State<UnifiedConversationScreen> createState() => _UnifiedConversationScreenState();
}

class _UnifiedConversationScreenState extends State<UnifiedConversationScreen> {
  final _mesh = MeshChatService.instance;
  final _bt = BluetoothService.instance;
  final _history = BluetoothChatHistoryService.instance;
  final _ctrl = TextEditingController();
  final List<_ChatLine> _lines = [];
  bool _connecting = false;
  String _statusLabel = 'Connecting…';
  String? _errorBanner;
  StreamSubscription<BluetoothPayloadRecord>? _btMsgSub;
  StreamSubscription<String>? _meshMsgSub;

  String get _historyKey => widget.contact.name.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _loadSavedLocalHistory();
    _btMsgSub = _bt.incomingPayloadStream.listen((p) {
      if (!mounted) return;
      if (p.senderDeviceId == (widget.contact.btAddress ?? widget.contact.id) ||
          p.senderName.toLowerCase() == widget.contact.name.toLowerCase()) {
        // Handle silent delivery ACK frames (e.g. "ACK:<msgId>")
        if (p.text.startsWith('ACK:')) {
          final ackId = p.text.substring(4).trim();
          if (ackId.isNotEmpty) {
            setState(() => _updateLineStatusById(ackId, 'DELIVERED'));
            unawaited(_history.updateMessageStatus(_historyKey, ackId, 'DELIVERED'));
          }
          return;
        }
        final msgId = 'in_${DateTime.now().microsecondsSinceEpoch}';
        String? attachmentName = (p.fileName != null && p.fileName!.trim().isNotEmpty)
            ? p.fileName!.trim()
            : null;
        if (attachmentName == null && p.text.startsWith('📎 ')) {
          final derived = p.text.substring('📎 '.length).trim();
          if (derived.isNotEmpty) {
            attachmentName = derived;
          }
        }
        final attachmentSize =
            (attachmentName != null && p.sizeBytes > 0) ? p.sizeBytes : null;
        setState(() {
          _lines.add(_ChatLine(
            id: msgId,
            text: p.text,
            isMe: false,
            status: 'Received',
            timestamp: p.timestamp,
            attachmentName: attachmentName,
            attachmentSizeBytes: attachmentSize,
          ));
        });
        unawaited(_history.appendMessage(SavedChatMessage(
          id: msgId,
          peerKey: _historyKey,
          peerName: widget.contact.name,
          text: p.text,
          isMe: false,
          status: 'Received',
          timestamp: p.timestamp,
          attachmentName: attachmentName,
          attachmentSizeBytes: attachmentSize,
        )));
      }
    });
    _meshMsgSub = _mesh.messageUpdatedStream.listen((_) {
      _loadMeshHistory();
      final proto = widget.contact.meshProtocol ?? MeshProtocolFamily.peerlinkNative;
      _mesh.markConversationRead('${proto.wireName.toLowerCase()}:${widget.contact.id}');
    });
    _autoConnect();
  }

  Future<void> _loadSavedLocalHistory() async {
    await _history.ensureLoaded();
    final saved = _history.getMessages(_historyKey);
    if (!mounted || saved.isEmpty) return;
    setState(() {
      for (final m in saved) {
        final exists = _lines.any((l) =>
            l.isMe == m.isMe &&
            l.text == m.text &&
            (l.timestamp.millisecondsSinceEpoch - m.timestamp.millisecondsSinceEpoch).abs() < 2000);
        if (!exists) {
          _lines.add(_ChatLine(
            id: m.id,
            text: m.text,
            isMe: m.isMe,
            status: m.status,
            timestamp: m.timestamp,
            attachmentName: m.attachmentName,
            attachmentSizeBytes: m.attachmentSizeBytes,
            localPath: m.localPath,
          ));
        }
      }
      _lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    });
  }

  Future<void> _autoConnect() async {
    setState(() {
      _connecting = true;
      _errorBanner = null;
    });
    final addr = widget.contact.btAddress ?? widget.contact.id;
    try {
      // Always keep BT RFCOMM ready as a reliable fallback alongside BLE Mesh
      if (_bt.isBluetoothSupported) {
        unawaited(_bt.startAdvertising());
      }
      if (widget.contact.isMesh && widget.contact.btAddress != null) {
        final meshOk = await _mesh.connectPeer(widget.contact.btAddress!);
        if (widget.contact.isBitchat && meshOk) {
          await _mesh.startNoiseHandshake(widget.contact.id);
        }
        await _loadMeshHistory();
        // Also pre-connect RFCOMM in background so private messages always go through
        final btOk = await _bt.connectToPeer(addr, peerName: widget.contact.name);
        if (mounted) {
          setState(() {
            _connecting = false;
            if (btOk) {
              _statusLabel = 'Connected · Ready to chat';
            } else if (meshOk) {
              _statusLabel = widget.contact.isBitchat
                  ? 'Connected · Encrypted Mesh'
                  : 'Connected · BLE Mesh';
            } else {
              _statusLabel = 'Tap Send to connect automatically';
            }
          });
        }
      } else {
        final ok = await _bt.connectToPeer(addr, peerName: widget.contact.name);
        if (mounted) {
          setState(() {
            _connecting = false;
            _statusLabel = ok ? 'Connected · Bluetooth' : 'Tap Send to connect automatically';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _connecting = false;
          _statusLabel = 'Tap Send to connect automatically';
        });
      }
    }
  }

  Future<void> _loadMeshHistory() async {
    final proto = widget.contact.meshProtocol ?? MeshProtocolFamily.peerlinkNative;
    final convId = '${proto.wireName.toLowerCase()}:${widget.contact.id}';
    final msgs = await _mesh.getMessages(convId);
    if (!mounted || msgs.isEmpty) return;
    setState(() {
      // Merge instead of clearing so pasted/in-flight/BT messages never vanish!
      for (final m in msgs) {
        final exists = _lines.any((l) =>
            l.isMe == m.isOutgoing &&
            l.text == m.text &&
            (l.timestamp.millisecondsSinceEpoch - m.timestampMs).abs() < 3000);
        if (!exists) {
          _lines.add(_ChatLine(
            text: m.text,
            isMe: m.isOutgoing,
            status: m.isOutgoing ? m.deliveryState : 'Received',
            timestamp: DateTime.fromMillisecondsSinceEpoch(
                m.timestampMs > 0 ? m.timestampMs : DateTime.now().millisecondsSinceEpoch),
          ));
        }
      }
      _lines.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    });
  }

  void _updateLineStatusById(String msgId, String status) {
    final i = _lines.indexWhere((l) => l.id == msgId);
    if (i != -1) {
      _lines[i] = _lines[i].copyWith(status: status);
    }
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();

    final now = DateTime.now();
    final msgId = 'out_${now.microsecondsSinceEpoch}';
    setState(() {
      _errorBanner = null;
      _lines.add(_ChatLine(
        id: msgId,
        text: text,
        isMe: true,
        status: 'QUEUED',
        timestamp: now,
      ));
    });
    unawaited(_history.appendMessage(SavedChatMessage(
      id: msgId,
      peerKey: _historyKey,
      peerName: widget.contact.name,
      text: text,
      isMe: true,
      status: 'QUEUED',
      timestamp: now,
    )));
    await _deliverTextMessage(msgId, text);
  }

  Future<void> _retryMessage(_ChatLine line) async {
    final msgId = line.id ?? 'out_${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _errorBanner = null;
      if (line.id != null) {
        _updateLineStatusById(line.id!, 'QUEUED');
      } else {
        final idx = _lines.indexOf(line);
        if (idx != -1) {
          _lines[idx] = _lines[idx].copyWith(id: msgId, status: 'QUEUED');
        }
      }
    });
    if (line.id != null) {
      unawaited(_history.updateMessageStatus(_historyKey, msgId, 'QUEUED'));
    }
    await _deliverTextMessage(msgId, line.text);
  }

  Future<void> _deliverTextMessage(String msgId, String text) async {
    final addr = widget.contact.btAddress ?? widget.contact.id;

    // 1. Try BLE Mesh first when peer is discovered over Mesh
    if (widget.contact.isMesh) {
      final proto = widget.contact.meshProtocol ?? MeshProtocolFamily.peerlinkNative;
      final res = await _mesh.sendPrivateMessage(widget.contact.id, text, proto);
      if (!mounted) return;
      final st = (res['deliveryState'] ?? 'FAILED').toString().toUpperCase();
      if (st != 'FAILED') {
        setState(() => _updateLineStatusById(msgId, st));
        unawaited(_history.updateMessageStatus(_historyKey, msgId, st));
        return;
      }
      // If Bitchat Noise handshake isn't ready yet, retry handshake & fall back to BT RFCOMM seamlessly
      if (widget.contact.isBitchat) {
        unawaited(_mesh.startNoiseHandshake(widget.contact.id));
      }
    }

    // 2. Seamless Bluetooth RFCOMM fallback (auto-connects if needed, matches paired name if BLE addr rotated)
    if (!_bt.isConnected) {
      await _bt.connectToPeer(addr, peerName: widget.contact.name);
    }
    final ok = await _bt.sendText(
      targetDeviceId: addr,
      text: text,
      peerName: widget.contact.name,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _updateLineStatusById(msgId, 'SENT');
        _statusLabel = 'Connected · Ready to chat';
      });
      unawaited(_history.updateMessageStatus(_historyKey, msgId, 'SENT'));
    } else {
      final simple = ErrorMessageSimplifier.simplify('BT_CONNECT_FAILED');
      setState(() {
        _updateLineStatusById(msgId, 'FAILED');
        _errorBanner = simple.title;
      });
      unawaited(_history.updateMessageStatus(_historyKey, msgId, 'FAILED'));
    }
  }

  Future<void> _showInlineAttachSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFEFF6FF),
                    child: Icon(Icons.photo_library_rounded, color: Color(0xFF1D4ED8)),
                  ),
                  title: const Text('Photo', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(sheetCtx, 'photo'),
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFF0FDF4),
                    child: Icon(Icons.insert_drive_file_rounded, color: Color(0xFF15803D)),
                  ),
                  title: const Text('File', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(sheetCtx, 'file'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    await _pickAndSendInline(isPhoto: choice == 'photo');
  }

  Future<void> _pickAndSendInline({required bool isPhoto}) async {
    String? localPath;
    String? displayName;
    try {
      if (PlatformCapabilities.isAndroid) {
        final uris = await AndroidNodeBridge.instance.pickContentUris(
          category: isPhoto ? 'images' : null,
        );
        if (uris.isEmpty) return;
        final uri = uris.first;
        if (uri.startsWith('content://')) {
          final resolved = await AndroidNodeBridge.instance.resolveContentUriToCacheFile(uri);
          localPath = resolved?['path'] as String?;
          displayName = resolved?['name'] as String?;
        } else {
          localPath = uri;
        }
      } else {
        final picked = await WindowsFileDialog.pickFiles(
          title: isPhoto ? 'Select Photo' : 'Select File',
        );
        if (picked.isEmpty) return;
        localPath = picked.first;
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pick failed')),
        );
      }
      return;
    }

    if (localPath == null || localPath.isEmpty || !mounted) return;
    final file = File(localPath);
    if (!await file.exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File not found')),
      );
      return;
    }
    final fileName = (displayName != null && displayName.isNotEmpty)
        ? displayName
        : localPath.split(RegExp(r'[\\/]')).last;
    final size = await file.length();
    if (!mounted) return;
    final now = DateTime.now();
    final msgId = 'file_${now.microsecondsSinceEpoch}';
    final label = '📎 $fileName';
    if (size > 512 * 1024) {
      final pathToSend = localPath;
      setState(() {
        _errorBanner = null;
        _lines.add(_ChatLine(
          id: msgId,
          text: label,
          isMe: true,
          status: 'WIFI_SUGGESTED',
          timestamp: now,
          attachmentName: fileName,
          attachmentSizeBytes: size,
          localPath: pathToSend,
        ));
      });
      unawaited(_history.appendMessage(SavedChatMessage(
        id: msgId,
        peerKey: _historyKey,
        peerName: widget.contact.name,
        text: label,
        isMe: true,
        status: 'WIFI_SUGGESTED',
        timestamp: now,
        attachmentName: fileName,
        attachmentSizeBytes: size,
        localPath: pathToSend,
      )));
      return;
    }

    final bytes = await file.readAsBytes();
    if (!mounted) return;

    setState(() {
      _errorBanner = null;
      _lines.add(_ChatLine(
        id: msgId,
        text: label,
        isMe: true,
        status: 'QUEUED',
        timestamp: now,
        attachmentName: fileName,
        attachmentSizeBytes: size,
        localPath: localPath,
      ));
    });
    unawaited(_history.appendMessage(SavedChatMessage(
      id: msgId,
      peerKey: _historyKey,
      peerName: widget.contact.name,
      text: label,
      isMe: true,
      status: 'QUEUED',
      timestamp: now,
      attachmentName: fileName,
      attachmentSizeBytes: size,
      localPath: localPath,
    )));

    final addr = widget.contact.btAddress ?? widget.contact.id;
    final ok = await _bt.sendSmallFile(
      targetDeviceId: addr,
      fileName: fileName,
      bytes: bytes,
      peerName: widget.contact.name,
    );
    if (!mounted) return;
    final finalStatus = ok ? 'SENT' : 'FAILED';
    setState(() => _updateLineStatusById(msgId, finalStatus));
    unawaited(_history.updateMessageStatus(_historyKey, msgId, finalStatus));
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Send failed')),
      );
    }
  }

  @override
  void dispose() {
    _btMsgSub?.cancel();
    _meshMsgSub?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.contact.isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8);
    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: accent.withValues(alpha: 0.14),
              child: Icon(Icons.person_rounded, color: accent, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                    _connecting ? 'Connecting…' : _statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Center(
            child: Tooltip(
              message: _history.retentionMode == ChatRetentionMode.sevenDays
                  ? 'Auto-cleans after 7 days (tap to keep)'
                  : 'Kept until cleared (tap for 7 days)',
              child: Material(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () async {
                    final next = _history.retentionMode == ChatRetentionMode.sevenDays
                        ? ChatRetentionMode.untilCleared
                        : ChatRetentionMode.sevenDays;
                    await _history.setRetentionMode(next);
                    if (mounted) setState(() {});
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            next == ChatRetentionMode.sevenDays
                                ? 'Chats auto-clean after 7 days'
                                : 'Chats kept until you clear them',
                          ),
                        ),
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _history.retentionMode == ChatRetentionMode.sevenDays
                              ? Icons.schedule_rounded
                              : Icons.all_inclusive_rounded,
                          size: 13,
                          color: const Color(0xFF475569),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _history.retentionMode == ChatRetentionMode.sevenDays ? '7d' : 'Keep',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Voice Call',
            icon: Icon(Icons.call_rounded, color: accent),
            onPressed: () {
              BluetoothCallingModal.show(
                context,
                peerId: widget.contact.btAddress ?? widget.contact.id,
                peerName: widget.contact.name,
                isIncoming: false,
              );
            },
          ),
          IconButton(
            tooltip: 'Send File',
            icon: const Icon(Icons.attach_file_rounded),
            onPressed: _showInlineAttachSheet,
          ),
          PopupMenuButton<String>(
            tooltip: 'Chat history options',
            onSelected: (value) async {
              switch (value) {
                case 'retain_7d':
                  await _history.setRetentionMode(ChatRetentionMode.sevenDays);
                  if (mounted) setState(() {});
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Chats auto-clean after 7 days')),
                    );
                  }
                  break;
                case 'retain_forever':
                  await _history.setRetentionMode(ChatRetentionMode.untilCleared);
                  if (mounted) setState(() {});
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Chats kept until you clear them')),
                    );
                  }
                  break;
                case 'watch_together':
                  if (mounted) await PeerRoomSheet.show(context);
                  break;
                case 'clear_chat':
                  await _history.clearConversation(_historyKey);
                  if (mounted) setState(() => _lines.clear());
                  break;
                case 'clear_all':
                  await _history.clearAll();
                  if (mounted) setState(() => _lines.clear());
                  break;
              }
            },
            itemBuilder: (_) {
              final mode = _history.retentionMode;
              return [
                PopupMenuItem(
                  value: 'retain_7d',
                  child: Row(
                    children: [
                      Icon(
                        mode == ChatRetentionMode.sevenDays
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      const Text('Save for 7 days'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'retain_forever',
                  child: Row(
                    children: [
                      Icon(
                        mode == ChatRetentionMode.untilCleared
                            ? Icons.check_circle_rounded
                            : Icons.all_inclusive_rounded,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      const Text('Keep until I clear'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'watch_together',
                  child: Row(
                    children: [
                      Icon(Icons.live_tv_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Watch Video Together'),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'clear_chat',
                  child: Text('Clear this chat'),
                ),
                const PopupMenuItem(
                  value: 'clear_all',
                  child: Text('Clear all saved chats'),
                ),
              ];
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_errorBanner != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFEF2F2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                _errorBanner!,
                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12),
              ),
            ),
          Expanded(
            child: _lines.isEmpty
                ? Center(
                    child: Text(
                      'Say hi to ${widget.contact.name} 👋',
                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _lines.length,
                    itemBuilder: (_, i) {
                      final line = _lines[i];
                      final showDateDivider = i == 0 ||
                          !_isSameCalendarDay(_lines[i - 1].timestamp, line.timestamp);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showDateDivider)
                            Center(
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10, top: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE2E8F0),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _formatChatDateDivider(line.timestamp),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ),
                            ),
                          Align(
                            alignment: line.isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 285),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                color: line.isMe ? accent : Colors.white,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16),
                                  topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(line.isMe ? 16 : 4),
                                  bottomRight: Radius.circular(line.isMe ? 4 : 16),
                                ),
                                border:
                                    line.isMe ? null : Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment:
                                    line.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                children: [
                                  if (line.hasAttachment)
                                    _buildInlineAttachmentContent(line, accent)
                                  else
                                    Text(
                                      line.text,
                                      style: TextStyle(
                                        color: line.isMe ? Colors.white : const Color(0xFF0F172A),
                                        fontSize: 14,
                                      ),
                                    ),
                                  const SizedBox(height: 3),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _formatChatTime(line.timestamp),
                                        style: TextStyle(
                                          color: (line.isMe
                                                  ? Colors.white
                                                  : const Color(0xFF64748B))
                                              .withValues(alpha: 0.78),
                                          fontSize: 10,
                                        ),
                                      ),
                                      if (line.isMe) ...[
                                        const SizedBox(width: 4),
                                        _buildWhatsAppTick(line.status),
                                      ],
                                    ],
                                  ),
                                  if (line.isMe &&
                                      !line.hasAttachment &&
                                      (line.status.toUpperCase() == 'FAILED' ||
                                          line.status.toUpperCase() == 'OFFLINE')) ...[
                                    const SizedBox(height: 5),
                                    Material(
                                      color: Colors.white.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(999),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(999),
                                        onTap: () => _retryMessage(line),
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.refresh_rounded, size: 12, color: Colors.white),
                                              SizedBox(width: 3),
                                              Text(
                                                'Retry',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Attach file',
                    icon: const Icon(Icons.attach_file_rounded, color: Color(0xFF475569)),
                    onPressed: _showInlineAttachSheet,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      minLines: 1,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Message',
                        filled: true,
                        fillColor: const Color(0xFFF1F5F9),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.outlined(
                    tooltip: 'Push-to-Talk (Bluetooth)',
                    onPressed: () => LocalWalkieTalkieSheet.show(
                      context,
                      peerName: widget.contact.name,
                    ),
                    icon: const Icon(Icons.mic_rounded, size: 19),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: _send,
                    style: IconButton.styleFrom(backgroundColor: accent),
                    icon: const Icon(Icons.send_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildInlineAttachmentContent(_ChatLine line, Color accent) {
    final name = line.attachmentName ?? line.text.replaceFirst('📎 ', '');
    final sizeLabel = _formatChatFileSize(line.attachmentSizeBytes);
    final path = line.localPath;
    final hasFile = path != null && path.isNotEmpty;
    final isImg = _isImageFileName(name);
    final fg = line.isMe ? Colors.white : const Color(0xFF0F172A);
    final sub = line.isMe
        ? Colors.white.withValues(alpha: 0.82)
        : const Color(0xFF64748B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isImg && hasFile && File(path).existsSync()) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.file(
              File(path),
              width: 220,
              height: 130,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: line.isMe
                    ? Colors.white.withValues(alpha: 0.18)
                    : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                isImg ? Icons.image_rounded : Icons.insert_drive_file_rounded,
                size: 18,
                color: line.isMe ? Colors.white : accent,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (sizeLabel.isNotEmpty)
                    Text(
                      sizeLabel,
                      style: TextStyle(color: sub, fontSize: 11),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (line.status == 'QUEUED') ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Colors.white.withValues(alpha: 0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
        ],
        if (hasFile || line.status == 'WIFI_SUGGESTED') ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              if (line.status == 'WIFI_SUGGESTED' && hasFile)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    backgroundColor: line.isMe
                        ? Colors.white.withValues(alpha: 0.22)
                        : const Color(0xFFDBEAFE),
                    foregroundColor: line.isMe ? Colors.white : const Color(0xFF1D4ED8),
                  ),
                  onPressed: () {
                    FileTransferProgressScreen.open(
                      context,
                      peerId: widget.contact.id,
                      peerName: widget.contact.name,
                      transportLabel: 'Local Wi-Fi',
                      selectedPaths: [path],
                    );
                  },
                  icon: const Icon(Icons.bolt_rounded, size: 14),
                  label: const Text('Send fast (Wi-Fi)', style: TextStyle(fontSize: 11.5)),
                ),
              if (hasFile)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    foregroundColor: fg,
                  ),
                  onPressed: () {
                    if (PlatformCapabilities.isWindows) {
                      DesktopShellBridge.instance.openWithNativeApp(path);
                    } else if (PlatformCapabilities.isAndroid) {
                      AndroidNodeBridge.instance.openFile(path);
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 13),
                  label: const Text('Open', style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

bool _isSameCalendarDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatChatDateDivider(DateTime dt) {
  final now = DateTime.now();
  if (_isSameCalendarDay(dt, now)) return 'Today';
  if (_isSameCalendarDay(dt, now.subtract(const Duration(days: 1)))) return 'Yesterday';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${dt.day} ${months[(dt.month - 1).clamp(0, 11)]}';
}

String _formatChatFileSize(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

bool _isImageFileName(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif');
}

String _formatChatTime(DateTime dt) {
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '$hour:$min $period';
}

Widget _buildWhatsAppTick(String status) {
  final upper = status.toUpperCase();
  if (upper == 'READ' || upper == 'SEEN') {
    return const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFF7DD3FC));
  }
  if (upper == 'DELIVERED') {
    return Icon(Icons.done_all_rounded, size: 14, color: Colors.white.withValues(alpha: 0.8));
  }
  if (upper == 'SENT') {
    return Icon(Icons.done_rounded, size: 14, color: Colors.white.withValues(alpha: 0.8));
  }
  if (upper == 'FAILED' || upper == 'OFFLINE') {
    return const Icon(Icons.error_outline_rounded, size: 13, color: Color(0xFFFCA5A5));
  }
  return Icon(Icons.schedule_rounded, size: 12, color: Colors.white.withValues(alpha: 0.7));
}

class _ChatLine {
  final String? id;
  final String text;
  final bool isMe;
  final String status;
  final DateTime timestamp;
  final String? attachmentName;
  final int? attachmentSizeBytes;
  final String? localPath;

  _ChatLine({
    this.id,
    required this.text,
    required this.isMe,
    required this.status,
    DateTime? timestamp,
    this.attachmentName,
    this.attachmentSizeBytes,
    this.localPath,
  }) : timestamp = timestamp ?? DateTime.now();

  bool get hasAttachment =>
      (attachmentName != null && attachmentName!.isNotEmpty) ||
      (localPath != null && localPath!.isNotEmpty);

  _ChatLine copyWith({String? id, String? status}) => _ChatLine(
        id: id ?? this.id,
        text: text,
        isMe: isMe,
        status: status ?? this.status,
        timestamp: timestamp,
        attachmentName: attachmentName,
        attachmentSizeBytes: attachmentSizeBytes,
        localPath: localPath,
      );
}
