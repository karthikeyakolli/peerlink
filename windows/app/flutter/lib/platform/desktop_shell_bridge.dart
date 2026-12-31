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
  final bool isBluetoothPan;
  final int recommendedStreamCount;
  final bool isRecommendedFastPath;

  const WindowsNetworkAdapter({
    required this.name,
    required this.description,
    required this.ip,
    required this.linkSpeedMbps,
    required this.isUsb,
    required this.isWifi,
    this.isBluetoothPan = false,
    this.recommendedStreamCount = 4,
    required this.isRecommendedFastPath,
  });

  factory WindowsNetworkAdapter.fromMap(Map<dynamic, dynamic> map) {
    final speedRaw = map['linkSpeedMbps'];
    final streamRaw = map['recommendedStreamCount'];
    return WindowsNetworkAdapter(
      name: (map['name'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      ip: (map['ip'] ?? '').toString(),
      linkSpeedMbps: speedRaw is num ? speedRaw.toInt() : int.tryParse('$speedRaw') ?? 0,
      isUsb: map['isUsb'] == true,
      isWifi: map['isWifi'] == true,
      isBluetoothPan: map['isBluetoothPan'] == true,
      recommendedStreamCount: streamRaw is num ? streamRaw.toInt() : 4,
      isRecommendedFastPath: map['isRecommendedFastPath'] == true,
    );
  }
}

/// Live state of the native Windows LAN MJPEG Screen Cast server.
class WindowsScreenCastStatus {
  final bool running;
  final int port;
  final String url;
  final int activeViewers;
  final int framesSent;
  final String? lastError;

  const WindowsScreenCastStatus({
    this.running = false,
    this.port = 8790,
    this.url = '',
    this.activeViewers = 0,
    this.framesSent = 0,
    this.lastError,
  });

  factory WindowsScreenCastStatus.fromMap(Map<dynamic, dynamic> map) {
    final err = map['lastError']?.toString();
    return WindowsScreenCastStatus(
      running: map['running'] == true,
      port: (map['port'] as num?)?.toInt() ?? 8790,
      url: (map['url'] ?? '').toString(),
      activeViewers: (map['activeViewers'] as num?)?.toInt() ?? 0,
      framesSent: (map['framesSent'] as num?)?.toInt() ?? 0,
      lastError: (err != null && err.isNotEmpty) ? err : null,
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
  String _lastNetworkCategory = 'unknown';

  /// Last reported Windows network category (`public`, `private`, `domain`, or `unknown`).
  String get lastNetworkCategory => _lastNetworkCategory;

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

  /// Launches the bundled Firewall helper script (`Allow LAN & HyperBeam Firewall.cmd`)
  /// via UAC elevation only when explicitly invoked by the user.
  Future<bool> runFirewallHelper() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('runFirewallHelper') ?? false;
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

      final rawHw = raw['hardware'];
      if (rawHw is Map) {
        final cat = rawHw['networkCategory']?.toString().trim().toLowerCase();
        if (cat != null && cat.isNotEmpty) {
          _lastNetworkCategory = cat;
        }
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
  /// `notifications`, `firewall`, `network`, `storage`, `cast`, `projection`,
  /// `nearby`, `bttether`.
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

  /// Starts the native Win32 GDI+ token-protected LAN MJPEG Screen Cast server.
  Future<WindowsScreenCastStatus> startScreenCast({int port = 8790}) async {
    if (!Platform.isWindows) return const WindowsScreenCastStatus();
    try {
      final raw = await _channel.invokeMethod<dynamic>(
        'startScreenCast',
        {'port': port},
      );
      if (raw is Map) {
        return WindowsScreenCastStatus.fromMap(raw);
      }
    } catch (e) {
      return WindowsScreenCastStatus(port: port, lastError: '$e');
    }
    return const WindowsScreenCastStatus();
  }

  /// Stops the native Windows LAN Screen Cast server.
  Future<bool> stopScreenCast() async {
    if (!Platform.isWindows) return false;
    try {
      return await _channel.invokeMethod<bool>('stopScreenCast') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Queries the live status of the native Windows LAN Screen Cast server.
  Future<WindowsScreenCastStatus> getScreenCastStatus() async {
    if (!Platform.isWindows) return const WindowsScreenCastStatus();
    try {
      final raw = await _channel.invokeMethod<dynamic>('getScreenCastStatus');
      if (raw is Map) {
        return WindowsScreenCastStatus.fromMap(raw);
      }
    } catch (_) {}
    return const WindowsScreenCastStatus();
  }
}
