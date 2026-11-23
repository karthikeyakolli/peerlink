# SHAREit Visual Design System Reverse Engineering & Analysis

**Document ID:** `PEERLINK-RESEARCH-05`  
**Reference Target:** `com.lenovo.anyshare.gps` (v6.55.59_ud)  
**Scope:** Color science, typography hierarchy, layout spacing grid, radii, elevation, and design audit  

---

## 1. Color System Reverse Engineering

SHAREit's visual recognition is driven by an iconic high-contrast two-tone primary palette: **Vibrant Electric Blue** for Send (representing outgoing energy) and **Emerald Green** for Receive (representing grounded arrival and receipt).

### 1.1 Extracted Palette & Hex Tokens

| Role | Color Name | Hex Code | Purpose in SHAREit | PeerLink Translation |
| :--- | :--- | :--- | :--- | :--- |
| **Primary Action (Send)** | Electric Blue 600 | `#1D4ED8` | Send button, primary buttons, active tabs | Adopted as Primary Accent (`#2563EB` / `#1D4ED8`) |
| **Secondary Action (Receive)** | Emerald Green 600 | `#047857` | Receive button, success badges, radar pulses | Adopted as Secondary Accent (`#059669` / `#047857`) |
| **Warning / Notice** | Amber Gold 500 | `#F59E0B` | Storage warning, interrupted transfer alerts | Adopted as Warning Token (`#D97706`) |
| **Destructive / Error** | Crimson Rose 600 | `#E11D48` | Delete file, cancel transfer, connection failure | Adopted as Destructive Token (`#DC2626`) |
| **Background (Light)** | Pure Neutral Slate 50 | `#F8FAFC` | Main app background canvas | Adopted for Clean Canvas (`#F8FAFC`) |
| **Surface (Light)** | Solid White | `#FFFFFF` | Cards, modals, bottom sheets | Adopted for Elevated Surfaces (`#FFFFFF`) |
| **Background (Dark)** | Midnight Slate 900 | `#0F172A` | Dark mode background canvas | Adopted for Dark Mode (`#0F172A`) |
| **Surface (Dark)** | Deep Slate 800 | `#1E293B` | Dark mode cards and sheets | Adopted for Dark Cards (`#1E293B`) |

---

## 2. Typography Hierarchy & Metrics

SHAREit utilizes system typography (`Roboto` on Android, `Segoe UI` on Windows) with high weight contrast to maximize readability during motion and low-light transfer scenarios.

| Typography Token | Font Weight | Size (sp/dp) | Line Height | Usage in UI |
| :--- | :--- | :--- | :--- | :--- |
| **Display Large** | Bold (700) | `28sp` | `36sp` | Hero transfer throughput (`38.4 MB/s`) |
| **Display Medium** | Bold (700) | `22sp` | `28sp` | Large modal titles, connection success |
| **Headline Small** | Semi-Bold (600) | `18sp` | `24sp` | Send / Receive hero button titles |
| **Title Medium** | Semi-Bold (600) | `16sp` | `22sp` | Card titles, section headers, device names |
| **Body Large** | Regular (400) | `14sp` | `20sp` | File names, list item primary text |
| **Body Medium** | Regular (400) | `13sp` | `18sp` | Secondary descriptions, file paths |
| **Label Small** | Medium (500) | `11sp` | `14sp` | Badge chips, transfer speed labels, metadata |

---

## 3. Layout Grid & Spacing System

SHAREit is built on a standard **8-Point Spacing Grid**. Every margin, padding, height, and dimension aligns to multiples of 4 or 8:

- **Spacing Micro (4dp):** Padding between icon and label inside chips, badge padding.
- **Spacing Small (8dp):** Gap between compact list items, inner chip padding.
- **Spacing Medium (16dp):** Standard screen horizontal gutter margins, card inner padding.
- **Spacing Large (24dp):** Section vertical spacing, distance between hero and grid.
- **Spacing X-Large (32dp):** Vertical padding around major radar animations.

### Corner Radii Hierarchy
- **Pill (Fully Rounded - 9999dp):** Filter chips, bottom dock buttons, status tags.
- **Extra Large (24dp):** Hero Send/Receive banners, bottom sheet top corners.
- **Large (16dp):** Dashboard cards, modal dialogs, category selector tiles.
- **Medium (12dp):** Action buttons, list item cards.
- **Small (8dp):** Media thumbnails, badge indicators.

---

## 4. UI/UX Strengths vs Flaws Analysis

### 4.1 What SHAREit Does Exceptionally Well (To Emulate in PeerLink)
1. **Immediate Action Hero:** The side-by-side Send (Blue) and Receive (Green) cards on the home screen remove all ambiguity. Within 0.5 seconds of launching the app, the user knows exactly where to tap.
2. **Category-Based Selection Tabs:** Organizing files into Apps, Photos, Videos, Music, Documents, and Files enables rapid multi-type batch selection without forcing the user to traverse confusing file system trees.
3. **Visual Radar Discovery:** Replacing boring IP or device list drop-downs with an animated radar creates emotional feedback that "the app is actively reaching out into the air to find peers".
4. **Resilient Channel Options:** Giving direct entry points to WebShare (browser), Connect PC, and QR Scanning ensures users have immediate fallbacks when direct Wi-Fi pairing fails.

### 4.2 Where SHAREit Degraded (To Strictly Eliminate in PeerLink)
1. **Aggressive Ad Bombardment:** Interstitial ads upon launching, banner ads between transfer items, and full-screen video ads after transfers ruin trust.
2. **Gaming Spaces & Fake Utilities:** Game centers, horoscope feeds, and "RAM cleaners" clutter the navigation and consume device battery in the background.
3. **Lack of Cryptographic Privacy:** Plaintext socket transfers and unverified peer discovery violate privacy.
4. **Intrusive Permission Demands:** Demanding phone state, contacts, and location indiscriminately without explaining the functional necessity.

### 4.3 The PeerLink Refined Aesthetic
PeerLink transforms SHAREit's utility power into a **pristine, minimalist, security-first professional tool**:
- High-fidelity typography with clean subtle borders (`1dp border: #E2E8F0`).
- Zero ads, zero games, zero tracking.
- Proactive inline hardware access verification cards (verifying hardware is physically turned ON, not just permission granted).
- Glassmorphic accents and smooth 60fps Flutter transitions across both Android and Windows.
