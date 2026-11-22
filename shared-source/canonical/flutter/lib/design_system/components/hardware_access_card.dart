import 'dart:async';
import 'package:flutter/material.dart';
import '../../platform/platform_capabilities.dart';
import '../../platform/android_node_bridge.dart';

/// Enum representing the hardware capabilities required by PeerLink features.
enum HardwareAccessType {
  camera,
  nearby,
  notifications,
  bluetooth,
  storage,
  localNetwork;

  String get id {
    switch (this) {
      case HardwareAccessType.camera:
        return 'camera';
      case HardwareAccessType.nearby:
        return 'nearby';
      case HardwareAccessType.notifications:
        return 'notifications';
      case HardwareAccessType.bluetooth:
        return 'bluetooth';
      case HardwareAccessType.storage:
        return 'storage';
      case HardwareAccessType.localNetwork:
        return 'localNetwork';
    }
  }

  String get permissionKey {
    switch (this) {
      case HardwareAccessType.camera:
        return 'camera';
      case HardwareAccessType.nearby:
        return 'nearbyDevices';
      case HardwareAccessType.notifications:
        return 'notifications';
      case HardwareAccessType.bluetooth:
        return 'bluetooth';
      case HardwareAccessType.storage:
        return 'storage';
      case HardwareAccessType.localNetwork:
        return 'localNetwork';
    }
  }

  String get label {
    switch (this) {
      case HardwareAccessType.camera:
        return 'Camera Optical Scanner';
      case HardwareAccessType.nearby:
        return 'Nearby Devices & Wi-Fi Direct';
      case HardwareAccessType.notifications:
        return 'Transfer Notifications';
      case HardwareAccessType.bluetooth:
        return 'Bluetooth Discovery & Beam';
      case HardwareAccessType.storage:
        return 'Storage & Vault Access';
      case HardwareAccessType.localNetwork:
        return 'Local Network Sockets';
    }
  }

  String get shortLabel {
    switch (this) {
      case HardwareAccessType.camera:
        return 'Camera';
      case HardwareAccessType.nearby:
        return 'Nearby P2P';
      case HardwareAccessType.notifications:
        return 'Notifications';
      case HardwareAccessType.bluetooth:
        return 'Bluetooth';
      case HardwareAccessType.storage:
        return 'Storage';
      case HardwareAccessType.localNetwork:
        return 'Local LAN';
    }
  }

  IconData get icon {
    switch (this) {
      case HardwareAccessType.camera:
        return Icons.qr_code_scanner_rounded;
      case HardwareAccessType.nearby:
        return Icons.wifi_tethering_rounded;
      case HardwareAccessType.notifications:
        return Icons.notifications_active_rounded;
      case HardwareAccessType.bluetooth:
        return Icons.bluetooth_searching_rounded;
      case HardwareAccessType.storage:
        return Icons.folder_shared_rounded;
      case HardwareAccessType.localNetwork:
        return Icons.lan_rounded;
    }
  }

  String get requirementDescription {
    switch (this) {
      case HardwareAccessType.camera:
        return 'Enables optical scanning of encrypted pairing QR codes directly from peer screens.';
      case HardwareAccessType.nearby:
        return 'Discovers nearby peers and establishes Wi-Fi Direct / mDNS high-speed direct transport.';
      case HardwareAccessType.notifications:
        return 'Alerts you of incoming transfer requests and keeps background streaming alive.';
      case HardwareAccessType.bluetooth:
        return 'Enables offline proximity discovery, BLE text messaging, and direct audio calls.';
      case HardwareAccessType.storage:
        return 'Allows selecting user files and writing received transfers to your vault.';
      case HardwareAccessType.localNetwork:
        return 'Permits high-speed socket streaming on local LAN and web portal sharing.';
    }
  }
}

/// Visual status badge displaying Verified, Requesting, or Action Required.
class HardwareAccessStatusBadge extends StatelessWidget {
  final HardwareAccessType type;
  final bool isVerified;
  final bool isRequesting;
  final VoidCallback? onTap;

