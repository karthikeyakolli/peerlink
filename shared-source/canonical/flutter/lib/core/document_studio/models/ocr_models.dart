/// Normalized bounding box with coordinates in [0.0..1.0].
class NormalizedRect {
  final double left;
  final double top;
  final double width;
  final double height;

  const NormalizedRect({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  double get right => left + width;
  double get bottom => top + height;
  double get centerY => top + (height / 2.0);
  double get centerX => left + (width / 2.0);

  NormalizedRect copyWith({
    double? left,
    double? top,
    double? width,
    double? height,
  }) {
    return NormalizedRect(
      left: left ?? this.left,
      top: top ?? this.top,
      width: width ?? this.width,
      height: height ?? this.height,
    );
  }

  Map<String, dynamic> toJson() => {
        'left': left,
        'top': top,
        'width': width,
        'height': height,
      };

  factory NormalizedRect.fromJson(Map<String, dynamic> json) {
    return NormalizedRect(
      left: (json['left'] as num).toDouble(),
      top: (json['top'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
    );
  }

  @override
  String toString() =>
      'NormalizedRect(L:${left.toStringAsFixed(3)}, T:${top.toStringAsFixed(3)}, W:${width.toStringAsFixed(3)}, H:${height.toStringAsFixed(3)})';
}

/// A single recognized word token with its spatial bounding box and confidence.
class OcrToken {
  final String text;
  final NormalizedRect box;
  final double confidence; // 0.0 to 1.0
  final int lineIndex;

  const OcrToken({
    required this.text,
    required this.box,
    required this.confidence,
    this.lineIndex = 0,
  });

  bool get isNumeric => RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text.trim());
  bool get isCurrency => RegExp(r'^\$|€|£|₹|\bUSD\b|\bEUR\b|\bINR\b').hasMatch(text.trim());

  Map<String, dynamic> toJson() => {
        'text': text,
        'box': box.toJson(),
        'confidence': confidence,
        'lineIndex': lineIndex,
      };

  factory OcrToken.fromJson(Map<String, dynamic> json) {
    return OcrToken(
      text: json['text'] as String,
      box: NormalizedRect.fromJson(json['box'] as Map<String, dynamic>),
      confidence: (json['confidence'] as num).toDouble(),
      lineIndex: json['lineIndex'] as int? ?? 0,
    );
  }
}

/// A line of recognized OCR tokens.
class OcrLine {
  final List<OcrToken> tokens;
  final NormalizedRect box;
  final String text;

  const OcrLine({
    required this.tokens,
    required this.box,
    required this.text,
  });

  Map<String, dynamic> toJson() => {
        'tokens': tokens.map((t) => t.toJson()).toList(),
        'box': box.toJson(),
        'text': text,
      };

  factory OcrLine.fromJson(Map<String, dynamic> json) {
    return OcrLine(
      tokens: (json['tokens'] as List)
          .map((t) => OcrToken.fromJson(t as Map<String, dynamic>))
          .toList(),
      box: NormalizedRect.fromJson(json['box'] as Map<String, dynamic>),
      text: json['text'] as String,
    );
  }
}

/// Comprehensive OCR result for an entire document page.
class OcrPageResult {
  final int pageIndex;
  final List<OcrLine> lines;
  final String fullText;
  final double meanConfidence;
  final String? languageCode;

  const OcrPageResult({
    required this.pageIndex,
    required this.lines,
    required this.fullText,
    required this.meanConfidence,
    this.languageCode,
  });

  int get wordCount => lines.fold<int>(0, (sum, l) => sum + l.tokens.length);
  int get lineCount => lines.length;
  int get charCount => fullText.length;

  List<OcrToken> get allTokens => lines.expand((l) => l.tokens).toList();

  Map<String, dynamic> toJson() => {
        'pageIndex': pageIndex,
        'lines': lines.map((l) => l.toJson()).toList(),
        'fullText': fullText,
        'meanConfidence': meanConfidence,
        'languageCode': languageCode,
      };

  factory OcrPageResult.fromJson(Map<String, dynamic> json) {
    return OcrPageResult(
      pageIndex: json['pageIndex'] as int,
      lines: (json['lines'] as List)
          .map((l) => OcrLine.fromJson(l as Map<String, dynamic>))
          .toList(),
      fullText: json['fullText'] as String,
      meanConfidence: (json['meanConfidence'] as num).toDouble(),
      languageCode: json['languageCode'] as String?,
    );
  }
}
