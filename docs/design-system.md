# Litty Design System (v3.0: Frameless Monochrome Instrument)

> **Interactive Showcase:** Open [`docs/design-system/index.html`](design-system/index.html) in any browser to inspect live Dark/Light tokens, drag the Battery Cap and Fan sliders, test custom monochrome switches, preview the full-amber Lid-Closed Awake menu bar state, inspect unified Settings & Annotator HUD, and try the 2.5s Clean Mode unlock ring.

> **North Star:** *Frameless precision instrument: zero nested box clutter, zero color clash, zero idle CPU.*  
> Litty sits in the macOS menu bar as a pure **Icon-Only** `17 pt` **I-1** mark (flipping full amber `#FF9F0A` while Lid-Closed Awake is active) and opens into a calm `328 pt` frameless canvas backed by 100% Pure AppKit + Force Touch haptics.

---

## 1. Design Principles

1. **Frameless Canvas Over Nested Boxes**
   - Eliminate stacked gray boxes inside a gray box. Top hardware telemetry sits directly on frosted macOS vibrancy with bold optical typography (`26 pt` light tabular figures for Battery `%` and exact integer Fan `RPM`, never abbreviated `k`), separated cleanly from Tools below by a single hairline.
2. **Monochrome Controls, Restraint on Semantic Color**
   - Stock blue `NSSwitch` controls and electric-blue sliders create visual clash next to amber awake states and thermal warnings.
   - Litty v3.0 uses custom **`28 × 16 pt` monochrome switches (`LittySwitch`)**, razor-clean **hairline sliders (`LittyHairlineSlider`)**, and a cohesive recessed **`Auto | Max` segmented control (`LittyModeSegmentControl`)**, reserving semantic color strictly for active Lid-Closed Awake text/countdown, the amber menu bar icon, thermal warnings (`≥80°C` / `≥90°C`), and Settings permission status dots.
3. **Physical Tactile Craft & Optical Alignment**
   - Every section title (`Battery`, `Lid-Closed Awake`, `Capture`, `Window Tiling`, `Clean Mode`, `Settings…`) aligns flush on the exact **`18 pt` left rail**, while full-row hover highlights (`Clean Mode`, footer links) bleed `6 pt` outward into the margin so nothing ever looks indented.
   - Force Touch trackpad haptics (`NSHapticFeedbackManager`) fire `.alignment` clicks on every `5%` Battery Cap snap (`60–90%`) and Fan slider endpoint (`0%` / `100%`), plus `.generic` feedback on toggle flips and `Auto`/`Max` selections.
   - All custom pills & buttons fire cleanly on `mouseUp` inside bounds with a crisp `110 ms` `0.965` press scale (`cubic-bezier(0.23, 1, 0.32, 1)`).
4. **Honest Live Feedback & Zero Layout Shift**
   - Lid-Closed Awake shows **live remaining time** (`47m left ▾`, `1h 12m ▾`, `∞ ▾`) synced directly from `LittyHelper` via `getLidAwakeRemainingSeconds`.
   - Routine success confirmations never inject temporary text rows; errors and safety cutoffs only appear when genuinely triggered.
5. **Icon-Only Menu Bar & 0% Idle CPU**
   - No background menu bar text polling: when the popover is closed and no override is active, Litty uses **0% idle CPU**.
   - Clicking outside or switching apps immediately dismisses the popover; Settings & Annotator always open on your active Desktop Space and active display.

---

## 2. Brand Mark & Menu Bar States

- **Canonical Mark:** **I-1 ("Sharp Classic" Gauge Arc)**, a 270° flat-cap arc + circular orbit dot at 1:30 (`-45°`).
  - Vector source: [`Resources/litty-mark.svg`](../Resources/litty-mark.svg)
  - App Icon: [`Resources/AppIcon.icns`](../Resources/AppIcon.icns) (824×824 obsidian `#0B0B0D` squircle on 1024×1024 HIG grid, pure `#FFFFFF` mark).
  - **Default Menu Bar State:** `17 × 17 pt` template glyph (`isTemplate = true`), pure Icon-Only.
  - **Lid-Closed Awake Active State:** `17 × 17 pt` full amber `#FF9F0A` glyph (`isTemplate = false`), automatically resetting to monochrome within ≤4s when a timed session or safety cutoff ends.