  const HardwareAccessStatusBadge({
    super.key,
    required this.type,
    required this.isVerified,
    this.isRequesting = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isVerified
        ? const Color(0xFFDCFCE7)
        : (isRequesting ? const Color(0xFFEFF6FF) : const Color(0xFFFEF2F2));

    final borderColor = isVerified
        ? const Color(0xFF86EFAC)
        : (isRequesting ? const Color(0xFFBFDBFE) : const Color(0xFFFECACA));

    final textColor = isVerified
        ? const Color(0xFF166534)
        : (isRequesting ? const Color(0xFF1D4ED8) : const Color(0xFF991B1B));

    final statusText = isVerified
        ? 'Verified'
        : (isRequesting ? 'Requesting...' : 'Action Required');

    return InkWell(
      key: Key('hardware_badge_${type.id}'),
      onTap: !isVerified ? onTap : null,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isRequesting)
              const SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
                ),
              )
            else
              Icon(
                isVerified ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                size: 12,
                color: textColor,
              ),
            const SizedBox(width: 4),
            Text(
              '${type.shortLabel}: $statusText',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal deck displaying status badges for all required hardware features.
class HardwareAccessReadinessDeck extends StatelessWidget {
  final List<HardwareAccessType> requiredTypes;
  final Map<String, bool> permissions;
  final bool isRequesting;
  final void Function(HardwareAccessType type)? onRequestSingle;
  final VoidCallback? onGrantAll;

  const HardwareAccessReadinessDeck({
    super.key,
    required this.requiredTypes,
    required this.permissions,
    this.isRequesting = false,
    this.onRequestSingle,
    this.onGrantAll,
  });

  @override
  Widget build(BuildContext context) {
    final allVerified = requiredTypes.every(
      (t) => permissions[t.permissionKey] == true,
    );

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final type in requiredTypes)
          HardwareAccessStatusBadge(
            type: type,
            isVerified: permissions[type.permissionKey] == true,
            isRequesting: isRequesting,
            onTap: () => onRequestSingle?.call(type),
          ),
        if (!allVerified && onGrantAll != null)
          TextButton(
            key: const Key('hardware_grant_all_btn'),
            onPressed: onGrantAll,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Allow All', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
          ),
      ],
    );
  }
}

/// Rich inline hardware permission banner displaying verified vs action required state.
class HardwareAccessInlineBanner extends StatelessWidget {
  final String featureName;
  final List<HardwareAccessType> requiredTypes;
  final Map<String, bool> permissions;
  final bool isRequesting;
  final VoidCallback onGrantRequested;

  const HardwareAccessInlineBanner({
    super.key,
    required this.featureName,
    required this.requiredTypes,
    required this.permissions,
    this.isRequesting = false,
    required this.onGrantRequested,
  });

