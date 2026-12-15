# Litty Design System (v2.0 — Pure Apple Native)

> **Interactive Showcase:** Open [`docs/design-system/index.html`](design-system/index.html) in any browser to inspect live Dark/Light tokens, drag the Control Center capsule fan slider, test the interactive Option 3 Apple Native Menu & S1 Tabbed Settings, and try the 2.5s Clean Mode unlock ring (zero build step, zero dependencies).

> **North Star:** *Feels like Apple shipped it inside macOS.*  
> Litty sits in the macOS menu bar beside Battery, Wi-Fi, and Control Center, running on 100% Pure AppKit (~1 MB binary, 0% idle CPU). Every visual, typographic, and motion decision serves four outcomes: **instant clarity (< 0.5s glance)**, **zero visual clutter**, **crisp native typography**, and **unmistakable hardware safety**.

---

## 1. Design Principles

1. **Direct Manipulation Over Form Chrome**
   - Avoid stacked card boxes, verbose subtitles, and redundant header bars inside the menu bar popover.
   - Let visual instruments carry the state: a **visual Battery Cap Bar** with a crisp vertical cap tick, a **draggable Control Center capsule Fan slider** (`24 pt` tall), and **native macOS menu rows** separated by `1 px` hairlines.
2. **Progressive Disclosure (`ⓘ`) Over Walls of Text**
   - Primary surfaces stay whisper-clean. Crucial safety cutoffs, cycle counts, battery health, and SMC backend names live inside quiet `15 × 15 pt` `LittyInfoButton` (`ⓘ`) tooltips right next to each section—available on hover without bloating the menu.
3. **Monochrome Restraint, Semantic Signal Only**
   - Default chrome is pure adaptive macOS vibrancy + monochrome graphite/ink (matching the **I-1** mark).
   - Color is *earned* — it appears **only** to communicate a live hardware override, a permission needing attention, or a thermal threshold. If nothing is overridden, the UI stays calm monochrome.
4. **Native SF Pro Shortcuts (Never Monospace Modifier Glyphs)**
   - Small monospace fonts (`9.5 pt SF Mono`) fall back unevenly on macOS modifier glyphs (`⌘ ⇧ ⌃ ⌥ ↵ ← → ↑ ↓`), making shortcuts look rough and misaligned.
   - Litty renders all shortcuts right-aligned in crisp **`11.5 pt SF Pro Regular`** (`NSFont.systemFont(ofSize: 11.5, weight: .regular)`), matching native macOS `NSMenu` rendering.
5. **Frequency-Based Motion (Zero Sluggishness)**
   - **100+ times/day (Keyboard actions: Window Tiling, Screenshot hotkeys, Annotator shortcuts):** **0 ms animation.** Instant execution.
   - **Direct manipulation (Presses, Capsule Slider, Dragging annotations):** Instant feedback on `mouseDown` (`scale(0.965)`), 1:1 pointer tracking, commit on `mouseUp`.
   - **Hover & state transitions:** Fast `ease-out` (`110–160 ms`, `cubic-bezier(0.23, 1, 0.32, 1)`). Never `ease-in`. Hover state always resets on `viewWillMove(toWindow: nil)` so popovers never show sticky hover highlights.

---

## 2. Brand Mark & Wordmark

- **Canonical Mark:** **I-1 ("Sharp Classic" Gauge Arc)** — 270° bold flat-cap precision arc open at the top-right quadrant with an optically balanced circular orbit point at 1:30 (`-45°`).
  - Vector source: [`Resources/litty-mark.svg`](../Resources/litty-mark.svg)
  - macOS App Icon: [`Resources/AppIcon.icns`](../Resources/AppIcon.icns) (824×824 obsidian squircle `#0B0B0D` on 1024×1024 HIG grid, 12% white hairline rim, pure `#FFFFFF` mark).
  - Menu Bar Glyph: 17×17 vector `NSImage` (`isTemplate = true`), adapting automatically to Dark/Light menu bars and Retina scale.
