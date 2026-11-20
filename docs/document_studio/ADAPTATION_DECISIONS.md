# PeerLink Document Studio — Adaptation Decisions & Architecture

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Final architectural decisions, concrete adoption/adaptation/rejection matrix, and seamless integration of Document Studio into the PeerLink Unified File Workspace.

---

## 1. Concrete Adoption, Adaptation & Rejection Matrix

Based on our reverse-engineering audit of the 10 reference systems, here is the explicit decision matrix for PeerLink Document Studio:

### 1.1. Reference 1: LibreScan (`librescan`)
- **Adopt:**
  - The multi-page scan session state model (`ScanPage` with raw image path, normalized quad coordinates, rotation, filter preset).
  - The interactive corner magnifier loupe ($2\times$ zoom offset above touch point).
- **Adapt:**
  - Rewrite the quadrilateral crop overlay in idiomatic Flutter with desktop mouse support (drag vertices or edges) in addition to touch.
  - Upgrade filter pipeline to support pure Dart fast pixel manipulation.
- **Reject:**
  - Android/iOS-only assumptions; lack of PDF editing/merging tools.

### 1.2. Reference 2: Scanly (`scanly`)
- **Adopt:**
  - The quadrilateral geometric sanity checks (interior angles $70^\circ-110^\circ$, area $>15\%$, convex hull verification).
  - Book spread splitting concept (dividing two-page scans into sequential pages).
- **Adapt:**
  - Implement the contour detection and polygon approximation in cross-platform Dart with optional native acceleration.
- **Reject:**
  - Heavy 15MB+ OpenCV C++ shared libraries in production bundles.

### 1.3. Reference 3: DocScannerPro (`docscannerpro`)
- **Adopt:**
  - The specialized scan workflow presets: **ID Card 2-in-1** (front + back composite), **Book Spread**, and **Receipt Mode**.
- **Adapt:**
  - Translate the ID card compositor to generate standard A4 PDF pages with proper margin guides and crop borders.
- **Reject:**
  - Jetpack Compose UI (incompatible with Windows desktop); complex multi-module build dependencies.

### 1.4. Reference 4: M24 PDF Scanner (`m24-pdf-scanner`)
- **Adopt:**
  - The **Table Extraction to CSV/TSV** workflow: OCR text spatial clustering, bounding-box row/column alignment, and interactive correction grid.
  - Streaming SHA-256 integrity check.
  - AcroForm PDF interactive form field filling.
- **Adapt:**
  - Author a clean-room spatial table parser in pure Dart, operating independently of Google Play Services.
- **Reject:**
  - All proprietary/unlicensed source code; closed Google Play Services Document Scanner dependency.

### 1.5. Reference 5: Mozilla PDF.js (`pdfjs`)
- **Adopt:**
  - The dual-layer rendering paradigm: background visual page bitmap + foreground interactive text/annotation overlay.
  - Find-as-you-type search highlight architecture with active match tracking.
- **Adapt:**
  - Implement the continuous scroll viewport using Flutter's high-performance `CustomScrollView` and virtualized slivers.
- **Reject:**
  - Web DOM / HTML5 Canvas / JavaScript runtime dependencies.

### 1.6. Reference 6: Stirling-PDF (`stirling-pdf`)
- **Adopt:**
  - The 5-domain taxonomy for Document Toolbox (**Organize**, **Convert**, **Security**, **Optimize**, **Enhance**).
  - Parameter schemas for atomic document operations (Merge, Split, Watermark, Compress, Encrypt).
- **Adapt:**
  - Replace server-based Spring Boot endpoints with instant local Dart/native executors.
- **Reject:**
  - Heavy Docker containerization, Java Spring Boot server requirements, and external LibreOffice daemon dependencies.

### 1.7. Reference 7: Apache PDFBox (`pdfbox`)
- **Adopt:**
  - Low-level COS object traversal and AcroForm field representation.
  - Multi-document concatenation algorithms with resource and font deduplication.
- **Adapt:**
  - Implement client-side PDF manipulation in pure Dart for zero-latency UI operations, reserving Java PDFBox for optional background batch operations in the existing PeerLink Java node.
