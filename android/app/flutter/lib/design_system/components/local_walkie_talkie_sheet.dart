import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/bluetooth_service.dart';
import 'dedicated_tool_page.dart';

/// Modal sheet for P2P Local Encrypted Walkie-Talkie & Push-to-Talk (PTT) Intercom.
/// Wired directly to real Bluetooth RFCOMM PLV1 encrypted voice streaming.
class LocalWalkieTalkieSheet extends StatefulWidget {
  final String peerName;
  final bool isPage;

  const LocalWalkieTalkieSheet({
    super.key,
    this.peerName = 'Connected Bluetooth Peer',
    this.isPage = false,
  });

  static Future<void> show(BuildContext context, {String peerName = 'Connected Bluetooth Peer'}) {
    return DedicatedToolPage.open(
      context,
      title: 'Push-to-Talk (PTT)',
      subtitle: 'Encrypted Bluetooth Voice Intercom',
      icon: Icons.mic_rounded,
      child: LocalWalkieTalkieSheet(peerName: peerName, isPage: true),
    );
  }

  @override
  State<LocalWalkieTalkieSheet> createState() => _LocalWalkieTalkieSheetState();
}

class _LocalWalkieTalkieSheetState extends State<LocalWalkieTalkieSheet> {
  bool _isTalking = false;
  String? _statusNote;

  Future<void> _onPressDown(PointerDownEvent event) async {
    HapticFeedback.heavyImpact();
    setState(() {
      _isTalking = true;
      _statusNote = 'Transmitting encrypted audio…';
    });
    final ok = await BluetoothService.instance.startVoiceStream();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _isTalking = false;
        _statusNote = 'Connect to a Bluetooth peer and allow Microphone permission first.';
      });
    }
  }

  Future<void> _onPressUp(PointerUpEvent event) async {
    HapticFeedback.mediumImpact();
    await BluetoothService.instance.stopVoiceStream();
    if (!mounted) return;
    setState(() {
      _isTalking = false;
      _statusNote = 'Hold the mic button to talk';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: widget.isPage ? BorderRadius.zero : const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.isPage) ...[
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                child: const Icon(Icons.record_voice_over_rounded, size: 20, color: Color(0xFF2563EB)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('P2P Encrypted Walkie-Talkie', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0F172A))),
                    Text('Direct LAN voice intercom with ${widget.peerName}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: Color(0xFF64748B)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 24),
          // Channel Status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: _isTalking ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _isTalking ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _isTalking ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _isTalking ? 'BROADCASTING VOICE (PTT ACTIVE)...' : 'INTERCOM STANDBY • 16kHz PCM mTLS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _isTalking ? const Color(0xFFB91C1C) : const Color(0xFF15803D),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          // Giant Push-to-Talk button
          Listener(
            onPointerDown: _onPressDown,
            onPointerUp: _onPressUp,
            child: Container(
              key: const Key('ptt_walkie_talkie_button'),
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                color: _isTalking ? const Color(0xFF2563EB) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
                border: Border.all(
                  color: _isTalking ? const Color(0xFF1D4ED8) : const Color(0xFFCBD5E1),
                  width: 3,
                ),
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _isTalking ? Icons.mic_rounded : Icons.mic_none_rounded,
                    size: 44,
                    color: _isTalking ? Colors.white : const Color(0xFF2563EB),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isTalking ? 'TALKING' : 'HOLD TO TALK',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: _isTalking ? Colors.white : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _statusNote ??
                'Push and hold the button to broadcast voice.\nRelease to listen. 100% offline, zero internet.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
