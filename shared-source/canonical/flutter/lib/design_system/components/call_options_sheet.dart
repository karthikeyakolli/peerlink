import 'package:flutter/material.dart';
import '../../core/bluetooth_voice_call_service.dart';
import 'bluetooth_calling_modal.dart';

/// Clean bottom sheet shown when tapping the Call button.
/// Lets the user choose between Auto (recommended), HD Wi-Fi (LAN UDP),
/// or Offline Bluetooth (RFCOMM), with an optional Peer IP override for LAN.
class CallOptionsSheet extends StatefulWidget {
  final String peerId;
  final String peerName;
  final String? detectedPeerIp;

  const CallOptionsSheet({
    super.key,
    required this.peerId,
    required this.peerName,
    this.detectedPeerIp,
  });

  static Future<void> show(
    BuildContext context, {
    required String peerId,
    required String peerName,
    String? detectedPeerIp,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CallOptionsSheet(
        peerId: peerId,
        peerName: peerName,
        detectedPeerIp: detectedPeerIp,
      ),
    );
  }

  @override
  State<CallOptionsSheet> createState() => _CallOptionsSheetState();
}

class _CallOptionsSheetState extends State<CallOptionsSheet> {
  late final TextEditingController _ipCtrl;

  @override
  void initState() {
    super.initState();
    _ipCtrl = TextEditingController(text: widget.detectedPeerIp ?? '');
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    super.dispose();
  }

  void _start(CallTransportPreference pref) {
    final ip = _ipCtrl.text.trim();
    Navigator.of(context).pop();
    BluetoothCallingModal.show(
      context,
      peerId: widget.peerId,
      peerName: widget.peerName,
      isIncoming: false,
      preferredTransport: pref,
      peerIp: ip.isNotEmpty ? ip : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final hasIp = _ipCtrl.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              const SizedBox(height: 16),
              Text(
                'Call ${widget.peerName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Choose how to connect. Auto-switching always asks your approval first.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 14),
              _optionTile(
                key: const Key('call_option_auto'),
                icon: Icons.auto_awesome_rounded,
                accent: const Color(0xFF1D4ED8),
                title: 'Auto (Recommended)',
                subtitle: hasIp
                    ? 'Starts on HD Wi-Fi, asks before switching to Bluetooth'
                    : 'Starts on best available link, asks before switching',
                onTap: () => _start(CallTransportPreference.auto),
              ),
              const SizedBox(height: 8),
              _optionTile(
                key: const Key('call_option_lan'),
                icon: Icons.wifi_calling_3_rounded,
                accent: const Color(0xFF059669),
                title: 'HD Wi-Fi Call (LAN UDP)',
                subtitle: hasIp
                    ? 'Fastest · ~15–40 ms · Ready for ${_ipCtrl.text.trim()}'
                    : 'Fastest · ~15–40 ms · Enter peer Wi-Fi IP below',
                onTap: () => _start(CallTransportPreference.lanUdp),
              ),
              const SizedBox(height: 8),
              _optionTile(
                key: const Key('call_option_bt'),
                icon: Icons.bluetooth_audio_rounded,
                accent: const Color(0xFF0F766E),
                title: 'Bluetooth Call (Offline)',
                subtitle: 'Works without Wi-Fi · Compressed low-latency audio',
                onTap: () => _start(CallTransportPreference.bluetoothRfcomm),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('call_option_ip_input'),
                controller: _ipCtrl,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'Peer Wi-Fi IP (optional for HD LAN)',
                  hintText: 'e.g. 192.168.1.7',
                  prefixIcon: const Icon(Icons.lan_rounded, size: 19),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _optionTile({
    Key? key,
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: accent.withValues(alpha: 0.12),
              child: Icon(icon, color: accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }
}
