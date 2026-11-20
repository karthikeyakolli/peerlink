# PeerLink Document Studio — User Workflow Analysis

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Exhaustive end-to-end user workflow mapping, interaction paths, edge-case recovery, and cross-platform handoff scenarios.

---

## 1. User Personas & Target Scenarios

To ensure PeerLink Document Studio addresses real-world friction, we defined four primary user personas based on research across the 10 reference systems:

1. **The Field Contractor / On-site Inspector (Mobile Touch-First):**
   - *Needs:* Rapidly scan multi-page physical contracts, utility meters, and delivery receipts in variable lighting; needs automatic edge detection, one-handed capture, and ID-card front/back merging.
   - *Constraints:* No cloud access on remote sites, limited cellular bandwidth, needs 100% offline local processing.
2. **The Financial Analyst / Accountant (Data & Table Focus):**
   - *Needs:* Receive scanned invoices and financial statements, extract tabular data directly into Excel/CSV without retyping, verify document cryptographic integrity (SHA-256).
   - *Constraints:* High sensitivity of financial data; zero tolerance for cloud storage uploads.
3. **The Legal & Compliance Officer (Desktop Heavy / Audit):**
   - *Needs:* Review 100+ page discovery bundles on Windows desktop, search terms with instant highlight jumping, fill AcroForms, append exhibits, sign electronically, and encrypt with AES-256 passwords before sharing.
   - *Constraints:* Exact layout preservation; non-destructive annotations that can be toggled or permanently burned in.
4. **The Academic Researcher / Student (Cross-Device Handoff):**
   - *Needs:* Capture book spreads on Android phone in library, transfer immediately over local Wi-Fi to Windows laptop, reorder pages, highlight key passages, add margin notes, and export clean PDF summaries.

---

## 2. Core User Workflows

### 2.1. Workflow 1: Physical Paper to Searchable PDF

```mermaid
sequenceDiagram
    autonumber
    actor User as User (Android Mobile)
    participant Cam as Camera / Scanner View
    participant Pipe as Edge Detection & Warp
    participant NonDest as Non-Destructive Session
    participant OCR as Local OCR Engine
    participant PDF as Sandwich PDF Builder
    participant Dist as Local Workspace / Transfer

    User->>Cam: Opens Document Studio -> Tap "Scan Document"
    Cam->>Pipe: Stream live camera frames (30fps)
    Pipe->>Cam: Real-time polygon overlay snaps to document boundary
    User->>Cam: Tap Shutter (or Auto-Capture triggers when steady)
    Cam->>NonDest: Save original uncompressed JPEG (immutable backup)
    NonDest->>Pipe: Execute Perspective Homography Warp (Corners -> Rectangle)
    Pipe->>User: Display Interactive Crop Screen with Corner Magnifier Loupe
    User->>Pipe: Adjust bottom-right corner slightly -> Tap "Confirm"
    User->>Pipe: Select Filter Preset ("Document Sharp B&W")
    Pipe->>NonDest: Store normalized quad coordinates & filter token
    alt User captures additional pages
        User->>Cam: Scan Page 2, Page 3...
    end
    User->>NonDest: Tap "Review & Generate"
    NonDest->>OCR: Request On-Device OCR Text Extraction
    OCR-->>PDF: Return Token Stream (text, bounding_box [x,y,w,h], confidence)
    PDF->>PDF: Render high-res bitmap + Overlay invisible glyphs (3 Tr)
    PDF->>Dist: Save finalized searchable PDF to Local Storage (with SHA-256)
    Dist-->>User: Instant preview: full text selection & search now active
```

