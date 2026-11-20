import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../models/document_project.dart';

/// Pure Dart Sandwich PDF Builder.
/// Renders authentic scanned documents with an invisible OCR text layer (TextRenderMode 3),
/// enabling native text selection, search, and copy-paste while preserving original scan visuals.
class SandwichPdfService {
  SandwichPdfService._();
  static final SandwichPdfService instance = SandwichPdfService._();

  /// Compiles a DocumentProject into a complete PDF byte buffer.
  Uint8List buildSandwichPdf(
    DocumentProject project, {
    String? watermarkText,
    bool addPageNumbers = true,
  }) {
    final buffer = BytesBuilder();
    buffer.add(utf8.encode('%PDF-1.7\n%\xE2\xE3\xCF\xD3\n'));

    final objects = <int, String>{};
    int currentObjId = 1;

    final catalogId = currentObjId++;
    final pagesId = currentObjId++;

    final pageObjectIds = <int>[];

    final isLetter = project.pageSize == 'Letter';
    final pageWidth = isLetter ? 612.0 : 595.28;
    final pageHeight = isLetter ? 792.0 : 841.89;
    final mediaBox = '[0 0 ${pageWidth.toStringAsFixed(2)} ${pageHeight.toStringAsFixed(2)}]';

    for (int p = 0; p < project.pages.length; p++) {
      final page = project.pages[p];
      final pageId = currentObjId++;
      final contentId = currentObjId++;
      pageObjectIds.add(pageId);

      final pageStream = StringBuffer();

      // 1. Visible Title and Page Header stream
      pageStream.writeln('BT');
      pageStream.writeln('/F1 12 Tf');
      pageStream.writeln('0 0 0 rg'); // Black text
      pageStream.writeln('50 ${(pageHeight - 50).toStringAsFixed(1)} Td');
      pageStream.writeln('(${_escapePdf(project.title)} - Page ${p + 1}) Tj');
      pageStream.writeln('ET');

      // 2. Invisible OCR "Sandwich" Text Layer (TextRenderMode 3)
      if (page.ocrResult != null && page.ocrResult!.allTokens.isNotEmpty) {
        pageStream.writeln('q'); // Push graphics state
        pageStream.writeln('BT');
        pageStream.writeln('/F1 10 Tf');
        pageStream.writeln('3 Tr'); // Mode 3: Neither fill nor stroke (Invisible Text)

        for (final token in page.ocrResult!.allTokens) {
          final tokenText = _escapePdf(token.text.trim());
          if (tokenText.isEmpty) continue;

          // Map normalized coords (0..1) to PDF page space (bottom-left origin)
          final x = (token.box.left * pageWidth).clamp(0.0, pageWidth - 10);
          final y = ((1.0 - (token.box.top + token.box.height)) * pageHeight).clamp(0.0, pageHeight - 10);
          final fontSize = (token.box.height * pageHeight).clamp(6.0, 36.0);

          pageStream.writeln('1 0 0 1 ${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)} Tm');
          pageStream.writeln('/F1 ${fontSize.toStringAsFixed(1)} Tf');
          pageStream.writeln('($tokenText) Tj');
        }

        pageStream.writeln('ET');
        pageStream.writeln('Q'); // Pop graphics state
      }

      // 3. Page Numbers Footer
      if (addPageNumbers) {
        pageStream.writeln('BT');
        pageStream.writeln('/F1 10 Tf');
        pageStream.writeln('0.4 0.4 0.4 rg'); // Gray
        final numText = 'Page ${p + 1} of ${project.pages.length}';
        pageStream.writeln('${(pageWidth / 2 - 30).toStringAsFixed(1)} 35 Td');
        pageStream.writeln('($numText) Tj');
        pageStream.writeln('ET');
      }

      // 4. Watermark Layer
      if (watermarkText != null && watermarkText.trim().isNotEmpty) {
        pageStream.writeln('q');
        pageStream.writeln('0.85 0.85 0.85 rg'); // Very light gray
        pageStream.writeln('BT');
        pageStream.writeln('/F1 32 Tf');
        pageStream.writeln('120 ${(pageHeight / 2).toStringAsFixed(1)} Td');
        pageStream.writeln('(${_escapePdf(watermarkText.trim())}) Tj');
        pageStream.writeln('ET');
        pageStream.writeln('Q');
      }

      final streamBytes = utf8.encode(pageStream.toString());
      final rotateClause = page.rotationDegrees > 0 ? '/Rotate ${page.rotationDegrees} ' : '';

      objects[pageId] =
          '<< /Type /Page /Parent $pagesId 0 R /MediaBox $mediaBox $rotateClause/Contents $contentId 0 R /Resources << /Font << /F1 5 0 R >> >> >>';
      objects[contentId] = '<< /Length ${streamBytes.length} >>\nstream\n${pageStream.toString()}endstream';
    }

    // Catalog & Pages
    objects[catalogId] = '<< /Type /Catalog /Pages $pagesId 0 R >>';
    final kidsArray = pageObjectIds.map((id) => '$id 0 R').join(' ');
    objects[pagesId] = '<< /Type /Pages /Kids [$kidsArray] /Count ${pageObjectIds.length} >>';

    // Standard Font (Helvetica)
    final fontId = currentObjId++;
    objects[fontId] = '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>';

    // Write all objects and track byte offsets
    final maxObj = currentObjId - 1;
    final offsets = <int, int>{};

    for (int i = 1; i <= maxObj; i++) {
      offsets[i] = buffer.length;
      final objContent = objects[i] ?? '<< >>';
      buffer.add(utf8.encode('$i 0 obj\n$objContent\nendobj\n'));
    }

    // XRef Table
    final startXref = buffer.length;
    buffer.add(utf8.encode('xref\n0 ${maxObj + 1}\n'));
    buffer.add(utf8.encode('0000000000 65535 f \n'));
    for (int i = 1; i <= maxObj; i++) {
      final off = offsets[i]!.toString().padLeft(10, '0');
      buffer.add(utf8.encode('$off 00000 n \n'));
    }

    // Trailer
    buffer.add(utf8.encode('trailer\n<< /Size ${maxObj + 1} /Root $catalogId 0 R >>\n'));
    buffer.add(utf8.encode('startxref\n$startXref\n%%EOF\n'));

    return buffer.toBytes();
  }

  /// Exports the sandwich PDF directly to disk.
  Future<File> exportToFile({
    required DocumentProject project,
    required File targetFile,
    String? watermarkText,
    bool addPageNumbers = true,
  }) async {
    final bytes = buildSandwichPdf(
      project,
      watermarkText: watermarkText,
      addPageNumbers: addPageNumbers,
    );
    if (!targetFile.parent.existsSync()) {
      targetFile.parent.createSync(recursive: true);
    }
    return targetFile.writeAsBytes(bytes, flush: true);
  }

  String _escapePdf(String text) {
    return text.replaceAll(r'\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');
  }
}
