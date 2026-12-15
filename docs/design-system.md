# Litty Design System (v1.0)

> **Interactive Showcase:** Open [`docs/design-system/index.html`](design-system/index.html) in any browser to inspect live Dark/Light tokens, test interactive Pure AppKit equivalents, try the 2.5s Clean Mode unlock ring, and play with the live Popover Playground (zero build step, zero dependencies).

> **North Star:** *Precision instrument, never noisy toy.*  
> Litty sits in the macOS menu bar beside system controls and runs on 100% Pure AppKit (~1 MB binary, 0% idle CPU). Every visual, typographic, and motion decision serves four outcomes: **instant clarity (< 0.5s glance)**, **tactile trust**, **zero visual jitter**, and **unmistakable hardware safety**.

---

## 1. Design Principles

1. **Monochrome Restraint, Semantic Signal Only**
   - Default chrome is pure adaptive macOS vibrancy + monochrome graphite/ink (matching the **I-1** mark).
   - Color is *earned* — it appears **only** to communicate a live hardware override, a permission needing attention, or a thermal safety threshold. If nothing is overridden, the UI stays calm monochrome.
2. **Glance First, Control Second, Diagnostics Quiet**
   - Users open a menu bar utility to answer three questions in under half a second:
     1. *How is my MacBook right now?* (Battery, Thermals, Fans)
     2. *Is anything actively overridden?* (Charge Limit, Manual Fans, Lid-Closed Awake)
     3. *Trigger one action or flip one switch.*
   - Engineering diagnostics (`SMC Backend: CHTE`, cycle counts, raw `SleepDisabled`) stay secondary and quiet — never competing visually with primary controls.
3. **Frequency-Based Motion (Zero Sluggishness)**
   - **100+ times/day (Keyboard actions: Window Tiling, Screenshot hotkeys, Annotator shortcuts):** **0 ms animation.** Instant execution.
   - **Direct manipulation (Presses, Sliders, Dragging annotations):** Instant feedback on `mouseDown` (`scale(0.97)`), 1:1 pointer tracking, zero artificial debounce.
   - **State & hover transitions:** Fast, crisp `ease-out` (`110–180 ms`, custom curve `cubic-bezier(0.23, 1, 0.32, 1)`). Never `ease-in`. Never > 220 ms on popover controls.
4. **Native macOS Citizens, Zero Web Imitation**
   - Use real `NSVisualEffectView` vibrancy, `SF Pro` optical sizing, `monospacedDigitSystemFont` for live numbers, `NSSwitch`, and true macOS accessibility flags (`Reduce Motion`, `Reduce Transparency`, `Increase Contrast`).
5. **Optical Precision Over Raw Math**
   - Nested corner radii obey `innerRadius = outerRadius - padding`.
   - Live metrics use tabular digits so updating `1499 RPM` → `4296 RPM` or `12.4 W` → `28.9 W` never shifts neighboring labels by a single pixel.

---

## 2. Brand Mark & Wordmark

- **Canonical Mark:** **I-1 ("Sharp Classic" Gauge Arc)** — 270° bold flat-cap precision arc open at the top-right quadrant with an optically balanced circular orbit point at 1:30 (`-45°`).
  - Vector source: [`Resources/litty-mark.svg`](../Resources/litty-mark.svg)
  - macOS App Icon: [`Resources/AppIcon.icns`](../Resources/AppIcon.icns) (824×824 obsidian squircle `#0B0B0D` on 1024×1024 HIG grid, 12% white hairline rim, pure `#FFFFFF` mark).
  - Menu Bar Glyph: 17×17 vector `NSImage` (`isTemplate = true`), adapting automatically to Dark/Light menu bars and Retina scale.
- **Prod vs. Dev Parity:** Both `Litty` and `Litty Dev` use the exact same monochrome **I-1** mark so development matches the authentic production feel; `Litty Dev` differentiates strictly via app name and a subtle `DEV` micro-pill inside the popover header.
- **Wordmark:** `Litty` set in `SF Pro Semibold`, tight tracking (`-0.02em`).

