# PeerLink Document Studio — Reference Repository Audit

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** In-depth architectural, algorithmic, licensing, and capability analysis of 10 reference document/PDF systems for Windows desktop and Android mobile targets.

---

## 1. Executive Summary

To establish PeerLink Document Studio as a professional, local-first document productivity environment, we conducted a rigorous source code audit and reverse-engineering investigation across 10 established open-source reference systems.

These repositories span mobile camera document scanners, enterprise PDF manipulation frameworks, web-standard PDF rendering engines, OCR sandwich-layer generators, low-level PDF structural optimizers, and vector annotation canvases:

| # | System | Primary Domain | Tech Stack | License | Commit Inspected | Key Architectural Strength |
|---|---|---|---|---|---|---|
| 1 | **LibreScan** | Mobile Scanner | Flutter / Dart | MIT | `e58b0d8` | Flutter-native quadrilateral crop UI & non-destructive session store |
| 2 | **Scanly** | Mobile Scanner | Kotlin / Android | MIT | `ab6ae11` | Canny/polygon document contour detection, book spread splitting |
| 3 | **DocScannerPro** | Mobile Scanner & Vault | Kotlin / Android | MIT | `9dbef35` | Multi-category scan presets (Receipt, ID, Book), secure document vault |
| 4 | **M24 PDF Scanner** | Mobile Scanner & Tools | Kotlin / Android | Proprietary/None | `8121b91` | OCR table extraction to CSV, AcroForm filling, SHA-256 calculation |
| 5 | **PDF.js** | PDF Viewport | JavaScript / Canvas | Apache-2.0 | `87f2fa7` | Sub-pixel text layer overlay for continuous scroll selection & search |
| 6 | **Stirling-PDF** | PDF Utility Suite | Java / Spring / Tauri | MIT | `f0fec0c` | 50+ tool catalog taxonomy, parameter schema, batch operation UI |
| 7 | **Apache PDFBox** | PDF Engine | Java | Apache-2.0 | `d905f2f` | Industrial-grade PDF manipulation, merging, splitting, font embedding |
| 8 | **OCRmyPDF** | Searchable PDF Engine | Python / Tesseract | MPL-2.0 | `86a5e72` | "Sandwich PDF" invisible glyph text layer (`TextRenderMode 3`) over bitmap |
| 9 | **QPDF** | Structural PDF Optimizer | C++17 | Apache-2.0 | `4eba958` | Object stream compression, linearisation, xref table recovery |
| 10 | **Xournal++** | Vector Document Annotator | C++ / GTK / Cairo | GPL-2.0 | `fd54c74` | Non-destructive layered annotation model (ink, highlighter, text, undo) |

---

## 2. Detailed Reference Repository Audits

### 2.1. LibreScan (`librescan`)
- **Repository URL:** `https://github.com/shubhambansal500/librescan.git`
- **Inspected Commit:** `e58b0d8cafd783cb901e7a9852b20d11d392f37e`
- **License:** MIT License (`Copyright (c) 2026 LibreScan contributors`)
- **Technology Stack:** Flutter (3.x) / Dart, Camera package, Path Provider, PDF package.

#### Architecture & Core Modules
1. **Document Session Model (`lib/models/scan_document.dart`, `scan_page.dart`):**
   - Implements multi-page scan sessions where each `ScanPage` stores:
     - `rawImagePath`: path to unmodified camera capture (original pixels).
     - `cropQuad`: 4 normalized corner points `(x, y)` in range `[0.0, 1.0]`.
     - `rotationDegrees`: discrete orientation `(0, 90, 180, 270)`.
     - `filterType`: applied filter preset (`original`, `grayscale`, `blackAndWhite`, `enhanced`).
     - `processedImagePath`: cached rendered bitmap after transform & filter.
2. **Interactive Quadrilateral Crop Overlay (`lib/widgets/corner_overlay.dart`):**
   - Renders touch handles on top of image with real-time magnification loupe.
   - Constrains quadrilateral to convex polygon; prevents self-intersecting bowties.
   - Smooth drag physics with thumb-offset so the user's finger does not obscure the corner vertex.
3. **Image Processing Pipeline (`lib/services/image_processing.dart`):**
   - Applies perspective homography warp via pure Dart matrix math / bilinear interpolation when native OpenCV is unavailable.
   - Contrast Enhancement: Local histogram equalization and adaptive thresholding for text sharpness.
4. **PDF Exporter (`lib/services/pdf_exporter.dart`):**
   - Multi-page A4/Letter PDF generation using Dart `pdf` package, scaling processed bitmaps to page dimensions while preserving aspect ratio.

