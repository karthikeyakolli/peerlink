import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_settings_service.dart';
import 'package:peerlink/core/document_studio/document_studio.dart';
import 'package:peerlink/core/file_converter_service.dart';
import 'package:peerlink/features/document_studio/document_crop_view.dart';
import 'package:peerlink/features/document_studio/document_page_organizer_view.dart';
import 'package:peerlink/features/document_studio/document_reader_view.dart';
import 'package:peerlink/features/document_studio/document_scanner_view.dart';
import 'package:peerlink/features/document_studio/document_studio_screen.dart';
import 'package:peerlink/features/document_studio/document_toolbox_view.dart';
import 'package:peerlink/features/document_studio/table_extractor_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('document_studio_ui_test_');
    AppSettingsService.instance.saveLocation = tempDir.path;
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  Widget wrapWithMaterial(Widget child, {Size size = const Size(1024, 768)}) {
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: child,
      ),
    );
  }

  group('DocumentStudioScreen Dashboard Widget Tests', () {
    testWidgets('renders hero card, preset pills, toolbox bar, and recent documents', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(const DocumentStudioScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Document Studio'), findsOneWidget);
      expect(find.text('Universal Document Studio'), findsOneWidget);
      expect(find.text('Scan with Camera'), findsOneWidget);
      expect(find.text('Create Sample Doc'), findsOneWidget);

      // Verify preset pills
      expect(find.text('ID Card 2-in-1'), findsOneWidget);
      expect(find.text('Book Spread'), findsOneWidget);
      expect(find.text('Receipt Mode'), findsOneWidget);
      expect(find.text('Extract Table to CSV'), findsOneWidget);

      // Verify quick toolbox
      expect(find.text('Document Toolbox'), findsOneWidget);
      expect(find.text('Merge PDFs'), findsOneWidget);
      expect(find.text('Compress'), findsOneWidget);
    });

    testWidgets('creates sample document and loads it in vault', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(const DocumentStudioScreen()));
      await tester.pumpAndSettle();

      final createButton = find.text('Create Sample Doc');
      expect(createButton, findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(createButton);
        await Future.delayed(const Duration(milliseconds: 600));
      });
      await tester.pumpAndSettle();

      // Navigated to Reader view
      expect(find.byType(DocumentReaderView), findsOneWidget);
    });
  });

  group('DocumentScannerView Widget Tests', () {
    testWidgets('renders camera viewfinder, torch control, and preset mode switcher', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(const DocumentScannerView(), size: const Size(400, 800)));
      await tester.pumpAndSettle();

      // Verify torch button
      expect(find.text('Auto'), findsOneWidget);

      // Verify presets
      expect(find.text('Document'), findsOneWidget);
      expect(find.text('ID Card 2-in-1'), findsOneWidget);
      expect(find.text('Book Spread'), findsOneWidget);
      expect(find.text('Receipt'), findsOneWidget);

      // Switch to ID Card preset
      await tester.tap(find.text('ID Card 2-in-1'));
      await tester.pumpAndSettle();
      expect(find.text('Capture Front side, then Back side for single A4 composite'), findsOneWidget);

      // Toggle Torch
      await tester.tap(find.text('Auto'));
      await tester.pumpAndSettle();
      expect(find.text('On'), findsOneWidget);
    });
  });

  group('DocumentCropView Interactive Loupe Tests', () {
    testWidgets('renders 4-corner crop controls, rotation, and auto-detect triggers', (tester) async {
      final page = DocumentPage(
        id: 'test_crop_pg',
        index: 0,
        rawImagePath: 'mock/path.bmp',
      );

      bool confirmed = false;

      await tester.pumpWidget(wrapWithMaterial(
        DocumentCropView(
          page: page,
          onCropConfirmed: () => confirmed = true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Perspective & Crop Adjustment'), findsOneWidget);
      expect(find.text('Auto-Detect'), findsOneWidget);
      expect(find.text('Confirm Crop'), findsOneWidget);

      // Rotate clockwise
      await tester.tap(find.byIcon(Icons.rotate_right_rounded));
      await tester.pumpAndSettle();
      expect(page.rotationDegrees, equals(90));

      // Reset to full frame
      await tester.tap(find.byIcon(Icons.crop_free_rounded));
      await tester.pumpAndSettle();

      // Confirm
      await tester.tap(find.text('Confirm Crop'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);
    });
  });

  group('DocumentReaderView 60fps Viewport Tests', () {
    testWidgets('renders continuous scroll pages, search find bar, and inspector', (tester) async {
      final project = DocumentProject(
        id: 'reader_proj_1',
        title: 'Master Service Agreement',
      );
      project.addPage(DocumentPage(
        id: 'p1',
        index: 0,
        rawImagePath: 'mock1.bmp',
        ocrResult: const OcrPageResult(
          pageIndex: 0,
          lines: [],
          fullText: 'Section 1. Definitions and Indemnity Clauses.\nSection 2. Governing Law.',
          meanConfidence: 0.99,
        ),
      ));
      project.addPage(DocumentPage(
        id: 'p2',
        index: 1,
        rawImagePath: 'mock2.bmp',
        ocrResult: const OcrPageResult(
          pageIndex: 1,
          lines: [],
          fullText: 'Section 3. Payment terms: \$50,000 net 30 days.\nSection 4. Termination.',
          meanConfidence: 0.98,
        ),
      ));

      await tester.pumpWidget(wrapWithMaterial(DocumentReaderView(project: project)));
      await tester.pumpAndSettle();

      expect(find.text('Master Service Agreement'), findsWidgets);
      expect(find.text('Thumbnails (2)'), findsOneWidget);

      // Open Search bar
      await tester.tap(find.byIcon(Icons.search_rounded));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);

      await tester.enterText(searchField, 'indemnity');
      await tester.pumpAndSettle();

      expect(find.text('Match 1 of 1'), findsOneWidget);

      // Open Inspector
      await tester.tap(find.byIcon(Icons.info_outline_rounded));
      await tester.pumpAndSettle();

      expect(find.text('Document Inspector'), findsOneWidget);
      expect(find.text('SHA-256 Integrity Seal'), findsOneWidget);
      expect(find.text('100% Offline Local • Never stored in Supabase'), findsOneWidget);
    });
  });

  group('DocumentPageOrganizerView Tests', () {
    testWidgets('renders page cards, rotates pages, and duplicates pages', (tester) async {
      final project = DocumentProject(
        id: 'organizer_proj',
        title: 'Discovery Bundle',
      );
      project.addPage(DocumentPage(id: 'pg1', index: 0, rawImagePath: 'm1.bmp'));
      project.addPage(DocumentPage(id: 'pg2', index: 1, rawImagePath: 'm2.bmp'));

      await tester.pumpWidget(wrapWithMaterial(DocumentPageOrganizerView(project: project)));
      await tester.pumpAndSettle();

      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 2'), findsOneWidget);
      expect(find.text('2 Pages • Drag cards to reorder • Tap to select'), findsOneWidget);

      // Rotate Page 1
      await tester.tap(find.byKey(const Key('rotate_page_0')));
      await tester.pumpAndSettle();
      expect(project.pages[0].rotationDegrees, equals(90));

      // Duplicate Page 1
      await tester.tap(find.byKey(const Key('duplicate_page_0')));
      await tester.pumpAndSettle();
      expect(project.pageCount, equals(3));
    });
  });

  group('TableExtractorView Tests', () {
    testWidgets('renders spreadsheet grid, allows cell editing and TSV copy', (tester) async {
      final table = TableMatrix(
        headers: ['Item', 'Quantity', 'Rate', 'Total'],
        rows: [
          ['Consulting', '10', '\$100.00', '\$1,000.00'],
          ['Software', '2', '\$500.00', '\$1,000.00'],
        ],
      );

      await tester.pumpWidget(wrapWithMaterial(TableExtractorView(
        table: table,
        documentTitle: 'Extracted Invoice Matrix',
      )));
      await tester.pumpAndSettle();

      expect(find.text('Extracted Invoice Matrix'), findsOneWidget);
      expect(find.text('2 Rows • 4 Columns'), findsOneWidget);
      expect(find.text('Consulting'), findsOneWidget);
      expect(find.text('\$1,000.00'), findsWidgets);

      // Edit Cell
      await tester.tap(find.text('Consulting'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Cell (R1, C1)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Principal Engineering');
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();

      expect(find.text('Principal Engineering'), findsOneWidget);
      expect(table.rows[0][0], equals('Principal Engineering'));
    });
  });

  group('DocumentToolboxView 5-Domain Hub Tests', () {
    testWidgets('renders all 5 domains and filters action tools', (tester) async {
      await tester.pumpWidget(wrapWithMaterial(const DocumentToolboxView()));
      await tester.pumpAndSettle();

      expect(find.text('Document Toolbox'), findsOneWidget);
      expect(find.text('Organize'), findsOneWidget);
      expect(find.text('Convert'), findsOneWidget);
      expect(find.text('Security'), findsOneWidget);
      expect(find.text('Optimize'), findsOneWidget);
      expect(find.text('Enhance'), findsOneWidget);

      // Organize domain shows Merge and Split
      expect(find.text('Merge Multiple PDFs'), findsOneWidget);
      expect(find.text('Split PDF by Range'), findsOneWidget);

      // Switch to Security
      await tester.tap(find.text('Security'));
      await tester.pumpAndSettle();
      expect(find.text('Protect with Password (AES-256)'), findsOneWidget);
      expect(find.text('Sanitize & Remove Metadata'), findsOneWidget);

      // Switch to Optimize
      await tester.tap(find.text('Optimize'));
      await tester.pumpAndSettle();
      expect(find.text('Compress PDF File Size'), findsOneWidget);
      expect(find.text('Lossless Flate Recompression'), findsOneWidget);

      // Switch to Enhance
      await tester.tap(find.text('Enhance'));
      await tester.pumpAndSettle();
      expect(find.text('Add Watermark Stamp'), findsOneWidget);
      expect(find.text('Add Page Numbers (Header/Footer)'), findsOneWidget);
    });
  });
}
