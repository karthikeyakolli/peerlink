import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/bluetooth_service.dart';
import '../../core/permission_preflight.dart';
import 'bluetooth_calling_modal.dart';
import 'stitch_sheet_header.dart';

class _ChatMessage {
  final String id;
  final String text;
  final bool isMe;
  final bool delivered;
  final DateTime timestamp;

  const _ChatMessage({
    required this.id,
    required this.text,
    required this.isMe,
    this.delivered = true,
    required this.timestamp,
  });
}

/// Offline Bluetooth Classic (RFCOMM) Text Messaging Sheet.
/// Styled in the unified PeerLink Stitch Light-Only design system.
class BluetoothChatSheet extends StatefulWidget {
  final String peerId;
  final String peerName;

  const BluetoothChatSheet({
    super.key,
    required this.peerId,
    required this.peerName,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerId,
    required String peerName,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: BluetoothChatSheet(peerId: peerId, peerName: peerName),
      ),
    );
  }

  @override
  State<BluetoothChatSheet> createState() => _BluetoothChatSheetState();
}

class _BluetoothChatSheetState extends State<BluetoothChatSheet> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  StreamSubscription<BluetoothPayloadRecord>? _payloadSub;
  StreamSubscription<String?>? _connSub;
  StreamSubscription<String>? _errorSub;
  bool _isConnected = false;

  @override
  void initState() {
    super.initState();
    final bt = BluetoothService.instance;
    _isConnected = bt.isConnected && bt.connectedDeviceId == widget.peerId;
    bt.startAdvertising();

    _messages.add(
      _ChatMessage(
        id: 'msg_0',
        text:
            'Direct Bluetooth RFCOMM chat with ${widget.peerName}. Keep Bluetooth ON and PeerLink open on both devices (no Wi-Fi or internet needed).',
        isMe: false,
        timestamp: DateTime.now(),
      ),
    );

    _payloadSub = bt.incomingPayloadStream.listen((payload) {
      if (!mounted) return;
      if (payload.senderDeviceId == widget.peerId ||
          payload.senderName == widget.peerName) {
        setState(() {
          _messages.add(
            _ChatMessage(
              id: payload.id,
              text: payload.text,
              isMe: false,
              timestamp: payload.timestamp,
            ),
          );
        });
        _scrollToBottom();
      }
    });

    _connSub = bt.connectionStream.listen((connectedId) {
      if (!mounted) return;
      setState(() {
        _isConnected = connectedId == widget.peerId;
      });
    });

    _errorSub = bt.errorStream.listen((msg) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    });
  }

  @override
  void dispose() {
    _payloadSub?.cancel();
    _connSub?.cancel();
    _errorSub?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? quickText]) async {
    final text = (quickText ?? _messageController.text).trim();
    if (text.isEmpty) return;

    final id = 'msg_${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _messages.add(
        _ChatMessage(
          id: id,
          text: text,
          isMe: true,
          delivered: false,
          timestamp: DateTime.now(),
        ),
      );
      if (quickText == null) _messageController.clear();
    });
    _scrollToBottom();

    final ok = await BluetoothService.instance.sendText(
      targetDeviceId: widget.peerId,
      text: text,
      peerName: widget.peerName,
    );

    if (!mounted) return;
    setState(() {
      final idx = _messages.indexWhere((m) => m.id == id);
      if (idx != -1) {
        final prev = _messages[idx];
        _messages[idx] = _ChatMessage(
          id: prev.id,
          text: prev.text,
          isMe: true,
          delivered: ok,
          timestamp: prev.timestamp,
        );
      }
    });

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not deliver over Bluetooth. Pair devices and keep PeerLink open on both phones.',
          ),
          backgroundColor: Color(0xFFD97706),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
        ),
      ),
      child: Column(
        children: [
          // Unified Stitch Light Header
          StitchSheetHeader(
            icon: Icons.bluetooth_rounded,
            title: widget.peerName,
            subtitle: _isConnected
                ? 'BT RFCOMM Connected'
                : 'Waiting for BT RFCOMM...',
            subtitleLeading: Icon(
              Icons.circle,
              size: 8,
              color: _isConnected
                  ? const Color(0xFF059669)
                  : const Color(0xFFD97706),
            ),
            trailing: IconButton(
              icon: const Icon(
                Icons.phone_rounded,
                size: 19,
                color: Color(0xFF2B66BD),
              ),
              tooltip: 'Call via Bluetooth Voice Intercom',
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFECF2FC),
                shape: const CircleBorder(),
              ),
              onPressed: () async {
                if (!await PermissionPreflight.ensureForBluetoothCall(context) ||
                    !context.mounted) {
                  return;
                }
                BluetoothCallingModal.show(
                  context,
                  peerId: widget.peerId,
                  peerName: widget.peerName,
                );
              },
            ),
          ),

          // Message Bubbles List
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final msg = _messages[index];
                final isMe = msg.isMe;

                return Align(
                  alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.78,
                    ),
                    decoration: BoxDecoration(
                      color: isMe
                          ? const Color(0xFF2B66BD)
                          : const Color(0xFFF6F8FB),
                      border: isMe
                          ? null
                          : Border.all(color: const Color(0xFFE5EAF1), width: 1.0),
                      borderRadius: BorderRadius.circular(18).copyWith(
                        bottomRight: isMe
                            ? const Radius.circular(4)
                            : const Radius.circular(18),
                        bottomLeft: !isMe
                            ? const Radius.circular(4)
                            : const Radius.circular(18),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment:
                          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg.text,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: isMe ? Colors.white : const Color(0xFF202B3C),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${msg.timestamp.hour.toString().padLeft(2, '0')}:${msg.timestamp.minute.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                fontSize: 10,
                                color: isMe
                                    ? Colors.white70
                                    : const Color(0xFF64748B),
                              ),
                            ),
                            if (isMe) ...[
                              const SizedBox(width: 4),
                              Icon(
                                msg.delivered
                                    ? Icons.done_all_rounded
                                    : Icons.error_outline_rounded,
                                size: 13,
                                color: msg.delivered
                                    ? Colors.white70
                                    : const Color(0xFFFDE68A),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Quick Action Chips
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _buildQuickChip('Hello!'),
                _buildQuickChip('Ready to beam'),
                _buildQuickChip('PIN verified'),
                _buildQuickChip('Accept the file'),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Message Input Bar
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF202B3C)),
                      decoration: InputDecoration(
                        hintText: 'Type a Bluetooth message...',
                        hintStyle: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF7B8798),
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFFF6F8FB),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: const BorderSide(color: Color(0xFFE5EAF1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: const BorderSide(color: Color(0xFFE5EAF1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: const BorderSide(
                            color: Color(0xFF2B66BD),
                            width: 1.2,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF2B66BD),
                      foregroundColor: Colors.white,
                      shape: const CircleBorder(),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    onPressed: () => _sendMessage(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickChip(String text) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        label: Text(
          text,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: Color(0xFF18478F),
          ),
        ),
        backgroundColor: const Color(0xFFECF2FC),
        side: BorderSide.none,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: VisualDensity.compact,
        onPressed: () => _sendMessage(text),
      ),
    );
  }
}