---

## 3. Color & Material Tokens (`Sources/LittyApp/UI/DesignSystem.swift`)

| Token | Dark Mode | Light Mode | Usage |
| :--- | :--- | :--- | :--- |
| `monochromeActiveFill` | `#FFFFFF` | `#141414` | Active `LittySwitch`, slider fill & thumb |
| `monochromeActiveInk` | `#0D0D0D` | `#FFFFFF` | Knob ink inside monochrome active fills |
| `surfaceElevated` | `rgba(255, 255, 255, 0.055)` | `rgba(0, 0, 0, 0.042)` | Capture tiles, Settings cards, `LittyModeSegmentControl` track |
| `surfaceHover` | `rgba(255, 255, 255, 0.10)` | `rgba(0, 0, 0, 0.075)` | Tactile tile & row hover |
| `surfacePressed` | `rgba(255, 255, 255, 0.145)` | `rgba(0, 0, 0, 0.11)` | Instant `mouseDown` press state |
| `trackFill` | `rgba(255, 255, 255, 0.12)` | `rgba(0, 0, 0, 0.09)` | Hairline slider track & off-state switch track |
| `hairline` | `rgba(255, 255, 255, 0.085)` | `rgba(0, 0, 0, 0.08)` | `1 px` horizontal/vertical dividers & card edges |
| `nominal` | `#30D158` | `#248A3D` | Settings permission granted dot |
| `caution` | `#FF9F0A` | `#B85E00` | Active Lid-Closed Awake text, countdown, menu bar icon, warm thermal (`≥ 80°C`) |
| `danger` | `#FF453A` | `#D70015` | Critical thermal ceiling (`≥ 90°C`) |

---

## 4. Typography Scale (`SF Pro` + Tabular Numerals)

| Token | Font | Size | Weight | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `heroMetricFont` | `monospacedDigitSystemFont` | `26 pt` | Light | Optical Battery `%` (`64%`) & exact full integer Fan RPM (`4512`) |
| `blockTitleFont` | `systemFont` | `12.5 pt` | Semibold | Settings section headings |
| `rowTitleMediumFont` | `systemFont` | `12.5 pt` | Medium | Primary Tool & Awake titles (`Capture`, `Window Tiling`, `Clean Mode`) |
| `rowTitleFont` | `systemFont` | `12.5 pt` | Regular | Settings rows |
| `shortcutFont` | `systemFont` | `11.5 pt` | Regular | Crisp native SF Pro shortcuts (`⌃ ⌥`, `Start →`) |
| `rowSubFont` | `systemFont` | `11 pt` | Medium | Hardware column headers (`Battery`, `Fans`) & SoC thermal (`68°`) |
| `compactShortcutFont` | `systemFont` | `10.5 pt` | Regular | Capture tile shortcuts (`⌘ ⇧ 2`, `⌘ ⇧ 1`, `⌃ ⌥ ⌘ O`) |

---

## 5. Pure AppKit Component Catalog (`Sources/LittyApp/UI/DesignSystem.swift`)

