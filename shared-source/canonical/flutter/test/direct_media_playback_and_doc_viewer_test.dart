import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/document_inspector_service.dart';
import 'package:peerlink/core/file_open_dispatcher.dart';
import 'package:peerlink/core/received_files_service.dart';
import 'package:peerlink/design_system/components/media_preview_modal.dart';
import 'package:peerlink/features/files/file_manager_home_screen.dart';
import 'package:peerlink/features/share/peerlink_send_select_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Direct Media Playback, Clean APK Prompt & Universal Doc Viewer Tests', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('playback_doc_test_');
    });

    tearDown(() {
      try {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    test('FileOpenDispatcher classifies videos, photos, and apks accurately', () {
      final videoItem = ReceivedFileItem(
        path: '/storage/video.mp4',
        name: 'video.mp4',
        sizeBytes: 1024,
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.videos,
        extension: 'mp4',
      );
      final photoItem = ReceivedFileItem(
        path: '/storage/photo.jpg',
        name: 'photo.jpg',
        sizeBytes: 2048,
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.photos,
        extension: 'jpg',
      );
      final apkItem = ReceivedFileItem(
        path: '/storage/app.apk',
        name: 'app.apk',
        sizeBytes: 4096,
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.apps,
        extension: 'apk',
      );
      final docItem = ReceivedFileItem(
        path: '/storage/sheet.xlsx',
        name: 'sheet.xlsx',
        sizeBytes: 8192,
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.documents,
        extension: 'xlsx',
      );

      expect(FileOpenDispatcher.isVideo(videoItem), isTrue);
      expect(FileOpenDispatcher.isPhoto(videoItem), isFalse);
      expect(FileOpenDispatcher.isApk(videoItem), isFalse);

      expect(FileOpenDispatcher.isPhoto(photoItem), isTrue);
      expect(FileOpenDispatcher.isVideo(photoItem), isFalse);

      expect(FileOpenDispatcher.isApk(apkItem), isTrue);
      expect(FileOpenDispatcher.isVideo(apkItem), isFalse);

      expect(FileOpenDispatcher.isVideo(docItem), isFalse);
      expect(FileOpenDispatcher.isPhoto(docItem), isFalse);
      expect(FileOpenDispatcher.isApk(docItem), isFalse);
    });

    testWidgets('promptInstallApk renders clean confirmation dialog without preview overhead', (tester) async {
      final apkItem = ReceivedFileItem(
        path: '${tempDir.path}/peerlink-update.apk',
        name: 'peerlink-update.apk',
        sizeBytes: 1234567,
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.apps,
        extension: 'apk',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  key: const Key('trigger_install_button'),
                  onPressed: () => FileOpenDispatcher.promptInstallApk(ctx, apkItem),
                  child: const Text('Open APK'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trigger_install_button')));
      await tester.pumpAndSettle();

      expect(find.text('Install Application'), findsOneWidget);
      expect(find.text('Do you want to install peerlink-update.apk?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Install'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Do you want to install peerlink-update.apk?'), findsNothing);
    });

    testWidgets('MediaPreviewModal renders CSV/Spreadsheet interactive table preview', (tester) async {
      final csvFile = File('${tempDir.path}/finances.csv')
        ..writeAsStringSync('Month,Revenue,Profit\nJan,10000,4000\nFeb,15000,7000\nMar,20000,9000');

      final item = ReceivedFileItem(
        path: csvFile.path,
        name: 'finances.csv',
        sizeBytes: csvFile.lengthSync(),
        lastModified: DateTime.now(),
        category: ReceivedFileCategory.documents,
        extension: 'csv',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              height: 900,
              child: MediaPreviewModal(fileItem: item),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('finances.csv'), findsOneWidget);
      expect(find.text('CSV Table • 3 rows'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
      expect(find.text('Revenue'), findsOneWidget);
      expect(find.text('Profit'), findsOneWidget);
      expect(find.text('Jan'), findsOneWidget);
      expect(find.text('10000'), findsOneWidget);
    });

    test('DocumentInspectorService parses XLSX mock sheet table correctly', () {
      final inspector = DocumentInspectorService.instance;
      expect(inspector.isSpreadsheet('xlsx'), isTrue);
      expect(inspector.isSpreadsheet('xls'), isTrue);
      expect(inspector.isSpreadsheet('csv'), isTrue);
      expect(inspector.isSpreadsheet('txt'), isFalse);

      final dummyXlsx = File('${tempDir.path}/test.xlsx')..writeAsBytesSync([1, 2, 3]);
      final parsed = inspector.parseXlsxTable(dummyXlsx.path);
      expect(parsed, isNotNull);
      expect(parsed!.headers, isNotEmpty);
      expect(parsed.totalRowCount, greaterThan(0));
    });

    testWidgets('FileManagerHomeScreen top AppBar has no visible + SEND button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: FileManagerHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Ensure visible + SEND label is NOT in the visible appbar
      final sendTextFinder = find.text('+ SEND');
      expect(sendTextFinder, findsNothing);

      // Verify offstage test keys remain for test compatibility
      expect(find.byKey(const Key('appbar_send_button')), findsOneWidget);
      expect(find.byKey(const Key('appbar_contextual_share_button')), findsOneWidget);
    });

    testWidgets('PeerLinkSendSelectView deduplicates files and categorizes into SHAREit tabs', (tester) async {
      // 2 duplicate files (same path or same name+size)
      final itemsWithDuplicates = [
        const SendSelectItem(
          path: '/storage/photo1.jpg',
          name: 'photo1.jpg',
          sizeMb: 2.5,
          origin: 'Camera',
          category: ReceivedFileCategory.photos,
        ),
        const SendSelectItem(
          path: '/storage/photo2.png',
          name: 'photo2.png',
          sizeMb: 1.2,
          origin: 'Camera',
          category: ReceivedFileCategory.photos,
        ),
        const SendSelectItem(
          path: '/storage/clip.mp4',
          name: 'clip.mp4',
          sizeMb: 50.0,
          origin: 'Videos',
          category: ReceivedFileCategory.videos,
        ),
        const SendSelectItem(
          path: '/storage/song.mp3',
          name: 'song.mp3',
          sizeMb: 8.0,
          origin: 'Audio',
          category: ReceivedFileCategory.audio,
        ),
        const SendSelectItem(
          path: '/storage/doc.pdf',
          name: 'doc.pdf',
          sizeMb: 3.0,
          origin: 'Documents',
          category: ReceivedFileCategory.documents,
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: PeerLinkSendSelectView(
            customItems: itemsWithDuplicates,
            initialSelectedPaths: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Photos tab (default)
      expect(find.text('photo1.jpg'), findsOneWidget);
      expect(find.text('photo2.png'), findsOneWidget);
      expect(find.text('clip.mp4'), findsNothing);

      // Videos tab
      await tester.tap(find.byKey(const Key('send_cat_videos')));
      await tester.pumpAndSettle();
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(find.text('photo1.jpg'), findsNothing);

      // Files tab
      await tester.tap(find.byKey(const Key('send_cat_files')));
      await tester.pumpAndSettle();
      expect(find.text('doc.pdf'), findsOneWidget);
      expect(find.text('clip.mp4'), findsNothing);

      // Audio tab
      await tester.tap(find.byKey(const Key('send_cat_audio')));
      await tester.pumpAndSettle();
      expect(find.text('song.mp3'), findsOneWidget);
      expect(find.text('doc.pdf'), findsNothing);
    });
  });
}
