# Litty Design System (v2.1 — Pure Apple Native)

> **Interactive Showcase:** Open [`docs/design-system/index.html`](design-system/index.html) in any browser to inspect live Dark/Light tokens, drag the Battery Cap Bar and Control Center Fan slider, preview the full-amber Lid-Closed Awake menu bar state, test S1 Tabbed Settings, and try the 2.5s Clean Mode unlock ring (zero build step, zero dependencies).

> **North Star:** *Feels like Apple shipped it inside macOS.*  
> Litty sits in the macOS menu bar beside Battery, Wi-Fi, and Control Center, running on 100% Pure AppKit (~1.1 MB binary, 0% idle CPU). Every visual, typographic, and motion decision serves four outcomes: **instant clarity (< 0.5s glance)**, **zero layout shift**, **crisp native typography**, and **unmistakable hardware safety**.

---

## 1. Design Principles

1. **Direct Manipulation Over Form Chrome**
   - No stacked card boxes, no redundant dropdown menus, no routine success banners that shift the layout.
   - Let visual instruments carry both state and control: a **draggable Battery Cap Bar** (`60–90%` in 5% snaps), a **draggable Control Center capsule Fan slider** paired with `Auto` / `Max` pills, a sleek **duration pill** for Lid-Closed Awake, and **grouped native macOS menu rows** separated by `1 px` hairlines.
2. **Progressive Disclosure (`ⓘ`) Over Walls of Text**
   - Primary surfaces stay whisper-clean. Crucial safety cutoffs, cycle counts, battery health, and SMC backend names live inside quiet `15 × 15 pt` `LittyInfoButton` (`ⓘ`) tooltips right next to each section—available on hover without bloating the menu.
3. **Zero Layout Shift & Instant Dismissal**
   - Routine hardware toggles never inject temporary confirmation text; the status line appears **strictly** for errors or safety cutoffs.
   - Clicking anywhere outside the popover or switching apps (`⌘Tab`) dismisses the popover immediately—never leaving gray inactive controls floating on screen.
4. **Monochrome Restraint, Semantic Signal Only**
   - Default chrome and menu bar icon stay calm monochrome.
   - Color is *earned* — it appears **only** to communicate a live hardware override, a permission needing attention, or a thermal threshold. When **Lid-Closed Awake** is active, the menu bar **I-1** glyph turns **full amber (`#FF9F0A`)** so you can tell at a glance without opening the popover.
5. **Native SF Pro Shortcuts (Never Monospace Modifier Glyphs)**
   - Small monospace fonts (`9.5 pt SF Mono`) fall back unevenly on macOS modifier glyphs (`⌘ ⇧ ⌃ ⌥ ↵ ← → ↑ ↓`).
   - Litty renders all shortcuts right-aligned in crisp **`11.5 pt SF Pro Regular`** (`NSFont.systemFont(ofSize: 11.5, weight: .regular)`), matching native macOS `NSMenu` rendering.

---

## 2. Brand Mark & Menu Bar States

- **Canonical Mark:** **I-1 ("Sharp Classic" Gauge Arc)** — 270° bold flat-cap precision arc open at the top-right quadrant with an optically balanced circular orbit point at 1:30 (`-45°`).
  - Vector source: [`Resources/litty-mark.svg`](../Resources/litty-mark.svg)
  - macOS App Icon: [`Resources/AppIcon.icns`](../Resources/AppIcon.icns) (824×824 obsidian squircle `#0B0B0D` on 1024×1024 HIG grid, 12% white hairline rim, pure `#FFFFFF` mark).
  - **Default Menu Bar State:** 17×17 vector `NSImage` (`isTemplate = true`), adapting automatically to Dark/Light menu bars.
  - **Lid-Closed Awake Active State:** Full amber `#FF9F0A` 17×17 vector `NSImage` (`isTemplate = false`), updated immediately on state change with 0% idle polling.
- **Prod vs. Dev Parity:** Both `Litty` and `Litty Dev` share the exact same monochrome **I-1** mark; `Litty Dev` differentiates cleanly via app name (`Quit Litty Dev`, `Litty Dev Settings`).

---

## 3. Color & Material Tokens

All colors resolve dynamically in [`DesignSystem.swift`](../Sources/LittyApp/UI/DesignSystem.swift) for **Dark Mode**, **Light Mode**, **Reduce Transparency**, and **Increase Contrast**.

### Surfaces & Borders