#### Detailed Workflow Steps:
1. **Initiation:** User taps the prominent Floating Action Button ("Scan") in Document Studio or selects "Scan Pages" from File Workspace.
2. **Preset Selection:** Mode slider allows switching between `Document` (default), `ID Card` (front/back 2-in-1), `Book` (spine split), and `Receipt`.
3. **Framing & Auto-Detection:** Camera feed runs real-time edge detection. When a steady convex quadrilateral is detected for 600ms, an animated green frame locks on. In Auto-Capture mode, the shutter fires automatically; in Manual mode, user taps the shutter.
4. **Interactive Crop Review:** The warped preview is presented. User can drag any of the 4 corner anchors. A magnified circular loupe (2x zoom) displays the exact corner pixel under the user's thumb to ensure 100% precision.
5. **Filter Adjustment:** Quick swipe selector previews:
   - *Original Color:* Unfiltered photo.
   - *Document Sharp (Color):* Retains color logos/stamps while neutralizing paper shadows.
   - *Black & White (Otsu threshold):* Crisp black text on pure white background, ideal for printing and tiny file size.
   - *Grayscale:* 8-bit smooth tonal gradation for photos/illustrations.
6. **Background OCR & Sandwich PDF Generation:** The pure Dart sandwich generator places invisible font glyphs directly over scanned characters, producing an authentic PDF where text can be selected, searched, and copied.

---

### 2.2. Workflow 2: Multi-Document Assembly & Visual Page Reordering

```mermaid
flowchart TD
    A[User Selects 'Assemble / Organize' in Document Studio] --> B[Pick Source Files: PDFs, JPEGs, PNGs]
    B --> C[Page Organizer Visual Canvas Opens]
    C --> D[Thumbnail Grid Displays All Pages Sequentially]
    D --> E{User Actions}
    E -->|Drag & Drop| F[Reorder Pages: Move Page 5 to Position 2]
    E -->|Select & Rotate| G[Rotate Pages 90° / 180° / 270°]
    E -->|Select & Delete| H[Remove Duplicate / Blank Pages]
    E -->|Add Page| I[Import Additional Document or Camera Scan]
    E -->|Split Document| J[Define Split Markers: e.g. Split at Page 4 & 10]
    F --> K[Live Preview Updates Instantaneously]
    G --> K
    H --> K
    I --> K
    J --> L[Batch Export Individual PDFs]
    K --> M[Tap 'Export Assembled PDF']
    M --> N[PDF Engine compiles assembled PDF with updated catalog]
    N --> O[Save to File Workspace with verified SHA-256]
```

#### Key Usability Invariants:
- **Zero Data Loss:** Original source files are NEVER modified in place. An assembled document is generated as a new file or explicit version.
- **Visual Drag Handles:** On desktop (Windows), mouse drag-and-drop features multi-select lasso and keyboard modifiers (`Ctrl+Click`, `Shift+Click`). On mobile (Android), long-press initiates card lift with haptic feedback.
- **Fast Thumbnail Virtualization:** Thumbnails are cached at $256 \times 256\text{px}$ resolution; only visible grid items reside in memory.

---

### 2.3. Workflow 3: Document Review, Search & Non-Destructive Annotation

```mermaid
sequenceDiagram
    autonumber
    actor User as User (Windows / Android)
    participant Reader as Document Studio Reader
    participant Search as Search & Find Engine
    participant Layer as Vector Annotation Canvas
    participant Undo as Undo / Redo Manager
    participant Disk as Local File System

    User->>Reader: Opens PDF document
    Reader->>Reader: Renders pages via 60fps virtualized viewport
    User->>Search: Types query: "indemnity" (or regex pattern)
    Search->>Reader: Highlights all 14 matches with yellow bounding boxes
    Search-->>User: "Match 1 of 14" (Next/Previous navigation buttons active)
    User->>Layer: Selects "Highlighter" tool (Color: Amber, Opacity: 40%)
    User->>Layer: Drags cursor across Section 4.2 clause
    Layer->>Undo: Push `StrokeAction` to Undo Stack
    User->>Layer: Selects "Text Note" tool -> Types "Verify clause with legal team"
    Layer->>Undo: Push `TextAnnotationAction` to Undo Stack
    User->>Undo: User hits Ctrl+Z (or taps Undo button)
    Undo->>Layer: Roll back last action cleanly
    User->>Layer: Selects "Sign Document" -> Draws cursive signature or selects stored signature stamp
    Layer->>Layer: Places signature overlay with resize & rotate anchors
    User->>Reader: Taps "Save / Export"
    alt Save Mode: Non-Destructive Project
        Reader->>Disk: Save annotations sidecar (`.plink_doc` metadata)
    else Save Mode: Burn-in PDF
        Reader->>Disk: Bake annotations into standard PDF appearance stream
    end
```

