import 'dart:async';
import 'package:flutter/material.dart';
import '../../platform/android_node_bridge.dart';
import '../../platform/desktop_shell_bridge.dart';
import '../../platform/platform_capabilities.dart';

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

  /// Key in checkHardwareStates() corresponding to this hardware adapter/radio
  String? get hardwareKey {
    switch (this) {
      case HardwareAccessType.camera:
        return 'cameraAvailable';
      case HardwareAccessType.nearby:
        return 'wifiEnabled';
      case HardwareAccessType.notifications:
        return null;
      case HardwareAccessType.bluetooth:
        return 'bluetoothEnabled';
      case HardwareAccessType.storage:
        return null;
      case HardwareAccessType.localNetwork:
        return 'wifiEnabled';
    }
  }

  /// System hardware name passed to requestEnableHardware()
  String? get hardwareName {
    switch (this) {
      case HardwareAccessType.camera:
        return 'camera';
      case HardwareAccessType.nearby:
        return 'wifi';
      case HardwareAccessType.bluetooth:
        return 'bluetooth';
      case HardwareAccessType.localNetwork:
        return 'wifi';
      default:
        return null;
    }
  }

  String get label {
    switch (this) {
      case HardwareAccessType.camera:
        return 'Camera';
      case HardwareAccessType.nearby:
        return 'Nearby & Wi-Fi';
      case HardwareAccessType.notifications:
        return 'Notifications';
      case HardwareAccessType.bluetooth:
        return 'Bluetooth';
      case HardwareAccessType.storage:
        return 'Storage';
      case HardwareAccessType.localNetwork:
        return 'Local Network';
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

  String get hardwareDeviceName {
    switch (this) {
      case HardwareAccessType.camera:
        return 'Camera Sensor';
      case HardwareAccessType.nearby:
        return 'Wi-Fi Radio';
      case HardwareAccessType.notifications:
        return 'Notifications';
      case HardwareAccessType.bluetooth:
        return 'Bluetooth Radio';
      case HardwareAccessType.storage:
        return 'Storage';
      case HardwareAccessType.localNetwork:
        return 'Wi-Fi / LAN';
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

/// Visual status badge displaying Verified, Hardware Radio OFF, Requesting, or Action Required.
class HardwareAccessStatusBadge extends StatelessWidget {
  final HardwareAccessType type;
  final bool isVerified;
  final bool isHardwareOff;
  final bool isRequesting;
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback? onEnableHardware;

  const HardwareAccessStatusBadge({
    super.key,
    required this.type,
    required this.isVerified,
    this.isHardwareOff = false,
    this.isRequesting = false,
    this.compact = false,
    this.onTap,
    this.onEnableHardware,
  });

  @override
  Widget build(BuildContext context) {
    Color bgColor;
    Color borderColor;
    Color textColor;
    String statusText;
    Widget statusIcon;

    if (isRequesting) {
      bgColor = const Color(0xFFEFF6FF);
      borderColor = const Color(0xFFBFDBFE);
      textColor = const Color(0xFF1D4ED8);
      statusText = 'Requesting...';
      statusIcon = const SizedBox(
        width: 10,
        height: 10,
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
        ),
      );
    } else if (isHardwareOff) {
      bgColor = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFFDE68A);
      textColor = const Color(0xFFB45309);
      statusText = '${type.hardwareDeviceName} OFF';
      statusIcon = const Icon(
        Icons.power_settings_new_rounded,
        size: 12,
        color: Color(0xFFD97706),
      );
    } else if (isVerified) {
      bgColor = const Color(0xFFDCFCE7);
      borderColor = const Color(0xFF86EFAC);
      textColor = const Color(0xFF166534);
      statusText = 'Verified';
      statusIcon = const Icon(
        Icons.check_circle_rounded,
        size: 12,
        color: Color(0xFF16A34A),
      );
    } else {
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
      textColor = const Color(0xFF991B1B);
      statusText = 'Action Required';
      statusIcon = const Icon(
        Icons.warning_amber_rounded,
        size: 12,
        color: Color(0xFFDC2626),
      );
    }

    final effectiveOnTap = isHardwareOff
        ? (onEnableHardware ?? onTap)
        : (!isVerified ? onTap : null);

    return InkWell(
      key: Key('hardware_badge_${type.id}'),
      onTap: effectiveOnTap,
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
            statusIcon,
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                compact
                    ? (isRequesting
                        ? 'Checking'
                        : isHardwareOff
                            ? 'OFF'
                            : isVerified
                                ? 'Verified'
                                : 'Allow')
                    : (isHardwareOff
                        ? statusText
                        : '${type.shortLabel}: $statusText'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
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
  final Map<String, bool> hardwareStates;
  final bool isRequesting;
  final void Function(HardwareAccessType type)? onRequestSingle;
  final void Function(String hardwareType)? onEnableHardware;
  final VoidCallback? onGrantAll;

  const HardwareAccessReadinessDeck({
    super.key,
    required this.requiredTypes,
    required this.permissions,
    this.hardwareStates = const {},
    this.isRequesting = false,
    this.onRequestSingle,
    this.onEnableHardware,
    this.onGrantAll,
  });

  @override
  Widget build(BuildContext context) {
    final allVerified = requiredTypes.every((t) {
      final permOk = permissions[t.permissionKey] == true;
      final hwKey = t.hardwareKey;
      final hwOk = hwKey == null || (hardwareStates[hwKey] ?? true);
      return permOk && hwOk;
    });

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final type in requiredTypes)
          HardwareAccessStatusBadge(
            type: type,
            isVerified: permissions[type.permissionKey] == true &&
                (type.hardwareKey == null || (hardwareStates[type.hardwareKey] ?? true)),
            isHardwareOff: permissions[type.permissionKey] == true &&
                type.hardwareKey != null &&
                hardwareStates[type.hardwareKey] == false,
            isRequesting: isRequesting,
            onTap: () => onRequestSingle?.call(type),
            onEnableHardware: () {
              if (type.hardwareName != null) {
                onEnableHardware?.call(type.hardwareName!);
              }
            },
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

/// Rich inline hardware permission & radio power banner.
/// Differentiates between:
/// 1) All Verified & Hardware Radio ON
/// 2) Hardware Radio is Turned OFF (even if permission is granted)
/// 3) Permission Missing
class HardwareAccessInlineBanner extends StatelessWidget {
  final String featureName;
  final List<HardwareAccessType> requiredTypes;
  final Map<String, bool> permissions;
  final Map<String, bool> hardwareStates;
  final bool isRequesting;
  final VoidCallback onGrantRequested;
  final void Function(String hardwareType)? onEnableHardwareRequested;

  const HardwareAccessInlineBanner({
    super.key,
    required this.featureName,
    required this.requiredTypes,
    required this.permissions,
    this.hardwareStates = const {},
    this.isRequesting = false,
    required this.onGrantRequested,
    this.onEnableHardwareRequested,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Check for missing permissions
    final missingTypes = requiredTypes
        .where((t) => permissions[t.permissionKey] != true)
        .toList();

    // 2. Check for physical radios turned OFF (where permission is granted)
    final disabledRadios = requiredTypes.where((t) {
      final permOk = permissions[t.permissionKey] == true;
      final hwKey = t.hardwareKey;
      if (!permOk || hwKey == null) return false;
      return hardwareStates.containsKey(hwKey) && hardwareStates[hwKey] == false;
    }).toList();

    // Also check Location service specifically for Nearby P2P / Wi-Fi Direct
    final isNearbyRequired = requiredTypes.contains(HardwareAccessType.nearby);
    final isLocationOff = isNearbyRequired &&
        hardwareStates.containsKey('locationEnabled') &&
        hardwareStates['locationEnabled'] == false;

    final isAllVerified = missingTypes.isEmpty && disabledRadios.isEmpty && !isLocationOff;

    if (isAllVerified) {
      // Reassuring verified banner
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

    // 2. Hardware Radio is Turned OFF (Permission is granted, but radio/hardware is off)
    if (disabledRadios.isNotEmpty || isLocationOff) {
      final targetType = disabledRadios.isNotEmpty ? disabledRadios.first : HardwareAccessType.nearby;
      final isWifiOff = targetType == HardwareAccessType.nearby || targetType == HardwareAccessType.localNetwork;
      final isBtOff = targetType == HardwareAccessType.bluetooth;

      String warningTitle;
      String warningDesc;
      String actionLabel;
      String hwParam;
      IconData warnIcon;

      if (isLocationOff) {
        warningTitle = 'Location Services are Turned OFF';
        warningDesc = 'Android requires device Location to be turned ON to scan and discover nearby Wi-Fi Direct peers.';
        actionLabel = 'Turn ON Location';
        hwParam = 'location';
        warnIcon = Icons.location_off_rounded;
      } else if (isWifiOff) {
        warningTitle = 'Wi-Fi Radio is Turned OFF';
        warningDesc = 'Wi-Fi hardware is switched off. Turn ON Wi-Fi so nearby devices can discover and connect via radar.';
        actionLabel = 'Turn ON Wi-Fi';
        hwParam = 'wifi';
        warnIcon = Icons.wifi_off_rounded;
      } else if (isBtOff) {
        warningTitle = 'Bluetooth Radio is Turned OFF';
        warningDesc = 'Bluetooth adapter is switched off. Turn ON Bluetooth to beam offline files and discover nearby peers.';
        actionLabel = 'Turn ON Bluetooth';
        hwParam = 'bluetooth';
        warnIcon = Icons.bluetooth_disabled_rounded;
      } else {
        warningTitle = '${targetType.hardwareDeviceName} is Inactive';
        warningDesc = 'The required hardware sensor is currently disabled or unavailable.';
        actionLabel = 'Turn ON ${targetType.shortLabel}';
        hwParam = targetType.hardwareName ?? 'appSettings';
        warnIcon = Icons.power_settings_new_rounded;
      }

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
                Icon(warnIcon, color: const Color(0xFFD97706), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    warningTitle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                FilledButton.tonal(
                  key: const Key('hardware_allow_access_btn'),
                  onPressed: isRequesting
                      ? null
                      : () {
                          if (onEnableHardwareRequested != null) {
                            onEnableHardwareRequested!(hwParam);
                          } else {
                            onGrantRequested();
                          }
                        },
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: const Color(0xFFD97706),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: isRequesting
                      ? const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(actionLabel, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              warningDesc,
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
                    isVerified: permissions[type.permissionKey] == true &&
                        (type.hardwareKey == null || (hardwareStates[type.hardwareKey] ?? true)),
                    isHardwareOff: permissions[type.permissionKey] == true &&
                        type.hardwareKey != null &&
                        hardwareStates[type.hardwareKey] == false,
                    isRequesting: isRequesting,
                    onTap: onGrantRequested,
                    onEnableHardware: () {
                      if (type.hardwareName != null) {
                        onEnableHardwareRequested?.call(type.hardwareName!);
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
      );
    }

    // 3. Missing permissions warning prompt banner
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
                  isVerified: permissions[type.permissionKey] == true &&
                      (type.hardwareKey == null || (hardwareStates[type.hardwareKey] ?? true)),
                  isHardwareOff: permissions[type.permissionKey] == true &&
                      type.hardwareKey != null &&
                      hardwareStates[type.hardwareKey] == false,
                  isRequesting: isRequesting,
                  onTap: onGrantRequested,
                  onEnableHardware: () {
                    if (type.hardwareName != null) {
                      onEnableHardwareRequested?.call(type.hardwareName!);
                    }
                  },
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
  final bool isHardwareUnavailable;

  const HardwareAccessGate({
    super.key,
    required this.type,
    required this.featureName,
    required this.onAllowPressed,
    this.onSecondaryAction,
    this.secondaryActionLabel,
    this.isHardwareUnavailable = false,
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
                color: isHardwareUnavailable ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
                border: Border.all(
                  color: isHardwareUnavailable ? const Color(0xFFFECACA) : const Color(0xFFBFDBFE),
                  width: 2,
                ),
              ),
              child: Icon(
                type.icon,
                color: isHardwareUnavailable ? const Color(0xFFDC2626) : const Color(0xFF2563EB),
                size: 32,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isHardwareUnavailable
                  ? '${type.hardwareDeviceName} Unavailable'
                  : '${type.label} Required',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              isHardwareUnavailable
                  ? 'The camera sensor on this device is occupied or unavailable. You can enter the pairing code manually.'
                  : type.requirementDescription,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            HardwareAccessStatusBadge(
              type: type,
              isVerified: false,
              isHardwareOff: isHardwareUnavailable,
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
                label: Text(isHardwareUnavailable ? 'Retry ${type.shortLabel}' : 'Allow ${type.shortLabel} Access'),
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

/// Comprehensive Hardware Permissions & Physical Device Access Card for Settings.
/// Displays BOTH Permission Authorization AND Physical Radio/Power Status side-by-side.
class HardwareAccessCenterCard extends StatefulWidget {
  final VoidCallback? onPermissionsChanged;

  const HardwareAccessCenterCard({super.key, this.onPermissionsChanged});

  @override
  State<HardwareAccessCenterCard> createState() => _HardwareAccessCenterCardState();
}

class _HardwareAccessCenterCardState extends State<HardwareAccessCenterCard> {
  Map<String, bool> _permissions = {};
  Map<String, bool> _hardwareStates = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _refreshPermissionsAndHardware();
  }

  Future<void> _refreshPermissionsAndHardware() async {
    setState(() => _isLoading = true);
    try {
      if (PlatformCapabilities.isWindows) {
        final winState = await DesktopShellBridge.instance.getHardwareState();
        if (mounted) {
          setState(() {
            _permissions = winState?['permissions'] ?? const {};
            _hardwareStates = winState?['hardware'] ?? const {};
            _isLoading = false;
          });
        }
        return;
      }
      final perms = await AndroidNodeBridge.instance.checkPermissions();
      final hw = await AndroidNodeBridge.instance.checkHardwareStates();
      if (mounted) {
        setState(() {
          _permissions = perms;
          _hardwareStates = hw;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _requestPermission(HardwareAccessType type) async {
    try {
      if (PlatformCapabilities.isWindows) {
        final page = switch (type) {
          HardwareAccessType.camera => 'camera',
          HardwareAccessType.nearby => 'wifi',
          HardwareAccessType.notifications => 'notifications',
          HardwareAccessType.bluetooth => 'bluetooth',
          HardwareAccessType.storage => 'storage',
          HardwareAccessType.localNetwork => 'network',
        };
        await DesktopShellBridge.instance.openSettingsPage(page);
        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        _refreshPermissionsAndHardware();
        widget.onPermissionsChanged?.call();
        return;
      }
      final res = await AndroidNodeBridge.instance.requestPermissions([type.id]);
      if (mounted) {
        setState(() {
          _permissions = {..._permissions, ...res};
        });
        widget.onPermissionsChanged?.call();
      }
    } catch (_) {}
    _refreshPermissionsAndHardware();
  }

  Future<void> _enableHardware(String hardwareType) async {
    try {
      if (PlatformCapabilities.isWindows) {
        await DesktopShellBridge.instance.openSettingsPage(hardwareType);
      } else {
        await AndroidNodeBridge.instance.requestEnableHardware(hardwareType);
      }
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    _refreshPermissionsAndHardware();
  }

  Future<void> _requestAll() async {
    try {
      if (PlatformCapabilities.isWindows) {
        await DesktopShellBridge.instance.openSettingsPage('network');
        await Future.delayed(const Duration(milliseconds: 500));
        if (!mounted) return;
        widget.onPermissionsChanged?.call();
        _refreshPermissionsAndHardware();
        return;
      }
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
    _refreshPermissionsAndHardware();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final allPermsGranted = HardwareAccessType.values.every(
      (t) => _permissions[t.permissionKey] == true,
    );

    final allHardwareOn = HardwareAccessType.values.every((t) {
      final hwKey = t.hardwareKey;
      if (hwKey == null) return true;
      return _hardwareStates[hwKey] ?? true;
    });

    final isAllFullyReady = allPermsGranted && allHardwareOn;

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
            children: [
              Expanded(
                child: Row(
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
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Hardware Access & Readiness',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          Text(
                            isAllFullyReady
                                ? 'All permissions granted & radios ON'
                                : (!allPermsGranted
                                    ? 'Permissions need attention'
                                    : 'Some hardware radios are OFF'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: isAllFullyReady
                                  ? const Color(0xFF16A34A)
                                  : const Color(0xFFD97706),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Refresh Status',
                onPressed: _refreshPermissionsAndHardware,
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // List of hardware capabilities with dual indicators: Permission & Radio State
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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

                  // Permission & Hardware Status Deck
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Status Badge
                      HardwareAccessStatusBadge(
                        type: type,
                        compact: true,
                        isVerified: _permissions[type.permissionKey] == true &&
                            (type.hardwareKey == null || (_hardwareStates[type.hardwareKey] ?? true)),
                        isHardwareOff: _permissions[type.permissionKey] == true &&
                            type.hardwareKey != null &&
                            _hardwareStates[type.hardwareKey] == false,
                        isRequesting: _isLoading,
                        onTap: () => _requestPermission(type),
                        onEnableHardware: () {
                          if (type.hardwareName != null) {
                            _enableHardware(type.hardwareName!);
                          }
                        },
                      ),

                      // Direct Turn ON CTA button if hardware radio is OFF
                      if (type.hardwareKey != null &&
                          _hardwareStates[type.hardwareKey] == false &&
                          type.hardwareName != null) ...[
                        const SizedBox(width: 4),
                        FilledButton.tonal(
                          onPressed: () => _enableHardware(type.hardwareName!),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                            backgroundColor: const Color(0xFFFEF3C7),
                            foregroundColor: const Color(0xFFB45309),
                          ),
                          child: const Text('Turn ON', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],

          if (!allPermsGranted) ...[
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
