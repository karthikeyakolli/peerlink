import 'package:flutter/material.dart';

enum DocumentToolCategory {
  create,
  organize,
  improve,
  convert,
  protect,
  extract;

  String get displayName {
    switch (this) {
      case DocumentToolCategory.create:
        return 'Create';
      case DocumentToolCategory.organize:
        return 'Organize';
      case DocumentToolCategory.improve:
        return 'Improve';
      case DocumentToolCategory.convert:
        return 'Convert';
      case DocumentToolCategory.protect:
        return 'Protect';
      case DocumentToolCategory.extract:
        return 'Extract';
    }
  }

  IconData get icon {
    switch (this) {
      case DocumentToolCategory.create:
        return Icons.add_circle_outline_rounded;
      case DocumentToolCategory.organize:
        return Icons.folder_copy_outlined;
      case DocumentToolCategory.improve:
        return Icons.auto_fix_high_rounded;
      case DocumentToolCategory.convert:
        return Icons.transform_rounded;
      case DocumentToolCategory.protect:
        return Icons.security_rounded;
      case DocumentToolCategory.extract:
        return Icons.table_view_rounded;
    }
  }
}

class DocumentToolItem {
  final String id;
  final String title;
  final String description;
  final DocumentToolCategory category;
  final IconData icon;
  final List<String> inputFormats;
  final List<String> outputFormats;
  final List<String> searchKeywords;
  final bool isImplemented;
  final bool isAvailableOnWindows;
  final bool isAvailableOnAndroid;

  const DocumentToolItem({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.icon,
    required this.inputFormats,
    required this.outputFormats,
    required this.searchKeywords,
    this.isImplemented = true,
    this.isAvailableOnWindows = true,
    this.isAvailableOnAndroid = true,
  });

  bool matchesQuery(String query) {
    final clean = query.trim().toLowerCase();
    if (clean.isEmpty) return true;
    if (title.toLowerCase().contains(clean)) return true;
    if (description.toLowerCase().contains(clean)) return true;
    if (category.displayName.toLowerCase().contains(clean)) return true;
    if (inputFormats.any((f) => f.toLowerCase().contains(clean))) return true;
    if (outputFormats.any((f) => f.toLowerCase().contains(clean))) return true;
    if (searchKeywords.any((k) => k.toLowerCase().contains(clean) || clean.contains(k.toLowerCase()))) return true;
    return false;
  }
}

/// Centralized Document Tool Registry (Following Stirling-PDF & PeerLink Contract).
class DocumentToolRegistry {
  DocumentToolRegistry._();

