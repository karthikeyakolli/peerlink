import 'ocr_models.dart';

/// Single cell inside an extracted tabular structure.
class TableCell {
  final int row;
  final int col;
  final int rowSpan;
  final int colSpan;
  String text;
  final double confidence;
  final bool isHeader;

  TableCell({
    required this.row,
    required this.col,
    this.rowSpan = 1,
    this.colSpan = 1,
    required this.text,
    this.confidence = 1.0,
    this.isHeader = false,
  });

  bool get isNumeric => RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text.trim());

  Map<String, dynamic> toJson() => {
        'row': row,
        'col': col,
        'rowSpan': rowSpan,
        'colSpan': colSpan,
        'text': text,
        'confidence': confidence,
        'isHeader': isHeader,
      };

  factory TableCell.fromJson(Map<String, dynamic> json) {
    return TableCell(
      row: json['row'] as int,
      col: json['col'] as int,
      rowSpan: json['rowSpan'] as int? ?? 1,
      colSpan: json['colSpan'] as int? ?? 1,
      text: json['text'] as String,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 1.0,
      isHeader: json['isHeader'] as bool? ?? false,
    );
  }
}

/// 2D Matrix of structured tabular data extracted from scanned documents or PDFs.
class TableMatrix {
  List<String> headers;
  List<List<String>> rows;
  final NormalizedRect? boundingBox;

  TableMatrix({
    required this.headers,
    required this.rows,
    this.boundingBox,
  });

  int get rowCount => rows.length;
  int get columnCount => headers.isNotEmpty ? headers.length : (rows.isNotEmpty ? rows.first.length : 0);

  /// Updates text of a specific cell.
  void updateCell(int row, int col, String value) {
    if (row < 0 || row >= rows.length) return;
    if (col < 0 || col >= rows[row].length) return;
    rows[row][col] = value;
  }

  /// Appends or inserts a new row.
  void addRow(List<String> values, {int? index}) {
    final padded = List<String>.from(values);
    while (padded.length < columnCount) {
      padded.add('');
    }
    if (index != null && index >= 0 && index <= rows.length) {
      rows.insert(index, padded);
    } else {
      rows.add(padded);
    }
  }

  /// Removes row at specified index.
  void removeRow(int index) {
    if (index >= 0 && index < rows.length) {
      rows.removeAt(index);
    }
  }

  /// Appends or inserts a new column.
  void addColumn(String header, {List<String>? values}) {
    headers.add(header);
    for (int r = 0; r < rows.length; r++) {
      final val = (values != null && r < values.length) ? values[r] : '';
      rows[r].add(val);
    }
  }

  /// Removes column at specified index.
  void removeColumn(int index) {
    if (index >= 0 && index < headers.length) {
      headers.removeAt(index);
      for (final r in rows) {
        if (index < r.length) {
          r.removeAt(index);
        }
      }
    }
  }

  /// Merges column A into column B with a space separator.
  void mergeColumns(int colA, int colB) {
    if (colA == colB || colA < 0 || colB < 0 || colA >= columnCount || colB >= columnCount) return;
    final primary = colA < colB ? colA : colB;
    final secondary = colA < colB ? colB : colA;

    headers[primary] = '${headers[primary]} ${headers[secondary]}'.trim();
    for (final r in rows) {
      if (primary < r.length && secondary < r.length) {
        r[primary] = '${r[primary]} ${r[secondary]}'.trim();
      }
    }
    removeColumn(secondary);
  }

  /// Formats matrix into standard RFC 4180 CSV string.
  String toCsv({String delimiter = ','}) {
    final buffer = StringBuffer();
    if (headers.isNotEmpty) {
      buffer.writeln(headers.map((h) => _escapeCsvCell(h, delimiter)).join(delimiter));
    }
    for (final row in rows) {
      buffer.writeln(row.map((cell) => _escapeCsvCell(cell, delimiter)).join(delimiter));
    }
    return buffer.toString();
  }

  /// Formats matrix into Tab-Separated Values (TSV) for direct paste into Excel/Calc.
  String toTsv() {
    return toCsv(delimiter: '\t');
  }

  /// Formats matrix into Markdown table.
  String toMarkdown() {
    if (headers.isEmpty && rows.isEmpty) return '';
    final buffer = StringBuffer();
    final effectiveHeaders = headers.isNotEmpty
        ? headers
        : List.generate(columnCount, (i) => 'Col ${i + 1}');

    buffer.writeln('| ${effectiveHeaders.join(' | ')} |');
    buffer.writeln('| ${effectiveHeaders.map((_) => '---').join(' | ')} |');
    for (final row in rows) {
      final padded = List<String>.from(row);
      while (padded.length < effectiveHeaders.length) {
        padded.add('');
      }
      buffer.writeln('| ${padded.map((c) => c.replaceAll('|', r'\|')).join(' | ')} |');
    }
    return buffer.toString();
  }

  static String _escapeCsvCell(String text, String delimiter) {
    if (text.contains(delimiter) || text.contains('"') || text.contains('\n') || text.contains('\r')) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  Map<String, dynamic> toJson() => {
        'headers': headers,
        'rows': rows,
        'boundingBox': boundingBox?.toJson(),
      };

  factory TableMatrix.fromJson(Map<String, dynamic> json) {
    return TableMatrix(
      headers: (json['headers'] as List).map((e) => e.toString()).toList(),
      rows: (json['rows'] as List)
          .map((r) => (r as List).map((e) => e.toString()).toList())
          .toList(),
      boundingBox: json['boundingBox'] != null
          ? NormalizedRect.fromJson(json['boundingBox'] as Map<String, dynamic>)
          : null,
    );
  }
}
