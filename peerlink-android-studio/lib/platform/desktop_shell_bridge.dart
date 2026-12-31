import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import '../core/file_staging_service.dart';

/// Describes a live Windows network adapter reported by the native shell runner.
class WindowsNetworkAdapter {
  final String name;
  final String description;
  final String ip;
  final int linkSpeedMbps;
  final bool isUsb;
  final bool isWifi;
  final bool isRecommendedFastPath;

  const WindowsNetworkAdapter({
    required this.name,
    required this.description,
    required this.ip,
    required this.linkSpeedMbps,
    required this.isUsb,
    required this.isWifi,
    required this.isRecommendedFastPath,
  });

  factory WindowsNetworkAdapter.fromMap(Map<dynamic, dynamic> map) {
    final speedRaw = map['linkSpeedMbps'];
    return WindowsNetworkAdapter(
      name: (map['name'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      ip: (map['ip'] ?? '').toString(),
      linkSpeedMbps: speedRaw is num ? speedRaw.toInt() : int.tryParse('$speedRaw') ?? 0,
      isUsb: map['isUsb'] == true,
      isWifi: map['isWifi'] == true,
      isRecommendedFastPath: map['isRecommendedFastPath'] == true,
    );
  }
}

/// Bridges native Windows Desktop shell events (Explorer drag-and-drop WM_DROPFILES,
/// System Tray Quick-Send menu, and right-click "Send with PeerLink" CLI launch args)
/// directly into PeerLink's contextual sharing workflow.
class DesktopShellBridge {
  static const MethodChannel _channel = MethodChannel('org.peerlink/desktop_shell');

  static final DesktopShellBridge instance = DesktopShellBridge._();

  final StreamController<List<String>> _droppedFilesController =
      StreamController<List<String>>.broadcast();
  final StreamController<void> _trayQuickSendController =
      StreamController<void>.broadcast();

  final List<String> _pendingLaunchArgs = [];

  Stream<List<String>> get droppedFilesStream => _droppedFilesController.stream;
  Stream<void> get trayQuickSendStream => _trayQuickSendController.stream;

  DesktopShellBridge._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFilesDropped') {
        final raw = call.arguments;
        if (raw is List) {
          final paths = raw
              .map((e) => e?.toString().trim() ?? '')
              .where((p) => p.isNotEmpty)
              .toList();
          handleIncomingPaths(paths);
        }
      } else if (call.method == 'onTrayQuickSend') {
        _trayQuickSendController.add(null);
      }
      return null;
    });
  }

  /// Records file paths passed via Windows Explorer "Send with PeerLink" CLI args
  /// so MainNavigationShell can immediately open the Contextual Share Sheet on startup.
  void recordLaunchArgs(List<String> paths) {
    final valid = paths.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    if (valid.isEmpty) return;
    _pendingLaunchArgs
      ..clear()
      ..addAll(valid);
    FileStagingService.instance.addPaths(valid);
  }

  /// Consumes and clears any pending cold-start Explorer file arguments.
  List<String> consumeLaunchArgs() {
    if (_pendingLaunchArgs.isEmpty) return const [];
    final copy = List<String>.from(_pendingLaunchArgs);
    _pendingLaunchArgs.clear();
    return copy;
  }

  /// Stages dropped/shared desktop paths and triggers the Quick-Send share sheet.
  void handleIncomingPaths(List<String> paths) {
    final valid = paths.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    if (valid.isEmpty) return;
    FileStagingService.instance.addPaths(valid);
    _droppedFilesController.add(valid);
  }

  /// Triggers the tray Quick-Send event (used by native tray menu & tests).
  void triggerTrayQuickSend() {
    _trayQuickSendController.add(null);
  }

  /// Opens a file using the native Windows default viewer/video player via Win32 ShellExecuteW.
  Future<bool> openWithNativeApp(String filePath) async {
    if (filePath.trim().isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openWithNativeApp', {'path': filePath});
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isRunAtStartupEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isRunAtStartupEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setRunAtStartupEnabled(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>(
            'setRunAtStartupEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isExplorerContextMenuEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isExplorerContextMenuEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setExplorerContextMenuEnabled(bool enabled) async {
    try {
      return await _channel.invokeMethod<bool>(
            'setExplorerContextMenuEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Windows Network & Firewall settings so users can allow Private LAN discovery.
  Future<bool> openFirewallSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openFirewallSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Queries live Windows network adapters (USB RNDIS, Wi-Fi, Ethernet) with link speeds.
  Future<List<WindowsNetworkAdapter>> getNetworkAdapters() async {
    if (!Platform.isWindows) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getNetworkAdapters');
      if (raw == null) return const [];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(WindowsNetworkAdapter.fromMap)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Opens Windows Mobile Hotspot settings for direct no-router pairing.
  Future<bool> openMobileHotspotSettings() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('openMobileHotspotSettings') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Queries live Windows hardware radio states (Wi-Fi, LAN, USB, Hotspot, Bluetooth)
  /// and Windows privacy consent store permissions (Camera, Microphone, Notifications).
  Future<Map<String, Map<String, bool>>?> getHardwareState() async {
    if (!Platform.isWindows) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('getHardwareState');
      if (raw is! Map) return null;
      Map<String, bool> toBoolMap(dynamic src) {
        final out = <String, bool>{};
        if (src is Map) {
          src.forEach((k, v) {
            out[k.toString()] = v == true;
          });
        }
        return out;
      }

      return {
        'permissions': toBoolMap(raw['permissions']),
        'hardware': toBoolMap(raw['hardware']),
      };
    } catch (_) {
      return null;
    }
  }

  /// Opens an allowlisted Windows `ms-settings:` page for requesting hardware access.
  /// Supported keys: `wifi`, `bluetooth`, `hotspot`, `camera`, `microphone`,
  /// `notifications`, `firewall`, `network`, `storage`.
  Future<bool> openSettingsPage(String page) async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'openSettingsPage',
            {'page': page},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
