# PeerLink Document Studio — Competitor Feature Matrix

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Direct cross-comparison of the 10 audited reference repositories against the planned PeerLink Document Studio production target.

---

## 1. Comprehensive Capability Matrix

The table below maps the specific functional capabilities across all 10 reference systems alongside the PeerLink Document Studio target specification:

| Feature / Capability | LibreScan | Scanly | DocScannerPro | M24 PDF Scanner | Mozilla PDF.js | Stirling-PDF | Apache PDFBox | OCRmyPDF | QPDF | Xournal++ | **PeerLink Target** |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **Platform Target** | Android / iOS | Android | Android | Android | Web / JS | Server / Tauri | JVM Cross-platform | CLI Cross-platform | C++ CLI / Lib | Desktop Linux/Win | **Windows + Android** |
| **Edge Detection (Auto)** | ⚠️ Basic | ✅ OpenCV Canny | ✅ Auto Contour | ✅ ML Kit | ❌ | ❌ | ❌ | ⚠️ Deskew only | ❌ | ❌ | **✅ Advanced Dart + Native** |
| **Interactive Quad Crop** | ✅ Corner Loupe | ✅ Polygon Quad | ✅ Touch Points | ✅ Crop Rect | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | **✅ Magnifier Touch Loupe** |
| **Non-Destructive Raw Scans** | ✅ Preserved | ✅ Preserved | ✅ Preserved | ⚠️ Exported | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | **✅ Immutable Raw Scans** |
| **Document Filter Presets** | ✅ 4 Presets | ✅ 5 Presets | ✅ 6 Presets | ⚠️ B&W / Color | ❌ | ❌ | ❌ | ⚠️ Clean binarize | ❌ | ❌ | **✅ 5 Specialized Presets** |
| **Scan Workflows (ID/Book)** | ❌ Single/Multi | ✅ Book Split | ✅ ID / Book / Receipt | ⚠️ 1/2/4 A4 | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | **✅ ID 2-in-1, Book, Receipt** |
| **Continuous Scroll Viewer** | ❌ (Paging) | ❌ (Paging) | ❌ (Paging) | ✅ Smooth Scroll | ✅ Virtualized 60fps | ⚠️ Basic Canvas | ❌ (Viewer App only) | ❌ | ❌ | ✅ Continuous Page | **✅ 60fps Virtualized Scroll** |
| **Page Organizer (Grid/Drag)** | ⚠️ Basic List | ⚠️ Grid List | ✅ Drag Reorder | ✅ Multi-select | ❌ | ✅ Full Canvas | ⚠️ Programmatic | ❌ | ⚠️ CLI | ⚠️ Thumbnail Sidebar | **✅ Visual Grid Drag & Drop** |
| **Page Rotate / Delete / Add** | ⚠️ Batch Rotate | ✅ Per-page | ✅ Per-page | ✅ Per-page | ❌ | ✅ 50+ Actions | ✅ Full COS API | ⚠️ Rotate flags | ✅ CLI page specs | ⚠️ Add/Remove | **✅ Per-page & Batch Operations** |
| **Document Merge & Split** | ❌ | ⚠️ In-session only | ⚠️ In-session only | ✅ Append PDF | ❌ | ✅ Comprehensive | ✅ PDFMerger / Splitter | ❌ | ✅ Comprehensive | ❌ | **✅ Interactive Merge/Split** |
| **PDF Form Filling (AcroForm)** | ❌ | ❌ | ❌ | ✅ Fallback Fonts | ⚠️ Web Forms | ⚠️ Flat / Simple | ✅ Full AcroForm | ❌ | ❌ | ⚠️ Text overlay | **✅ AcroForm Field Editor** |
| **Search & On-Page Highlight** | ❌ | ⚠️ SQLite FTS | ⚠️ FTS Index | ✅ Viewport Search | ✅ Multi-term / Regex | ❌ | ⚠️ Text extraction | ❌ | ❌ | ⚠️ Text search | **✅ Real-time Search Overlay** |
| **OCR Text Extraction** | ✅ On-device | ✅ ML Kit | ✅ ML Kit | ✅ On-device | ❌ | ✅ Tesseract | ❌ (Extracts embedded) | ✅ Tesseract Engine | ❌ | ❌ | **✅ Local On-Device OCR** |
| **Sandwich Searchable PDF** | ⚠️ Basic text | ❌ | ⚠️ Text layer | ✅ Searchable PDF | ❌ | ✅ OCR Graft | ⚠️ TextStripper API | ✅ Pixel-exact Graft | ❌ | ❌ | **✅ Invisible Text Grafting** |
| **Table Detection to CSV/TSV** | ❌ | ❌ | ❌ | ✅ OCR Spatial Grid | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | **✅ Interactive Grid -> CSV** |
| **Layered Vector Annotations** | ❌ | ❌ | ❌ | ❌ | ⚠️ Annotations API | ⚠️ Flatten Stamp | ⚠️ COS Annotations | ❌ | ❌ | ✅ Vector Layers / Ink | **✅ Non-destructive Ink/Shapes** |
| **Digital Signature / Stamp** | ❌ | ❌ | ⚠️ Signature Pad | ⚠️ Signature stamp | ❌ | ✅ Cert Signatures | ✅ Cryptographic PKI | ❌ | ❌ | ⚠️ Draw stamp | **✅ Visual + Touch Signature** |
| **Lossless Compression** | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ Ghostscript/QPDF | ⚠️ Font subsetting | ✅ Lossless Flate | ✅ ObjStm / Flate | ❌ | **✅ Flate Stream Compressor** |
| **AES-256 Protect / Decrypt** | ❌ | ❌ | ✅ Local Vault | ⚠️ Password | ❌ | ✅ Encrypt/Decrypt | ✅ Standard Security | ❌ | ✅ Full AES-256 Spec | ❌ | **✅ Standard PDF AES-256** |
| **Watermark & Header/Footer** | ❌ | ❌ | ❌ | ❌ | ❌ | ✅ Text/Image Stamp | ✅ ContentStream API | ❌ | ❌ | ❌ | **✅ Custom Text/Image Stamp** |
| **SHA-256 Integrity Verification**| ❌ | ❌ | ❌ | ✅ Streaming Hash | ❌ | ❌ | ❌ | ❌ | ❌ | ❌ | **✅ Instant Streaming Hash** |
| **100% Offline / Local-First** | ✅ 100% Local | ✅ 100% Local | ✅ 100% Local | ✅ 100% Local | ✅ 100% Local | ⚠️ Self-hosted server| ✅ 100% Local | ✅ 100% Local | ✅ 100% Local | ✅ 100% Local | **✅ 100% Offline Local-First** |

