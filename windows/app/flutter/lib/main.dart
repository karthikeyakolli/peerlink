import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app/peerlink_app.dart';
import 'core/media/playback_backend.dart';
import 'platform/desktop_shell_bridge.dart';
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
    if (Platform.isWindows && !WindowsNodeManager.isTestEnvironment) {
      WindowsNodeManager.instance.autoStartAndAuthenticate();
    }
  } catch (_) {}
  runApp(const PeerLinkApp());
}