---

## 3. Color & Material Tokens

All colors resolve dynamically for **Dark Mode**, **Light Mode**, **Reduce Transparency**, and **Increase Contrast**.

### Surfaces & Borders

| Token | Dark Mode | Light Mode | Usage |
| :--- | :--- | :--- | :--- |
| `canvasMaterial` | `NSVisualEffectView(.popover)` | `NSVisualEffectView(.popover)` | Popover root backdrop |
| `hudMaterial` | `NSVisualEffectView(.hudWindow)` | `NSVisualEffectView(.hudWindow)` | Floating Annotator toolbar & toast |
| `surfaceCard` | `rgba(255, 255, 255, 0.055)` | `rgba(0, 0, 0, 0.038)` | Primary grouped card container |
| `surfaceCardHover` | `rgba(255, 255, 255, 0.095)` | `rgba(0, 0, 0, 0.068)` | Interactive card/button hover |
| `surfaceCardPressed` | `rgba(255, 255, 255, 0.13)` | `rgba(0, 0, 0, 0.095)` | Instant `mouseDown` active state |
| `surfaceControl` | `rgba(255, 255, 255, 0.08)` | `rgba(255, 255, 255, 0.72)` | Inset segmented track / keycap well |
| `hairline` | `rgba(255, 255, 255, 0.09)` | `rgba(0, 0, 0, 0.08)` | 1px (0.5pt @2x) crisp card border |
| `hairlineStrong` | `rgba(255, 255, 255, 0.16)` | `rgba(0, 0, 0, 0.14)` | Focused / active card edge |

### Typography Ink

| Token | Value | Usage |
| :--- | :--- | :--- |
| `inkPrimary` | `.labelColor` | Hero metrics, row titles, active values |
| `inkSecondary` | `.secondaryLabelColor` | Subtitles, units, secondary telemetry |
| `inkTertiary` | `.tertiaryLabelColor` | Section headers, quiet keycaps, disclaimers |

### Semantic Status Accents *(Used ONLY for live active states or warnings)*

| Token | Color | Soft Tint Fill | Meaning |
| :--- | :--- | :--- | :--- |
| `accentNominal` | `#30D158` (Dark) / `#248A3D` (Light) | `12%` opacity | Battery Charge Limit active · Permission granted |
| `accentCaution` | `#FF9F0A` (Dark) / `#B25000` (Light) | `13%` opacity | Lid-Closed Keep-Awake active · Needs approval · Warm thermal |
| `accentControl` | `#0A84FF` (Dark) / `#007AFF` (Light) | `13%` opacity | Manual Fan override active · Selected annotator tool |
| `accentDanger` | `#FF453A` (Dark) / `#D70015` (Light) | `14%` opacity | Thermal ceiling warning (`≥ 90 °C`) · Destructive action |

---

## 4. Typography Scale (`SF Pro` + Tabular Numerals)

| Token | Font | Size | Weight | Tracking | Usage |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `metricHero` | `monospacedDigitSystemFont` | `18 pt` | Semibold | `-0.02em` | Top telemetry tile primary value (`80%`, `52°`, `1.5k`) |
| `headerTitle` | `systemFont` | `14 pt` | Semibold | `-0.015em` | Popover header title (`Litty`) |
| `sectionLabel` | `systemFont` | `10 pt` | Semibold | `+0.06em` | Uppercase tracked section header (`WORKSPACE`, `HARDWARE`) |
| `rowTitle` | `systemFont` | `12.5 pt` | Medium | `0` | Primary control row title |
| `rowSub` | `systemFont` | `11 pt` | Regular | `0` | Secondary hint or status subtext |
| `monoValue` | `monospacedDigitSystemFont` | `11.5 pt` | Medium | `0` | Inline live telemetry (`-12.4 W`, `1499 RPM`, `33.2 °C`) |
| `keycap` | `monospacedSystemFont` | `10 pt` | Medium | `0` | Keyboard shortcut pill (`⌃⌥↵`, `⌘⇧2`) |
| `microBadge` | `systemFont` | `9.5 pt` | Semibold | `+0.04em` | Compact live status badge (`ACTIVE`, `DEV`, `AUTO`) |

