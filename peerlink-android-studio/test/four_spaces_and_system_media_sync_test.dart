import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_settings_service.dart';
import 'package:peerlink/core/system_media_scanner_service.dart';
import 'package:peerlink/design_system/components/dedicated_tool_page.dart';
import 'package:peerlink/features/media/media_hub_flow_view.dart';
import 'package:peerlink/features/share/share_hub_flow_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late Directory picturesDir;
  late Directory musicDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('peerlink_sys_media_test_');
    AppSettingsService.instance.saveLocation = tempDir.path;

    picturesDir = Directory('${tempDir.path}${Platform.pathSeparator}Pictures')..createSync();
    musicDir = Directory('${tempDir.path}${Platform.pathSeparator}Music')..createSync();

    File('${picturesDir.path}${Platform.pathSeparator}vacation.jpg')
      ..writeAsBytesSync([255, 216, 255, 224, 0, 16, 74, 70, 73, 70]);
    File('${musicDir.path}${Platform.pathSeparator}track01.mp3')
      ..writeAsBytesSync([73, 68, 51, 3, 0, 0]);
  });

  tearDown(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('SystemMediaScannerService Tests', () {
    test('Scans media from specified system directory paths and categorizes items', () async {
      final scanner = SystemMediaScannerService.instance;
      final results = await scanner.scanDeviceStorage(customRootDir: picturesDir, forceRefresh: true);

      expect(results.isNotEmpty, isTrue);
      expect(results.any((f) => f.name == 'vacation.jpg' && f.isImage), isTrue);
    });

    test('cachedFiles returns list of cached items', () {
      final scanner = SystemMediaScannerService.instance;
      final cached = scanner.cachedFiles;
      expect(cached, isNotNull);
    });

    test('addCustomScanFolder, removeCustomScanFolder and customFolderPaths work correctly', () {
      final scanner = SystemMediaScannerService.instance;
      scanner.clearCustomScanFolders();
      expect(scanner.customFolderPaths.isEmpty, isTrue);

      scanner.addCustomScanFolder(picturesDir.path);
      expect(scanner.customFolderPaths.contains(picturesDir.path), isTrue);

      scanner.removeCustomScanFolder(picturesDir.path);
      expect(scanner.customFolderPaths.contains(picturesDir.path), isFalse);
    });
  });

  group('DedicatedToolPage Widget Tests', () {
    testWidgets('DedicatedToolPage renders title, subtitle, icon and pops on back button', (tester) async {
      bool popped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                key: const Key('open_tool_button'),
                onPressed: () {
                  DedicatedToolPage.open(
                    ctx,
                    title: 'Studio Workspace',
                    subtitle: 'Full-Screen Testing Page',
                    icon: Icons.architecture_rounded,
                    child: const Text('Workspace Content Loaded'),
                  ).then((_) => popped = true);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open_tool_button')));
      await tester.pumpAndSettle();

      expect(find.text('Studio Workspace'), findsOneWidget);
      expect(find.text('Full-Screen Testing Page'), findsOneWidget);
      expect(find.text('Workspace Content Loaded'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();

      expect(popped, isTrue);
    });
  });


}
