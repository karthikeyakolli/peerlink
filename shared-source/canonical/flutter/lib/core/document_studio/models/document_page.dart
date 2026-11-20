import 'annotation_models.dart';
import 'filter_presets.dart';
import 'ocr_models.dart';
import 'quad_geometry.dart';
import 'table_models.dart';

/// Represents a single page within a Document Studio project.
/// Retains the immutable raw image path to ensure 100% non-destructive editing.
class DocumentPage {
  final String id;
  int index;
  final String rawImagePath;
  String? processedImagePath;
  NormalizedQuad cropQuad;
  int rotationDegrees;
  DocScanFilterPreset filter;
  double brightness;
  double contrast;
  List<AnnotationItem> annotations;
  OcrPageResult? ocrResult;
  TableMatrix? table;
  int width;
  int height;

  DocumentPage({
    required this.id,
    required this.index,
    required this.rawImagePath,
    this.processedImagePath,
    NormalizedQuad? cropQuad,
    this.rotationDegrees = 0,
    this.filter = DocScanFilterPreset.original,
    this.brightness = 0.0,
    this.contrast = 1.0,
    List<AnnotationItem>? annotations,
    this.ocrResult,
    this.table,
    this.width = 0,
    this.height = 0,
  })  : cropQuad = cropQuad ?? NormalizedQuad.defaultBounds(),
        annotations = annotations ?? [];

  void rotateClockwise() {
    rotationDegrees = (rotationDegrees + 90) % 360;
  }

  void rotateCounterClockwise() {
    rotationDegrees = (rotationDegrees - 90 + 360) % 360;
  }

  void addAnnotation(AnnotationItem item) {
    annotations.add(item);
  }

  void removeAnnotation(String annotationId) {
    annotations.removeWhere((a) => a.id == annotationId);
  }

  void clearAnnotations() {
    annotations.clear();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'index': index,
        'rawImagePath': rawImagePath,
        'processedImagePath': processedImagePath,
        'cropQuad': cropQuad.toJson(),
        'rotationDegrees': rotationDegrees,
        'filter': filter.name,
        'brightness': brightness,
        'contrast': contrast,
        'annotations': annotations.map((a) => a.toJson()).toList(),
        'ocrResult': ocrResult?.toJson(),
        'table': table?.toJson(),
        'width': width,
        'height': height,
      };

  factory DocumentPage.fromJson(Map<String, dynamic> json) {
    return DocumentPage(
      id: json['id'] as String,
      index: json['index'] as int,
      rawImagePath: json['rawImagePath'] as String,
      processedImagePath: json['processedImagePath'] as String?,
      cropQuad: json['cropQuad'] != null
          ? NormalizedQuad.fromJson(json['cropQuad'] as Map<String, dynamic>)
          : NormalizedQuad.defaultBounds(),
      rotationDegrees: json['rotationDegrees'] as int? ?? 0,
      filter: DocScanFilterPreset.values.firstWhere(
        (e) => e.name == json['filter'],
        orElse: () => DocScanFilterPreset.original,
      ),
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0.0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 1.0,
      annotations: (json['annotations'] as List?)
              ?.map((a) => AnnotationItem.fromJson(a as Map<String, dynamic>))
              .toList() ??
          [],
      ocrResult: json['ocrResult'] != null
          ? OcrPageResult.fromJson(json['ocrResult'] as Map<String, dynamic>)
          : null,
      table: json['table'] != null
          ? TableMatrix.fromJson(json['table'] as Map<String, dynamic>)
          : null,
      width: json['width'] as int? ?? 0,
      height: json['height'] as int? ?? 0,
    );
  }
}