- **Prod vs. Dev Parity:** Both `Litty` and `Litty Dev` share the exact same monochrome **I-1** mark so development matches the authentic production feel; `Litty Dev` differentiates cleanly via app name (`Quit Litty Dev`, `Litty Dev Settings`).

---

## 3. Color & Material Tokens

All colors resolve dynamically in [`DesignSystem.swift`](../Sources/LittyApp/UI/DesignSystem.swift) for **Dark Mode**, **Light Mode**, **Reduce Transparency**, and **Increase Contrast**.

### Surfaces & Borders

| Token | Dark Mode | Light Mode | Usage |
| :--- | :--- | :--- | :--- |
| `popoverMaterial` | `NSVisualEffectView(.popover)` | `NSVisualEffectView(.popover)` | Menu bar popover backdrop |
| `settingsMaterial` | `NSVisualEffectView(.windowBackground)` | `NSVisualEffectView(.windowBackground)` | Settings window backdrop |
| `hudMaterial` | `NSVisualEffectView(.hudWindow)` | `NSVisualEffectView(.hudWindow)` | Floating Annotator toolbar & toast |
| `surfaceCard` | `rgba(255, 255, 255, 0.052)` | `rgba(0, 0, 0, 0.036)` | Grouped card surface in Settings |
| `surfaceCardHover` | `rgba(255, 255, 255, 0.088)` | `rgba(0, 0, 0, 0.062)` | Native menu row & button hover |
| `surfaceCardPressed` | `rgba(255, 255, 255, 0.135)` | `rgba(0, 0, 0, 0.095)` | Instant `mouseDown` active state |
| `surfaceControl` | `rgba(255, 255, 255, 0.078)` | `rgba(255, 255, 255, 0.86)` | Compact pill buttons & controls |
| `surfaceControlHover` | `rgba(255, 255, 255, 0.13)` | `rgba(255, 255, 255, 0.98)` | Compact pill button hover |
| `hairline` | `rgba(255, 255, 255, 0.09)` | `rgba(0, 0, 0, 0.085)` | `1 px` section dividers & card borders |
| `hairlineStrong` | `rgba(255, 255, 255, 0.17)` | `rgba(0, 0, 0, 0.14)` | Focused / hovered pill border |

### Typography Ink

| Token | Value | Usage |
| :--- | :--- | :--- |
| `inkPrimary` | `.labelColor` | Block titles, menu actions, active values |
| `inkSecondary` | `.secondaryLabelColor` | Sub-labels, secondary readouts, SF Symbols |
| `inkTertiary` | `.tertiaryLabelColor` | Right-aligned `SF Pro` shortcuts, idle `ⓘ` icons, footers |

### Semantic Status Accents *(Used ONLY for live active states or warnings)*

| Token | Dark Mode | Light Mode | Meaning |
| :--- | :--- | :--- | :--- |
| `nominal` | `#30D158` | `#248A3D` | Battery Charge Limit active · Permission granted |
| `caution` | `#FF9F0A` | `#B85E00` | Lid-Closed Awake active · Needs approval · Warm thermal (`≥ 80°C`) |
| `control` | `#0A84FF` | `#007AFF` | Manual Fan slider fill · Active tool / Window Tiling icon |
| `danger` | `#FF453A` | `#D70015` | Thermal ceiling warning (`≥ 90°C`) · Destructive action |

---

## 4. Typography Scale (`SF Pro` + Tabular Numerals)

| Token | Font | Size | Weight | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `blockTitleFont` | `systemFont` | `12.5 pt` | Semibold | Popover block headers (`Battery`, `Fans`) & Safety headings |
| `rowTitleMediumFont` | `systemFont` | `12.5 pt` | Medium | Primary power toggle rows (`Lid-Closed Awake`, `Hardware Helper`) |
| `rowTitleFont` | `systemFont` | `12.5 pt` | Regular | Native menu action rows & Settings rows |
| `monoValueFont` | `monospacedDigitSystemFont` | `12 pt` | Medium | Live telemetry (`63% · +66.5W`, `77°`) — zero width jitter |
| `shortcutFont` | `systemFont` | `11.5 pt` | Regular | Native macOS keyboard shortcuts (`⌘ ⇧ 2`, `⌃ ⌥ ↵`, `Hold Esc`) |
| `rowSubFont` | `systemFont` | `11 pt` | Regular | Secondary labels & compact pill labels |
| `microBadgeFont` | `systemFont` | `10 pt` | Semibold | Micro labels & capsule readouts |

