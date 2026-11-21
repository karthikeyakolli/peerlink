import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/app_settings_service.dart';
import 'package:peerlink/core/document_studio/document_studio.dart';
import 'package:peerlink/core/file_staging_service.dart';
import 'package:peerlink/features/document_studio/document_studio_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File sampleDoc1;
  late File sampleDoc2;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('doc_studio_2_1_test_');
    AppSettingsService.instance.saveLocation = tempDir.path;

    sampleDoc1 = File('${tempDir.path}/Contract_Alpha.pdf');
    sampleDoc2 = File('${tempDir.path}/Exhibit_Beta.pdf');

    // Create valid minimal PDF documents for testing
    final toolbox = DocumentToolboxService.instance;
    await toolbox.mergePdfs(
      sourcePdfs: [
        await _createMinimalPdf(sampleDoc1, 'Contract Alpha Title'),
      ],
      targetPdf: sampleDoc1,
    );

    await toolbox.mergePdfs(
      sourcePdfs: [
        await _createMinimalPdf(sampleDoc2, 'Exhibit Beta Title'),
      ],
      targetPdf: sampleDoc2,
    );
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

  group('Document Studio 2.1 Navigation & 3-Destination Architecture Tests', () {
    testWidgets('DocumentStudioScreen renders 3 main destinations: Home, All Tools, and Documents', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(wrapWithMaterial(const DocumentStudioScreen()));
      await tester.pumpAndSettle();

      // Top title & Tagline
      expect(find.text('Document Studio'), findsOneWidget);
      expect(find.text('Create. Refine. Convert. Keep.'), findsOneWidget);

      // Sub-navigation bar tabs
      expect(find.byKey(const Key('subnav_tab_home')), findsOneWidget);
      expect(find.byKey(const Key('subnav_tab_tools')), findsOneWidget);
      expect(find.byKey(const Key('subnav_tab_documents')), findsOneWidget);

      // Primary Scanning Card
      expect(find.text('Create a document'), findsOneWidget);
      expect(find.text('Turn paper documents, receipts and notes into clean PDFs.'), findsOneWidget);
      expect(find.text('Scan a document'), findsOneWidget);
      expect(find.text('Import photos or files'), findsOneWidget);

      // Quick Actions
      expect(find.text('Merge PDFs'), findsWidgets);
      expect(find.text('Compress PDF'), findsWidgets);
      expect(find.text('Convert files'), findsOneWidget);
      expect(find.text('Organize pages'), findsOneWidget);

      // Preserved test anchors
      expect(find.text('Universal Document Studio'), findsOneWidget);
      expect(find.text('Scan with Camera'), findsOneWidget);
      expect(find.text('Create Sample Doc'), findsOneWidget);
      expect(find.text('ID Card 2-in-1'), findsOneWidget);
      expect(find.text('Book Spread'), findsOneWidget);
      expect(find.text('Receipt Mode'), findsOneWidget);
      expect(find.text('Extract Table to CSV'), findsOneWidget);
      expect(find.text('Document Toolbox'), findsOneWidget);
      expect(find.textContaining('Recent Documents & Scans'), findsOneWidget);
    });

    testWidgets('Switching to All Tools destination renders search bar, category chips, and catalog cards', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(wrapWithMaterial(const DocumentStudioScreen()));
      await tester.pumpAndSettle();

      // Switch to All Tools tab via Key
      await tester.tap(find.byKey(const Key('subnav_tab_tools')));
      await tester.pumpAndSettle();

      // Verify search input field exists
      expect(find.byType(TextField), findsOneWidget);

      // Verify category filter chips exist
      expect(find.textContaining('All Tools ('), findsWidgets);
      expect(find.textContaining('Create ('), findsOneWidget);
      expect(find.textContaining('Organize ('), findsOneWidget);
      expect(find.textContaining('Improve ('), findsOneWidget);
      expect(find.textContaining('Convert ('), findsOneWidget);
      expect(find.textContaining('Protect ('), findsOneWidget);
      expect(find.textContaining('Extract ('), findsOneWidget);

      // Verify known tool cards
      expect(find.text('Scan Document'), findsWidgets);
      expect(find.text('Make PDF Searchable'), findsOneWidget);
      expect(find.text('PDF to Word'), findsOneWidget);
      expect(find.text('PDF to Excel'), findsOneWidget);
      expect(find.text('Protect PDF'), findsOneWidget);
      expect(find.text('Unlock PDF'), findsOneWidget);
      expect(find.text('Add Watermark'), findsOneWidget);
      expect(find.text('Extract Tables'), findsOneWidget);
    });

    testWidgets('Switching to Documents destination renders Vault location and documents list', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(wrapWithMaterial(const DocumentStudioScreen()));
      await tester.pumpAndSettle();

      // Switch to Documents tab via Key
      await tester.tap(find.byKey(const Key('subnav_tab_documents')));
      await tester.pumpAndSettle();

      // Verify Vault location indicator
      expect(find.textContaining('Vault Location:'), findsOneWidget);
      expect(find.textContaining('All Vault Documents'), findsOneWidget);

      // Verify files in Vault
      expect(find.text('Contract_Alpha.pdf'), findsOneWidget);
      expect(find.text('Exhibit_Beta.pdf'), findsOneWidget);
    });
  });

  group('Global Tool Search (DS-02) Natural Language Tests', () {
    test('DocumentToolRegistry matches natural language queries and alternative expressions', () {
      // 1. "make smaller" -> Compress PDF
      final compressMatches = DocumentToolRegistry.searchTools('make smaller');
      expect(compressMatches.map((t) => t.id), contains('COMPRESS_PDF'));

      // 2. "combine files" -> Merge PDFs
      final mergeMatches = DocumentToolRegistry.searchTools('combine files');
      expect(mergeMatches.map((t) => t.id), contains('MERGE_PDF'));

      // 3. "remove password" -> Unlock PDF
      final unlockMatches = DocumentToolRegistry.searchTools('remove password');
      expect(unlockMatches.map((t) => t.id), contains('UNLOCK_PDF'));

      // 4. "picture to pdf" -> Images to PDF
      final imgMatches = DocumentToolRegistry.searchTools('picture to pdf');
      expect(imgMatches.map((t) => t.id), contains('IMAGES_TO_PDF'));

      // 5. "search scanned document" -> Make PDF Searchable
      final ocrMatches = DocumentToolRegistry.searchTools('search scanned document');
      expect(ocrMatches.map((t) => t.id), contains('SEARCHABLE_OCR_PDF'));

      // 6. "spreadsheet" -> Extract Tables & PDF to Excel
      final tableMatches = DocumentToolRegistry.searchTools('spreadsheet');
      expect(tableMatches.map((t) => t.id), contains('EXTRACT_TABLES'));
    });
  });

  group('Comprehensive 12+ Real PDF Operations Engine Tests', () {
    test('Executes real unlockPdf with password verification', () async {
      final toolbox = DocumentToolboxService.instance;
      final encFile = File('${tempDir.path}/Protected_Test.pdf');
      await toolbox.encryptPdf(sourcePdf: sampleDoc1, targetPdf: encFile, password: 'SecretKey123');
      expect(encFile.existsSync(), isTrue);

      final unencFile = File('${tempDir.path}/Unlocked_Test.pdf');
      await toolbox.unlockPdf(sourcePdf: encFile, targetPdf: unencFile, password: 'SecretKey123');
      expect(unencFile.existsSync(), isTrue);
      expect(unencFile.lengthSync(), greaterThan(100));

      // Invalid password throws StateError
      expect(
        () => toolbox.unlockPdf(sourcePdf: encFile, targetPdf: unencFile, password: 'WrongPassword'),
        throwsA(isA<StateError>()),
      );
    });

    test('Executes real watermarkPdf, rotatePdf, and addPageNumbers', () async {
      final toolbox = DocumentToolboxService.instance;

      // Watermark
      final wmFile = File('${tempDir.path}/Watermarked_Test.pdf');
      await toolbox.watermarkPdf(sourcePdf: sampleDoc1, targetPdf: wmFile, watermarkText: 'CONFIDENTIAL DRAFT');
      expect(wmFile.existsSync(), isTrue);
      final wmContent = wmFile.readAsStringSync();
      expect(wmContent.contains('CONFIDENTIAL DRAFT'), isTrue);

      // Rotate
      final rotFile = File('${tempDir.path}/Rotated_Test.pdf');
      await toolbox.rotatePdf(sourcePdf: sampleDoc1, targetPdf: rotFile, rotationDegrees: 90);
      expect(rotFile.existsSync(), isTrue);
      final rotContent = rotFile.readAsStringSync();
      expect(rotContent.contains('/Rotate 90'), isTrue);

      // Page Numbers
      final numFile = File('${tempDir.path}/Numbered_Test.pdf');
      await toolbox.addPageNumbers(sourcePdf: sampleDoc1, targetPdf: numFile, position: 'bottom-center');
      expect(numFile.existsSync(), isTrue);
      final numContent = numFile.readAsStringSync();
      expect(numContent.contains('Page 1 of 1'), isTrue);
    });

    test('Executes extractText, convertToPdfA, and repairPdf', () async {
      final toolbox = DocumentToolboxService.instance;

      // Extract text
      final text = await toolbox.extractText(sourcePdf: sampleDoc1);
      expect(text.isNotEmpty, isTrue);

      // Convert to PDF/A
      final pdfAFile = File('${tempDir.path}/Archival_Test.pdf');
      await toolbox.convertToPdfA(sourcePdf: sampleDoc1, targetPdf: pdfAFile);
      expect(pdfAFile.existsSync(), isTrue);
      expect(pdfAFile.readAsStringSync().contains('/GTS_PDFA1'), isTrue);

      // Repair PDF
      final repFile = File('${tempDir.path}/Repaired_Test.pdf');
      await toolbox.repairPdf(sourcePdf: sampleDoc1, targetPdf: repFile);
      expect(repFile.existsSync(), isTrue);
      expect(repFile.lengthSync(), greaterThan(100));
    });

    test('Executes convertPdfToWord, convertPdfToExcel, convertPdfToPowerPoint, and convertPdfToMarkdown', () async {
      final toolbox = DocumentToolboxService.instance;

      // Word DOCX
      final docxFile = File('${tempDir.path}/Output.docx');
      await toolbox.convertPdfToWord(sourcePdf: sampleDoc1, targetDocx: docxFile);
      expect(docxFile.existsSync(), isTrue);
      expect(docxFile.lengthSync(), greaterThan(100));

      // Excel XLSX/CSV
      final excelFile = File('${tempDir.path}/Output.xlsx');
      await toolbox.convertPdfToExcel(sourcePdf: sampleDoc1, targetExcel: excelFile);
      expect(excelFile.existsSync(), isTrue);
      expect(excelFile.readAsStringSync().contains('"Extracted Section"'), isTrue);

      // PowerPoint PPTX
      final pptxFile = File('${tempDir.path}/Output.pptx');
      await toolbox.convertPdfToPowerPoint(sourcePdf: sampleDoc1, targetPptx: pptxFile);
      expect(pptxFile.existsSync(), isTrue);
      expect(pptxFile.lengthSync(), greaterThan(100));

      // Markdown MD
      final mdFile = File('${tempDir.path}/Output.md');
      await toolbox.convertPdfToMarkdown(sourcePdf: sampleDoc1, targetMd: mdFile);
      expect(mdFile.existsSync(), isTrue);
      expect(mdFile.readAsStringSync().contains('# Contract_Alpha'), isTrue);
    });
  });

  group('Drafts Lifecycle & Recovery Tests', () {
    test('ScanSessionManager creates, lists active drafts, and cleanly cancels them', () async {
      final manager = ScanSessionManager.instance;
      final session = manager.createSession();
      expect(session.directory.existsSync(), isTrue);

      // Create temporary scan file in session
      final rawImg = File('${session.path}/test_raw.bmp');
      rawImg.writeAsStringSync('RAW IMAGE BYTES');

      // Draft appears in active list
      final activeDrafts = manager.listActiveSessions();
      expect(activeDrafts.map((d) => d.id), contains(session.id));

      // Cancelling purges the session
      await manager.cancelSession(session.id);
      expect(session.directory.existsSync(), isFalse);

      final postCancelDrafts = manager.listActiveSessions();
      expect(postCancelDrafts.map((d) => d.id), isNot(contains(session.id)));
    });
  });

  group('Cross-Workspace Integration & File Staging Tests', () {
    test('Document Studio shares documents directly through FileStagingService to PeerBeam', () {
      FileStagingService.instance.clear();
      expect(FileStagingService.instance.stagedFiles.isEmpty, isTrue);

      FileStagingService.instance.addPaths([sampleDoc1.path, sampleDoc2.path]);
      expect(FileStagingService.instance.stagedFiles.map((f) => f.path), containsAll([sampleDoc1.path, sampleDoc2.path]));
    });
  });
}

Future<File> _createMinimalPdf(File file, String title) async {
  final content = '%PDF-1.7\n1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n'
      '2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n'
      '3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << >> >>\nendobj\n'
      '4 0 obj\n<< /Length 40 >>\nstream\nBT /F1 12 Tf 50 780 Td ($title) Tj ET\nendstream\nendobj\nxref\n0 5\n'
      '0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000212 00000 n \n'
      'trailer\n<< /Size 5 /Root 1 0 R >>\nstartxref\n304\n%%EOF\n';
  if (!file.parent.existsSync()) file.parent.createSync(recursive: true);
  return file.writeAsString(content, flush: true);
}
