/// Document scanner visual filter profiles.
enum DocScanFilterPreset {
  original,
  documentSharp,
  bwOtsu,
  grayscale,
  vibrantReceipt,
}

extension DocScanFilterPresetExt on DocScanFilterPreset {
  String get displayName {
    switch (this) {
      case DocScanFilterPreset.original:
        return 'Original Color';
      case DocScanFilterPreset.documentSharp:
        return 'Document Sharp';
      case DocScanFilterPreset.bwOtsu:
        return 'B&W Otsu';
      case DocScanFilterPreset.grayscale:
        return 'Grayscale';
      case DocScanFilterPreset.vibrantReceipt:
        return 'Vibrant Receipt';
    }
  }

  String get description {
    switch (this) {
      case DocScanFilterPreset.original:
        return 'Raw camera capture with original lighting and colors';
      case DocScanFilterPreset.documentSharp:
        return 'Removes page shadows, enhances text contrast, preserves color stamps';
      case DocScanFilterPreset.bwOtsu:
        return 'Pure black & white binary thresholding for maximum readability and tiny file size';
      case DocScanFilterPreset.grayscale:
        return 'Smooth 8-bit tonal transitions for photos, diagrams, and pencil sketches';
      case DocScanFilterPreset.vibrantReceipt:
        return 'Boosts low-contrast thermal paper printouts and receipt ink';
    }
  }
}

/// Specialized document capture workflow modes.
enum DocScanPresetMode {
  document,
  idCardFrontBack,
  bookSpread,
  receipt,
}

extension DocScanPresetModeExt on DocScanPresetMode {
  String get displayName {
    switch (this) {
      case DocScanPresetMode.document:
        return 'Document';
      case DocScanPresetMode.idCardFrontBack:
        return 'ID Card 2-in-1';
      case DocScanPresetMode.bookSpread:
        return 'Book Spread';
      case DocScanPresetMode.receipt:
        return 'Receipt';
    }
  }

  String get guidanceText {
    switch (this) {
      case DocScanPresetMode.document:
        return 'Align paper corners within the viewport guide';
      case DocScanPresetMode.idCardFrontBack:
        return 'Capture Front side, then Back side for single A4 composite';
      case DocScanPresetMode.bookSpread:
        return 'Align book spine vertically along the center guideline';
      case DocScanPresetMode.receipt:
        return 'Position receipt flat against high-contrast background';
    }
  }
}
