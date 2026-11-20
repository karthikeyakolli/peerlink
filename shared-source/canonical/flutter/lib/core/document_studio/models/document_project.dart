import 'dart:convert';
import 'document_metadata.dart';
import 'document_page.dart';
import 'filter_presets.dart';

/// Root model for a Document Studio session/project.
/// Can be saved and loaded as a lightweight `.pldoc` JSON sidecar file.
class DocumentProject {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime modifiedAt;
  DocScanPresetMode presetMode;
  final List<DocumentPage> pages;
  String pageSize; // 'A4', 'Letter'
  DocumentMetadata? metadata;
  String? projectFilePath;

  DocumentProject({
    required this.id,
    required this.title,
    DateTime? createdAt,
    DateTime? modifiedAt,
    this.presetMode = DocScanPresetMode.document,
    List<DocumentPage>? pages,
    this.pageSize = 'A4',
    this.metadata,
    this.projectFilePath,
  })  : createdAt = createdAt ?? DateTime.now(),
        modifiedAt = modifiedAt ?? DateTime.now(),
        pages = pages ?? [];

  int get pageCount => pages.length;
  bool get isEmpty => pages.isEmpty;
  bool get isNotEmpty => pages.isNotEmpty;

  /// Reorders pages safely, updating sequential indices.
  void reorderPages(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= pages.length) return;
    if (newIndex < 0 || newIndex >= pages.length) return;
    final item = pages.removeAt(oldIndex);
    pages.insert(newIndex, item);
    _reindexPages();
    modifiedAt = DateTime.now();
  }

  /// Rotates a specific page by 90°.
  void rotatePage(int pageIndex, {bool clockwise = true}) {
    if (pageIndex < 0 || pageIndex >= pages.length) return;
    if (clockwise) {
      pages[pageIndex].rotateClockwise();
    } else {
      pages[pageIndex].rotateCounterClockwise();
    }
    modifiedAt = DateTime.now();
  }

  /// Rotates all pages in the document by 90°.
  void rotateAllPages({bool clockwise = true}) {
    for (final page in pages) {
      if (clockwise) {
        page.rotateClockwise();
      } else {
        page.rotateCounterClockwise();
      }
    }
    modifiedAt = DateTime.now();
  }

  /// Appends a new page and updates its index.
  void addPage(DocumentPage page) {
    page.index = pages.length;
    pages.add(page);
    modifiedAt = DateTime.now();
  }

  /// Removes a page and updates subsequent indices.
  void deletePage(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= pages.length) return;
    pages.removeAt(pageIndex);
    _reindexPages();
    modifiedAt = DateTime.now();
  }

  /// Duplicates a page at the specified index.
  void duplicatePage(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= pages.length) return;
    final src = pages[pageIndex];
    final copy = DocumentPage(
      id: 'page_${DateTime.now().millisecondsSinceEpoch}_${pages.length}',
      index: pageIndex + 1,
      rawImagePath: src.rawImagePath,
      processedImagePath: src.processedImagePath,
      cropQuad: src.cropQuad.copyWith(),
      rotationDegrees: src.rotationDegrees,
      filter: src.filter,
      brightness: src.brightness,
      contrast: src.contrast,
      width: src.width,
      height: src.height,
    );
    pages.insert(pageIndex + 1, copy);
    _reindexPages();
    modifiedAt = DateTime.now();
  }

  void _reindexPages() {
    for (int i = 0; i < pages.length; i++) {
      pages[i].index = i;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt.toIso8601String(),
        'modifiedAt': modifiedAt.toIso8601String(),
        'presetMode': presetMode.name,
        'pageSize': pageSize,
        'pages': pages.map((p) => p.toJson()).toList(),
        'metadata': metadata?.toJson(),
        'projectFilePath': projectFilePath,
      };

  String toJsonString() => jsonEncode(toJson());

  factory DocumentProject.fromJson(Map<String, dynamic> json) {
    return DocumentProject(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled Document',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      modifiedAt: json['modifiedAt'] != null
          ? DateTime.parse(json['modifiedAt'] as String)
          : DateTime.now(),
      presetMode: DocScanPresetMode.values.firstWhere(
        (e) => e.name == json['presetMode'],
        orElse: () => DocScanPresetMode.document,
      ),
      pageSize: json['pageSize'] as String? ?? 'A4',
      pages: (json['pages'] as List?)
              ?.map((p) => DocumentPage.fromJson(p as Map<String, dynamic>))
              .toList() ??
          [],
      metadata: json['metadata'] != null
          ? DocumentMetadata.fromJson(json['metadata'] as Map<String, dynamic>)
          : null,
      projectFilePath: json['projectFilePath'] as String?,
    );
  }

  factory DocumentProject.fromJsonString(String source) =>
      DocumentProject.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
