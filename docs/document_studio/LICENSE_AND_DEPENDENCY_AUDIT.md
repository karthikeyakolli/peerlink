# PeerLink Document Studio — License & Dependency Audit

**Document Version:** 1.0.0  
**Phase:** Phase 1 — Research & Reference Reverse Engineering  
**Scope:** Intellectual property, licensing compliance, and dependency verification across all 10 reference repositories and the PeerLink Document Studio production target.

---

## 1. Reference Repository License Audit

Every inspected reference repository was audited for license terms, restrictions, patent grants, and copyleft triggers:

| Repository | Declared License | SPDF / OSI Status | Permissible Use in PeerLink | Specific Compliance Directives |
|---|---|:---:|:---:|---|
| **docscannerpro** | MIT License | OSI Permissive | ✅ Full Clean-Room & Reference | Retain copyright notice if any MIT code is adapted; clean-room implementation of presets. |
| **librescan** | MIT License | OSI Permissive | ✅ Full Clean-Room & Reference | Retain copyright notice if any Flutter widgets are adapted; clean-room UI crop overlay. |
| **scanly** | MIT License | OSI Permissive | ✅ Full Clean-Room & Reference | Permissive MIT; algorithms translated to Dart under clean-room protocol. |
| **m24-pdf-scanner** | *No License File / Proprietary* | Proprietary | ⚠️ Conceptual Reverse-Engineering Only | **STRICT PROHIBITION:** Do not copy, paste, or link any source code or assets. Clean-room specification recreation only. |
| **pdfjs** | Apache License 2.0 | OSI Permissive | ✅ Architectural Blueprint | Apache-2.0 compliant; text-layer concept implemented independently in Dart. |
| **stirling-pdf** | MIT License | OSI Permissive | ✅ Architectural Blueprint | Taxonomy and workflow schemas adopted under MIT terms. |
| **pdfbox** | Apache License 2.0 | OSI Permissive | ✅ Dependency & Architecture | May be linked in Java backend node or replicated in Dart; Apache-2.0 attribution preserved. |
| **ocrmypdf** | Mozilla Public License 2.0 | Weak Copyleft | ⚠️ Conceptual Reverse-Engineering Only | **PROHIBITION:** Do not copy Python code. The "sandwich PDF" specification (`3 Tr` invisible glyph placement) is an open PDF 1.7 standard. |
| **qpdf** | Apache License 2.0 | OSI Permissive | ✅ Structural Optimization Reference | Apache-2.0 compliant; object stream principles applied to Dart writer. |
| **xournalpp** | GNU General Public License v2 | Strong Copyleft | ⚠️ Conceptual Reverse-Engineering Only | **STRICT PROHIBITION:** Never copy C++/GTK code into PeerLink. Clean-room vector canvas and command-pattern undo stack created independently. |

---

## 2. PeerLink Clean-Room Implementation Protocol

To guarantee that PeerLink maintains its unencumbered MIT/permissive open-source licensing and zero intellectual property contamination:

1. **Clean-Room Separation:**
   - Reference repositories reside strictly inside `research/document-studio-references/` (excluded from production Git builds and distribution packaging).
   - All production code for Document Studio is authored natively in `lib/` and `windows/` / `android/` directories.
2. **Open Standard Reliance:**
   - All PDF manipulation conforms strictly to ISO 32000-1 (PDF 1.7) and ISO 32000-2 (PDF 2.0) public specifications.
   - Form field manipulation adheres to standard AcroForm interactive form specifications.
   - Sandwich PDF generation adheres to standard PDF Text Rendering Mode 3 (`3 Tr`).
3. **No Copyleft Contamination:**
   - Zero GPLv2/GPLv3/AGPL/MPL code, headers, or assets are copied into the PeerLink repository.
   - Any mathematical formulas (such as projective homography or Otsu's thresholding) are implemented from academic textbooks and public mathematical formulations.

---

## 3. Production Dependency Inventory & Security Audit

The dependencies required for Document Studio are lightweight, trusted, and 100% offline-capable:

### 3.1. Core Production Dependencies

| Package / Library | Version | License | Domain / Purpose | Security & Offline Audit |
|---|---|:---:|---|---|
| `pdf` | ^3.11.0 | Apache-2.0 | Pure Dart PDF generation, layout & font rasterization | 100% offline, zero network access, memory safe. |
| `image` | ^4.3.0 | Apache-2.0 | Pure Dart image decoding, encoding, perspective warp, filters | 100% offline, zero C-dependency crashes, memory safe. |
| `crypto` | ^3.0.3 | BSD-3-Clause | SHA-256 streaming hash calculation for document integrity | 100% offline, cryptographic standard. |
| `intl` | ^0.19.0 | BSD-3-Clause | Date/time and currency formatting in extracted tables | 100% offline. |
| `path` & `path_provider` | ^1.9.0 / ^2.1.0 | BSD-3-Clause | Safe local filesystem directory management | Complies with Android scoped storage and Windows AppData. |

### 3.2. Prohibited Dependencies
- ❌ **Supabase Storage for User Documents:** Strictly prohibited by rule 5 (*Never place normal user file content in Supabase*). User documents are stored exclusively on local disk.
- ❌ **Cloud OCR APIs (Google Cloud Vision, AWS Textract, Azure AI):** Prohibited. All OCR and document analysis must run locally on device.
- ❌ **External Analytics / Telemetry SDKs:** Prohibited. No third-party network pings or user document tracking.