- **Reject:**
  - Heavy JVM memory footprint for routine mobile viewing tasks.

### 1.8. Reference 8: OCRmyPDF (`ocrmypdf`)
- **Adopt:**
  - The **Sandwich PDF** standard: generating invisible font glyphs (`TextRenderMode 3`) over scanned raster bitmaps at exact OCR coordinates.
- **Adapt:**
  - Port the sandwich PDF content-stream generator directly into Dart.
- **Reject:**
  - Python runtime, Ghostscript, and external CLI dependencies.

### 1.9. Reference 9: QPDF (`qpdf`)
- **Adopt:**
  - PDF structural repair principles (rebuilding broken cross-reference tables).
  - Flate stream compression for lossless PDF file size reduction.
- **Adapt:**
  - Implement stream recompression and xref parsing natively in Dart.
- **Reject:**
  - Complex native C++ toolchain integration.

### 1.10. Reference 10: Xournal++ (`xournalpp`)
- **Adopt:**
  - Non-destructive layered annotation model (background PDF is immutable; ink, highlighter, text, and shapes reside in overlay vector layers).
  - Command Pattern undo/redo architecture (`UndoAction`).
- **Adapt:**
  - Implement vector stroke rendering and smoothing via Flutter's `CustomPainter` with hardware acceleration.
- **Reject:**
  - All GPLv2 source code; GTK3 and Cairo desktop dependencies.

---

## 2. Integration into PeerLink Unified File Workspace

Document Studio is an integrated productivity space, **NOT** a disconnected standalone app and **NOT** a second redundant file explorer:

```mermaid
graph TD
    subgraph PeerLink Unified Workspace Navigation
        Dest1[1. Home Hub]
        Dest2[2. Files Browser]
        Dest3[3. Devices]
        Dest4[4. Shared Hub]
        Dest5[5. Transfers Center]
        Dest6[6. Activity Log]
        Dest7[7. Settings]
    end

    subgraph Document Studio Workspace
        DS_Home[Document Studio Dashboard]
        DS_Scan[Scanner & Presets: Doc / ID 2-in-1 / Book]
        DS_Reader[Universal PDF Reader & Search Highlight]
        DS_Org[Page Organizer: Drag & Drop Reorder]
        DS_Annot[Layered Vector Annotation Canvas]
        DS_Table[Table Extraction & Correction Grid]
        DS_Toolbox[Document Toolbox: Merge, Split, Compress, Encrypt]
    end

    Dest1 -->|Quick Action: 'Scan Document' / 'PDF Tools'| DS_Home
    Dest2 -->|Context Menu on PDF/Image: 'Open in Document Studio'| DS_Reader
    Dest2 -->|Context Menu: 'Organize Pages'| DS_Org
    Dest2 -->|Context Menu: 'Extract Table'| DS_Table

    DS_Home --> DS_Scan
    DS_Home --> DS_Reader
    DS_Home --> DS_Org
    DS_Home --> DS_Toolbox

    DS_Reader --> DS_Annot
    DS_Reader --> DS_Org
    DS_Reader --> DS_Table

    DS_Scan -->|Export Final PDF| Dest2
    DS_Org -->|Export Reordered PDF| Dest2
    DS_Toolbox -->|Export Processed PDF| Dest2
    DS_Table -->|Export CSV/TSV| Dest2

    DS_Home -->|One-Tap 'Send via PeerLink'| Dest5
```

---

## 3. Storage & Security Invariants

1. **Storage Policy:**
   - Raw captures, temporary page renders, and project files reside exclusively on the local filesystem (`Local Documents` / `PeerLink/Documents`).
   - **Rule 5 Compliance:** Normal user file content is NEVER sent to Supabase.
2. **Security & Cryptographic Integrity:**
   - Every scanned or processed document computes its streaming SHA-256 hash upon generation.
   - Tamper-evident verification badge is visible on document inspection.
3. **Non-Destructive Invariant:**
   - Original scanned images and imported documents are never overwritten. Output files are created as new items or explicit versions.