---

## 5. Layout Grid, Spacing & Radii

- **Base grid:** Strict `4 pt` rhythm (`4, 6, 8, 10, 12, 14, 16, 20`).
- **Popover width:** `324 pt` (compact Control Center footprint; dynamic height that fits content cleanly without dead space).
- **Outer padding:** `12 pt` horizontal & vertical around main stack; `10 pt` inner card padding.
- **Corner radius nesting:**
  - Outer card: `10 pt`
  - Inner action button / tile inside card: `7 pt` (`10 - 3` optical fit)
  - Compact segmented pill / badge: `6 pt`
  - Keyboard keycap: `4.5 pt`
  - Floating Annotator HUD bar: `12 pt`

---

## 6. Motion & Interaction Specification

| Interaction | Behavior | Timing / Curve | Reduce Motion Fallback |
| :--- | :--- | :--- | :--- |
| **Keyboard tiling & hotkeys** | **Zero animation** | `0 ms` | `0 ms` |
| **Action button press** | Subtle tactile scale `0.97` + `surfaceCardPressed` on `mouseDown` | `110 ms`, `cubic-bezier(0.23, 1, 0.32, 1)` | Color press only (no scale) |
| **Card / button hover** | Smooth background & border shift | `120 ms`, `ease-out` | Instant |
| **Hardware override toggle** | Card border & status pill tint crossfade | `160 ms`, `ease-out` | Instant tint |
| **Popover expand/collapse** | Dynamic height update when Helper unlocks | `180 ms`, `ease-out` | Instant resize |
| **Clean Mode hold `Esc`** | Smooth linear progress ring around I-1 mark (`0 → 1` over `2.5 s`); fast `180 ms ease-out` reset on early release | Linear hold / `180 ms` release | Same (functional progress indicator) |
| **Annotator saved/copied toast** | Fade + subtle `4 pt` rise (`scale 0.96 → 1.0`), exit faster (`150 ms`) | Enter `180 ms`, Exit `140 ms` | Opacity crossfade only |

---

## 7. Pure AppKit Component Catalog (`Sources/LittyApp/UI/DesignSystem.swift`)

All views are lightweight `NSView` subclasses using `CALayer` (zero SwiftUI, zero Auto Layout thrash):

1. **`LittyCardView`** — Rounded `10 pt` hairline-bordered card supporting dynamic `Dark`/`Light` re-resolution on `viewDidChangeEffectiveAppearance()`, optional semantic active tint (`statusAccent: LittyAccent?`), and `Reduce Transparency` solid fallback.
2. **`LittyMetricTile`** — Compact telemetry glance card (`3-up` top strip: **Battery**, **Thermals**, **Fans**) displaying uppercase micro-label, `18 pt` tabular hero figure, and quiet single-line detail (`+0.0 W · Full`, `GPU 41°`, `Auto · 2 fans`) plus optional active status dot.
3. **`LittyTactileButton`** — Custom `NSControl` button with instant `mouseDown` press feedback (`scale 0.97`), smooth hover highlight via `NSTrackingArea`, icon + title + optional trailing `LittyKeycapView`.
4. **`LittyKeycapView`** — Authentic crisp macOS shortcut pill (`⌘⇧2`, `⌃⌥←`) using `surfaceControl` fill, `hairline` border, and `10 pt` monospaced glyph.
5. **`LittyStatusPill`** — Compact status indicator (`6 pt` dot + `9.5 pt` semibold label, e.g. `80% CAP`, `AWAKE · 2H`, `MANUAL`, `AUTO`) that appears cleanly on active overrides.
6. **`LittySegmentedControl`** — Minimalist monochrome pill segmented switch for `Auto | Manual`, `1h | 2h | 4h | ∞`, and Annotator `S | M | L | XL`.
7. **`LittySectionHeader`** — Tracked `10 pt` uppercase label with optional right-aligned status pill or action link.

