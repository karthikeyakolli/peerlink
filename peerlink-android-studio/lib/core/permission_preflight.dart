import 'package:flutter/material.dart';
import '../design_system/components/permission_readiness_sheet.dart';
import '../platform/android_node_bridge.dart';
import '../platform/desktop_shell_bridge.dart';
import '../platform/platform_capabilities.dart';

/// Capabilities that can be verified on-demand before any PeerLink action runs.
enum PeerLinkCapability {
  storage,
  wifi,
  hotspot,
  bluetooth,
  camera,
  microphone,
  notifications,
  anyTransport,
}

/// Live snapshot of runtime permissions and hardware radios.
class PermissionSnapshot {
  final Map<String, bool> permissions;
  final Map<String, bool> hardware;

  const PermissionSnapshot({
    required this.permissions,
    required this.hardware,
  });

  bool get storageGranted => permissions['storage'] == true;
  bool get nearbyGranted => permissions['nearbyDevices'] == true;
  bool get localNetworkGranted => permissions['localNetwork'] != false;
  bool get bluetoothGranted => permissions['bluetooth'] == true;
  bool get cameraGranted => permissions['camera'] == true;
  bool get microphoneGranted => permissions['microphone'] == true;
  bool get notificationsGranted => permissions['notifications'] == true;

  bool get wifiEnabled => hardware['wifiEnabled'] == true;
  bool get hotspotEnabled => hardware['hotspotEnabled'] == true;
  bool get bluetoothEnabled => hardware['bluetoothEnabled'] == true;
  bool get anyTransportEnabled => wifiEnabled || hotspotEnabled || bluetoothEnabled;

  /// Returns whether a single capability is currently satisfied.
  bool isSatisfied(PeerLinkCapability cap) {
    switch (cap) {
      case PeerLinkCapability.storage:
        return storageGranted;
      case PeerLinkCapability.wifi:
        return nearbyGranted && localNetworkGranted && wifiEnabled;
      case PeerLinkCapability.hotspot:
        return nearbyGranted && hotspotEnabled;
      case PeerLinkCapability.bluetooth:
        return bluetoothGranted && nearbyGranted && bluetoothEnabled;
      case PeerLinkCapability.camera:
        return cameraGranted;
      case PeerLinkCapability.microphone:
        return microphoneGranted;
      case PeerLinkCapability.notifications:
        return notificationsGranted;
      case PeerLinkCapability.anyTransport:
        return (nearbyGranted || bluetoothGranted) && anyTransportEnabled;
    }
  }

  /// Human-readable status text for each capability.
  String statusLabel(PeerLinkCapability cap) {
    switch (cap) {
      case PeerLinkCapability.storage:
        return storageGranted ? 'Allowed' : 'Permission needed';
      case PeerLinkCapability.wifi:
        if (!nearbyGranted || !localNetworkGranted) return 'Permission needed';
        return wifiEnabled ? 'Wi-Fi ON' : 'Wi-Fi OFF';
      case PeerLinkCapability.hotspot:
        if (!nearbyGranted) return 'Permission needed';
        return hotspotEnabled ? 'Hotspot ON' : 'Hotspot OFF';
      case PeerLinkCapability.bluetooth:
        if (!bluetoothGranted || !nearbyGranted) return 'Permission needed';
        return bluetoothEnabled ? 'Bluetooth ON' : 'Bluetooth OFF';
      case PeerLinkCapability.camera:
        return cameraGranted ? 'Allowed' : 'Permission needed';
      case PeerLinkCapability.microphone:
        return microphoneGranted ? 'Allowed' : 'Permission needed';
      case PeerLinkCapability.notifications:
        return notificationsGranted ? 'Allowed' : 'Permission needed';
      case PeerLinkCapability.anyTransport:
        if (!nearbyGranted && !bluetoothGranted) return 'Permission needed';
        if (wifiEnabled) return 'Wi-Fi Ready';
        if (hotspotEnabled) return 'Hotspot Ready';
        if (bluetoothEnabled) return 'Bluetooth Ready';
        return 'No connection ON';
    }
  }

  /// Android permission keys required for the given capability set.
  List<String> missingAndroidPermissions(Set<PeerLinkCapability> required) {
    final missing = <String>{};
    for (final cap in required) {
      switch (cap) {
        case PeerLinkCapability.storage:
          if (!storageGranted) missing.add('storage');
          break;
        case PeerLinkCapability.wifi:
        case PeerLinkCapability.hotspot:
          if (!nearbyGranted) missing.add('nearby');
          if (!localNetworkGranted) missing.add('localNetwork');
          break;
        case PeerLinkCapability.bluetooth:
          if (!bluetoothGranted) missing.add('bluetooth');
          if (!nearbyGranted) missing.add('nearby');
          break;
        case PeerLinkCapability.camera:
          if (!cameraGranted) missing.add('camera');
          break;
        case PeerLinkCapability.microphone:
          if (!microphoneGranted) missing.add('microphone');
          break;
        case PeerLinkCapability.notifications:
          if (!notificationsGranted) missing.add('notifications');
          break;
        case PeerLinkCapability.anyTransport:
          if (!nearbyGranted) missing.add('nearby');
          if (!bluetoothGranted) missing.add('bluetooth');
          if (!localNetworkGranted) missing.add('localNetwork');
          break;
      }
    }
    return missing.toList();
  }

