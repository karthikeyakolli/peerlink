# PeerLink Document Studio — Technology Evaluation

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Technical evaluation of candidate architectures, engines, dependencies, and implementation trade-offs for Windows desktop (x64) and Android mobile (ARM64/v7a/x86).

---

## 1. Subsystem Technology Evaluations

### 1.1. PDF Rendering Engine

Rendering high-resolution PDF pages smoothly at 60fps across Windows and Android requires careful architectural selection.

| Candidate Engine | Windows Support | Android Support | Pros | Cons | Recommendation |
|---|:---:|:---:|---|---|:---:|
| **Pdfium via C FFI (`pdfx` / `pdfrx`)** | ✅ Native x64 DLL | ✅ Native ARM64/v7a `.so` | • Google-backed PDF engine (used in Chromium)<br>• Sub-pixel font rasterization<br>• Fast memory-mapped page rendering<br>• Extracts text glyphs & bounding boxes | • Native binary size (~4MB per ABI) | **SELECTED** (Primary Rendering Engine) |
| **Android `PdfRenderer`** | ❌ None | ✅ Built into Android OS | • Zero binary size overhead on Android<br>• High-performance hardware acceleration | • Android API 21+ only<br>• Zero Windows desktop compatibility<br>• No text bounding box extraction | *Secondary fallback on Android* |
| **`Windows.Data.Pdf` (WinRT)** | ✅ Native WinRT | ❌ None | • Zero binary size on Windows<br>• Built into Windows 10/11 | • No Android support<br>• Cannot extract text positions | *Rejected for cross-platform core* |
| **PDF.js in WebView** | ⚠️ Heavy | ⚠️ Heavy | • Full web standard feature set | • Huge memory overhead<br>• Unacceptable startup latency<br>• Sandboxed file access issues | *REJECTED* |
| **Pure Dart PDF Rasterizer** | ✅ Cross-platform | ✅ Cross-platform | • Zero native binaries | • Incomplete font parsing<br>• Extremely slow for complex vector streams | *REJECTED* |

**Conclusion:** Pdfium (via standard FFI) provides identical, pixel-exact rendering on both Windows and Android, exposing both high-res bitmaps for the viewport and character bounding boxes for search highlighting and text selection.

---

### 1.2. Camera Document Scanning & Perspective Transform

To provide automatic page snapping and perspective correction without licensing or platform lock-in:

| Approach | Portability | Detection Quality | Performance | Dependencies | Recommendation |
|---|:---:|:---:|:---:|:---:|:---:|
| **Hybrid Pipeline: Native CameraX / MediaFoundation + Pure Dart Geometry** | ✅ Windows & Android | ⭐⭐⭐⭐ High | ⚡ Fast (30fps) | Minimal (Standard Camera) | **SELECTED** (Core Architecture) |
| **OpenCV C++ via FFI** | ✅ Windows & Android | ⭐⭐⭐⭐⭐ Highest | ⚡ Fast | Heavy (15MB+ OpenCV binaries) | *Optional Enhancement* |
| **Google Play Services ML Kit Scanner** | ❌ Android only | ⭐⭐⭐⭐⭐ High | ⚡ Fast | Requires Google Play Services; closed-source | *Platform Fallback on Android* |

#### Pure Dart Perspective Homography Algorithm:
To ensure 100% cross-platform parity on Windows (when importing photos from digital cameras or scanners) and Android without heavy OpenCV builds, PeerLink implements the direct bilinear perspective warp in Dart:
1. **Matrix Inversion:** Given 4 source points $P_i = (x_i, y_i)$ and destination points $P'_i = (u_i, v_i)$, compute the $3 \times 3$ projective homography matrix $\mathbf{H}$ using Direct Linear Transformation (DLT).
2. **Backward Mapping & Bilinear Interpolation:** For each pixel $(u, v)$ in the output rectangle, compute source coordinate $(x, y) = \mathbf{H}^{-1}(u, v)$ and sample with bilinear weighting to eliminate aliasing artifacts.

---