#### Strengths & Weaknesses
- **Strengths:** 100% Flutter architecture, directly portable logic, elegant non-destructive page state, responsive touch crop UI.
- **Weaknesses:** Lacks advanced PDF manipulation (cannot open, split, or reorder arbitrary existing PDFs); no OCR table extraction; no desktop-optimized navigation.
- **Relevance to PeerLink:** High. We adapt its touch quadrilateral crop UI and non-destructive page session model for PeerLink's Android scanner and Windows manual crop view.

---

### 2.2. Scanly (`scanly`)
- **Repository URL:** `https://github.com/thejusdutt/scanly.git`
- **Inspected Commit:** `ab6ae111deada8f965d558605443049063f08917`
- **License:** MIT License (`Copyright (c) 2026 Thejus Dutt`)
- **Technology Stack:** Kotlin, Android CameraX, OpenCV 4.x, Room DB, ML Kit.

#### Architecture & Core Modules
1. **OpenCV Edge Detection Pipeline (`app/src/main/java/com/scanly/cv/OpenCvDocumentDetector.kt`):**
   - Downscales frame to 800px max dimension for real-time 30fps camera feed processing.
   - Pre-filtering: Gaussian Blur ($5 \times 5$ kernel, $\sigma = 1.4$) followed by morphological gradient.
   - Edge detection: Canny thresholding with auto-calculated low/high thresholds based on median pixel intensity.
   - Contour finding: `cv::findContours` with `RETR_LIST` and `CHAIN_APPROX_SIMPLE`.
   - Polygon approximation: `cv::approxPolyDP` with $\epsilon = 0.02 \times \text{perimeter}$.
   - Quadrilateral validation (`QuadGeometry.kt`): Enforces area $> 15\%$ of frame, interior angles within $70^\circ - 110^\circ$, and convexity check.
2. **Book Splitter (`app/src/main/java/com/scanly/cv/BookSplitter.kt`):**
   - Identifies central spine shadow in dual-page spreads using vertical projection profile of intensity.
   - Splits spread into two ordered rectangular pages (Left page $\rightarrow$ Right page).
3. **Strict Zero-Internet Verification (`AndroidManifest.xml`):**
   - Enforces 100% offline security: `android.permission.INTERNET` is completely absent.

#### Strengths & Weaknesses
- **Strengths:** High-accuracy contour detection with angle/area sanity filters; intelligent book spine detection; strict offline invariant.
- **Weaknesses:** Native Android/C++ OpenCV dependency makes Windows desktop porting non-trivial without abstraction.
- **Relevance to PeerLink:** High. We translate the polygon approximation and quadrilateral validation geometry into pure Dart for cross-platform edge validation on Windows and Android.

---

### 2.3. DocScannerPro (`docscannerpro`)
- **Repository URL:** `https://github.com/REBEL-ROOT/DocScannerPro.git`
- **Inspected Commit:** `9dbef35ff4bee64301cdba131f45cc1a7a6bca25`
- **License:** MIT License (`Copyright (c) 2026 REBELROOT`)
- **Technology Stack:** Kotlin, Jetpack Compose, CameraX, Room, ML Kit Vision, Apache POI.

#### Architecture & Core Modules
1. **Workflow Presets (`core/model/DocumentModels.kt`):**
   - Specialised scan pipelines:
     - `Document`: Standard multi-page contract/letter scan.
     - `Book`: Spread capture with dewarping and page pagination.
     - `Receipt`: High-contrast receipt filter with total/date metadata extraction.
     - `ID Card`: Two-sided capture (Front + Back) automatically merged onto a single A4 page with layout margins.
     - `Business Card`: Card detection with VCF contact export (`ContactParser.kt`).
2. **Encrypted Document Vault (`core/security/VaultManager.kt`):**
   - Hardware-backed AES-256-GCM encryption for confidential documents using Android Keystore.
3. **Multi-Format Export Engine (`core/export/`):**
   - Generates PDF, DOCX (Word), and clean TXT from OCR text blocks.

#### Strengths & Weaknesses
- **Strengths:** Excellent user-facing scan presets (especially ID Card 2-in-1 and Receipt mode); multi-format export capabilities.
- **Weaknesses:** Jetpack Compose UI cannot be used on Windows desktop; heavy external export libraries.
- **Relevance to PeerLink:** High for feature workflows: ID card 2-in-1 layout and receipt capture presets fit perfectly into PeerLink Document Studio.

