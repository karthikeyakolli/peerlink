import 'ocr_models.dart';
import 'quad_geometry.dart';

enum AnnotationType {
  ink,
  highlighter,
  text,
  shape,
  signature,
}

abstract class AnnotationItem {
  final String id;
  final int pageIndex;
  final AnnotationType type;
  final String timestamp;

  const AnnotationItem({
    required this.id,
    required this.pageIndex,
    required this.type,
    required this.timestamp,
  });

  Map<String, dynamic> toJson();

  factory AnnotationItem.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String;
    switch (typeStr) {
      case 'ink':
        return InkStroke.fromJson(json);
      case 'highlighter':
        return HighlighterStroke.fromJson(json);
      case 'text':
        return TextAnnotation.fromJson(json);
      case 'shape':
        return ShapeAnnotation.fromJson(json);
      case 'signature':
        return SignatureStamp.fromJson(json);
      default:
        throw UnsupportedError('Unknown annotation type: $typeStr');
    }
  }
}

/// Freehand vector ink stroke with pressure/width styling.
class InkStroke extends AnnotationItem {
  final List<Point2D> points;
  final double strokeWidth;
  final String colorHex;
  final double opacity;

  InkStroke({
    required super.id,
    required super.pageIndex,
    required this.points,
    this.strokeWidth = 2.0,
    this.colorHex = '#2563EB',
    this.opacity = 1.0,
    String? timestamp,
  }) : super(
          type: AnnotationType.ink,
          timestamp: timestamp ?? DateTime.now().toIso8601String(),
        );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pageIndex': pageIndex,
        'type': 'ink',
        'timestamp': timestamp,
        'points': points.map((p) => p.toJson()).toList(),
        'strokeWidth': strokeWidth,
        'colorHex': colorHex,
        'opacity': opacity,
      };

  factory InkStroke.fromJson(Map<String, dynamic> json) {
    return InkStroke(
      id: json['id'] as String,
      pageIndex: json['pageIndex'] as int,
      points: (json['points'] as List)
          .map((p) => Point2D.fromJson(p as Map<String, dynamic>))
          .toList(),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
      colorHex: json['colorHex'] as String? ?? '#2563EB',
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      timestamp: json['timestamp'] as String?,
    );
  }
}

/// Translucent highlighter stroke that enhances underlying text.
class HighlighterStroke extends AnnotationItem {
  final List<Point2D> points;
  final double strokeWidth;
  final String colorHex;
  final double opacity;

  HighlighterStroke({
    required super.id,
    required super.pageIndex,
    required this.points,
    this.strokeWidth = 14.0,
    this.colorHex = '#FFF59D',
    this.opacity = 0.40,
    String? timestamp,
  }) : super(
          type: AnnotationType.highlighter,
          timestamp: timestamp ?? DateTime.now().toIso8601String(),
        );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pageIndex': pageIndex,
        'type': 'highlighter',
        'timestamp': timestamp,
        'points': points.map((p) => p.toJson()).toList(),
        'strokeWidth': strokeWidth,
        'colorHex': colorHex,
        'opacity': opacity,
      };

  factory HighlighterStroke.fromJson(Map<String, dynamic> json) {
    return HighlighterStroke(
      id: json['id'] as String,
      pageIndex: json['pageIndex'] as int,
      points: (json['points'] as List)
          .map((p) => Point2D.fromJson(p as Map<String, dynamic>))
          .toList(),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 14.0,
      colorHex: json['colorHex'] as String? ?? '#FFF59D',
      opacity: (json['opacity'] as num?)?.toDouble() ?? 0.40,
      timestamp: json['timestamp'] as String?,
    );
  }
}

/// Floating text note annotation.
class TextAnnotation extends AnnotationItem {
  final NormalizedRect box;
  String text;
  final double fontSize;
  final String colorHex;
  final String? backgroundColorHex;
  final bool hasBorder;