---

## 2. Key Synthesis & Gap Analysis

### 2.1. Why Existing Solutions Are Fragmented
1. **The Mobile Scanner vs. PDF Utility Chasm:**
   - Mobile scanner apps (`librescan`, `scanly`, `docscannerpro`, `m24-pdf-scanner`) excel at camera edge detection, perspective warping, and thresholding filters, but they cannot act as general-purpose desktop PDF readers or advanced PDF organizers.
   - Enterprise PDF tools (`stirling-pdf`, `pdfbox`, `qpdf`) provide deep structural manipulation, splitting, merging, and compression, but have zero concept of camera scanning, touch-based perspective adjustment, or receipt/ID card capture workflows.
2. **The Annotation vs. Manipulation Chasm:**
   - Vector annotators like `xournalpp` provide fluid freehand inking and highlighter strokes, but lack standard AcroForm PDF field editing and sandwich OCR grafting.
3. **The Searchable PDF Gap:**
   - Most mobile scanners either generate flat image-only PDFs (unsearchable) or generate crude text dumps. Only `ocrmypdf` solved the exact math for invisible font glyph layering (`TextRenderMode 3`), but `ocrmypdf` is a Python CLI tool not easily packaged in client mobile applications.

### 2.2. The PeerLink Opportunity
PeerLink Document Studio unifies these capabilities into a single, cohesive local-first environment:
- **Phase A (Capture):** Camera/file import with Canny edge detection, interactive touch loupe crop, non-destructive original caching, and specialized presets (ID 2-in-1, Book Spread, Receipt).
- **Phase B (Inspection & Reader):** 60fps virtualized continuous scroll, sub-pixel text search & highlight overlay, AcroForm field filling, and streaming SHA-256 integrity verification.
- **Phase C (Extraction):** Table bounding-box spatial clustering with interactive correction grid and CSV/TSV export; OCR text extraction and invisible sandwich-PDF grafting.
- **Phase D (Annotation):** Non-destructive layered vector canvas (pen, highlighter, text box, shapes, signatures) with full undo/redo stack.
- **Phase E (Organization & Toolbox):** Visual drag-and-drop page organizer (reorder, rotate, delete, insert) + categorized PDF toolbox (merge, split, compress, watermark, AES-256 encrypt/decrypt).

All delivered in clean-room Flutter/Dart with native platform integration on Windows desktop and Android mobile, with zero cloud dependency.
