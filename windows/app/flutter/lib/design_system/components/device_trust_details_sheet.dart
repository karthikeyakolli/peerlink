import 'package:flutter/material.dart';
import '../../core/device_trust_service.dart';

/// Clean bottom sheet for managing per-device trust controls:
/// - 6-digit safety number + Verify button + Key-Changed alert
/// - Per-device permission toggles
/// - Expiring guest indicator
/// - Block / Revoke actions
class DeviceTrustDetailsSheet extends StatefulWidget {
  final PairedDevice device;

  const DeviceTrustDetailsSheet({super.key, required this.device});

  static Future<void> show(BuildContext context, PairedDevice device) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DeviceTrustDetailsSheet(device: device),
    );
  }

  @override
  State<DeviceTrustDetailsSheet> createState() => _DeviceTrustDetailsSheetState();
}

class _DeviceTrustDetailsSheetState extends State<DeviceTrustDetailsSheet> {
  final _trust = DeviceTrustService.instance;

  PairedDevice? get _current => _trust.getDevice(widget.device.id) ?? widget.device;

  @override
  Widget build(BuildContext context) {
    final d = _current!;
    final perms = d.permissions;

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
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
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: const Color(0xFFECF2FC),
                    child: Icon(
                      d.deviceType.toLowerCase().contains('laptop') ||
                              d.deviceType.toLowerCase().contains('desktop')
                          ? Icons.laptop_rounded
                          : Icons.smartphone_rounded,
                      color: const Color(0xFF1D4ED8),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          d.lastKnownHost != null
                              ? 'Last Wi-Fi IP: ${d.lastKnownHost}'
                              : d.trustLevel == DeviceTrustLevel.temporaryGuest
                                  ? (d.expiresAt != null
                                      ? 'Temporary guest · expires soon'
                                      : 'Temporary guest')
                                  : 'Trusted peer',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (d.keyChangedWarning) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Text(
                    'Security Warning: This device’s public key changed. Verify the 6-digit safety number before sharing sensitive files.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Safety Number',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.safetyNumber.substring(0, 3)} ${d.safetyNumber.substring(3)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (d.isVerified && !d.keyChangedWarning)
                      const Chip(
                        avatar: Icon(Icons.verified_rounded, size: 16, color: Color(0xFF059669)),
                        label: Text('Verified'),
                        backgroundColor: Color(0xFFECFDF5),
                      )
                    else
                      FilledButton(
                        key: const Key('trust_mark_verified_button'),
                        onPressed: () {
                          _trust.verifyDevice(d.id);
                          setState(() {});
                        },
                        child: const Text('Mark Verified'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Permissions',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Send files', style: TextStyle(fontSize: 14)),
                value: perms.canSendFiles,
                onChanged: (v) {
                  _trust.updatePermissions(d.id, perms.copyWith(canSendFiles: v));
                  setState(() {});
                },
              ),
              SwitchListTile(
                key: const Key('trust_auto_accept_toggle'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-accept incoming files', style: TextStyle(fontSize: 14)),
                subtitle: const Text('Skip prompt for this trusted device', style: TextStyle(fontSize: 11.5)),
                value: perms.autoAcceptFiles,
                onChanged: (v) {
                  _trust.updatePermissions(d.id, perms.copyWith(autoAcceptFiles: v));
                  setState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Chat & Voice Calls', style: TextStyle(fontSize: 14)),
                value: perms.canChatAndCall,
                onChanged: (v) {
                  _trust.updatePermissions(d.id, perms.copyWith(canChatAndCall: v));
                  setState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remote Access', style: TextStyle(fontSize: 14)),
                value: perms.canRemoteAccess,
                onChanged: (v) {
                  _trust.updatePermissions(d.id, perms.copyWith(canRemoteAccess: v));
                  setState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-Sync folders', style: TextStyle(fontSize: 14)),
                value: perms.canAutoSync,
                onChanged: (v) {
                  _trust.updatePermissions(d.id, perms.copyWith(canAutoSync: v));
                  setState(() {});
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('trust_block_device_button'),
                      onPressed: () {
                        _trust.blockDevice(d.id);
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.block_rounded, size: 17, color: Color(0xFFDC2626)),
                      label: const Text('Block', style: TextStyle(color: Color(0xFFDC2626))),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        _trust.revokeDevice(d.id);
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.link_off_rounded, size: 17),
                      label: const Text('Revoke Trust'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
      ),
    );
  }
}