  @override
  Widget build(BuildContext context) {
    final missingTypes = requiredTypes
        .where((t) => permissions[t.permissionKey] != true)
        .toList();

    final isAllVerified = missingTypes.isEmpty;

    if (isAllVerified) {
      // Reassuring verified badge
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_user_rounded, color: Color(0xFF16A34A), size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Hardware Access Verified • $featureName ready',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF166534),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final type in requiredTypes)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(type.icon, size: 10, color: const Color(0xFF16A34A)),
                        const SizedBox(width: 3),
                        Text(
                          '${type.shortLabel}: Verified',
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF166534),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    // Missing permissions warning prompt banner
    final missingNames = missingTypes.map((t) => t.shortLabel).join(', ');

    return Container(
      key: const Key('hardware_access_warning_banner'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.security_update_warning_rounded, color: Color(0xFFD97706), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Hardware Access Required for $featureName',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              FilledButton.tonal(
                key: const Key('hardware_allow_access_btn'),
                onPressed: isRequesting ? null : onGrantRequested,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: isRequesting
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Allow Access', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Missing: $missingNames. Grant access for wireless peer discovery, optical pairing, and background reception.',
            style: const TextStyle(fontSize: 11, color: Color(0xFF78350F)),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final type in requiredTypes)
                HardwareAccessStatusBadge(
                  type: type,
                  isVerified: permissions[type.permissionKey] == true,
                  isRequesting: isRequesting,
                  onTap: onGrantRequested,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Standalone Hardware Access Gate view when a specific mandatory permission is missing (e.g., Camera in Scanner).
class HardwareAccessGate extends StatelessWidget {
  final HardwareAccessType type;
  final String featureName;
  final VoidCallback onAllowPressed;
  final VoidCallback? onSecondaryAction;
  final String? secondaryActionLabel;

  const HardwareAccessGate({
    super.key,
    required this.type,
    required this.featureName,
    required this.onAllowPressed,
    this.onSecondaryAction,
    this.secondaryActionLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFBFDBFE), width: 2),
              ),
              child: Icon(type.icon, color: const Color(0xFF2563EB), size: 32),
            ),
            const SizedBox(height: 14),
            Text(
              '${type.label} Required',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              type.requirementDescription,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const HardwareAccessStatusBadge(
              type: HardwareAccessType.camera,
              isVerified: false,
              isRequesting: false,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: FilledButton.icon(
                key: const Key('hardware_gate_allow_btn'),
                onPressed: onAllowPressed,
                icon: const Icon(Icons.security_rounded, size: 18),
                label: Text('Allow ${type.shortLabel} Access'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            if (onSecondaryAction != null && secondaryActionLabel != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onSecondaryAction,
                child: Text(secondaryActionLabel!, style: const TextStyle(fontSize: 12)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Comprehensive Hardware Permissions & Device Access Card for Settings or Dashboard.
class HardwareAccessCenterCard extends StatefulWidget {
  final VoidCallback? onPermissionsChanged;

  const HardwareAccessCenterCard({super.key, this.onPermissionsChanged});

  @override
  State<HardwareAccessCenterCard> createState() => _HardwareAccessCenterCardState();
}

class _HardwareAccessCenterCardState extends State<HardwareAccessCenterCard> {
  Map<String, bool> _permissions = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _refreshPermissions();
  }

  Future<void> _refreshPermissions() async {
    setState(() => _isLoading = true);
    try {
      final perms = await AndroidNodeBridge.instance.checkPermissions();
      if (mounted) {
        setState(() {
          _permissions = perms;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _requestPermission(HardwareAccessType type) async {
    try {
      final res = await AndroidNodeBridge.instance.requestPermissions([type.id]);
      if (mounted) {
        setState(() {
          _permissions = {..._permissions, ...res};
        });
        widget.onPermissionsChanged?.call();
      }
    } catch (_) {}
    _refreshPermissions();
  }

  Future<void> _requestAll() async {
    try {
      final toRequest = <String>[];
      for (final type in HardwareAccessType.values) {
        if (_permissions[type.permissionKey] != true) {
          toRequest.add(type.id);
        }
      }
      if (toRequest.isNotEmpty) {
        await AndroidNodeBridge.instance.requestPermissions(toRequest);
        widget.onPermissionsChanged?.call();
      }
    } catch (_) {}
    _refreshPermissions();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final allVerified = HardwareAccessType.values.every(
      (t) => _permissions[t.permissionKey] == true,
    );

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.shield_rounded, color: Color(0xFF2563EB), size: 20),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hardware Access & Readiness',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        allVerified
                            ? 'All hardware permissions verified'
                            : 'Some hardware permissions require attention',
                        style: TextStyle(
                          fontSize: 11,
                          color: allVerified ? const Color(0xFF16A34A) : const Color(0xFFD97706),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Refresh Status',
                onPressed: _refreshPermissions,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // List of hardware capabilities
          for (final type in HardwareAccessType.values) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6.0),
              child: Row(
                children: [
                  Icon(type.icon, size: 18, color: const Color(0xFF64748B)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          type.label,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          type.requirementDescription,
                          style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  HardwareAccessStatusBadge(
                    type: type,
                    isVerified: _permissions[type.permissionKey] == true,
                    isRequesting: _isLoading,
                    onTap: () => _requestPermission(type),
                  ),
                ],
              ),
            ),
          ],

          if (!allVerified) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: FilledButton.icon(
                key: const Key('hardware_center_grant_all_btn'),
                onPressed: _requestAll,
                icon: const Icon(Icons.checklist_rounded, size: 16),
                label: const Text('Grant All Pending Permissions', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