  TextAnnotation({
    required super.id,
    required super.pageIndex,
    required this.box,
    required this.text,
    this.fontSize = 14.0,
    this.colorHex = '#0F172A',
    this.backgroundColorHex,
    this.hasBorder = false,
    String? timestamp,
  }) : super(
          type: AnnotationType.text,
          timestamp: timestamp ?? DateTime.now().toIso8601String(),
        );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pageIndex': pageIndex,
        'type': 'text',
        'timestamp': timestamp,
        'box': box.toJson(),
        'text': text,
        'fontSize': fontSize,
        'colorHex': colorHex,
        'backgroundColorHex': backgroundColorHex,
        'hasBorder': hasBorder,
      };

  factory TextAnnotation.fromJson(Map<String, dynamic> json) {
    return TextAnnotation(
      id: json['id'] as String,
      pageIndex: json['pageIndex'] as int,
      box: NormalizedRect.fromJson(json['box'] as Map<String, dynamic>),
      text: json['text'] as String,
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 14.0,
      colorHex: json['colorHex'] as String? ?? '#0F172A',
      backgroundColorHex: json['backgroundColorHex'] as String?,
      hasBorder: json['hasBorder'] as bool? ?? false,
      timestamp: json['timestamp'] as String?,
    );
  }
}

enum ShapeType { line, arrow, rectangle, ellipse }

/// Geometric shape annotation.
class ShapeAnnotation extends AnnotationItem {
  final ShapeType shapeType;
  final Point2D startPoint;
  final Point2D endPoint;
  final double strokeWidth;
  final String colorHex;
  final bool isFilled;
  final String? fillColorHex;

  ShapeAnnotation({
    required super.id,
    required super.pageIndex,
    required this.shapeType,
    required this.startPoint,
    required this.endPoint,
    this.strokeWidth = 2.0,
    this.colorHex = '#EF4444',
    this.isFilled = false,
    this.fillColorHex,
    String? timestamp,
  }) : super(
          type: AnnotationType.shape,
          timestamp: timestamp ?? DateTime.now().toIso8601String(),
        );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pageIndex': pageIndex,
        'type': 'shape',
        'timestamp': timestamp,
        'shapeType': shapeType.name,
        'startPoint': startPoint.toJson(),
        'endPoint': endPoint.toJson(),
        'strokeWidth': strokeWidth,
        'colorHex': colorHex,
        'isFilled': isFilled,
        'fillColorHex': fillColorHex,
      };

  factory ShapeAnnotation.fromJson(Map<String, dynamic> json) {
    return ShapeAnnotation(
      id: json['id'] as String,
      pageIndex: json['pageIndex'] as int,
      shapeType: ShapeType.values.firstWhere(
        (e) => e.name == json['shapeType'],
        orElse: () => ShapeType.rectangle,
      ),
      startPoint: Point2D.fromJson(json['startPoint'] as Map<String, dynamic>),
      endPoint: Point2D.fromJson(json['endPoint'] as Map<String, dynamic>),
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 2.0,
      colorHex: json['colorHex'] as String? ?? '#EF4444',
      isFilled: json['isFilled'] as bool? ?? false,
      fillColorHex: json['fillColorHex'] as String?,
      timestamp: json['timestamp'] as String?,
    );
  }
}

/// Electronic signature stamp.
class SignatureStamp extends AnnotationItem {
  final NormalizedRect box;
  final String signerName;
  final String dateIso;
  final List<List<Point2D>> strokePaths;

  SignatureStamp({
    required super.id,
    required super.pageIndex,
    required this.box,
    required this.signerName,
    required this.dateIso,
    this.strokePaths = const [],
    String? timestamp,
  }) : super(
          type: AnnotationType.signature,
          timestamp: timestamp ?? DateTime.now().toIso8601String(),
        );

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'pageIndex': pageIndex,
        'type': 'signature',
        'timestamp': timestamp,
        'box': box.toJson(),
        'signerName': signerName,
        'dateIso': dateIso,
        'strokePaths': strokePaths
            .map((path) => path.map((p) => p.toJson()).toList())
            .toList(),
      };

  factory SignatureStamp.fromJson(Map<String, dynamic> json) {
    return SignatureStamp(
      id: json['id'] as String,
      pageIndex: json['pageIndex'] as int,
      box: NormalizedRect.fromJson(json['box'] as Map<String, dynamic>),
      signerName: json['signerName'] as String? ?? 'Signer',
      dateIso: json['dateIso'] as String? ?? DateTime.now().toIso8601String(),
      strokePaths: (json['strokePaths'] as List?)
              ?.map((path) => (path as List)
                  .map((p) => Point2D.fromJson(p as Map<String, dynamic>))
                  .toList())
              .toList() ??
          [],
      timestamp: json['timestamp'] as String?,
    );
  }
}
