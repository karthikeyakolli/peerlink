import 'package:flutter/material.dart';
import '../../core/permission_preflight.dart';
import '../../platform/android_node_bridge.dart';
import 'stitch_sheet_header.dart';

/// Reusable Stitch Light-Only bottom sheet displaying live permission & radio
/// readiness with one-tap Allow / Turn On buttons and automatic re-verification.
class PermissionReadinessSheet extends StatefulWidget {
  final Set<PeerLinkCapability> required;
  final PermissionSnapshot initialSnapshot;
  final String actionLabel;

  const PermissionReadinessSheet({
    super.key,
    required this.required,
    required this.initialSnapshot,
    this.actionLabel = 'Continue',
  });

  static Future<bool?> show(
    BuildContext context, {
    required Set<PeerLinkCapability> required,
    required PermissionSnapshot initialSnapshot,
    String actionLabel = 'Continue',
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PermissionReadinessSheet(
        required: required,
        initialSnapshot: initialSnapshot,
        actionLabel: actionLabel,
      ),
    );
  }

  @override
  State<PermissionReadinessSheet> createState() =>
      _PermissionReadinessSheetState();
}

class _PermissionReadinessSheetState extends State<PermissionReadinessSheet> {
  late PermissionSnapshot _snapshot;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    _snapshot = widget.initialSnapshot;
  }

  Future<void> _recheck() async {
    setState(() => _isChecking = true);
    try {
      final fresh = await PermissionPreflight.checkLive();
      if (!mounted) return;
      setState(() {
        _snapshot = fresh;
        _isChecking = false;
      });
      if (fresh.allSatisfied(widget.required)) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  Future<void> _fixCapability(PeerLinkCapability cap) async {
    try {
      switch (cap) {
        case PeerLinkCapability.storage:
          await AndroidNodeBridge.instance.requestPermissions(['storage']);
          break;
        case PeerLinkCapability.wifi:
          await AndroidNodeBridge.instance.requestPermissions(['nearby', 'localNetwork']);
          await AndroidNodeBridge.instance.requestEnableHardware('wifi');
          break;
        case PeerLinkCapability.hotspot:
          await AndroidNodeBridge.instance.requestPermissions(['nearby']);
          await AndroidNodeBridge.instance.requestEnableHardware('hotspot');
          break;
        case PeerLinkCapability.bluetooth:
          await AndroidNodeBridge.instance.requestPermissions(['bluetooth', 'nearby']);
          await AndroidNodeBridge.instance.requestEnableHardware('bluetooth');
          break;
        case PeerLinkCapability.camera:
          await AndroidNodeBridge.instance.requestPermissions(['camera']);
          break;
        case PeerLinkCapability.microphone:
          await AndroidNodeBridge.instance.requestPermissions(['microphone']);
          break;
        case PeerLinkCapability.notifications:
          await AndroidNodeBridge.instance.requestPermissions(['notifications']);
          break;
        case PeerLinkCapability.anyTransport:
          await AndroidNodeBridge.instance.requestPermissions(['nearby', 'bluetooth', 'localNetwork']);
          await AndroidNodeBridge.instance.requestEnableHardware('wifi');
          break;
      }
    } catch (_) {}
    await _recheck();
  }

  @override
  Widget build(BuildContext context) {
    final allReady = _snapshot.allSatisfied(widget.required);
    final items = widget.required.toList();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: Color(0xFFE5EAF1), width: 1.0),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchSheetHeader(
              icon: Icons.verified_user_rounded,
              title: 'Permissions & Connectivity',
              subtitle: 'Required before: ${widget.actionLabel}',
              onClose: () => Navigator.pop(context, false),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF6F8FB),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE5EAF1)),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      _buildRow(items[i]),
                      if (i < items.length - 1)
                        const Divider(height: 1, color: Color(0xFFE5EAF1)),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF202B3C),
                        side: const BorderSide(color: Color(0xFFE5EAF1)),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _isChecking ? null : _recheck,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(_isChecking ? 'Checking...' : 'Re-check'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: allReady
                            ? const Color(0xFF059669)
                            : const Color(0xFF2B66BD),
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: allReady
                          ? () => Navigator.pop(context, true)
                          : () => Navigator.pop(context, false),
                      child: Text(allReady ? widget.actionLabel : 'Not Now'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(PeerLinkCapability cap) {
    final ready = _snapshot.isSatisfied(cap);
    final label = _snapshot.statusLabel(cap);
    final meta = _capabilityMeta(cap);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: ready ? const Color(0xFFECFDF5) : const Color(0xFFECF2FC),
              shape: BoxShape.circle,
            ),
            child: Icon(
              meta.icon,
              size: 18,
              color: ready ? const Color(0xFF059669) : const Color(0xFF2B66BD),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meta.title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF202B3C),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: ready
                        ? const Color(0xFF059669)
                        : const Color(0xFFD97706),
                  ),
                ),
              ],
            ),
          ),
          if (ready)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF059669), size: 22)
          else
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2B66BD),
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _fixCapability(cap),
              child: Text(meta.actionText, style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }

  _CapMeta _capabilityMeta(PeerLinkCapability cap) {
    switch (cap) {
      case PeerLinkCapability.storage:
        return const _CapMeta(Icons.folder_rounded, 'Storage Access', 'Allow');
      case PeerLinkCapability.wifi:
        return const _CapMeta(Icons.wifi_rounded, 'Wi-Fi / LAN', 'Enable');
      case PeerLinkCapability.hotspot:
        return const _CapMeta(Icons.wifi_tethering_rounded, 'Hotspot', 'Enable');
      case PeerLinkCapability.bluetooth:
        return const _CapMeta(Icons.bluetooth_rounded, 'Bluetooth', 'Enable');
      case PeerLinkCapability.camera:
        return const _CapMeta(Icons.qr_code_scanner_rounded, 'Camera (QR)', 'Allow');
      case PeerLinkCapability.microphone:
        return const _CapMeta(Icons.mic_rounded, 'Microphone', 'Allow');
      case PeerLinkCapability.notifications:
        return const _CapMeta(Icons.notifications_rounded, 'Notifications', 'Allow');
      case PeerLinkCapability.anyTransport:
        return const _CapMeta(Icons.hub_rounded, 'Wi-Fi / Hotspot / BT', 'Enable');
    }
  }
}

class _CapMeta {
  final IconData icon;
  final String title;
  final String actionText;
  const _CapMeta(this.icon, this.title, this.actionText);
}
