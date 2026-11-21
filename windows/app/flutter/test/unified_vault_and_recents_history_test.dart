import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_settings_service.dart';
import 'package:peerlink/core/received_files_service.dart';
import 'package:peerlink/design_system/components/file_preview_thumbnail.dart';
import 'package:peerlink/features/home/home_dashboard.dart';
import 'package:peerlink/features/files/received_vault_view.dart';

void main() {
  group('Unified Vault and Recents / History Suite', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('unified_vault_test_');
      AppSettingsService.instance.saveLocation = tempDir.path;
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    testWidgets('HomeDashboardScreen renders Unified Vault indicator and recentsorhistory section', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeDashboardScreen(
              onNavigate: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Unified Vault button exists on Home Dashboard
      expect(find.text('Unified Vault'), findsOneWidget);

      // Verify recentsorhistory key and title exists
      expect(find.byKey(const Key('recentsorhistory')), findsOneWidget);
      expect(find.text('Recents / History'), findsOneWidget);
      expect(find.text('Shared with App'), findsOneWidget);
    });

    testWidgets('ReceivedVaultView renders Unified Vault scope and recentsorhistory section', (tester) async {
      // Create sample files of diverse types
      File('${tempDir.path}/photo.jpg').writeAsBytesSync([255, 216, 255, 224]);
      File('${tempDir.path}/clip.mp4').writeAsBytesSync([0, 0, 0, 24]);
      File('${tempDir.path}/song.mp3').writeAsBytesSync([73, 68, 51]);
      File('${tempDir.path}/contract.pdf').writeAsBytesSync([37, 80, 68, 70]);
      File('${tempDir.path}/app.apk').writeAsBytesSync([80, 75, 3, 4]);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ReceivedVaultView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Unified Vault scope selector is present and labeled
      expect(find.byKey(const Key('vault_storage_scope_vault')), findsOneWidget);
      expect(find.text('Unified Vault'), findsWidgets);

      // Verify recentsorhistory quick access filter exists
      final recentsHistoryFinder = find.byKey(const Key('recentsorhistory'));
      expect(recentsHistoryFinder, findsOneWidget);

      // Tap recentsorhistory filter to toggle "Shared with App" filter
      await tester.tap(recentsHistoryFinder);
      await tester.pumpAndSettle();

      expect(find.text('Recents / History (Shared with App)'), findsOneWidget);
    });

    testWidgets('PeerLinkFilePreviewThumbnail generates preview images for multiple file types', (tester) async {
      // Create mock file items for each distinct file type
      final photo = File('${tempDir.path}/pic.png')..writeAsBytesSync([137, 80, 78, 71]);
      final video = File('${tempDir.path}/movie.mp4')..writeAsBytesSync([0, 0, 0, 20]);
      final audio = File('${tempDir.path}/tune.wav')..writeAsBytesSync([82, 73, 70, 70]);
      final pdf = File('${tempDir.path}/doc.pdf')..writeAsBytesSync([37, 80, 68, 70]);
      final code = File('${tempDir.path}/main.dart')..writeAsStringSync('void main() {}');
      final zip = File('${tempDir.path}/pack.zip')..writeAsBytesSync([80, 75, 3, 4]);
      final apk = File('${tempDir.path}/setup.apk')..writeAsBytesSync([80, 75, 3, 4]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'pic.png',
                      path: photo.path,
                      sizeBytes: 1024,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.photos,
                      extension: 'png',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'movie.mp4',
                      path: video.path,
                      sizeBytes: 2048,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.videos,
                      extension: 'mp4',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'tune.wav',
                      path: audio.path,
                      sizeBytes: 4096,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.audio,
                      extension: 'wav',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'doc.pdf',
                      path: pdf.path,
                      sizeBytes: 8192,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.documents,
                      extension: 'pdf',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'main.dart',
                      path: code.path,
                      sizeBytes: 512,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.other,
                      extension: 'dart',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'pack.zip',
                      path: zip.path,
                      sizeBytes: 16384,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.archives,
                      extension: 'zip',
                    ),
                    size: 60,
                  ),
                  PeerLinkFilePreviewThumbnail(
                    file: ReceivedFileItem(
                      name: 'setup.apk',
                      path: apk.path,
                      sizeBytes: 32768,
                      lastModified: DateTime.now(),
                      category: ReceivedFileCategory.apps,
                      extension: 'apk',
                    ),
                    size: 60,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify that all 7 PeerLinkFilePreviewThumbnail instances rendered
      expect(find.byType(PeerLinkFilePreviewThumbnail), findsNWidgets(7));
    });
  });
}
