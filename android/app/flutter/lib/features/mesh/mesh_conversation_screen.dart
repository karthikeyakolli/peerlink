import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/mesh_chat_service.dart';
import '../share/peerlink_send_select_view.dart';

/// Protocol-aware Mesh Conversation screen for both PeerLink Native and Bitchat-compatible peers.
class MeshConversationScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  final String peerId;
  final MeshProtocolFamily protocol;
  final bool isPublic;

  const MeshConversationScreen({
    super.key,
    required this.conversationId,
    required this.title,
    required this.peerId,
    required this.protocol,
    this.isPublic = false,
  });

  static Future<void> open(
    BuildContext context, {
    required String conversationId,
    required String title,
    required String peerId,
    required MeshProtocolFamily protocol,
    bool isPublic = false,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MeshConversationScreen(
          conversationId: conversationId,
          title: title,
          peerId: peerId,
          protocol: protocol,
          isPublic: isPublic,
        ),
      ),
    );
  }

  @override
  State<MeshConversationScreen> createState() => _MeshConversationScreenState();
}

class _MeshConversationScreenState extends State<MeshConversationScreen> {
  final _service = MeshChatService.instance;
  final _controller = TextEditingController();
  List<MeshMessageRecord> _messages = const [];
  StreamSubscription<String>? _msgSub;
  bool _sending = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _service.markConversationRead(widget.conversationId);
    _msgSub = _service.messageUpdatedStream.listen((convId) {
      if (mounted && convId == widget.conversationId) {
        _loadMessages();
      }
    });
  }

  @override
  void dispose() {
    _msgSub?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    final msgs = await _service.getMessages(widget.conversationId);
    if (mounted) setState(() => _messages = msgs);
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _errorText = null;
    });
    final res = widget.isPublic
        ? await _service.sendPublicMessage(text, widget.protocol)
        : await _service.sendPrivateMessage(widget.peerId, text, widget.protocol);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (res['error'] != null) {
        _errorText = res['error'] == 'NOISE_SESSION_REQUIRED'
            ? 'Start encrypted Noise XX handshake before sending private Bitchat messages.'
            : 'Send failed: ${res['error']}';
      } else {
        _controller.clear();
      }
    });
    await _loadMessages();
  }

  @override
  Widget build(BuildContext context) {
    final isBitchat = widget.protocol == MeshProtocolFamily.bitchatCompat;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            Text(
              '${widget.protocol.label} · ${widget.isPublic ? "Public mesh" : (isBitchat ? "Noise XX encrypted" : "Private mesh")}',
              style: TextStyle(
                fontSize: 11,
                color: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
              ),
            ),
          ],
        ),
        actions: [
          if (!widget.isPublic && isBitchat)
            TextButton(
              onPressed: () async {
                final ok = await _service.startNoiseHandshake(widget.peerId);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(ok ? 'Noise XX handshake initiated' : 'Peer not connected')),
                );
              },
              child: const Text('Handshake'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_errorText != null)
            Container(
              width: double.infinity,
              color: const Color(0xFFFEF2F2),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(_errorText!, style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12)),
            ),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Text(
                      widget.isPublic
                          ? 'No public mesh messages yet.'
                          : 'No private messages yet.',
                      style: const TextStyle(color: Color(0xFF64748B)),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => _buildBubble(_messages[i]),
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  if (!isBitchat)
                    IconButton(
                      tooltip: 'Send file via PeerLink transfer',
                      icon: const Icon(Icons.attach_file_rounded),
                      onPressed: () => PeerLinkSendSelectView.open(context),
                    ),
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Message (${widget.protocol.label})',
                        filled: true,
                        fillColor: const Color(0xFFF1F5F9),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    style: IconButton.styleFrom(
                      backgroundColor: isBitchat ? const Color(0xFF0F766E) : const Color(0xFF1D4ED8),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBubble(MeshMessageRecord m) {
    final align = m.isOutgoing ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bg = m.isOutgoing
        ? (widget.protocol == MeshProtocolFamily.bitchatCompat
            ? const Color(0xFF0F766E)
            : const Color(0xFF1D4ED8))
        : Colors.white;
    final fg = m.isOutgoing ? Colors.white : const Color(0xFF0F172A);
    return Column(
      crossAxisAlignment: align,
      children: [
        Container(
          constraints: const BoxConstraints(maxWidth: 280),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: m.isOutgoing ? null : Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: align,
            children: [
              if (!m.isOutgoing && widget.isPublic)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    m.senderName,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                  ),
                ),
              Text(m.text, style: TextStyle(color: fg, fontSize: 14)),
              const SizedBox(height: 3),
              Text(
                m.isOutgoing ? m.deliveryState : (m.hopCount > 0 ? '${m.hopCount} hop' : 'direct'),
                style: TextStyle(color: fg.withValues(alpha: 0.72), fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