---

## 5. Layout Grid, Spacing & Radii

- **Base grid:** Strict `4 pt` rhythm (`4, 6, 8, 10, 12, 14, 16, 18`).
- **Popover width:** `304 pt` (`14 pt` outer padding → locked `276 pt` content width so wrapping text never widens or clips the popover).
- **Settings window:** `430 × 356 pt` fixed compact footprint with native `264 pt` segmented tab bar.
- **Corner radii:**
  - Settings grouped card (`LittyCardView`): `10 pt` (`.continuous`)
  - Capsule fan slider (`LittyCapsuleSlider`): `12 pt` (full pill for `24 pt` height)
  - Tactile pill button (`LittyTactileButton`): `6 pt` (`5.5 pt` for accent pill)
  - Menu row hover highlight (`LittyMenuRowButton`): `6 pt`
  - Annotator HUD bar: `48 pt` tall frosted `.hudWindow` strip with `6 pt` tool/action pills

---

## 6. Motion & Interaction Specification

| Interaction | Behavior | Timing / Curve | Reduce Motion Fallback |
| :--- | :--- | :--- | :--- |
| **Keyboard tiling & hotkeys** | **Zero animation** | `0 ms` | `0 ms` |
| **Capsule fan slider drag** | 1:1 continuous pointer tracking, commits XPC target on `mouseUp` | Instant (`0 ms` lag) | Same |
| **Tactile button press** | Subtle scale `0.965` on `mouseDown` + `surfaceCardPressed` | `110 ms`, `cubic-bezier(0.23, 1, 0.32, 1)` | Color press only (no scale) |
| **Menu row / icon hover** | Instant native macOS row highlight; resets cleanly on popover close | `120 ms`, `ease-out` | Instant |
| **Hardware override toggle** | Semantic bar/icon/pill tint update (guarded against 1.5s poll bounce) | `160 ms`, `ease-out` | Instant |
| **Clean Mode hold `Esc`** | Smooth linear progress ring around **I-1** mark (`0 → 1` over `2.5 s`); smooth release reset | Linear hold / fast reset | Same (functional progress indicator) |
| **Annotator toast** | Floating dark frosted capsule above bottom edge of canvas | `180 ms` in / `140 ms` out | Opacity crossfade only |

---

## 7. Pure AppKit Component Catalog (`Sources/LittyApp/UI/DesignSystem.swift`)

All views are lightweight `NSView` subclasses backed by CoreGraphics / `CALayer` (zero SwiftUI runtime):

1. **`LittyBatteryBarView`** — `10 pt` tall visual battery gauge (`6 pt` rounded bar + crisp `2.5 × 10 pt` vertical cap tick at the active limit percentage). Tints nominal green when Charge Limit is active, caution amber at `≤ 20%` unplugged, or clean monochrome otherwise.
2. **`LittyCapsuleSlider`** — Authentic `24 pt` tall macOS Control Center capsule slider with embedded `fan` SF Symbol, continuous 1:1 drag tracking, control-blue fill when in Manual mode, and right-aligned tabular RPM / `%` readout.
3. **`LittyInfoButton`** — Quiet `15 × 15 pt` `info.circle` progressive-disclosure icon that stays tertiary until hovered (or tinted amber when an active safety cutoff applies) and carries rich multi-line tooltips without cluttering the menu.
4. **`LittyMenuRowButton`** — `26 pt` tall native macOS menu row with `16 × 16 pt` SF Symbol, `12.5 pt` regular label, and right-aligned `11.5 pt SF Pro` shortcut. Resets hover/press cleanly on `viewWillMove(toWindow: nil)`.
5. **`LittyCardView`** — Rounded `10 pt` hairline-bordered card used inside Settings tabs, adapting dynamically to Dark/Light, `Reduce Transparency`, and `Increase Contrast`.
6. **`LittyTactileButton`** — Custom `NSView` button supporting `.compactPill`, `.accentPill` (`Auto`), and `.plainText` (`Settings…`, `Quit Litty`) styles with instant `0.965` tactile press animation.
7. **`LittyHairlineDivider`** — `1 pt` crisp adaptive hairline separating native menu sections.

