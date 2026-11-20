import '../models/ocr_models.dart';
import '../models/table_models.dart';

/// Service responsible for extracting structured tabular data from OCR token bounding boxes
/// or raw textual transcripts, producing editable TableMatrix models and standard CSV/TSV exports.
class TableExtractorService {
  TableExtractorService._();
  static final TableExtractorService instance = TableExtractorService._();

  /// Clusters spatial OCR tokens into rows and columns to reconstruct table geometry.
  TableMatrix extractTableFromOcrTokens(
    List<OcrToken> tokens, {
    double rowYThreshold = 0.018,
    double columnGutterThreshold = 0.035,
  }) {
    if (tokens.isEmpty) {
      return TableMatrix(headers: [], rows: []);
    }

    // 1. Sort tokens vertically (top-to-bottom), then horizontally (left-to-right)
    final sorted = List<OcrToken>.from(tokens)
      ..sort((a, b) {
        final dy = a.box.centerY.compareTo(b.box.centerY);
        if (dy != 0) return dy;
        return a.box.left.compareTo(b.box.left);
      });

    // 2. Cluster tokens into horizontal rows based on Y-centroid proximity
    final rowClusters = <List<OcrToken>>[];
    for (final token in sorted) {
      bool added = false;
      for (final cluster in rowClusters) {
        final avgY = cluster.fold<double>(0.0, (s, t) => s + t.box.centerY) / cluster.length;
        if ((token.box.centerY - avgY).abs() <= rowYThreshold) {
          cluster.add(token);
          added = true;
          break;
        }
      }
      if (!added) {
        rowClusters.add([token]);
      }
    }

    // Sort tokens within each cluster from left to right
    for (final cluster in rowClusters) {
      cluster.sort((a, b) => a.box.left.compareTo(b.box.left));
    }

    if (rowClusters.isEmpty) {
      return TableMatrix(headers: [], rows: []);
    }

    // 3. Detect global column boundaries by sampling X-intervals
    final allLefts = <double>[];
    for (final cluster in rowClusters) {
      for (final t in cluster) {
        allLefts.add(t.box.left);
      }
    }
    allLefts.sort();

    final columnAnchors = <double>[];
    for (final x in allLefts) {
      if (columnAnchors.isEmpty) {
        columnAnchors.add(x);
      } else {
        final last = columnAnchors.last;
        if ((x - last).abs() > columnGutterThreshold) {
          columnAnchors.add(x);
        }
      }
    }

    final columnCount = columnAnchors.length;

    // 4. Map row clusters to cells in the matrix
    final matrixRows = <List<String>>[];
    for (final cluster in rowClusters) {
      final cells = List<String>.filled(columnCount, '');
      for (final token in cluster) {
        int bestCol = 0;
        double minDistance = double.infinity;
        for (int c = 0; c < columnAnchors.length; c++) {
          final dist = (token.box.left - columnAnchors[c]).abs();
          if (dist < minDistance) {
            minDistance = dist;
            bestCol = c;
          }
        }
        cells[bestCol] = cells[bestCol].isEmpty
            ? token.text
            : '${cells[bestCol]} ${token.text}'.trim();
      }
      matrixRows.add(cells);
    }

    // First row defaults to headers, subsequent rows to body
    final headers = matrixRows.isNotEmpty ? matrixRows.first : <String>[];
    final bodyRows = matrixRows.length > 1 ? matrixRows.sublist(1) : <List<String>>[];

    return TableMatrix(
      headers: headers,
      rows: bodyRows,
    );
  }

  /// Extracts table from raw multi-line text (e.g. pasted CSV, TSV, or markdown).
  TableMatrix extractTableFromText(String rawText) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return TableMatrix(headers: [], rows: []);
    }

    // Detect delimiter: tab, pipe, or comma
    String delimiter = ',';
    final firstLine = lines.first;
    if (firstLine.contains('\t')) {
      delimiter = '\t';
    } else if (firstLine.contains('|')) {
      return _parseMarkdownTable(lines);
    }

    final parsedRows = lines.map((l) => _splitDelimitedRow(l, delimiter)).toList();
    final headers = parsedRows.isNotEmpty ? parsedRows.first : <String>[];
    final bodyRows = parsedRows.length > 1 ? parsedRows.sublist(1) : <List<String>>[];

    return TableMatrix(
      headers: headers,
      rows: bodyRows,
    );
  }

  TableMatrix _parseMarkdownTable(List<String> lines) {
    final rows = <List<String>>[];
    for (final line in lines) {
      if (line.contains('---')) continue; // Skip markdown separator line
      final parts = line
          .split('|')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.isNotEmpty) {
        rows.add(parts);
      }
    }
    final headers = rows.isNotEmpty ? rows.first : <String>[];
    final body = rows.length > 1 ? rows.sublist(1) : <List<String>>[];
    return TableMatrix(headers: headers, rows: body);
  }

  List<String> _splitDelimitedRow(String row, String delimiter) {
    final result = <String>[];
    final buffer = StringBuffer();
    bool insideQuotes = false;

    for (int i = 0; i < row.length; i++) {
      final char = row[i];
      if (char == '"') {
        if (insideQuotes && i + 1 < row.length && row[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          insideQuotes = !insideQuotes;
        }
      } else if (char == delimiter && !insideQuotes) {
        result.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    result.add(buffer.toString().trim());
    return result;
  }
}