| Token | Dark Mode | Light Mode | Usage |
| :--- | :--- | :--- | :--- |
| `popoverMaterial` | `NSVisualEffectView(.popover)` | `NSVisualEffectView(.popover)` | Menu bar popover backdrop |
| `settingsMaterial` | `NSVisualEffectView(.windowBackground)` | `NSVisualEffectView(.windowBackground)` | Settings window backdrop |
| `hudMaterial` | `NSVisualEffectView(.hudWindow)` | `NSVisualEffectView(.hudWindow)` | Annotator toolbar & OCR floating toast |
| `surfaceCard` | `rgba(255, 255, 255, 0.052)` | `rgba(0, 0, 0, 0.036)` | Grouped card surface in Settings |
| `surfaceCardHover` | `rgba(255, 255, 255, 0.088)` | `rgba(0, 0, 0, 0.062)` | Native menu row & pill hover |
| `surfaceCardPressed` | `rgba(255, 255, 255, 0.135)` | `rgba(0, 0, 0, 0.095)` | Instant `mouseDown` active state |
| `surfaceControl` | `rgba(255, 255, 255, 0.078)` | `rgba(255, 255, 255, 0.86)` | Compact pill buttons & controls |
| `surfaceControlHover` | `rgba(255, 255, 255, 0.13)` | `rgba(255, 255, 255, 0.98)` | Compact pill button hover |
| `hairline` | `rgba(255, 255, 255, 0.09)` | `rgba(0, 0, 0, 0.085)` | `1 px` section dividers & card borders |
| `hairlineStrong` | `rgba(255, 255, 255, 0.17)` | `rgba(0, 0, 0, 0.14)` | Focused / hovered pill border |

### Semantic Status Accents *(Used ONLY for live active states or warnings)*

| Token | Dark Mode | Light Mode | Meaning |
| :--- | :--- | :--- | :--- |
| `nominal` | `#30D158` | `#248A3D` | Battery Charge Limit active · Permission granted · OCR copied |
| `caution` | `#FF9F0A` | `#B85E00` | Lid-Closed Awake active (popover & full menu bar icon) · Warm thermal (`≥ 80°C`) |
| `control` | `#0A84FF` | `#007AFF` | Manual Fan slider fill · `Auto` / `Max` active pill · Window Tiling icon · OCR selection box |
| `danger` | `#FF453A` | `#D70015` | Thermal ceiling warning (`≥ 90°C`) · Destructive action |

---

## 4. Typography Scale (`SF Pro` + Tabular Numerals)

| Token | Font | Size | Weight | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `blockTitleFont` | `systemFont` | `12.5 pt` | Semibold | Popover block headers (`Battery`, `Fans`) & Safety headings |
| `rowTitleMediumFont` | `systemFont` | `12.5 pt` | Medium | Primary power toggle rows (`Lid-Closed Awake`, `Hardware Helper`) |
| `rowTitleFont` | `systemFont` | `12.5 pt` | Regular | Native menu action rows & Settings rows |
| `monoValueFont` | `monospacedDigitSystemFont` | `12 pt` | Medium | Live telemetry (`80% · Cap 80%`, `71°`) — zero width jitter |
| `shortcutFont` | `systemFont` | `11.5 pt` | Regular | Native macOS keyboard shortcuts (`⌘ ⇧ 2`, `⌃ ⌥ ⌘ O`, `⌃ ⌥ ↵`) |
| `rowSubFont` | `systemFont` | `11 pt` | Regular | Secondary labels & compact pill labels |
| `microBadgeFont` | `systemFont` | `10 pt` | Semibold | Micro labels & capsule readouts |

---

## 5. Pure AppKit Component Catalog (`Sources/LittyApp/UI/DesignSystem.swift`)

All views are lightweight `NSView` subclasses backed by CoreGraphics / `CALayer` (zero SwiftUI runtime):

1. **`LittyBatteryBarView`** — Direct-manipulation `16 pt` visual battery gauge (`7 pt` bar + draggable `3–4 pt` vertical cap handle). Drag anywhere along the bar to snap Charge Limit in `5%` increments (`60%–90%`), previewing live in the header and committing on release.
2. **`LittyCapsuleSlider`** — Authentic `24 pt` tall macOS Control Center capsule slider with embedded `fan` SF Symbol, 1:1 pointer drag tracking, control-blue fill in Manual mode, and right-aligned tabular RPM / `%` readout.
3. **`LittyDurationPillButton`** — Clean, borderless hover-pill (`1h ▾`, `2h ▾`, `4h ▾`, `∞ ▾`) popping a crisp native `NSMenu` with zero vertical layout shift and exact switch alignment.
4. **`LittyInfoButton`** — Quiet `15 × 15 pt` `info.circle` progressive-disclosure icon carrying multi-line hover tooltips.
5. **`LittyMenuRowButton`** — `26 pt` tall native macOS menu row with `16 × 16 pt` SF Symbol, `12.5 pt` regular label, and right-aligned `11.5 pt SF Pro` shortcut. Resets hover/press cleanly on popover close.
6. **`LittyCardView`** — Rounded `10 pt` hairline-bordered card used inside Settings tabs.
7. **`LittyTactileButton`** — Custom `NSView` button supporting `.compactPill`, `.accentPill` (`Auto`, `Max`), and `.plainText` (`Settings…`, `Quit Litty`) with `0.965` tactile press animation.
8. **`LittyHairlineDivider`** — `1 pt` crisp adaptive hairline separating functional groups.

