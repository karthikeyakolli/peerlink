import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/peerlink_app.dart';
import 'core/app_settings_service.dart';
import 'core/media/playback_backend.dart';
import 'core/transfer/transfer_receive_policy_service.dart';
import 'platform/desktop_shell_bridge.dart';
import 'platform/hyperbeam_bridge.dart';
import 'platform/windows_node_manager.dart';

export 'app/peerlink_app.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  MediaPlaybackBackend.ensureMediaLibrariesReady();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  if (args.isNotEmpty) {
    final fileArgs = args.where((a) => !a.startsWith('--')).toList();
    if (fileArgs.isNotEmpty) {
      DesktopShellBridge.instance.recordLaunchArgs(fileArgs);
    }
  }
  try {
    if (!WindowsNodeManager.isTestEnvironment) {
      final home = Platform.environment['USERPROFILE'] ??
          Platform.environment['HOME'] ??
          Directory.current.path;
      final policyFile = File('$home${Platform.pathSeparator}.peerlink${Platform.pathSeparator}receive_policy.json');
      TransferReceivePolicyService.instance.enableAutoPersistence(policyFile);
      if (Platform.isWindows) {
        WindowsNodeManager.instance.autoStartAndAuthenticate();
        HyperBeamBridge.instance.startServer(
          saveDir: AppSettingsService.instance.saveLocation,
        );
      }
    }
  } catch (_) {}
  runApp(const PeerLinkApp());
}
