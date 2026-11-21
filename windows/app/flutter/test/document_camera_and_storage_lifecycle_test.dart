import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/camera/document_camera_service.dart';
import 'package:peerlink/core/document_studio/services/scan_session_manager.dart';
import 'package:peerlink/core/storage_cleaner_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('document_camera_lifecycle_test_');
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('DocumentCameraService Tests', () {
    test('Camera service initializes safely in headless test environment', () async {
      final cameraService = DocumentCameraService.instance;
      expect(cameraService, isNotNull);

      await cameraService.initialize();
      // In FLUTTER_TEST headless mode, camera correctly falls back to noCamera without crashing
      expect(cameraService.status, equals(CameraLifecycleStatus.noCamera));
      expect(cameraService.errorMessage, contains('Headless test environment'));

      // Cycle flash mode safely
      await cameraService.cycleFlashMode();

      // Zoom limits
      await cameraService.setZoom(1.5);

      // Honest fallback capture in headless / test mode
      final photo = await cameraService.takePicture(destinationDir: tempDir);
      expect(photo, isNotNull);
      expect(photo.existsSync(), isTrue);

      try {
        photo.deleteSync();
      } catch (_) {}
    });
  });

  group('ScanSessionManager Lifecycle & Storage Tests', () {
    test('Session directory creation, capture, and clean cancellation', () async {
      final sessionManager = ScanSessionManager.instance;
      final session = sessionManager.createSession();

      expect(session.id, isNotEmpty);
      expect(session.directory.existsSync(), isTrue);

      // Write a simulated captured page into session directory
      final pageFile = File('${session.path}${Platform.pathSeparator}page_1.bmp');
      pageFile.writeAsStringSync('simulated page 1 content');
      expect(pageFile.existsSync(), isTrue);

      // Cancel session - must immediately delete all temporary session files
      await sessionManager.cancelSession(session.id);
      expect(session.directory.existsSync(), isFalse);
      expect(pageFile.existsSync(), isFalse);
    });

    test('Session finalization preserves exported PDF and purges intermediate raw images', () async {
      final sessionManager = ScanSessionManager.instance;
      final session = sessionManager.createSession();

      // Raw capture in session
      final rawPage = File('${session.path}${Platform.pathSeparator}raw_page_1.bmp');
      rawPage.writeAsStringSync('raw intermediate scan');
      expect(rawPage.existsSync(), isTrue);

      // Exported PDF in session
      final exportedPdf = File('${session.path}${Platform.pathSeparator}scanned_document.pdf');
      exportedPdf.writeAsStringSync('%PDF-1.4 simulated export document');

      await sessionManager.finalizeSession(
        sessionId: session.id,
        exportedPdf: exportedPdf,
      );

      // Intermediate images should be pruned
      expect(rawPage.existsSync(), isFalse);
      // Final PDF must remain intact
      expect(exportedPdf.existsSync(), isTrue);

      // Clean up session
      await sessionManager.cancelSession(session.id);
    });

    test('reconcileOrphanedSessions purges abandoned sessions and loose doc_scan BMPs', () async {
      final baseTemp = Directory.systemTemp;
      
      // Simulate abandoned session dir
      final abandonedDir = Directory('${baseTemp.path}${Platform.pathSeparator}peerlink_scan_sessions${Platform.pathSeparator}abandoned_session_test');
      abandonedDir.createSync(recursive: true);
      final abandonedFile = File('${abandonedDir.path}${Platform.pathSeparator}raw_scan.bmp');
      abandonedFile.writeAsStringSync('stale raw data');

      // Simulate legacy loose BMP in system temp
      final looseBmp = File('${baseTemp.path}${Platform.pathSeparator}doc_scan_test_loose.bmp');
      looseBmp.writeAsStringSync('loose_bmp_content');

      expect(abandonedFile.existsSync(), isTrue);
      expect(looseBmp.existsSync(), isTrue);

      final reclaimed = await ScanSessionManager.instance.reconcileOrphanedSessions(
        maxAge: Duration.zero,
      );
      expect(reclaimed, greaterThanOrEqualTo(2));

      expect(abandonedFile.existsSync(), isFalse);
      expect(abandonedDir.existsSync(), isFalse);
      expect(looseBmp.existsSync(), isFalse);
    });
  });

  group('StorageCleanerService Scanner Junk Category Tests', () {
    test('StorageCleanerService detects and purges JunkCategory.scannerTempCache', () async {
      final cleaner = StorageCleanerService.instance;

      // Create a dummy session to represent junk
      final session = ScanSessionManager.instance.createSession();
      final junkFile = File('${session.path}${Platform.pathSeparator}cached_page.jpg');
      junkFile.writeAsBytesSync(List.filled(2048, 0xAA));

      final summary = await cleaner.scanJunk();
      expect(summary.scannerCaches, isNotEmpty);

      final matchingItem = summary.scannerCaches.firstWhere((item) => item.path == junkFile.path);
      expect(matchingItem.sizeBytes, equals(2048));

      // Clean scanner junk
      final purgedCount = await cleaner.purgeItems([matchingItem], moveToTrash: false);
      expect(purgedCount, equals(1));
      expect(junkFile.existsSync(), isFalse);

      // Clean up session dir
      await ScanSessionManager.instance.cancelSession(session.id);
    });
  });
}