---

### 2.4. M24 PDF Scanner (`m24-pdf-scanner`)
- **Repository URL:** `https://github.com/meuse24/PDF_Scanner.git`
- **Inspected Commit:** `8121b9165cc9e2d4a2f520a5ace34a2509ce3e01`
- **License:** Proprietary / Missing License (Reverse-engineered for architectural research; zero code copying).
- **Technology Stack:** Kotlin, Android PdfRenderer, Google ML Kit Document Scanner API, Room DB.

#### Architecture & Core Modules
1. **Table Detection & Editable Correction Grid:**
   - Detects tabular structures on invoices/receipts using OCR word bounding-box spatial clustering.
   - Groups text into horizontal rows based on Y-axis centroid alignment within $\pm 6\text{pt}$ tolerance.
   - Detects column dividers from vertical white-space gutters.
   - Presents an interactive mobile spreadsheet grid: user can edit misinterpreted cells, add/delete rows/columns, and export to CSV or TSV.
2. **AcroForm Form Filling:**
   - Parses PDF interactive form fields: text fields, checkboxes, radio buttons, dropdowns.
   - Injects user values with multi-script fallback fonts (Latin, Cyrillic, Devanagari, Arabic, CJK) to prevent tofu (`\uFFFD`) characters.
3. **SHA-256 Document Integrity:**
   - Computes stream-based SHA-256 cryptographic hash of files without holding entire document in RAM, displaying verification badges.
4. **Multi-Image Layouts (1, 2, 4 per A4):**
   - Offers composite grid layouts for printing slides, ID photos, and receipts.

#### Strengths & Weaknesses
- **Strengths:** Table-to-CSV workflow is unmatched in convenience; native form filling; streaming SHA-256 calculation.
- **Weaknesses:** Relies on proprietary Google Play Services scanner on Android; closed source licensing prevents direct dependency.
- **Relevance to PeerLink:** High for functional requirements: We implement an independent clean-room Table Extractor and AcroForm field inspector in Dart.

---

### 2.5. Mozilla PDF.js (`pdfjs`)
- **Repository URL:** `https://github.com/mozilla/pdf.js.git`
- **Inspected Commit:** `87f2fa772da9fc11977280c4773a60175cabc1e4`
- **License:** Apache License 2.0
- **Technology Stack:** JavaScript (ES6+), HTML5 Canvas 2D, Web Workers.

#### Architecture & Core Modules
1. **Dual-Layer Rendering Engine (`src/display/`):**
   - **Canvas Layer:** Bitmapped visual rendering of PDF vector graphics, images, and embedded fonts.
   - **Text Layer Overlay:** Transparent DOM `span` elements positioned with absolute CSS transforms exactly over the canvas text glyphs.
   - Enables native mouse text selection, copy-paste, double-click word selection, and browser text searching while preserving pixel-perfect visual styling.
2. **FindController & Search Highlighting (`web/pdf_find_controller.js`):**
   - Multi-word and regular expression document search.
   - Matches are highlighted across page boundaries with active match navigation and total match count telemetry.
3. **Continuous Scroll Viewport (`web/pdf_viewer.js`):**
   - Virtualized page rendering: pages outside visible viewport $+ 1$ buffer page are unloaded from memory to maintain 60fps scrolling on 1000+ page documents.

#### Strengths & Weaknesses
- **Strengths:** Industry standard for browser-based PDF rendering, text selection accuracy, and virtualized scrolling performance.
- **Weaknesses:** Web/DOM-specific architecture; high memory footprint if text layer spans are unvirtualized.
- **Relevance to PeerLink:** High. Informs our Flutter document reader architecture: rendering page bitmap on a base layer and overlaying an interactive gesture/selection layer for highlights and annotations.

---

### 2.6. Stirling-PDF (`stirling-pdf`)
- **Repository URL:** `https://github.com/Stirling-Tools/Stirling-PDF.git`
- **Inspected Commit:** `f0fec0c87c3f6dae49823f25f6b7c971c79e7675`
- **License:** MIT License (`Copyright (c) 2025 Stirling PDF Inc.`)
- **Technology Stack:** Java 17+, Spring Boot, React / Tauri, Apache PDFBox, QPDF.

