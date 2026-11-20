/// Cryptographic and descriptive metadata for a document.
class DocumentMetadata {
  final String title;
  final String? author;
  final String? subject;
  final String? keywords;
  final String? creator;
  final String? producer;
  final String pdfVersion;
  final int pageCount;
  final int fileSizeBytes;
  final String sha256Hash;
  final bool isEncrypted;
  final bool hasAcroForm;
  final DateTime creationDate;
  final DateTime modificationDate;

  const DocumentMetadata({
    required this.title,
    this.author,
    this.subject,
    this.keywords,
    this.creator,
    this.producer,
    this.pdfVersion = '1.7',
    this.pageCount = 1,
    this.fileSizeBytes = 0,
    required this.sha256Hash,
    this.isEncrypted = false,
    this.hasAcroForm = false,
    required this.creationDate,
    required this.modificationDate,
  });

  String get formattedFileSize {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024) return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'author': author,
        'subject': subject,
        'keywords': keywords,
        'creator': creator,
        'producer': producer,
        'pdfVersion': pdfVersion,
        'pageCount': pageCount,
        'fileSizeBytes': fileSizeBytes,
        'sha256Hash': sha256Hash,
        'isEncrypted': isEncrypted,
        'hasAcroForm': hasAcroForm,
        'creationDate': creationDate.toIso8601String(),
        'modificationDate': modificationDate.toIso8601String(),
      };

  factory DocumentMetadata.fromJson(Map<String, dynamic> json) {
    return DocumentMetadata(
      title: json['title'] as String? ?? 'Untitled Document',
      author: json['author'] as String?,
      subject: json['subject'] as String?,
      keywords: json['keywords'] as String?,
      creator: json['creator'] as String?,
      producer: json['producer'] as String?,
      pdfVersion: json['pdfVersion'] as String? ?? '1.7',
      pageCount: json['pageCount'] as int? ?? 1,
      fileSizeBytes: json['fileSizeBytes'] as int? ?? 0,
      sha256Hash: json['sha256Hash'] as String? ?? '',
      isEncrypted: json['isEncrypted'] as bool? ?? false,
      hasAcroForm: json['hasAcroForm'] as bool? ?? false,
      creationDate: json['creationDate'] != null
          ? DateTime.parse(json['creationDate'] as String)
          : DateTime.now(),
      modificationDate: json['modificationDate'] != null
          ? DateTime.parse(json['modificationDate'] as String)
          : DateTime.now(),
    );
  }
}

/// The 5 core operational domains of the Document Toolbox (following Stirling-PDF taxonomy).
enum ToolboxDomain {
  organize,
  convert,
  security,
  optimize,
  enhance,
}

extension ToolboxDomainExt on ToolboxDomain {
  String get displayName {
    switch (this) {
      case ToolboxDomain.organize:
        return 'Organize';
      case ToolboxDomain.convert:
        return 'Convert';
      case ToolboxDomain.security:
        return 'Security';
      case ToolboxDomain.optimize:
        return 'Optimize';
      case ToolboxDomain.enhance:
        return 'Enhance';
    }
  }

  String get description {
    switch (this) {
      case ToolboxDomain.organize:
        return 'Merge, split, reorder, rotate, and manage multi-page documents';
      case ToolboxDomain.convert:
        return 'Export pages to images, convert pictures to PDF, and inspect formats';
      case ToolboxDomain.security:
        return 'Encrypt with AES-256, remove passwords, sanitize metadata, and redact';
      case ToolboxDomain.optimize:
        return 'Compress file sizes, recompress flate streams, and linearize for fast viewing';
      case ToolboxDomain.enhance:
        return 'Add watermarks, number pages, headers, footers, and stamps';
    }
  }
}

/// Specific atomic action within the Document Toolbox.
enum ToolboxAction {
  mergePdfs,
  splitPdf,
  rotatePages,
  reorderPages,
  pdfToImages,
  imagesToPdf,
  officeToPdf,
  pdfToText,
  encryptAes256,
  decryptPassword,
  sanitizeMetadata,
  compressPdf,
  losslessFlate,
  repairXref,
  watermarkText,
  pageNumbers,
}

extension ToolboxActionExt on ToolboxAction {
  String get displayName {
    switch (this) {
      case ToolboxAction.mergePdfs:
        return 'Merge Multiple PDFs';
      case ToolboxAction.splitPdf:
        return 'Split PDF by Range';
      case ToolboxAction.rotatePages:
        return 'Rotate Document Pages';
      case ToolboxAction.reorderPages:
        return 'Reorder & Organize Pages';
      case ToolboxAction.pdfToImages:
        return 'PDF to Image Archive (ZIP)';
      case ToolboxAction.imagesToPdf:
        return 'Images to Multi-Page PDF';
      case ToolboxAction.officeToPdf:
        return 'Office Doc Preview & PDF';
      case ToolboxAction.pdfToText:
        return 'Extract Text / OCR Transcript';
      case ToolboxAction.encryptAes256:
        return 'Protect with Password (AES-256)';
      case ToolboxAction.decryptPassword:
        return 'Unlock / Remove Password';
      case ToolboxAction.sanitizeMetadata:
        return 'Sanitize & Remove Metadata';
      case ToolboxAction.compressPdf:
        return 'Compress PDF File Size';
      case ToolboxAction.losslessFlate:
        return 'Lossless Flate Recompression';
      case ToolboxAction.repairXref:
        return 'Repair Damaged PDF XRef';
      case ToolboxAction.watermarkText:
        return 'Add Watermark Stamp';
      case ToolboxAction.pageNumbers:
        return 'Add Page Numbers (Header/Footer)';
    }
  }

  ToolboxDomain get domain {
    switch (this) {
      case ToolboxAction.mergePdfs:
      case ToolboxAction.splitPdf:
      case ToolboxAction.rotatePages:
      case ToolboxAction.reorderPages:
        return ToolboxDomain.organize;
      case ToolboxAction.pdfToImages:
      case ToolboxAction.imagesToPdf:
      case ToolboxAction.officeToPdf:
      case ToolboxAction.pdfToText:
        return ToolboxDomain.convert;
      case ToolboxAction.encryptAes256:
      case ToolboxAction.decryptPassword:
      case ToolboxAction.sanitizeMetadata:
        return ToolboxDomain.security;
      case ToolboxAction.compressPdf:
      case ToolboxAction.losslessFlate:
      case ToolboxAction.repairXref:
        return ToolboxDomain.optimize;
      case ToolboxAction.watermarkText:
      case ToolboxAction.pageNumbers:
        return ToolboxDomain.enhance;
    }
  }
}