### 1.3. OCR Engine & Searchable Sandwich PDF Generation

| Candidate | Windows Support | Android Support | Accuracy | Packaging / Footprint | Recommendation |
|---|:---:|:---:|:---:|:---:|:---:|
| **Google ML Kit Text Recognition v2** | ❌ None | ✅ Android Native | ⭐⭐⭐⭐⭐ 98%+ | Zero bloat (downloaded on demand or bundled) | **SELECTED** (Android Native OCR) |
| **Tesseract 5 C++ via FFI** | ✅ Windows x64 | ✅ Android Native | ⭐⭐⭐⭐ 95%+ | ~8MB traineddata per language | **SELECTED** (Windows Desktop OCR) |
| **Sandwich PDF Builder (Pure Dart)** | ✅ Cross-platform | ✅ Cross-platform | 100% Exact | Zero external dependencies | **SELECTED** (Cross-Platform Sandwich Builder) |

#### Sandwich PDF Architecture:
The OCR engine produces a list of recognized words:
$$\text{Word} = \{\text{text: "PeerLink"}, \text{box: } [x_0, y_0, x_1, y_1], \text{confidence: } 0.98\}$$
The Dart PDF builder creates an A4 page:
1. Embeds the processed document bitmap on the page canvas.
2. Injects a PDF content stream with Text Rendering Mode 3 (`3 Tr`):
   ```postscript
   BT
   /F1 12 Tf
   3 Tr
   1 0 0 1 72 750 Tm
   (PeerLink) Tj
   ET
   ```
3. Font size and horizontal text scaling (`Tz`) are dynamically adjusted to fit the exact width and height of the OCR bounding box.
4. **Outcome:** The document remains visually authentic to the original scanned paper, but the operating system and PDF readers can highlight, select, and search text natively.

---

### 1.4. PDF Manipulation & Assembly Engine

| Engine | Language | Merging / Splitting | Form Filling | Compression | Binary Footprint | Recommendation |
|---|---|:---:|:---:|:---:|:---:|:---:|
| **Pure Dart PDF Engine (`pdf` + custom COS parser)** | Dart | ✅ Full | ✅ Full | ✅ Flate / Image | 0 MB (Pure Dart) | **SELECTED** (Client Application Core) |
| **Apache PDFBox** | Java | ✅ Full | ✅ Full | ⚠️ Moderate | Heavy (requires JVM) | **SELECTED** (Java Node Daemon Backend) |
| **libqpdf** | C++ | ✅ Full | ⚠️ Low | ⭐⭐⭐ Best | ~3 MB native | *Optional Native Plugin* |

**Strategy:**
- Client-side interactive operations (page reordering, rotation, deletion, insertion, annotations, form filling) run via high-performance Pure Dart in Flutter for instant UI feedback.
- Heavy background batch tasks (bulk merging of 100+ documents, deep structural repair) can optionally delegate to PeerLink's existing local Java Node.

---

### 1.5. Table Detection & Extraction Engine

To reliably extract tables without multi-gigabyte neural networks:
1. **Spatial Text Clustering Algorithm:**
   - Group words into line candidates by sorting vertically and clustering within $y \pm \Delta y$ threshold.
   - Detect tabular column boundaries by projecting vertical gaps between word boxes across rows.
   - Cells with missing intersections are treated as empty or merged cells.
2. **Interactive UI Grid:**
   - Flutter dynamic spreadsheet widget allows user verification, single-tap cell editing, row/column addition or removal, and instant export to RFC 4180 compliant CSV / TSV.

---

### 1.6. Non-Destructive Project State Architecture

To honor the core PeerLink invariant (*Never blindly replay destructive operations* and *Never destroy original user files*):
1. Original captured photos and imported source documents are stored immutably in application cache directory.
2. Modifications (crop corners, filter tokens, rotation, vector annotation strokes, extracted table data) are serialized into a lightweight JSON project model (`.pldoc`).
3. Finalized PDFs are compiled on-demand upon user export with full SHA-256 integrity verification.
