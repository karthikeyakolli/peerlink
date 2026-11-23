# PeerLink Component Design System & Token Specifications

**Document ID:** `PEERLINK-RESEARCH-10`  
**Design System Name:** PeerLink Precision Design System (PDS v2.0)  
**Foundational Principles:** High clarity, tactile feedback, zero visual clutter, cryptographic transparency  

---

## 1. Design Tokens: Colors & Scales

```mermaid
graph LR
    subgraph Color System
        Primary[Primary Blue: Send & Actions<br/>#1D4ED8 to #2563EB]
        Secondary[Secondary Green: Receive & Success<br/>#047857 to #059669]
        Warning[Warning Amber: Notice & Hardware<br/>#D97706]
        Destructive[Destructive Red: Errors & Deletions<br/>#DC2626]
        Neutral[Neutral Slate Scale<br/>#0F172A to #F8FAFC]
    end
```

### 1.1 Complete Color Token Table

| Token Identifier | Light Mode Value | Dark Mode Value | Semantic Role |
| :--- | :--- | :--- | :--- |
| `color.brand.send.primary` | `#1D4ED8` | `#2563EB` | Send hero background, primary action buttons |
| `color.brand.send.gradient` | `#2563EB` | `#3B82F6` | Send gradient stop |
| `color.brand.receive.primary` | `#047857` | `#059669` | Receive hero background, success indicators |
| `color.brand.receive.gradient`| `#059669` | `#10B981` | Receive gradient stop |
| `color.channel.pc` | `#4F46E5` | `#6366F1` | Connect PC accent |
| `color.channel.web` | `#0891B2` | `#06B6D4` | WebShare accent |
| `color.channel.group` | `#9333EA` | `#A855F7` | Group Share accent |
| `color.channel.clone` | `#D97706` | `#F59E0B` | Phone Clone accent |
| `color.channel.qr` | `#2563EB` | `#3B82F6` | Scan QR accent |
| `color.channel.radar` | `#0D9488` | `#14B8A6` | Radar accent |
| `color.feedback.warning` | `#D97706` | `#F59E0B` | Hardware warnings, battery warnings |
| `color.feedback.error` | `#DC2626` | `#EF4444` | Transfer failures, connection drops |
| `color.background.canvas` | `#F8FAFC` | `#0F172A` | Window/screen background |
| `color.surface.card` | `#FFFFFF` | `#1E293B` | Elevated cards and containers |
| `color.border.subtle` | `#E2E8F0` | `#334155` | 1dp card borders, dividers |
| `color.text.primary` | `#0F172A` | `#F8FAFC` | Primary headlines, file titles |
| `color.text.secondary` | `#64748B` | `#94A3B8` | Subtext, timestamps, paths |

---

## 2. Typography Token Scale

PeerLink utilizes `Inter` / `Roboto` (Android) and `Segoe UI` (Windows) with exact vertical cadence:

| Token Identifier | Weight | Size | Line Height | Letter Spacing |
| :--- | :--- | :--- | :--- | :--- |
| `type.display.hero` | 700 (Bold) | `32sp` | `40sp` | `-0.5px` |
| `type.display.large` | 700 (Bold) | `26sp` | `32sp` | `-0.25px` |
| `type.headline.large` | 600 (Semi-Bold)| `20sp` | `28sp` | `0px` |
| `type.headline.medium`| 600 (Semi-Bold)| `18sp` | `24sp` | `0px` |
| `type.title.medium` | 600 (Semi-Bold)| `16sp` | `22sp` | `0.15px` |
| `type.body.large` | 400 (Regular) | `14sp` | `20sp` | `0.25px` |
| `type.body.medium` | 400 (Regular) | `13sp` | `18sp` | `0.25px` |
| `type.label.small` | 500 (Medium) | `11sp` | `16sp` | `0.5px` |

---

## 3. Spacing & Elevation Tokens

### Spacing Tokens
- `spacing.xxs`: `2dp` (Micro divider margins)
- `spacing.xs`: `4dp` (Inner badge padding, chip spacing)
- `spacing.sm`: `8dp` (List item vertical gap, icon-to-label spacing)
- `spacing.md`: `12dp` (Options grid gap, hero button gap)
- `spacing.lg`: `16dp` (Standard screen gutters, card padding)
- `spacing.xl`: `24dp` (Section header margins)
- `spacing.xxl`: `32dp` (Radar canvas padding)

### Corner Radius Tokens
- `radius.xs`: `4dp` (Small tags)
- `radius.sm`: `8dp` (Media thumbnails, badges)
- `radius.md`: `12dp` (Action buttons, option grid cards)
- `radius.lg`: `16dp` (Standard cards, dialog windows)
- `radius.xl`: `24dp` (Send/Receive hero banners, bottom sheets)
- `radius.full`: `9999dp` (Pills, search bar, round avatars)

---

## 4. Reusable Core UI Components

### 4.1 Component: `SendReceiveHero`
- **Specification:** A bilateral responsive widget containing dual hero action cards.
- **Contract:** Accepts callbacks `onSendPressed` and `onReceivePressed`.
- **States:**
  - Default: 4dp elevation, 12dp card spacing, dual gradients.
  - Hover (Desktop): Scale `1.01`, elevation `6dp`, cursor pointer.
  - Pressed: Scale `0.96`, elevation `2dp`, haptic light feedback.

### 4.2 Component: `TransferOptionTile`
- **Specification:** 3x2 responsive grid tile representing specialized transfer modalities.
- **Parameters:** `icon`, `title`, `subtitle`, `accentColor`, `badgeText`, `onTap`.
- **Visual:** 1dp subtle border, 12dp corner radius, circular tinted icon container.

### 4.3 Component: `PeerRadarCanvas`
- **Specification:** Interactive radar widget with concentric animated waves and orbiting peer nodes.
- **Parameters:** `isScanning`, `peersList`, `onPeerSelected`, `selfDeviceName`.
- **Animation Engine:** Single `AnimationController` driving 3 out-of-phase sin waves ($800\text{ms}$ delay).

### 4.4 Component: `ProactiveHardwareBanner`
- **Specification:** Inline status widget inspecting Wi-Fi, Bluetooth, Location, and Storage.
- **Parameters:** `hardwareStates` (Map of hardware to boolean ready state), `onRequestAccess`.
- **Visual:** Warning amber banner when any required hardware is disabled, green confirmation badge when 100% ready.