#### Architecture & Core Modules
1. **Categorized Tool Taxonomy:**
   - Organizes 50+ PDF operations into 5 intuitive buckets:
     - **Organize:** Merge, Split, Reorder, Rotate, Delete pages, Multi-page layout.
     - **Convert:** PDF to Image, Image to PDF, PDF to Text, Webpage to PDF.
     - **Security:** Password protect (AES-256), Decrypt, Sanitize/Remove Metadata, Add Watermark, Digital Signatures.
     - **Optimize:** Compress (DPI downscaling, image re-encoding), Linearize (Fast Web View), Repair damaged xref.
     - **Advance:** Auto-rename by OCR content, Redaction, Compare documents.
2. **Atomic Parameter Schemas:**
   - Every operation is designed as an isolated pipeline step with explicit typed inputs (e.g. `pageRange`, `rotationAngle`, `compressionQuality`, `password`, `watermarkConfig`).

#### Strengths & Weaknesses
- **Strengths:** World-class feature breadth, clean categorization that prevents user cognitive fatigue, robust batch processing pipelines.
- **Weaknesses:** Server-centric origin requires simplification for desktop/mobile local client execution.
- **Relevance to PeerLink:** High. We adopt Stirling-PDF's 5-category taxonomy for the PeerLink Document Toolbox, creating an uncluttered, card-based interface.

---

### 2.7. Apache PDFBox (`pdfbox`)
- **Repository URL:** `https://github.com/apache/pdfbox.git`
- **Inspected Commit:** `d905f2f28a069e126a63aa96bdf65d30d6dea70e`
- **License:** Apache License 2.0
- **Technology Stack:** Java 8+, FontBox, JempBox.

#### Architecture & Core Modules
1. **Low-Level Object Model (`cos` package):**
   - COS (Carousel Object System) representations: `COSDictionary`, `COSArray`, `COSStream`, `COSInteger`, `COSName`.
   - Enables surgical byte-level modifications to PDF dictionaries without corrupting unchanged streams.
2. **High-Level Document Model (`pdmodel` package):**
   - `PDDocument`: Root document management (load, save, encrypt, decrypt).
   - `PDPageTree` & `PDPage`: Page extraction, reordering, rotation (`setRotation(degrees)`).
   - `PDFMergerUtility`: High-efficiency document concatenation with font deduplication.
   - `Splitter`: Splits document by page count or page ranges.
3. **Interactive Form Architecture (`pdmodel.interactive.form.PDAcroForm`):**
   - Traverses document field hierarchies (`PDTextField`, `PDCheckBox`, `PDComboBox`), reads field values, and writes updated appearance streams.

#### Strengths & Weaknesses
- **Strengths:** Complete standard-compliant PDF 1.7/2.0 manipulation engine; battle-tested reliability over two decades.
- **Weaknesses:** Verbose API, requires JVM runtime environment.
- **Relevance to PeerLink:** High. PeerLink already has a Java Node runtime for background services; PDFBox algorithms also serve as the blueprint for our pure Dart PDF manipulation utilities.

---

### 2.8. OCRmyPDF (`ocrmypdf`)
- **Repository URL:** `https://github.com/ocrmypdf/OCRmyPDF.git`
- **Inspected Commit:** `86a5e723ea2b612e8df4a647056b0ebf3b3c97a5`
- **License:** Mozilla Public License 2.0 (MPL-2.0)
- **Technology Stack:** Python 3, Tesseract OCR, pikepdf / QPDF, Ghostscript.

#### Architecture & Core Modules
1. **The "Sandwich PDF" Engine (`_graft.py`):**
   - Solves the core scanned PDF challenge: how to make scanned paper text-searchable without ruining visual appearance or replacing scans with computer fonts.
   - Architecture:
     1. Original scanned raster image remains untouched on the foreground/background layer.
     2. OCR engine extracts text tokens with exact bounding box coordinates `[left, top, right, bottom]`.
     3. An invisible text layer is rendered directly beneath/over the image at identical spatial coordinates using PDF text rendering mode 3 (`3 Tr` = neither fill nor stroke text).
     4. Result: PDF displays 100% authentic scanned paper, but mouse cursor can select text, search works, and copy-paste extracts clean text.
2. **Page Deskew & Auto-Rotation (`imageops.py`):**
   - Computes text orientation angle via Leptonica Hough transform and rotates pages automatically before OCR.

#### Strengths & Weaknesses
- **Strengths:** Definitive reference for creating authentic searchable PDFs; perfect text coordinate grafting.
- **Weaknesses:** Python codebase with external native binaries.
- **Relevance to PeerLink:** Critical. We implement OCRmyPDF's sandwich PDF technique (`TextRenderMode 3` invisible text stream at OCR bounding boxes) in our Dart PDF generator.

---