  bool allSatisfied(Set<PeerLinkCapability> required) =>
      required.every(isSatisfied);
}

/// Centralized, on-demand permission & hardware radio verification system.
/// Queries live state every time before running an action — never trusts stale cache.
class PermissionPreflight {
  PermissionPreflight._();

  /// Fetches a fresh live snapshot from the platform bridge.
  static Future<PermissionSnapshot> checkLive() async {
    if (PlatformCapabilities.isWindows) {
      final winState = await DesktopShellBridge.instance.getHardwareState();
      if (winState != null) {
        return PermissionSnapshot(
          permissions: winState['permissions'] ?? const {},
          hardware: winState['hardware'] ?? const {},
        );
      }
      return const PermissionSnapshot(
        permissions: {
          'storage': true,
          'nearbyDevices': false,
          'localNetwork': false,
          'bluetooth': false,
          'camera': false,
          'microphone': false,
          'notifications': true,
        },
        hardware: {
          'wifiEnabled': false,
          'hotspotEnabled': false,
          'bluetoothEnabled': false,
        },
      );
    }
    if (!PlatformCapabilities.isAndroid) {
      return const PermissionSnapshot(
        permissions: {
          'storage': true,
          'nearbyDevices': true,
          'localNetwork': true,
          'bluetooth': true,
          'camera': true,
          'microphone': true,
          'notifications': true,
        },
        hardware: {
          'wifiEnabled': true,
          'hotspotEnabled': true,
          'bluetoothEnabled': true,
        },
      );
    }
    final perms = await AndroidNodeBridge.instance.checkPermissions();
    final hw = await AndroidNodeBridge.instance.checkHardwareStates();
    return PermissionSnapshot(permissions: perms, hardware: hw);
  }

  /// Opens the matching Windows `ms-settings:` page for [cap] when running on Windows.
  static Future<bool> openWindowsSettingsFor(PeerLinkCapability cap) {
    if (!PlatformCapabilities.isWindows) return Future.value(false);
    final key = switch (cap) {
      PeerLinkCapability.wifi || PeerLinkCapability.anyTransport => 'wifi',
      PeerLinkCapability.hotspot => 'hotspot',
      PeerLinkCapability.bluetooth => 'bluetooth',
      PeerLinkCapability.camera => 'camera',
      PeerLinkCapability.microphone => 'microphone',
      PeerLinkCapability.notifications => 'notifications',
      PeerLinkCapability.storage => 'storage',
    };
    return DesktopShellBridge.instance.openSettingsPage(key);
  }

  /// Verifies all [required] capabilities right now.
  /// Automatically requests missing Android permissions once, then shows
  /// [PermissionReadinessSheet] if any permission or radio is still missing/off.
  static Future<bool> verify(
    BuildContext context,
    Set<PeerLinkCapability> required, {
    String actionLabel = 'Continue',
  }) async {
    if (PlatformCapabilities.isWindows) {
      try {
        final snap = await checkLive();
        if (snap.allSatisfied(required)) return true;
        if (!context.mounted) return false;
        final ready = await PermissionReadinessSheet.show(
          context,
          required: required,
          initialSnapshot: snap,
          actionLabel: actionLabel,
        );
        return ready == true;
      } catch (_) {
        return false;
      }
    }
    if (!PlatformCapabilities.isAndroid) return true;

    try {
      var snap = await checkLive();
      if (snap.allSatisfied(required)) return true;

      // Prompt Android runtime permissions for anything missing
      final missing = snap.missingAndroidPermissions(required);
      if (missing.isNotEmpty) {
        await AndroidNodeBridge.instance.requestPermissions(missing);
        snap = await checkLive();
        if (snap.allSatisfied(required)) return true;
      }

      if (!context.mounted) return false;
      final ready = await PermissionReadinessSheet.show(
        context,
        required: required,
        initialSnapshot: snap,
        actionLabel: actionLabel,
      );
      return ready == true;
    } catch (_) {
      return true;
    }
  }

  /// Convenience wrappers for common PeerLink workflows.
  static Future<bool> ensureForSharing(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.anyTransport},
        actionLabel: 'Share Files',
      );

  static Future<bool> ensureForStorage(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.storage},
        actionLabel: 'Browse Files',
      );

  static Future<bool> ensureForWifi(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.wifi},
        actionLabel: 'Use Wi-Fi / LAN',
      );

  static Future<bool> ensureForHotspot(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.hotspot},
        actionLabel: 'Use Hotspot',
      );

  static Future<bool> ensureForCamera(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.camera},
        actionLabel: 'Scan QR Code',
      );

  static Future<bool> ensureForBluetoothChat(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.bluetooth},
        actionLabel: 'Start BT Chat',
      );

  static Future<bool> ensureForBluetoothCall(BuildContext context) => verify(
        context,
        const {PeerLinkCapability.bluetooth, PeerLinkCapability.microphone},
        actionLabel: 'Start BT Call',
      );
}