---

## 8. Surface-by-Surface UX Architecture

### A. Menu Bar Popover — Option 3: Pure Apple Native Menu (`304 pt` wide)
1. **Battery Block:** `Battery ⓘ` + right-aligned tabular readout (`63% · +66.5W` or `80% · Cap 80%`) → full-width **`LittyBatteryBarView`** with live cap tick → inline `Charge Limit` (`60–90%` popup + switch when Helper is enabled).
2. **Fans Block:** `Fans` + tabular SoC peak temp (`77°`) + `ⓘ` + right-aligned `Auto` accent pill → full-width draggable **`LittyCapsuleSlider`** (`0 RPM · Idle` or `3.2k RPM · 60%`). Automatically hides slider on fanless MacBook Airs.
3. **Lid-Closed Awake / Helper Opt-In:** Single crisp row (`moon.fill` + `Lid-Closed Awake ⓘ` + `1h / 2h / 4h / ∞` + switch) when Helper is enabled, or a single quiet `Hardware Helper ⓘ [Enable]` row before opt-in.
4. **Native Menu Actions:** Five tight `26 pt` macOS menu rows:
   - `Capture Area` (`⌘ ⇧ 2`)
   - `Capture Screen` (`⌘ ⇧ 1`)
   - `Capture Window` (`⌘ ⇧ 6`)
   - `Clean Mode` (`Lock`)
   - `Window Tiling` (`⌃ ⌥` + switch, or `Grant AX` pill if Accessibility is missing)
5. **Minimal Footer:** Left-aligned `Settings…` and right-aligned `Quit Litty` (with revert tooltip) — zero clutter, zero footer telemetry noise.

### B. Settings Window — S1: Native Segmented Tabs (`430 × 356 pt`)
Top-centered native `NSSegmentedControl` switching cleanly between three zero-scroll tabs:
1. **General:** App Behavior card (`Menu Bar` display style, `Screenshot Hotkeys` switch, `Launch at Login` switch) + Permissions card (`Accessibility`, `Screen Recording`, `Hardware Helper` with live status dots and 1-click actions).
2. **Shortcuts:** Clean 8-row reference card rendered in crisp `11.5 pt SF Pro` (no jagged monospace keycap boxes).
3. **Safety:** Three concise, scannable hardware safety blocks (`Dead-Man's Switch`, `Thermal & Battery Cutoffs`, `Boot Recovery & MIT License`) populated dynamically from `SafetyLimits`.

### C. Screenshot Annotator (`AnnotatorWindowController.swift`)
- `48 pt` frosted `.hudWindow` toolbar above a deep graphite (`#131416`) Retina canvas.
- Crisp icon + letter `AnnotatorToolPill` buttons (`V`, `L`, `A`, `R`, `D`, `B`), circular color swatches with white active ring, compact `S M L XL` stroke/blur selector, Undo/Redo/Delete icon buttons, and right-aligned `Copy Esc` + high-contrast white `Save ⌘S` pills — zero filler hint sentences.
- Instant frosted bottom toast (`Copied Retina PNG` / `Saved PNG`) on action.

### D. Physical Clean Mode Overlay (`CleanOverlayWindow.swift`)
- Pure `#000000` dust-inspection surface spanning all connected displays.
- Centered minimal **I-1** gauge ring (`76 × 76 pt`) that illuminates and fills smoothly over `2.5 s` as you hold `Esc` (`Hold Esc` label below; quiet whisper `⌘ ⌥ ⌃ Esc` at the bottom edge).
- **No auto-exit timer:** stays locked for as long as you need to clean your MacBook until you deliberately hold `Esc` (or press `⌘ ⌥ ⌃ Esc`).