1. **`LittySwitch`**: `28 × 16 pt` custom monochrome pill toggle with `160 ms ease-out` slide animation and `.generic` Force Touch haptic.
2. **`LittyHairlineSlider`**: `16 pt` hit target (`3.5 pt` track + `10.5-12 pt` draggable circular thumb) supporting Battery Cap (`60-90%` in 5% haptic snaps) and Fan Speed (`0-100%` with endpoint haptic snaps).
3. **`LittyModeSegmentControl`**: Recessed `20 pt` mini segmented track (`Auto | Max`) with subtle elevated active pill (`rgba(255,255,255,0.165)` dark / `#FFFFFF` light) and unselected custom-manual state when dragging the slider.
4. **`LittyCaptureTileButton`**: `44 pt` tactile action tile (`Area`, `Screen`, `Text`) with SF Pro shortcut subtitle and `0.968` press scale.
5. **`LittyDurationPillButton`**: Minimal hover-pill displaying live remaining Awake time (`47m left ▾`, `∞ ▾`) or saved preset (`1h ▾`), popping a native `NSMenu`.
6. **`LittyGhostActionRow`**: Frameless hover row (`Clean Mode` / `Start →`) mounted with `6 pt` negative horizontal bleed so text aligns flush on the `18 pt` rail.
7. **`LittySegmentedTabs`**: Frosted monochrome segmented tab bar (`General | Shortcuts | Safety`) for Settings.
8. **`LittyInfoButton`**, **`LittyCardView`**, **`LittyTactileButton`**, **`LittyHairlineDivider`** (horizontal & vertical).

---

## 6. Surface Architecture

### A. Menu Bar Popover: Frameless Canvas (`328 pt` wide)
- **Hardware Zone:**
  - Two side-by-side frameless hero columns divided by a `1 px` vertical hairline: **Battery** (`Battery ⓘ` + `LittySwitch`, `64%` `≤80%`, draggable Cap slider) and **Fans** (`Fans ⓘ` + recessed `Auto | Max` segmented track, exact `4512 RPM` + right-aligned `68°`, draggable Fan slider).
  - Frameless **`Lid-Closed Awake`** row separated by crisp hairlines (`Lid-Closed Awake ⓘ` + `1h ↕` + `LittySwitch`; when active, title & live countdown `47m left ↕` turn warm amber while `ⓘ` stays neutral gray; or `Hardware Helper ⓘ [Enable]` prior to opt-in).
- **Tools Zone (separated by crisp hairline; both toggles upfront, strictly separate domains):**
  - **Capture:** `Capture` + `LittySwitch` (tooltip: global capture shortcuts) with 3 side-by-side tiles (`Area ⌘ ⇧ 2`, `Screen ⌘ ⇧ 1`, `Text ⌃ ⌥ ⌘ O`).
  - **Window Tiling:** `Window Tiling` `⌃ ⌥` + `LittySwitch` (or `Grant AX` pill if missing Accessibility).
  - **Clean Mode:** `Clean Mode` / `Start →` (flush `18 pt` rail alignment, `6 pt` hover bleed).
- **Footer:** `Settings…` | optional amber `Update X.Y.Z ↗` (`caution` accent, shown only when a newer GitHub release exists) | `Quit Litty` (flush `18 pt` rail alignment, `6 pt` hover bleed).

### B. Settings Window (`430 × 386 pt`, Active-Space Aware)
- Frosted monochrome `LittySegmentedTabs` (`General | Shortcuts | Safety`).
- **General:** `Launch at Login` (`LittySwitch`), `Check Updates Daily` (`LittySwitch`, default ON), `Updates` (`Check Now` / `Download ↗` pill), plus Permissions card with explicit accessible status labels (`Granted`, `Active`, `Needs Approval`, `Off`).
- **Shortcuts & Safety:** Clean SF Pro reference table and hardware safety contract.

### C. Screenshot Annotator (`AnnotatorWindowController.swift`)
- 100% unified dark frosted HUD bar over seamless `#121316` canvas: monochrome active white tool pills (`V L A R D B T C`), ringed swatches, unified dark `S M L XL` bar, unified dark Undo/Redo/Delete icon pills, `Copy Esc`, and solid white `Save ⌘S`. Every control fires on `mouseUp` inside bounds with `0.965` tactile press scale.

### D. Physical Clean Mode Overlay (`CleanOverlayWindow.swift`)
- Pure `#000000` full-screen overlay with centered **I-1** progress ring, `Clean Mode`, `Keyboard & trackpad locked`, and `Hold Esc for 2.5s to unlock` (`Unlocking…` while holding), backed by a silent 5-minute tap-thread safety failsafe.