  static final List<DocumentToolItem> _tools = [
    // 1. CREATE DOCUMENTS
    const DocumentToolItem(
      id: 'SCAN_DOCUMENT',
      title: 'Scan Document',
      description: 'Capture paper documents, receipts and IDs using camera with perspective crop.',
      category: DocumentToolCategory.create,
      icon: Icons.camera_alt_rounded,
      inputFormats: ['Camera', 'Photos'],
      outputFormats: ['PDF'],
      searchKeywords: ['camera', 'scanner', 'scan', 'paper', 'receipt', 'document', 'photo scan', 'take picture'],
    ),
    const DocumentToolItem(
      id: 'IMAGES_TO_PDF',
      title: 'Images to PDF',
      description: 'Convert single or batch JPG, PNG, and BMP images into a clean PDF document.',
      category: DocumentToolCategory.create,
      icon: Icons.image_rounded,
      inputFormats: ['JPG', 'PNG', 'BMP', 'WEBP'],
      outputFormats: ['PDF'],
      searchKeywords: ['picture to pdf', 'photo to pdf', 'convert images', 'combine photos', 'images'],
    ),
    const DocumentToolItem(
      id: 'TEXT_TO_PDF',
      title: 'Text to PDF',
      description: 'Compile plain text and code documents into cleanly formatted PDF pages.',
      category: DocumentToolCategory.create,
      icon: Icons.article_rounded,
      inputFormats: ['TXT', 'MD', 'LOG'],
      outputFormats: ['PDF'],
      searchKeywords: ['text to pdf', 'compile text', 'notes to pdf', 'txt to pdf'],
    ),
    const DocumentToolItem(
      id: 'HTML_TO_PDF',
      title: 'HTML to PDF',
      description: 'Convert structured HTML and web pages into printable PDF documents.',
      category: DocumentToolCategory.create,
      icon: Icons.html_rounded,
      inputFormats: ['HTML', 'HTM'],
      outputFormats: ['PDF'],
      searchKeywords: ['web to pdf', 'html to pdf', 'page to pdf'],
    ),

    // 2. ORGANIZE DOCUMENTS
    const DocumentToolItem(
      id: 'MERGE_PDF',
      title: 'Merge PDFs',
      description: 'Combine multiple PDF files into one consolidated document.',
      category: DocumentToolCategory.organize,
      icon: Icons.call_merge_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['combine files', 'join', 'merge', 'stitch', 'append', 'bundle', 'combine pdf'],
    ),
    const DocumentToolItem(
      id: 'SPLIT_PDF',
      title: 'Split PDF',
      description: 'Extract pages, split into separate files, or divide by page ranges.',
      category: DocumentToolCategory.organize,
      icon: Icons.call_split_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['split', 'cut', 'extract pages', 'divide pdf', 'separate pages', 'slice'],
    ),
    const DocumentToolItem(
      id: 'ROTATE_PAGES',
      title: 'Rotate Pages',
      description: 'Rotate PDF pages 90, 180, or 270 degrees to correct orientation.',
      category: DocumentToolCategory.organize,
      icon: Icons.rotate_right_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['turn', 'rotate', 'orientation', 'landscape', 'portrait', 'flip'],
    ),
    const DocumentToolItem(
      id: 'PAGE_NUMBERS',
      title: 'Add Page Numbers',
      description: 'Add header or footer page numbers with custom positioning.',
      category: DocumentToolCategory.organize,
      icon: Icons.format_list_numbered_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['numbers', 'pagination', 'header', 'footer', 'page count', 'number pages'],
    ),
    const DocumentToolItem(
      id: 'ORGANIZE_PAGES',
      title: 'Organize Pages',
      description: 'Visual page organizer: reorder, duplicate, rotate, and delete pages.',
      category: DocumentToolCategory.organize,
      icon: Icons.view_quilt_rounded,
      inputFormats: ['PDF', 'Project'],
      outputFormats: ['PDF'],
      searchKeywords: ['reorder', 'organize', 'delete page', 'duplicate page', 'grid preview'],
    ),

    // 3. IMPROVE DOCUMENTS
    const DocumentToolItem(
      id: 'COMPRESS_PDF',
      title: 'Compress PDF',
      description: 'Reduce file size while preserving high visual document fidelity.',
      category: DocumentToolCategory.improve,
      icon: Icons.compress_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['make smaller', 'reduce size', 'shrink', 'compress', 'optimize', 'mb to kb', 'smaller file'],
    ),
    const DocumentToolItem(
      id: 'SEARCHABLE_OCR_PDF',
      title: 'Make PDF Searchable',
      description: 'Inject Sandwich Mode 3 invisible text layer for copy and search.',
      category: DocumentToolCategory.improve,
      icon: Icons.find_in_page_rounded,
      inputFormats: ['PDF', 'Scanned Image'],
      outputFormats: ['PDF'],
      searchKeywords: ['search scanned document', 'ocr', 'text layer', 'sandwich pdf', 'searchable', 'recognize text'],
    ),
    const DocumentToolItem(
      id: 'CORRECT_PERSPECTIVE',
      title: 'Correct Perspective',
      description: 'Quad corner adjustment, homography deskew, and Otsu B&W document cleanup.',
      category: DocumentToolCategory.improve,
      icon: Icons.crop_rotate_rounded,
      inputFormats: ['Scanned Image', 'BMP'],
      outputFormats: ['BMP', 'PDF'],
      searchKeywords: ['crop', 'deskew', 'corner adjust', 'perspective', 'loupe', 'straighten'],
    ),
    const DocumentToolItem(
      id: 'REPAIR_PDF',
      title: 'Repair Damaged PDF',
      description: 'Rebuild damaged object xref catalog and recover readable page contents.',
      category: DocumentToolCategory.improve,
      icon: Icons.build_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['fix', 'repair', 'corrupted', 'damaged', 'recover', 'broken pdf'],
    ),

    // 4. CONVERT DOCUMENTS
    const DocumentToolItem(
      id: 'PDF_TO_WORD',
      title: 'PDF to Word',
      description: 'Convert PDF document structure and text into an editable Word document (.docx).',
      category: DocumentToolCategory.convert,
      icon: Icons.description_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['DOCX'],
      searchKeywords: ['docx', 'word', 'editable document', 'doc', 'convert to word'],
    ),
    const DocumentToolItem(
      id: 'PDF_TO_EXCEL',
      title: 'PDF to Excel',
      description: 'Extract data and tabular figures into spreadsheet workbook (.xlsx / .csv).',
      category: DocumentToolCategory.convert,
      icon: Icons.table_chart_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['XLSX', 'CSV'],
      searchKeywords: ['excel', 'spreadsheet', 'xlsx', 'csv', 'sheets', 'convert to excel'],
    ),
    const DocumentToolItem(
      id: 'PDF_TO_POWERPOINT',
      title: 'PDF to PowerPoint',
      description: 'Convert document pages into Microsoft PowerPoint presentation slides (.pptx).',
      category: DocumentToolCategory.convert,
      icon: Icons.slideshow_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PPTX'],
      searchKeywords: ['powerpoint', 'presentation', 'slides', 'pptx', 'convert to ppt'],
    ),
    const DocumentToolItem(
      id: 'PDF_TO_MARKDOWN',
      title: 'PDF to Markdown',
      description: 'Convert PDF document text and headings into structured GitHub Flavored Markdown.',
      category: DocumentToolCategory.convert,
      icon: Icons.code_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['MD'],
      searchKeywords: ['markdown', 'md', 'plain text format', 'convert to markdown'],
    ),
    const DocumentToolItem(
      id: 'PDF_TO_PDFA',
      title: 'PDF/A Conversion',
      description: 'Convert PDF to ISO archival PDF/A-1b standard for long-term preservation.',
      category: DocumentToolCategory.convert,
      icon: Icons.archive_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF/A'],
      searchKeywords: ['pdf/a', 'archival', 'iso standard', 'long term storage', 'preservation'],
    ),

    // 5. PROTECT DOCUMENTS
    const DocumentToolItem(
      id: 'PROTECT_PDF',
      title: 'Protect PDF',
      description: 'Encrypt document with standard password protection and permission restrictions.',
      category: DocumentToolCategory.protect,
      icon: Icons.lock_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['encrypt', 'password', 'secure', 'lock', 'protect', 'aes-256', 'add password'],
    ),
    const DocumentToolItem(
      id: 'UNLOCK_PDF',
      title: 'Unlock PDF',
      description: 'Remove password and decrypt protected PDF document with authorized passkey.',
      category: DocumentToolCategory.protect,
      icon: Icons.lock_open_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['remove password', 'unlock', 'decrypt', 'remove protection', 'clear password'],
    ),
    const DocumentToolItem(
      id: 'WATERMARK_PDF',
      title: 'Add Watermark',
      description: 'Stamp custom forensic watermark, copyright, or confidentiality label.',
      category: DocumentToolCategory.protect,
      icon: Icons.branding_watermark_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['watermark', 'stamp', 'confidential', 'draft', 'copyright', 'text stamp'],
    ),
    const DocumentToolItem(
      id: 'SANITIZE_METADATA',
      title: 'Sanitize Metadata',
      description: 'Strip hidden author, creation dates, software tags, and tracking metadata.',
      category: DocumentToolCategory.protect,
      icon: Icons.cleaning_services_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['PDF'],
      searchKeywords: ['sanitize', 'strip metadata', 'privacy', 'remove author', 'clean pdf'],
    ),

    // 6. EXTRACT INFORMATION
    const DocumentToolItem(
      id: 'EXTRACT_TEXT',
      title: 'Extract Text',
      description: 'Extract raw text transcripts from document content streams and OCR layers.',
      category: DocumentToolCategory.extract,
      icon: Icons.text_snippet_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['TXT'],
      searchKeywords: ['extract text', 'copy text', 'transcribe', 'read text', 'dump text'],
    ),
    const DocumentToolItem(
      id: 'EXTRACT_IMAGES',
      title: 'Extract Images',
      description: 'Extract embedded images, charts, and diagrams from PDF pages into BMP files.',
      category: DocumentToolCategory.extract,
      icon: Icons.collections_rounded,
      inputFormats: ['PDF'],
      outputFormats: ['BMP', 'PNG'],
      searchKeywords: ['extract images', 'rip images', 'save pictures', 'pull photos'],
    ),
    const DocumentToolItem(
      id: 'EXTRACT_TABLES',
      title: 'Extract Tables',
      description: 'Cluster table bounding boxes into structured spreadsheet matrix with CSV export.',
      category: DocumentToolCategory.extract,
      icon: Icons.table_chart_outlined,
      inputFormats: ['PDF', 'OCR Data'],
      outputFormats: ['CSV', 'TSV'],
      searchKeywords: ['table', 'csv', 'excel', 'sheets', 'spreadsheet', 'grid', 'matrix', 'extract table'],
    ),
  ];

  static List<DocumentToolItem> get allTools => List.unmodifiable(_tools);

  static List<DocumentToolItem> getToolsByCategory(DocumentToolCategory category) {
    return _tools.where((t) => t.category == category).toList();
  }

  static List<DocumentToolItem> searchTools(String query) {
    if (query.trim().isEmpty) return allTools;
    return _tools.where((t) => t.matchesQuery(query)).toList();
  }

  static DocumentToolItem? findById(String id) {
    try {
      return _tools.firstWhere((t) => t.id == id);
    } catch (_) {
      return null;
    }
  }
}