---

## 8. Surface-by-Surface UX Architecture

### A. Menu Bar Popover (`324 pt` wide)
1. **Header Bar:** Inline **I-1** mark + `Litty` wordmark + live active-override summary pill (or quiet `DEV` pill) + clean Settings (`gearshape`) & Quit (`power`) icon buttons (removes bulky bottom Quit bar overhead!).
2. **Hero Telemetry Strip (3-up Metric Tiles):**
   - **Battery:** `80%` · `+0.0 W · Cap` (tints green border when Charge Limit is active)
   - **Thermals:** `48°` · `CPU · GPU 42°` (tints amber ≥ 80°C, red ≥ 90°C)
   - **Fans:** `1.5k` · `RPM · Auto` (tints blue border when Manual is active)
3. **Workspace Card (Unprivileged):**
   - **Screenshot Capture Row:** 3 crisp tactile tiles (`Area ⌘⇧2` · `Screen ⌘⇧1` · `Window ⌘⇧6`) + quiet hotkeys switch in header.
   - **Window Tiling Row:** Title + crisp keycap hint (`⌃⌥ Arrows / ↵`) + switch (or inline `Grant AX` pill if missing).
   - **Physical Clean Mode Row:** One-click `Clean Mac` tactile action button (`Hold Esc 2.5s`).
4. **Hardware Control Card (Opt-in Root Helper):**
   - *When Helper not enabled:* Single calm, trustworthy opt-in card explaining **Battery Limit · Fan Speed · Lid-Closed Awake**, with `Enable Helper` button + honest micro-note (`Auto-reverts on quit/crash · MIT As-Is`).
   - *When Helper enabled:* 3 tight, clearly separated instrument rows inside one cohesive card:
     - **Battery Limit** — `60–90%` compact selector + switch (shows green `CAPPED` pill when active; quiet health/backend info in tooltip or collapsible detail).
     - **Fan Control** — `Auto | Manual` segmented pill + sleek inline slider + live `% / RPM` readout (slider row smoothly collapses when in `Auto`!).
     - **Lid-Closed Awake** — `1h | 2h | 4h | ∞` selector + switch (shows amber `AWAKE` pill + safety floor caption when active!).
5. **Quiet Footer:** Compact permission dots (`AX` · `Screen` · `Helper`) + subtle `Quit` / `Settings` link — zero clutter.

### B. Settings Window (`520 × 540 pt`, macOS System Settings style)
- Clean inset grouped `LittyCardView` sections:
  1. **General & Menu Bar** (Display Style + Launch at Login toggle)
  2. **Permissions** (Accessibility, Screen Recording, Privileged Helper with colored status pills & 1-click actions)
  3. **Shortcuts Reference** (clean 2-column table with real `LittyKeycapView` pills)
  4. **Hardware Safety Contract & MIT License** (scannable bullet points with explicit thresholds)

### C. Screenshot Annotator
- Frosted `.hudWindow` floating capsule toolbar anchored cleanly above the canvas with generous breathing room.
- Tactile tool buttons (`V L A R D B`) with active pill highlight, circular color swatches with crisp outer selection ring, compact `S M L XL` weight pill, and right-aligned `Copy (Esc)` / `Save (⌘S)` actions.
- Instant micro-toast feedback (`Copied Retina PNG` / `Saved`) on action.

### D. Physical Clean Mode Overlay
- Pure `#000000` dust-inspection surface.
- Centered minimal **I-1** brand ring that smoothly illuminates and fills as you hold `Esc` (`2.5s`), with quiet low-contrast typography (`Hold Esc to unlock` · `⌘⌥⌃ Esc instant exit`) that fades away when untouched so dust inspection is unobstructed.
