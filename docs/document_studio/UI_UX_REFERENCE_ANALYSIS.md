# PeerLink Document Studio — UI/UX Reference Analysis

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Ergonomic, layout, interaction, and visual design analysis across the 10 reference applications, distilling industry best practices into PeerLink Document Studio's interface system for Windows desktop and Android mobile.

---

## 1. Ergonomic & Interaction Paradigm Synthesis

### 1.1. Mobile Touch-First Scanning & Perspective Cropping UX
Analyzing `librescan`, `scanly`, and `docscannerpro` revealed critical touch-interaction requirements:
1. **The Occlusion Problem (The "Fat Finger" Law):**
   - When a user touches a corner handle to adjust crop geometry, their thumb naturally occludes the exact corner vertex.
   - *Reference Solution (`librescan` & `scanly`):* Provide a circular magnifier loupe ($120\text{px}$ diameter) positioned $72\text{px}$ vertically *above* the user's touch point with a crosshair and $2\times$ zoom.
   - *PeerLink Adoption:* Implement the floating circular loupe with haptic click when snapping to detected document edges.
2. **Convexity & Bowtie Prevention:**
   - In standard crop UIs, moving a corner past its diagonal counterpart creates a self-intersecting polygon ("bowtie"), corrupting the perspective transform matrix.
   - *Reference Solution (`scanly/QuadGeometry.kt`):* Enforce vector cross-product sign consistency across all four vertices. If an edge violates convexity, visual handles glow red, and drag is constrained along the legal boundary.
3. **Thumb-Zone Optimization:**
   - Primary action controls (Shutter, Torch Toggle, Preset Selector, Retake, Accept) must reside strictly within the bottom $35\%$ of the mobile viewport, accessible with one-handed grip.

```
+------------------------------------+
|  [X] Close           [⚡ Torch Auto] |  <- Secondary Controls (Top)
|                                    |
|             (Magnifier)            |  <- Floats 72dp above active touch
|               [ + ]                |
|                                    |
|        /-----------------\         |
|       /   Document View   \        |
|      /                     \       |
|     /-----------------------\      |
|                                    |
| [Doc]  [ID 2-in-1]  [Book]  [Rcpt] |  <- Workflow Preset Carousel
|                                    |
|   (Retake)      [ 🔘 ]      (Done) |  <- Thumb Ergonomic Bar (Bottom)
+------------------------------------+
```

---

### 1.2. Desktop Productivity PDF Reader UX (Windows Desktop)
Analyzing `pdfjs` and `xournalpp` desktop layouts:
1. **Dual-Pane Workstation Architecture:**
   - Left Navigation Pane ($260\text{px}$ collapsible):
     - Tabs: `Thumbnails`, `Document Outline / Bookmarks`, `Search Results`, `Annotations Index`.
     - Fast scroll thumbnail strip with live page number indicator.
   - Central Viewport:
     - 60fps virtualized document canvas with smooth mouse wheel zooming (`Ctrl+Wheel`), pinch-to-zoom on precision touchpads, and continuous multi-page scrolling.
     - Sub-pixel text selection layer allowing native cursor selection, right-click contextual actions (Copy, Highlight, Strikethrough, Define).
   - Right Inspector Pane (Context-sensitive, $300\text{px}$ collapsible):
     - Displays document metadata, SHA-256 integrity hash, font breakdown, AcroForm properties, or annotation stroke settings.
2. **Keyboard Productivity Accelerators:**
   - `Ctrl+F`: Instant find dialog with real-time match count.
   - `Ctrl+G` / `F3`: Jump to next search match.
   - `Ctrl+Shift+G`: Jump to previous search match.
   - `Ctrl+1` / `Ctrl+2` / `Ctrl+3`: Zoom to Fit Width, Fit Page, 100%.
   - `Ctrl+Z` / `Ctrl+Y`: Global Undo / Redo for annotations and page operations.
   - `Ctrl+P`: Print document.
   - `Ctrl+S`: Save / Export with integrity check.

---

### 1.3. Visual Page Organizer Canvas UX
Analyzing `stirling-pdf` and `docscannerpro` page manipulation:
1. **Grid-Based Card Metaphor:**
   - Each page is represented as a high-density thumbnail card with:
     - Sequential page badge (e.g., `Page 3 of 18`).
     - Dimension and orientation indicator (e.g., `A4 • Portrait`).
     - Quick action buttons on card hover / focus: Rotate Left ($90^\circ$), Rotate Right ($90^\circ$), Delete, Extract.
