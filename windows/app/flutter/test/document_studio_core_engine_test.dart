import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:peerlink/core/document_studio/document_studio.dart';
import 'package:peerlink/core/file_converter_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() {
    tempDir = Directory.systemTemp.createTempSync('document_studio_core_test_');
  });

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('NormalizedQuad and Point2D Geometry Tests', () {
    test('Point2D clamp, distance, and serialization', () {
      final p1 = const Point2D(-0.2, 1.5).clamp();
      expect(p1.x, equals(0.0));
      expect(p1.y, equals(1.0));

      const p2 = Point2D(0.0, 0.0);
      const p3 = Point2D(3.0, 4.0);
      expect(p2.distanceTo(p3), closeTo(5.0, 1e-5));

      final json = p3.toJson();
      final restored = Point2D.fromJson(json);
      expect(restored, equals(p3));
    });

    test('NormalizedQuad calculates area correctly using Shoelace formula', () {
      // Unit square area should be 1.0
      final unitQuad = NormalizedQuad.fullFrame();
      expect(unitQuad.area, closeTo(1.0, 1e-5));

      // Centered 0.5 x 0.5 box area should be 0.25
      const smallQuad = NormalizedQuad(
        topLeft: Point2D(0.25, 0.25),
        topRight: Point2D(0.75, 0.25),
        bottomRight: Point2D(0.75, 0.75),
        bottomLeft: Point2D(0.25, 0.75),
      );
      expect(smallQuad.area, closeTo(0.25, 1e-5));
    });

    test('NormalizedQuad convexity and bowtie prevention', () {
      final validQuad = NormalizedQuad.defaultBounds();
      expect(validQuad.isConvex, isTrue);
      expect(validQuad.hasBowtie, isFalse);
      expect(validQuad.isValidDocumentQuad(), isTrue);

      // Self-intersecting bowtie polygon (crossing diagonals)
      const bowtieQuad = NormalizedQuad(
        topLeft: Point2D(0.1, 0.1),
        topRight: Point2D(0.9, 0.9), // crossed
        bottomRight: Point2D(0.9, 0.1),
        bottomLeft: Point2D(0.1, 0.9),
      );
      expect(bowtieQuad.hasBowtie, isTrue);
      expect(bowtieQuad.isValidDocumentQuad(), isFalse);
    });

    test('NormalizedQuad JSON serialization roundtrip', () {
      final original = NormalizedQuad.defaultBounds();
      final json = original.toJson();
      final restored = NormalizedQuad.fromJson(json);

      expect(restored.topLeft, equals(original.topLeft));
      expect(restored.topRight, equals(original.topRight));
      expect(restored.bottomRight, equals(original.bottomRight));
      expect(restored.bottomLeft, equals(original.bottomLeft));
    });
  });

  group('DocumentPerspectiveService Tests', () {
    final perspectiveService = DocumentPerspectiveService.instance;

    test('computeHomography and invert3x3 solve affine matrix', () {
      final src = [
        const Point2D(0.0, 0.0),
        const Point2D(100.0, 0.0),
        const Point2D(100.0, 100.0),
        const Point2D(0.0, 100.0),
      ];
      final dst = [
        const Point2D(0.0, 0.0),
        const Point2D(200.0, 0.0),
        const Point2D(200.0, 200.0),
        const Point2D(0.0, 200.0),
      ];

      final h = perspectiveService.computeHomography(src, dst);
      expect(h.length, equals(9));
      expect(h[8], equals(1.0));

      final invH = perspectiveService.invert3x3(h);
      expect(invH.length, equals(9));
    });

    test('warpBmp warps 24-bit BMP image cleanly', () {
      // Create a solid 100x100 test BMP image
      final bmpBytes = FileConverterService.instance.createSolidBmp(
        width: 100,
        height: 100,
        red: 220,
        green: 220,
        blue: 220,
      );

      final quad = const NormalizedQuad(
        topLeft: Point2D(0.1, 0.1),
        topRight: Point2D(0.9, 0.1),
        bottomRight: Point2D(0.9, 0.9),
        bottomLeft: Point2D(0.1, 0.9),
      );

      final warped = perspectiveService.warpBmp(bmpBytes, quad, outWidth: 80, outHeight: 80);
      expect(warped.length, greaterThan(54));
      // Check BMP magic bytes
      expect(warped[0], equals(0x42));
      expect(warped[1], equals(0x4D));
    });

    test('applyDocumentFilter applies grayscale and Otsu B&W', () {
      final bmpBytes = FileConverterService.instance.createSolidBmp(
        width: 20,
        height: 20,
        red: 200,
        green: 150,
        blue: 100,
      );

      final gray = perspectiveService.applyDocumentFilter(bmpBytes, DocScanFilterPreset.grayscale);
      expect(gray.length, equals(bmpBytes.length));

      final bw = perspectiveService.applyDocumentFilter(bmpBytes, DocScanFilterPreset.bwOtsu);
      expect(bw.length, equals(bmpBytes.length));
    });
  });

  group('TableExtractorService & TableMatrix Tests', () {
    final tableService = TableExtractorService.instance;

    test('extractTableFromOcrTokens clusters tokens into structured table', () {
      final tokens = [
        const OcrToken(text: 'Item', box: NormalizedRect(left: 0.10, top: 0.10, width: 0.15, height: 0.03), confidence: 0.99),
        const OcrToken(text: 'Price', box: NormalizedRect(left: 0.40, top: 0.10, width: 0.15, height: 0.03), confidence: 0.98),
        const OcrToken(text: 'Widget', box: NormalizedRect(left: 0.10, top: 0.15, width: 0.15, height: 0.03), confidence: 0.95),
        const OcrToken(text: '\$15.00', box: NormalizedRect(left: 0.40, top: 0.15, width: 0.15, height: 0.03), confidence: 0.94),
        const OcrToken(text: 'Gadget', box: NormalizedRect(left: 0.10, top: 0.20, width: 0.15, height: 0.03), confidence: 0.96),
        const OcrToken(text: '\$32.50', box: NormalizedRect(left: 0.40, top: 0.20, width: 0.15, height: 0.03), confidence: 0.97),
      ];

      final table = tableService.extractTableFromOcrTokens(tokens);
      expect(table.headers.length, greaterThanOrEqualTo(2));
      expect(table.rows.length, equals(2));

      final csv = table.toCsv();
      expect(csv, contains('Widget'));
      expect(csv, contains('\$15.00'));
      expect(csv, contains('Gadget'));

      final tsv = table.toTsv();
      expect(tsv, contains('\t'));

      final md = table.toMarkdown();
      expect(md, contains('|'));
      expect(md, contains('---'));
    });

    test('extractTableFromText parses CSV and Markdown strings', () {
      const csvData = 'Product,Quantity,Cost\nApple,5,\$2.50\nBanana,12,\$3.00';
      final table = tableService.extractTableFromText(csvData);

      expect(table.headers, equals(['Product', 'Quantity', 'Cost']));
      expect(table.rowCount, equals(2));
      expect(table.rows[0], equals(['Apple', '5', '\$2.50']));

      table.updateCell(0, 0, 'Honeycrisp Apple');
      expect(table.rows[0][0], equals('Honeycrisp Apple'));

      table.addRow(['Orange', '8', '\$4.00']);
      expect(table.rowCount, equals(3));
    });
  });

  group('SandwichPdfService & Invisible Text Layer Tests', () {
    final sandwichService = SandwichPdfService.instance;

    test('buildSandwichPdf injects TextRenderMode 3 invisible glyph stream', () {
      final project = DocumentProject(
        id: 'test_sandwich_proj',
        title: 'Searchable Invoice',
      );

      final ocrTokens = [
        const OcrToken(text: 'INVOICE', box: NormalizedRect(left: 0.1, top: 0.1, width: 0.2, height: 0.04), confidence: 0.99),
        const OcrToken(text: 'TOTAL: \$1,200.00', box: NormalizedRect(left: 0.1, top: 0.3, width: 0.3, height: 0.03), confidence: 0.98),
      ];

      final page = DocumentPage(
        id: 'page_1',
        index: 0,
        rawImagePath: 'mock/path.bmp',
        ocrResult: OcrPageResult(
          pageIndex: 0,
          lines: [OcrLine(tokens: ocrTokens, box: const NormalizedRect(left: 0.1, top: 0.1, width: 0.3, height: 0.3), text: 'INVOICE TOTAL: \$1,200.00')],
          fullText: 'INVOICE TOTAL: \$1,200.00',
          meanConfidence: 0.985,
        ),
      );

      project.addPage(page);

      final pdfBytes = sandwichService.buildSandwichPdf(
        project,
        watermarkText: 'CONFIDENTIAL',
        addPageNumbers: true,
      );

      final pdfString = utf8.decode(pdfBytes, allowMalformed: true);

      // Verify PDF-1.7 compliance
      expect(pdfString.startsWith('%PDF-1.7'), isTrue);
      // Verify invisible text rendering mode 3
      expect(pdfString, contains('3 Tr'));
      // Verify tokens are present in the PDF stream
      expect(pdfString, contains('(INVOICE) Tj'));
      expect(pdfString, contains('CONFIDENTIAL'));
      expect(pdfString, contains('Page 1 of 1'));
      // Verify xref and trailer
      expect(pdfString, contains('startxref'));
      expect(pdfString.trimRight().endsWith('%%EOF'), isTrue);
    });
  });

  group('DocumentToolboxService Operations Tests', () {
    final toolbox = DocumentToolboxService.instance;

    test('calculateSha256 computes accurate streaming hash', () async {
      final testFile = File('${tempDir.path}/sha_test.txt');
      await testFile.writeAsString('PeerLink Document Studio Cryptographic Verification');

      final hash = await toolbox.calculateSha256(testFile);
      expect(hash.length, equals(64)); // 256 bits = 64 hex characters

      final byteHash = toolbox.calculateSha256Bytes(utf8.encode('PeerLink Document Studio Cryptographic Verification'));
      expect(hash, equals(byteHash));
    });

    test('mergePdfs, splitPdf, compressPdf, and sanitizeMetadata', () async {
      final pdf1 = File('${tempDir.path}/doc1.pdf');
      final pdf2 = File('${tempDir.path}/doc2.pdf');

      final proj1 = DocumentProject(id: 'p1', title: 'Part 1')..addPage(DocumentPage(id: 'pg1', index: 0, rawImagePath: 'mock.bmp'));
      final proj2 = DocumentProject(id: 'p2', title: 'Part 2')..addPage(DocumentPage(id: 'pg2', index: 0, rawImagePath: 'mock.bmp'));

      await SandwichPdfService.instance.exportToFile(project: proj1, targetFile: pdf1);
      await SandwichPdfService.instance.exportToFile(project: proj2, targetFile: pdf2);

      // 1. Merge
      final mergedPdf = File('${tempDir.path}/merged.pdf');
      await toolbox.mergePdfs(sourcePdfs: [pdf1, pdf2], targetPdf: mergedPdf, title: 'Consolidated Case');
      expect(mergedPdf.existsSync(), isTrue);
      expect(mergedPdf.lengthSync(), greaterThan(100));

      // 2. Split
      final splitDir = Directory('${tempDir.path}/split_output');
      final splitResults = await toolbox.splitPdf(sourcePdf: mergedPdf, outputDir: splitDir, splitPoints: [1]);
      expect(splitResults.length, equals(2));

      // 3. Compress
      final compressedPdf = File('${tempDir.path}/compressed.pdf');
      await toolbox.compressPdf(sourcePdf: mergedPdf, targetPdf: compressedPdf);
      expect(compressedPdf.existsSync(), isTrue);

      // 4. Sanitize
      final sanitizedPdf = File('${tempDir.path}/sanitized.pdf');
      await toolbox.sanitizeMetadata(sourcePdf: mergedPdf, targetPdf: sanitizedPdf);
      expect(sanitizedPdf.existsSync(), isTrue);

      // 5. Encrypt with AES-256
      final encPdf = File('${tempDir.path}/encrypted.pdf');
      await toolbox.encryptPdf(sourcePdf: mergedPdf, targetPdf: encPdf, password: 'SecurePassword123');
      expect(encPdf.existsSync(), isTrue);
      final encString = utf8.decode(await encPdf.readAsBytes(), allowMalformed: true);
      expect(encString, contains('/Encrypt'));
    });
  });

  group('DocumentStudioService Orchestrator Tests', () {
    final studio = DocumentStudioService.instance;

    test('Complete Project Lifecycle: create, add pages, sidecar save/load, export PDF with SHA-256', () async {
      final project = studio.createNewProject(title: 'Legal Contract Review', presetMode: DocScanPresetMode.document);
      expect(studio.activeProject, equals(project));

      // Create a mock raw image
      final mockRaw = File('${tempDir.path}/contract_page1.bmp');
      final bmpBytes = FileConverterService.instance.createSolidBmp(width: 80, height: 80, red: 240, green: 240, blue: 240);
      await mockRaw.writeAsBytes(bmpBytes);

      final page = studio.addRawPage(rawImageFile: mockRaw, filter: DocScanFilterPreset.documentSharp);
      expect(project.pageCount, equals(1));
      expect(page.filter, equals(DocScanFilterPreset.documentSharp));

      // Process page
      final processedFile = await studio.processPage(page: page, cacheDir: Directory('${tempDir.path}/cache'));
      expect(processedFile.existsSync(), isTrue);
      expect(page.processedImagePath, equals(processedFile.path));

      // Table extraction simulation
      const simulatedInvoice = 'Item,Qty,Rate,Amount\nConsulting Services,10,\$150.00,\$1,500.00\nSoftware License,1,\$800.00,\$800.00';
      final table = studio.extractTableForPage(0, simulatedText: simulatedInvoice);
      expect(table.rowCount, equals(2));
      expect(table.headers, equals(['Item', 'Qty', 'Rate', 'Amount']));

      // Save project sidecar (.pldoc)
      final sidecarFile = await studio.saveProjectSidecar(tempDir);
      expect(sidecarFile.existsSync(), isTrue);
      expect(sidecarFile.path.endsWith('.pldoc'), isTrue);

      // Load project sidecar
      final loadedProject = await studio.loadProjectSidecar(sidecarFile);
      expect(loadedProject.title, equals('Legal Contract Review'));
      expect(loadedProject.pageCount, equals(1));
      expect(loadedProject.pages.first.table?.rowCount, equals(2));

      // Export to final PDF
      final targetPdf = File('${tempDir.path}/Final_Contract.pdf');
      final exportedPdf = await studio.exportProjectToPdf(targetPdfFile: targetPdf, addPageNumbers: true);
      expect(exportedPdf.existsSync(), isTrue);
      expect(exportedPdf.lengthSync(), greaterThan(200));

      // Verify SHA-256 metadata attached
      expect(studio.activeProject?.metadata?.sha256Hash.length, equals(64));

      // Recent documents list
      final recents = studio.listRecentDocuments(tempDir);
      expect(recents.any((f) => f.path.endsWith('.pdf')), isTrue);
      expect(recents.any((f) => f.path.endsWith('.pldoc')), isTrue);
    });
  });
}