---

## 6. Surface-by-Surface UX Architecture

### A. Menu Bar Popover — Option 3: Pure Apple Native Menu (`304 pt` wide)
1. **Battery Block (2 lines):** `Battery ⓘ` + right-aligned tabular readout (`63% · +66.5W` or `80% · Cap 80%`) + inline Charge Limit switch → full-width draggable **`LittyBatteryBarView`** (`60–90%` in 5% steps).
2. **Fans Block (2 lines):** `Fans` + tabular SoC peak temp (`71°`) + `ⓘ` + right-aligned **`Auto`** & **`Max`** pills → full-width draggable **`LittyCapsuleSlider`**. Automatically hides slider/pills on fanless MacBook Airs.
3. **Lid-Closed Awake / Helper Opt-In:** Single crisp row (`moon.fill` + `Lid-Closed Awake ⓘ` + `LittyDurationPillButton` + switch) when Helper is enabled, or `Hardware Helper ⓘ [Enable]` before opt-in. Error/cutoff line stays hidden during normal use (zero layout shift).
4. **Capture Group (3 rows):**
   - `Capture Area` (`⌘ ⇧ 2`)
   - `Capture Screen` (`⌘ ⇧ 1`)
   - `Capture Text` (`⌃ ⌥ ⌘ O` — Apple Vision OCR -> clipboard + floating frosted toast)
5. **Clean Mode Row (separated by hairline):** `Clean Mode` (`Lock`).
6. **Window Tiling Row (separated by hairline):** `Window Tiling` (`⌃ ⌥` + switch, or `Grant AX` pill if Accessibility is missing).
7. **Minimal Footer:** Left-aligned `Settings…` and right-aligned `Quit Litty`.

### B. Settings Window — S1: Native Segmented Tabs (`430 × 356 pt`)
1. **General:** `Menu Bar` display style, `Capture Hotkeys` switch, `Launch at Login` switch + Permissions card (`Accessibility`, `Screen Recording`, `Hardware Helper`).
2. **Shortcuts:** Clean 8-row reference card in crisp `11.5 pt SF Pro` (`⌃ ⌥ Arrows`, `⌃ ⌥ ↵`, `⌘ ⇧ 2`, `⌘ ⇧ 1`, `⌃ ⌥ ⌘ O`, `V L A R D B · [ ]`, `Esc · ⌘ S`, `Hold Esc (2.5s)`).
3. **Safety:** Concise `Dead-Man's Switch`, `Thermal & Battery Cutoffs`, and `Boot Recovery & MIT License` blocks populated from `SafetyLimits`.

### C. Screenshot Annotator & OCR Toast
- **Annotator (`AnnotatorWindowController.swift`):** `48 pt` frosted `.hudWindow` toolbar with icon+letter `AnnotatorToolPill`s (`V L A R D B`), ringed swatches, `S M L XL`, Undo/Redo/Delete, and `Copy Esc` / high-contrast white `Save ⌘S` pills.
- **OCR Toast (`TextOCRService.swift`):** Non-activating floating frosted HUD capsule near top-center (`Copied text · 3 lines` or `No text found`) fading cleanly after `1.5 s` without stealing focus.

### D. Physical Clean Mode Overlay (`CleanOverlayWindow.swift`)
- Pure `#000000` dust-inspection surface spanning all connected displays.
- Centered calm, panic-proof monochrome HUD: **I-1** gauge ring (`72 × 72 pt`), `Clean Mode`, `Keyboard & trackpad locked`, and `Hold Esc for 2.5s to unlock` (which illuminates and updates to `Unlocking…` while holding `Esc`).
- Backed by a silent 5-minute safety failsafe enforced directly on the `CGEventTap` thread — zero stressful countdown on screen.