### 2.9. QPDF (`qpdf`)
- **Repository URL:** `https://github.com/qpdf/qpdf.git`
- **Inspected Commit:** `4eba95899886e851cc41d76886483b347612f2a8`
- **License:** Apache License 2.0
- **Technology Stack:** C++17, zlib.

#### Architecture & Core Modules
1. **Structural PDF Transformation (`libqpdf/QPDF.cc`):**
   - Parses cross-reference tables (both classic xref tables and modern cross-reference streams).
   - Reconstructs corrupted or truncated xref tables by scanning file bytes backwards for `startxref` and stream markers.
2. **Object Stream Optimization & Linearisation (`libqpdf/QPDFWriter.cc`):**
   - Bundles uncompressed individual PDF objects into compressed Object Streams (`/ObjStm`), reducing PDF file sizes by $30\% - 50\%$ without image loss.
   - Reorders objects into Linearized format ("Fast Web View"), placing first-page dictionaries at the start of the file for instant viewing.
3. **Encryption & Decryption Pipeline:**
   - Standard PDF 1.4-2.0 encryption: 40-bit RC4, 128-bit RC4/AES, and 256-bit AES (Revision 5 and 6).

#### Strengths & Weaknesses
- **Strengths:** Best-in-class PDF structural sanitizer, linearizer, and lossless compressor.
- **Weaknesses:** Low-level C++ library requiring compilation toolchains.
- **Relevance to PeerLink:** High for optimization and repair concepts: lossless flate stream recompression and xref table recovery techniques.

---

### 2.10. Xournal++ (`xournalpp`)
- **Repository URL:** `https://github.com/xournalpp/xournalpp.git`
- **Inspected Commit:** `fd54c74c89b0e45d9ac40df03ea6db6218c42012`
- **License:** GNU General Public License v2 (GPL-2.0) — **Strict clean-room inspiration only. Zero code reproduction.**
- **Technology Stack:** C++, GTK3, Cairo, Poppler.

#### Architecture & Core Modules
1. **Non-Destructive Layered Annotation Model (`src/core/model/`):**
   - Architectural separation:
     - **Background Layer (immutable):** The underlying PDF page rendered via Poppler/Pdfium. Never mutated during editing.
     - **Annotation Overlay Layers (mutable):** Arbitrary vector layers containing:
       - `Stroke`: Array of points `(x, y, pressure)` with Bezier smoothing, stroke width, and RGBA color.
       - `Highlighter`: Semi-transparent multiplicative blending mode strokes.
       - `Text`: Freeform floating text boxes with font family, size, color, and box bounds.
       - `Shape`: Rectangles, circles, arrows, coordinate axes.
2. **Undo/Redo Command Architecture (`src/core/undo/`):**
   - Implements classic Command Pattern: Every user stroke or text insertion is encapsulated in an `UndoAction` with `redo()` and `undo()` rollback.
3. **Composite Export Pipeline:**
   - When exporting to PDF, draws background page followed by painting annotation vectors on top, flattening into standard PDF annotation dictionaries (`/Annots`) or baked vector streams.

#### Strengths & Weaknesses
- **Strengths:** Professional stylus/mouse handwriting engine; pristine undo/redo architecture; non-destructive preservation of base documents.
- **Weaknesses:** GPLv2 licensing prevents code reuse; GTK-specific UI code.
- **Relevance to PeerLink:** High architectural blueprint. We implement an independent clean-room Dart `AnnotationOverlay` with ink, highlighter, text, shapes, and an immutable undo stack.

---

## 3. Comparative Architectural Summary

```mermaid
graph TD
    subgraph Capture & Preprocessing
        A[Mobile Camera / Image Import] --> B[Contour Detection & Sanity Validation]
        B --> C[Interactive Quad Crop & Deskew]
        C --> D[Adaptive Contrast & Document Filters]
    end

    subgraph Processing & Analysis
        D --> E[On-Device OCR & Bounding Box Engine]
        E --> F[Table Detection & Layout Clustering]
        E --> G[Sandwich PDF Generator Invisible Text]
    end

    subgraph Document Studio Workspace
        G --> H[Universal PDF Viewer & Continuous Scroll]
        F --> I[Editable Table Grid -> CSV/TSV]
        H --> J[Non-Destructive Vector Annotation Layer]
        H --> K[Page Organizer: Reorder, Rotate, Split, Merge]
        H --> L[Document Toolbox: Compress, Encrypt, Watermark]
    end
```

This completes the audit of the 10 reference systems. The findings provide the technical and architectural foundation for the remaining research deliverables.
