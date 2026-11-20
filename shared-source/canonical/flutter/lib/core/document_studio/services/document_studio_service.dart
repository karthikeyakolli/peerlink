import 'dart:io';
import '../models/document_metadata.dart';
import '../models/document_page.dart';
import '../models/document_project.dart';
import '../models/filter_presets.dart';
import '../models/quad_geometry.dart';
import '../models/table_models.dart';
import 'document_perspective_service.dart';
import 'document_toolbox_service.dart';
import 'sandwich_pdf_service.dart';
import 'table_extractor_service.dart';

/// Central Orchestrator for PeerLink Document Studio.
/// Coordinates project state, image processing, OCR, table extraction, and PDF export.
class DocumentStudioService {
  DocumentStudioService._();
  static final DocumentStudioService instance = DocumentStudioService._();

  DocumentProject? _activeProject;
  DocumentProject? get activeProject => _activeProject;

  final DocumentPerspectiveService _perspectiveService = DocumentPerspectiveService.instance;
  final SandwichPdfService _sandwichService = SandwichPdfService.instance;
  final TableExtractorService _tableService = TableExtractorService.instance;
  final DocumentToolboxService _toolboxService = DocumentToolboxService.instance;

  /// Starts a new document project session.
  DocumentProject createNewProject({
    required String title,
    DocScanPresetMode presetMode = DocScanPresetMode.document,
    String pageSize = 'A4',
  }) {
    final id = 'doc_${DateTime.now().millisecondsSinceEpoch}';
    final project = DocumentProject(
      id: id,
      title: title.trim().isEmpty ? 'Scanned Document' : title.trim(),
      presetMode: presetMode,
      pageSize: pageSize,
    );
    _activeProject = project;
    return project;
  }

  /// Sets the active working project.
  void setActiveProject(DocumentProject project) {
    _activeProject = project;
  }

  /// Adds a raw capture to the active project, automatically calculating initial crop quad.
  DocumentPage addRawPage({
    required File rawImageFile,
    NormalizedQuad? initialQuad,
    DocScanFilterPreset filter = DocScanFilterPreset.original,
  }) {
    if (_activeProject == null) {
      createNewProject(title: 'Scanned Document');
    }

    final pageId = 'page_${DateTime.now().millisecondsSinceEpoch}_${_activeProject!.pages.length}';
    final page = DocumentPage(
      id: pageId,
      index: _activeProject!.pages.length,
      rawImagePath: rawImageFile.path,
      cropQuad: initialQuad ?? NormalizedQuad.defaultBounds(),
      filter: filter,
    );

    _activeProject!.addPage(page);
    return page;
  }

  /// Warps and applies filters to a document page, saving the processed bitmap cache.
  Future<File> processPage({
    required DocumentPage page,
    required Directory cacheDir,
  }) async {
    final rawFile = File(page.rawImagePath);
    if (!rawFile.existsSync()) {
      throw ArgumentError('Raw image file does not exist: ${page.rawImagePath}');
    }

    final rawBytes = await rawFile.readAsBytes();

    // 1. Perspective Homography Warp
    final warpedBytes = _perspectiveService.warpBmp(rawBytes, page.cropQuad);

    // 2. Filter Enhancement (Contrast/Otsu/B&W/Grayscale)
    final filteredBytes = _perspectiveService.applyDocumentFilter(
      warpedBytes,
      page.filter,
      brightness: page.brightness,
      contrast: page.contrast,
    );

    final outName = 'processed_${page.id}_${page.filter.name}.bmp';
    final outFile = File('${cacheDir.path}${Platform.pathSeparator}$outName');
    if (!cacheDir.existsSync()) {
      cacheDir.createSync(recursive: true);
    }

    await outFile.writeAsBytes(filteredBytes, flush: true);
    page.processedImagePath = outFile.path;

    // Default dimensions
    page.width = 800;
    page.height = 1131;

    return outFile;
  }

  /// Extracts structured table from OCR text or simulated receipt lines on the specified page.
  TableMatrix extractTableForPage(int pageIndex, {String? simulatedText}) {
    if (_activeProject == null || pageIndex < 0 || pageIndex >= _activeProject!.pages.length) {
      return TableMatrix(headers: [], rows: []);
    }
    final page = _activeProject!.pages[pageIndex];

    if (page.ocrResult != null && page.ocrResult!.allTokens.isNotEmpty) {
      final matrix = _tableService.extractTableFromOcrTokens(page.ocrResult!.allTokens);
      page.table = matrix;
      return matrix;
    }

    if (simulatedText != null && simulatedText.isNotEmpty) {
      final matrix = _tableService.extractTableFromText(simulatedText);
      page.table = matrix;
      return matrix;
    }

    // Default empty table
    final empty = TableMatrix(headers: ['Item', 'Quantity', 'Price', 'Total'], rows: []);
    page.table = empty;
    return empty;
  }

  /// Saves the active project model as a lightweight `.pldoc` JSON sidecar file.
  Future<File> saveProjectSidecar(Directory destinationDir) async {
    if (_activeProject == null) {
      throw StateError('No active project to save.');
    }
    if (!destinationDir.existsSync()) {
      destinationDir.createSync(recursive: true);
    }
    final safeTitle = _activeProject!.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]+'), '_');
    final file = File('${destinationDir.path}${Platform.pathSeparator}${safeTitle}_${_activeProject!.id}.pldoc');
    final jsonStr = _activeProject!.toJsonString();
    await file.writeAsString(jsonStr, flush: true);
    _activeProject!.projectFilePath = file.path;
    return file;
  }

  /// Loads a document project from a `.pldoc` JSON file.
  Future<DocumentProject> loadProjectSidecar(File pldocFile) async {
    if (!pldocFile.existsSync()) {
      throw ArgumentError('Project file does not exist: ${pldocFile.path}');
    }
    final content = await pldocFile.readAsString();
    final project = DocumentProject.fromJsonString(content);
    project.projectFilePath = pldocFile.path;
    _activeProject = project;
    return project;
  }

  /// Compiles the active project into a complete Sandwich PDF with cryptographic SHA-256 seal.
  Future<File> exportProjectToPdf({
    required File targetPdfFile,
    String? watermarkText,
    bool addPageNumbers = true,
  }) async {
    if (_activeProject == null || _activeProject!.pages.isEmpty) {
      throw StateError('Cannot export empty document project.');
    }

    final exportedFile = await _sandwichService.exportToFile(
      project: _activeProject!,
      targetFile: targetPdfFile,
      watermarkText: watermarkText,
      addPageNumbers: addPageNumbers,
    );

    // Compute SHA-256 hash and attach to metadata
    final hash = await _toolboxService.calculateSha256(exportedFile);
    _activeProject!.metadata = DocumentMetadata(
      title: _activeProject!.title,
      pageCount: _activeProject!.pageCount,
      fileSizeBytes: exportedFile.lengthSync(),
      sha256Hash: hash,
      creationDate: _activeProject!.createdAt,
      modificationDate: DateTime.now(),
    );

    return exportedFile;
  }

  /// Lists all `.pldoc` sidecars and compiled `.pdf` files in the given directory.
  List<File> listRecentDocuments(Directory dir) {
    if (!dir.existsSync()) return [];
    try {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) {
            final p = f.path.toLowerCase();
            return p.endsWith('.pdf') || p.endsWith('.pldoc');
          })
          .toList();
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      return files;
    } catch (_) {
      return [];
    }
  }
}
