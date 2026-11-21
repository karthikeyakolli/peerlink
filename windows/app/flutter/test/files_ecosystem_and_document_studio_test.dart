import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_settings_service.dart';
import 'package:peerlink/core/document_studio/document_studio.dart';
import 'package:peerlink/core/file_staging_service.dart';
import 'package:peerlink/core/received_files_service.dart';
import 'package:peerlink/features/converter/file_converter_flow_view.dart';
import 'package:peerlink/features/document_studio/document_reader_view.dart';
import 'package:peerlink/features/document_studio/document_studio_screen.dart';
import 'package:peerlink/features/document_studio/document_toolbox_view.dart';
import 'package:peerlink/features/files/file_manager_home_screen.dart';
import 'package:peerlink/features/files/received_vault_view.dart';
import 'package:peerlink/features/media/media_hub_flow_view.dart';
import 'package:peerlink/features/share/share_hub_flow_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File sampleDoc;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('peerlink_files_ecosystem_test_');
    AppSettingsService.instance.saveLocation = tempDir.path;

    sampleDoc = File('${tempDir.path}${Platform.pathSeparator}audit_contract.pdf');
    sampleDoc.writeAsStringSync('%PDF-1.4 sample contract content for testing');
  });

  tearDownAll(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Files Ecosystem 4-Space Architecture Tests', () {
    testWidgets('FileManagerHomeScreen renders 4 distinct symbols and corrects navigation routes', (tester) async {
      int? navigatedTo;

      await tester.pumpWidget(
        MaterialApp(
          home: FileManagerHomeScreen(
            onNavigate: (index) => navigatedTo = index,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify all 4 spaces are available in app bar
      expect(find.byKey(const Key('appbar_mode_filemanager')), findsOneWidget);
      expect(find.byKey(const Key('appbar_mode_media')), findsOneWidget);
      expect(find.byKey(const Key('appbar_mode_share')), findsOneWidget);
      expect(find.byKey(const Key('appbar_mode_conversions')), findsOneWidget);

      // Verify default is File Explorer Space (Mode 0)
      expect(find.text('File Explorer Space'), findsOneWidget);
      expect(find.byType(ReceivedVaultView), findsOneWidget);

      // Verify AppBar navigation button routes are correctly mapped
      // Search button -> 8
      await tester.tap(find.byTooltip('Search & Query'));
      await tester.pumpAndSettle();
      expect(navigatedTo, equals(8));

      // Sync Spaces button -> 7
      await tester.tap(find.byKey(const Key('appbar_sync_spaces_button')));
      await tester.pumpAndSettle();
      expect(navigatedTo, equals(7));

      // Settings button -> 6
      await tester.tap(find.byTooltip('Settings & Security'));
      await tester.pumpAndSettle();
      expect(navigatedTo, equals(6));
    });

    testWidgets('Mode switching transitions smoothly between all 4 dedicated spaces', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: FileManagerHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. File Manager (Mode 0)
      expect(find.byType(ReceivedVaultView), findsOneWidget);

      // 2. Switch to Media Hub (Mode 1)
      await tester.tap(find.byKey(const Key('appbar_mode_media')));
      await tester.pumpAndSettle();
      expect(find.byType(MediaHubFlowView), findsOneWidget);
      expect(find.text('Player Hub Space'), findsOneWidget);

      // 3. Switch to Share Hub (Mode 2)
      await tester.tap(find.byKey(const Key('appbar_mode_share')));
      await tester.pumpAndSettle();
      expect(find.byType(ShareHubFlowView), findsOneWidget);
      expect(find.text('P2P Share & Link Space'), findsOneWidget);

      // 4. Switch to Document Studio (Mode 3)
      await tester.tap(find.byKey(const Key('appbar_mode_conversions')));
      await tester.pumpAndSettle();
      expect(find.byType(FileConverterFlowView), findsOneWidget);
      expect(find.text('Document Studio Space'), findsOneWidget);
    });
  });

  group('Document Studio Priority Milestone Tests', () {
    testWidgets('FileConverterFlowView renders Document Studio hero scanner, toolbox shortcuts, and recent scans', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: FileConverterFlowView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Assert Hero Workspace & Open Document Studio button
      expect(find.text('Mobile Document Scanner Studio'), findsOneWidget);
      expect(find.byKey(const Key('hero_open_document_studio_button')), findsOneWidget);
      expect(find.byKey(const Key('hero_scanner_camera_button')), findsOneWidget);
      expect(find.byKey(const Key('hero_scanner_import_button')), findsOneWidget);

      // Assert Consolidated Tool Suite Cards
      expect(find.text('iLovePDF Studio (20+ PDF Tools)'), findsOneWidget);
      expect(find.byKey(const Key('open_ilovepdf_studio_button')), findsOneWidget);
      expect(find.text('5-Domain Toolbox Hub'), findsOneWidget);

      expect(find.text('Document Scanner (Camera & Paper Scan)'), findsOneWidget);
      expect(find.byKey(const Key('open_doc_scanner_button')), findsOneWidget);
      expect(find.text('Full-Screen Camera Studio'), findsOneWidget);

      // Assert 6 original offline tools are preserved
      expect(find.text('Offline Format Converter'), findsOneWidget);
      expect(find.text('Disk Space Treemap & Heatmap'), findsOneWidget);
      expect(find.text('Security, Privacy & Split-APKs'), findsOneWidget);
      expect(find.text('In-App Video Trimmer & Audio Extractor'), findsOneWidget);
      expect(find.text('Checksum & Integrity Verifier'), findsOneWidget);
      expect(find.text('Storage Junk Scrubber'), findsOneWidget);
    });

    testWidgets('DocumentReaderView has direct Share via PeerBeam action', (tester) async {
      final project = DocumentStudioService.instance.createNewProject(
        title: 'Shareable_Project',
      );
      project.addPage(DocumentPage(
        id: 'pg_1',
        index: 0,
        rawImagePath: sampleDoc.path,
      ));

      await tester.pumpWidget(
        MaterialApp(
          home: DocumentReaderView(
            project: project,
            pdfFile: sampleDoc,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Share via PeerBeam icon exists in AppBar
      expect(find.byTooltip('Share via PeerBeam'), findsOneWidget);

      // Tap Share
      await tester.tap(find.byTooltip('Share via PeerBeam'));
      await tester.pumpAndSettle();

      // Verified that file was staged in FileStagingService
      expect(FileStagingService.instance.stagedFiles.map((f) => f.path), contains(sampleDoc.path));
    });

    testWidgets('DocumentStudioScreen loads documents from vault and renders 5-domain toolbox shortcuts', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: DocumentStudioScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Document Studio'), findsOneWidget);
      expect(find.text('Universal Document Studio'), findsOneWidget);
      expect(find.text('Scan Document'), findsOneWidget);
      expect(find.textContaining('Recent Documents & Scans'), findsOneWidget);

      // Verify 5-Domain toolbox action opens DocumentToolboxView
      await tester.tap(find.byTooltip('Document Toolbox'));
      await tester.pumpAndSettle();

      expect(find.byType(DocumentToolboxView), findsOneWidget);
      expect(find.text('Organize'), findsOneWidget);
      expect(find.text('Convert'), findsOneWidget);
      expect(find.text('Security'), findsOneWidget);
      expect(find.text('Optimize'), findsOneWidget);
      expect(find.text('Enhance'), findsOneWidget);
    });
  });
}
