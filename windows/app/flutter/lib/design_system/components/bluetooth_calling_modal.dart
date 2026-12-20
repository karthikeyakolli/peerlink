import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/bluetooth_voice_call_service.dart';

/// Offline Bluetooth Classic (RFCOMM) Voice Intercom Call Modal.
/// Styled in the unified PeerLink Stitch Light-Only design system.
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

        final statusText = isConnected
            ? _formatDuration(_callService.callDuration)
            : (_callService.statusMessage ??
                (isRinging
                    ? 'Incoming Bluetooth call...'
                    : (isEnded ? 'Call ended' : 'Connecting via Bluetooth RFCOMM...')));

        return Container(
          height: MediaQuery.of(context).size.height * 0.72,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 32),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Honest Transport Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: isConnected
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFECF2FC),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isConnected
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFD6E4FA),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isConnected
                            ? Icons.bluetooth_connected_rounded
                            : Icons.bluetooth_audio_rounded,
                        size: 14,
                        color: isConnected
                            ? const Color(0xFF059669)
                            : const Color(0xFF2B66BD),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Bluetooth RFCOMM Voice • Offline P2P',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isConnected
                              ? const Color(0xFF047857)
                              : const Color(0xFF18478F),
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
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF202B3C),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Text(
                  statusText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: isConnected ? 16 : 13,
                    fontWeight: isConnected ? FontWeight.w600 : FontWeight.w500,
                    color: isConnected
                        ? const Color(0xFF059669)
                        : const Color(0xFF55647A),
                    fontFamily: isConnected ? 'monospace' : null,
                  ),
                ),
                const Spacer(),

                // Animated Pulsing Cobalt/Green Avatar
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    final scale = 1.0 + (_pulseController.value * 0.08);
                    final ringColor = isConnected
                        ? const Color(0xFF059669)
                        : const Color(0xFF2B66BD);
                    return Transform.scale(
                      scale: isConnected ? 1.0 : scale,
                      child: Container(
                        width: 116,
                        height: 116,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: ringColor,
                          boxShadow: [
                            BoxShadow(
                              color: ringColor.withValues(alpha: 0.24),
                              blurRadius: 24,
                              spreadRadius: 6,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Icon(
                            isConnected
                                ? Icons.phone_in_talk_rounded
                                : (isRinging
                                    ? Icons.ring_volume_rounded
                                    : Icons.bluetooth_audio_rounded),
                            size: 46,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 24),

                // Live Microphone Audio Level Indicator (When Connected)
                if (isConnected) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(12, (i) {
                      final height = 6.0 +
                          (sin((i * 0.6) + (_callService.currentAudioLevel * 5)) *
                                  14)
                              .abs();
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        width: 4,
                        height: height.clamp(4.0, 22.0),
                        decoration: BoxDecoration(
                          color: _callService.isMuted
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF059669),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _callService.isMuted
                        ? 'Microphone muted'
                        : '16kHz PCM audio streaming over Bluetooth',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _callService.isMuted
                          ? const Color(0xFFDC2626)
                          : const Color(0xFF55647A),
                    ),
                  ),
                ],
                const Spacer(),

                // Call Controls (Stitch Light Circular Buttons)
                if (isRinging) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildActionButton(
                        icon: Icons.call_end_rounded,
                        bgColor: const Color(0xFFDC2626),
                        fgColor: Colors.white,
                        label: 'Decline',
                        onTap: () {
                          _callService.declineCall();
                          Navigator.pop(context);
                        },
                      ),
                      _buildActionButton(
                        icon: Icons.call_rounded,
                        bgColor: const Color(0xFF059669),
                        fgColor: Colors.white,
                        label: 'Accept',
                        onTap: _callService.acceptCall,
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildActionButton(
                        icon: _callService.isMuted
                            ? Icons.mic_off_rounded
                            : Icons.mic_rounded,
                        bgColor: _callService.isMuted
                            ? const Color(0xFFFEE2E2)
                            : const Color(0xFFF6F8FB),
                        fgColor: _callService.isMuted
                            ? const Color(0xFFDC2626)
                            : const Color(0xFF202B3C),
                        borderColor: _callService.isMuted
                            ? const Color(0xFFFCA5A5)
                            : const Color(0xFFE5EAF1),
                        label: _callService.isMuted ? 'Unmute' : 'Mute',
                        onTap: _callService.toggleMute,
                      ),
                      _buildActionButton(
                        icon: Icons.call_end_rounded,
                        bgColor: const Color(0xFFDC2626),
                        fgColor: Colors.white,
                        label: 'End Call',
                        isBig: true,
                        onTap: () {
                          _callService.endCall();
                          Navigator.pop(context);
                        },
                      ),
                      _buildActionButton(
                        icon: _callService.isSpeakerOn
                            ? Icons.volume_up_rounded
                            : Icons.volume_down_rounded,
                        bgColor: _callService.isSpeakerOn
                            ? const Color(0xFFECF2FC)
                            : const Color(0xFFF6F8FB),
                        fgColor: _callService.isSpeakerOn
                            ? const Color(0xFF2B66BD)
                            : const Color(0xFF202B3C),
                        borderColor: _callService.isSpeakerOn
                            ? const Color(0xFFD6E4FA)
                            : const Color(0xFFE5EAF1),
                        label: _callService.isSpeakerOn ? 'Speaker' : 'Earpiece',
                        onTap: _callService.toggleSpeaker,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required Color bgColor,
    required Color fgColor,
    Color? borderColor,
    required String label,
    required VoidCallback onTap,
    bool isBig = false,
  }) {
    final size = isBig ? 64.0 : 54.0;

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
              color: bgColor,
              shape: BoxShape.circle,
              border: borderColor != null ? Border.all(color: borderColor) : null,
              boxShadow: isBig
                  ? [
                      BoxShadow(
                        color: bgColor.withValues(alpha: 0.30),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Icon(icon, size: isBig ? 28 : 22, color: fgColor),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: Color(0xFF55647A),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