2. **Multi-Selection & Batch Actions:**
   - Multi-select via checkboxes, `Shift+Click` range selection, or touch long-press.
   - Sticky batch action bar surfaces when $\ge 1$ page is selected:
     - `Rotate Selected`, `Delete Selected`, `Extract Selected to New PDF`, `Duplicate Pages`.
3. **Smooth Reordering Physics:**
   - Drag-and-drop with spring animations and auto-scroll when dragging near viewport edges.

---

### 1.4. Layered Annotation Toolbar Design
Analyzing `xournalpp` drawing ergonomics:
1. **Floating / Dockable Palette:**
   - Tools:
     - 🖊️ **Pen / Freehand Ink:** Variable stroke width ($0.5\text{pt} - 8.0\text{pt}$), 8 primary swatches + custom hex color.
     - 🖍️ **Highlighter:** Translucent multiplicative overlay ($30\% - 50\%$ opacity) that illuminates underlying text without obscuring ink.
     - 🔤 **Text Note:** Floating bounding box with automatic font scaling, background fill toggle, and border styling.
     - 📐 **Geometric Shapes:** Line, Arrow, Rectangle, Ellipse with snap-to-grid options.
     - ✍️ **Signature & Stamp:** Quick placement of saved user signatures or approval stamps ("APPROVED", "CONFIDENTIAL", "DRAFT").
     - 🧹 **Eraser:** Stroke-based eraser (erases whole object) and pixel-based eraser.
2. **Stylus & Palm Rejection Handling:**
   - Distinguishes between active stylus input (drawing) and two-finger pan/zoom gestures on touchscreen laptops and Android tablets.

---

### 1.5. Document Toolbox Layout (Anti-Fatigue Design)
Analyzing `stirling-pdf`'s catalog of 50+ tools:
1. **The Fatigue Pitfall:** Listing 50 flat buttons causes decision paralysis and cognitive overload.
2. **The 5-Domain Card Hub Solution:**
   - Group all operations into 5 clear visual cards with icon accents and descriptive tooltips:
     - 📂 **Organize:** Merge Multiple PDFs, Split by Range, Extract Pages, Reorder & Rotate.
     - 🔄 **Convert:** PDF to Images (ZIP), Images to PDF, Office Doc to PDF, PDF to Clean Text.
     - 🛡️ **Security:** AES-256 Encrypt, Decrypt / Remove Password, Sanitize Metadata, Redact Sensitive Text.
     - ⚡ **Optimize:** Compress PDF (DPI / Quality presets), Lossless Flate Recompression, Linearize.
     - 🎨 **Enhance:** Add Text/Image Watermark, Page Numbering, Header & Footer stamps.
3. **Recent & Favorite Tools Strip:**
   - Top horizontal quick-bar surfaces the user's top 4 most frequently used operations (e.g., "Merge PDFs", "Compress", "ID Card Scan", "Extract Table").

---

## 2. Design System Tokens & Accessibility Standards

### 2.1. Color Tokens (Light & Dark Theme)
- **Primary Brand Accent:** `#1E88E5` (PeerLink Cobalt Blue)
- **Document Studio Specialty Accent:** `#7B1FA2` (Document Deep Purple) / `#43A047` (Scanner Jade Green)
- **Surface Dark:** `#121214` (Neutral Dark Surface) / `#1E1E22` (Card Dark Surface)
- **Surface Light:** `#F8F9FA` (Clean Off-White) / `#FFFFFF` (Card Crisp White)
- **Overlay Scrim:** `rgba(0, 0, 0, 0.65)` for camera crop overlays and modal sheets.
- **Search Highlight:** `#FFF59D` (Standard Yellow) with active match in `#FFB74D` (Amber Orange).

### 2.2. Touch Targets & Responsive Scaling
- All interactive buttons on mobile strictly observe $\ge 48\text{dp} \times 48\text{dp}$ touch target guidelines with minimum $8\text{dp}$ gutters.
- Desktop icon buttons feature compact visual density ($32\text{px} \times 32\text{px}$) with rich tooltip hover delay ($400\text{ms}$) and hotkey hints.
- Responsive breakpoint adapts seamlessly between single-column mobile viewports ($< 600\text{dp}$) and multi-pane desktop workstations ($\ge 1024\text{dp}$).