---

### 2.4. Workflow 4: Table & Data Extraction to CSV/TSV

```mermaid
flowchart LR
    A[Scanned Invoice / Table PDF] --> B[Document Studio: 'Extract Table']
    B --> C[Spatial Bounding Box Clustering Algorithm]
    C --> D[Identify Rows: Y-coordinate centroid alignment]
    D --> E[Identify Columns: Vertical whitespace gutters]
    E --> F[Generate Structured Matrix]
    F --> G[Interactive Correction Grid UI]
    G --> H[User Edits Typo in Cell B3]
    G --> I[User Merges Split Column C & D]
    G --> J[User Taps 'Export CSV / TSV']
    J --> K[Formatted CSV saved to Local Downloads / Workspace]
```

#### Key Capabilities:
- **Automatic Gutter Detection:** Detects column separators even in borderless tables.
- **In-Place Cell Editing:** Tapping any table cell opens an inline text editor.
- **Data Validation:** Highlights potential numeric/currency parse errors (e.g., misreading '$1,000.00' as '1.000.00').
- **Export Formats:** Standard RFC 4180 CSV, tab-delimited TSV, and markdown table format.

---

### 2.5. Workflow 5: Document Toolbox Operations

The Toolbox provides dedicated one-touch operations without requiring full document viewer entry:
1. **Compress PDF:** User selects document $\rightarrow$ chooses compression target (`Balanced (150 DPI)` / `Maximum (72 DPI)` / `Lossless Flate Recompression`) $\rightarrow$ displays file size delta before/after (e.g. `24.5 MB -> 4.2 MB (-82.8%)`).
2. **Encrypt with AES-256:** User enters and confirms password $\rightarrow$ selects permissions (allow printing: yes/no, allow copying: yes/no) $\rightarrow$ writes encrypted PDF dictionary.
3. **Decrypt PDF:** User enters password $\rightarrow$ verifies authentication $\rightarrow$ exports unprotected clean copy.
4. **Watermark Document:** User inputs text (e.g., "CONFIDENTIAL - DRAFT") or custom logo $\rightarrow$ sets angle ($45^\circ$), opacity ($25\%$), and page range $\rightarrow$ applies stamp.
5. **Convert Formats:** PDF $\rightarrow$ High-Res PNG/JPEG archive (ZIP); Images $\rightarrow$ Multi-page PDF; Office Document $\rightarrow$ PDF preview.

---

### 2.6. Workflow 6: Cross-Device Handoff (Mobile $\leftrightarrow$ Desktop)

```mermaid
sequenceDiagram
    autonumber
    actor Mobile as User on Android Phone
    actor Desktop as User on Windows PC
    participant PNet as PeerLink Wi-Fi Direct / Local Bonded Engine

    Note over Mobile: User scans 15-page physical contract in conference room
    Mobile->>Mobile: Document Studio creates non-destructive scan bundle
    Mobile->>PNet: Tap "Send to Windows PC" via PeerLink Local Node
    PNet->>Desktop: Direct high-speed LAN transfer (40+ MB/s, zero cloud)
    Desktop-->>Desktop: Notification: "Scanned Contract (15 pages) received"
    Desktop->>Desktop: Opens directly in Windows Document Studio
    Note over Desktop: User reviews on 27" monitor, fills form fields, adds digital signature
    Desktop->>Desktop: Generates final compliance PDF with SHA-256 seal
```

This workflow leverages PeerLink's core local peer-to-peer transport, creating a unified cross-device workflow that neither pure mobile scanner apps nor pure desktop PDF readers can match.
