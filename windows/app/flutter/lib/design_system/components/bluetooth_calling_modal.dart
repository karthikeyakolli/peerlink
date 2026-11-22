import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/bluetooth_voice_call_service.dart';

/// Full-featured, offline Bluetooth & Local P2P Voice Intercom Call Modal.
/// Operates without internet access, router dependency, or third-party servers.
class BluetoothCallingModal extends StatefulWidget {
  final String peerId;
  final String peerName;
  final bool isIncoming;

  const BluetoothCallingModal({
    super.key,
    required this.peerId,
    required this.peerName,
    this.isIncoming = false,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerId,
    required String peerName,
    bool isIncoming = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BluetoothCallingModal(
        peerId: peerId,
        peerName: peerName,
        isIncoming: isIncoming,
      ),
    );
  }

  @override
  State<BluetoothCallingModal> createState() => _BluetoothCallingModalState();
}

class _BluetoothCallingModalState extends State<BluetoothCallingModal>
    with SingleTickerProviderStateMixin {
  final BluetoothVoiceCallService _callService = BluetoothVoiceCallService.instance;
  late final AnimationController _pulseController;
  Timer? _autoCloseTimer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    if (widget.isIncoming) {
      _callService.handleIncomingCall(
        fromPeerId: widget.peerId,
        fromPeerName: widget.peerName,
      );
    } else {
      _callService.startCall(
        targetPeerId: widget.peerId,
        targetPeerName: widget.peerName,
      );
    }
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _pulseController.dispose();
    if (_callService.state != BluetoothCallState.idle) {
      _callService.reset();
    }
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _callService,
      builder: (context, _) {
        final state = _callService.state;
        final isConnected = state == BluetoothCallState.connected;
        final isRinging = state == BluetoothCallState.ringing;
        final isEnded = state == BluetoothCallState.ended;

        if (isEnded) {
          _autoCloseTimer?.cancel();
          _autoCloseTimer = Timer(const Duration(milliseconds: 700), () {
            if (mounted && Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          });
        }

        return Container(
          height: MediaQuery.of(context).size.height * 0.72,
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Title and Security Tag
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.shield_outlined, size: 13, color: Color(0xFF10B981)),
                    SizedBox(width: 5),
                    Text(
                      'P2P Bluetooth Voice Intercom • End-to-End',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFE2E8F0),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Peer Name & Call Status
              Text(
                widget.peerName,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                isConnected
                    ? _formatDuration(_callService.callDuration)
                    : (isRinging
                        ? 'Incoming Bluetooth Call...'
                        : (isEnded ? 'Call Ended' : 'Connecting to Bluetooth Peer...')),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isConnected ? FontWeight.bold : FontWeight.w500,
                  color: isConnected ? const Color(0xFF34D399) : const Color(0xFF94A3B8),
                  fontFamily: isConnected ? 'monospace' : null,
                ),
              ),
              const Spacer(),

              // Animated Pulsing Avatar
              AnimatedBuilder(
                animation: _pulseController,
                builder: (context, child) {
                  final scale = 1.0 + (_pulseController.value * 0.08);
                  return Transform.scale(
                    scale: isConnected ? 1.0 : scale,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isConnected
                              ? [const Color(0xFF059669), const Color(0xFF10B981)]
                              : [const Color(0xFF0284C7), const Color(0xFF38BDF8)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isConnected
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFF38BDF8))
                                .withOpacity(0.35),
                            blurRadius: 24,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                      child: Center(
                        child: Icon(
                          isConnected
                              ? Icons.phone_in_talk_rounded
                              : (isRinging ? Icons.ring_volume_rounded : Icons.bluetooth_audio_rounded),
                          size: 48,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 24),

              // Audio Level Live Indicator (When Connected)
              if (isConnected) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(12, (i) {
                    final height = 6.0 +
                        (sin((i * 0.6) + (_callService.currentAudioLevel * 5)) * 14).abs();
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 4,
                      height: height.clamp(4.0, 22.0),
                      decoration: BoxDecoration(
                        color: _callService.isMuted
                            ? Colors.red.shade400
                            : const Color(0xFF34D399),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  _callService.isMuted ? 'Microphone Muted' : 'Direct Audio Streaming',
                  style: TextStyle(
                    fontSize: 11,
                    color: _callService.isMuted ? Colors.red.shade300 : const Color(0xFF94A3B8),
                  ),
                ),
              ],
              const Spacer(),

              // Call Controls
              if (isRinging) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Decline
                    _buildActionButton(
                      icon: Icons.call_end_rounded,
                      color: Colors.red,
                      label: 'Decline',
                      onTap: () {
                        _callService.declineCall();
                        Navigator.pop(context);
                      },
                    ),
                    // Accept
                    _buildActionButton(
                      icon: Icons.call_rounded,
                      color: const Color(0xFF10B981),
                      label: 'Accept',
                      onTap: _callService.acceptCall,
                    ),
                  ],
                ),
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Mute Button
                    _buildActionButton(
                      icon: _callService.isMuted
                          ? Icons.mic_off_rounded
                          : Icons.mic_rounded,
                      color: _callService.isMuted
                          ? Colors.red.shade600
                          : const Color(0xFF334155),
                      label: _callService.isMuted ? 'Unmute' : 'Mute',
                      onTap: _callService.toggleMute,
                    ),
                    // End Call Button
                    _buildActionButton(
                      icon: Icons.call_end_rounded,
                      color: Colors.red,
                      label: 'End Call',
                      isBig: true,
                      onTap: () {
                        _callService.endCall();
                        Navigator.pop(context);
                      },
                    ),
                    // Speaker Button
                    _buildActionButton(
                      icon: _callService.isSpeakerOn
                          ? Icons.volume_up_rounded
                          : Icons.volume_down_rounded,
                      color: _callService.isSpeakerOn
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF334155),
                      label: _callService.isSpeakerOn ? 'Speaker' : 'Earpiece',
                      onTap: _callService.toggleSpeaker,
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onTap,
    bool isBig = false,
  }) {
    final size = isBig ? 64.0 : 52.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(size / 2),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: isBig
                  ? [
                      BoxShadow(
                        color: Colors.red.withOpacity(0.4),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, size: isBig ? 30 : 24, color: Colors.white),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFFCBD5E1), fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
