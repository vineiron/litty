# Litty Design System (v3.1: Machined Monochrome Instrument)

> **Interactive Showcase:** Open [`docs/design-system/index.html`](design-system/index.html) in any browser to inspect live Dark/Light tokens, drag the Battery Cap and Fan sliders, test custom monochrome switches, preview the full-amber Lid-Closed Awake menu bar state, inspect Settings & Annotator layouts, and try the 2.5s Clean Mode unlock fill.

> **North Star:** *Frameless precision instrument: zero nested box clutter, zero color clash, zero idle CPU.*  
> Litty sits in the macOS menu bar as a pure **Icon-Only** `17 pt` **Snap** mark (turning full amber `#FF9F0A` while Lid-Closed Awake is active) and opens into a calm `348 pt` frameless canvas backed by 100% Pure AppKit + Force Touch haptics.

---

## 1. Design Principles

1. **Frameless Canvas Over Nested Boxes**
   - Eliminate stacked gray boxes inside a gray box. Top hardware telemetry sits directly on frosted macOS vibrancy with bold optical typography (`26 pt` light tabular figures with `-0.7 pt` tracking for Battery `%` and exact integer Fan `RPM`, never abbreviated `k`), separated cleanly from Workspace controls below by a single hairline.
2. **Monochrome Controls, Restraint on Semantic Color**
   - Stock blue `NSSwitch` controls and electric-blue sliders create visual clash next to amber awake states and thermal warnings.
   - Litty v3.1 uses custom **`30 × 17 pt` elastic monochrome switches (`LittySwitch`)**, razor-clean **hairline sliders (`LittyHairlineSlider`)**, and a gliding frosted **`Auto | Max` segmented control (`LittyModeSegmentControl`)**, reserving semantic color strictly for active Lid-Closed Awake state, the amber menu bar icon, thermal warnings (`≥80°C` / `≥90°C`), update pills, destructive hover (`Quit`, `Uninstall`), and Settings permission status dots.
3. **Physical Tactile Craft & Optical Alignment**
   - Every primary section aligns flush on the exact **`18 pt` left rail**, while full-row hover highlights (`Clean Mode`, footer links) bleed `6 pt` outward into the margin so text stays dead-flush.
   - Battery and Fans metric rows share a locked `31 pt` height so both sliders sit on the exact same horizontal axis.
   - Force Touch trackpad haptics (`NSHapticFeedbackManager`) fire `.alignment` clicks on every `5%` Battery Cap snap (`60–90%`) and Fan slider endpoints (`0%` / `100%`), plus `.generic` feedback on toggle flips, `Auto`/`Max` switches, and Clean Mode unlock.
   - All custom pills and tiles fire cleanly on `mouseUp` inside bounds with a crisp `110 ms` `0.965` press scale (`cubic-bezier(0.23, 1, 0.32, 1)`).
4. **Honest Live Feedback & Zero Layout Shift**
   - Lid-Closed Awake shows **live remaining time** (`47m left`, `1h 12m`, `∞`) synced directly from `LittyHelper` via `getLidAwakeRemainingSeconds`.
   - Detailed sensor specs live in zero-shift `ⓘ` hover tooltips. Routine actions never inject temporary rows; safety cutoff notices appear only when `SafetyWatchdog` actually intervened.
5. **Icon-Only Menu Bar & 0% Idle CPU**
   - No background menu bar text polling: when the popover is closed and no hardware override is active, Litty uses **0% idle CPU**.
   - Clicking outside or switching apps immediately dismisses the popover; Settings, Helper Opt-In, and Annotator always open on your active Desktop Space and active display.

---

## 2. Brand Mark & Menu Bar States

- **Canonical Mark:** **Snap**, a rounded `L` with one tile snapped into its open corner. The inner corner of the `L` is concentric with the tile, so the gap stays even all the way around. Proportions of the mark side: arm `36.04%`, gap `16.67%`, corner radius `9.52%`.
  - Vector source: [`Resources/litty-mark.svg`](../Resources/litty-mark.svg)
  - App Icon: [`Resources/AppIcon.icns`](../Resources/AppIcon.icns) (824×824 obsidian `#0B0B0D` squircle on 1024×1024 HIG grid, pure `#FFFFFF` mark).
  - **Default Menu Bar State:** `17 × 17 pt` template glyph (`isTemplate = true`), pure Icon-Only. Every menu bar state shares one centered `23 × 19 pt` canvas, so the mark never moves.
  - **Safety Cutoff Notices:** shown as a banner inside the popover. The menu bar glyph stays monochrome.
  - **Lid-Closed Awake Active State:** `17 × 17 pt` full amber `#FF9F0A` glyph (`isTemplate = false`), automatically resetting when a timed session or safety cutoff ends.
  - **Unseen Update Dot:** a still `3.5 pt` dot outside the top right corner of the mark (box origin `x 16`, `y -0.5` in `17 pt` glyph coordinates), in the same color as the glyph: template monochrome, or amber during Lid-Closed Awake. No number, text, or motion. It shows only while `Check Updates Daily` is on and a newer version has not been seen. Opening the popover clears it for that version; the footer update pill stays until the update is installed.

---

## 3. Color & Material Tokens (`Sources/LittyApp/UI/DesignSystem.swift`)

| Token | Dark Mode | Light Mode | Usage |
| :--- | :--- | :--- | :--- |
| `monochromeActiveFill` | `#FFFFFF` | `#141414` | Active `LittySwitch`, slider fill & thumb, primary pills |
| `monochromeActiveInk` | `#0D0D0D` | `#FFFFFF` | Knob/text ink inside monochrome active fills |
| `surfaceElevated` | `rgba(255, 255, 255, 0.058)` | `rgba(0, 0, 0, 0.040)` | Settings cards, segment tracks, ghost row hover |
| `surfaceHover` | `rgba(255, 255, 255, 0.105)` | `rgba(0, 0, 0, 0.072)` | Subtle button & pill hover |
| `surfacePressed` | `rgba(255, 255, 255, 0.15)` | `rgba(0, 0, 0, 0.11)` | Instant `mouseDown` press state |
| `surfaceControl` | `rgba(255, 255, 255, 0.08)` | `rgba(255, 255, 255, 0.88)` | Compact pill button base |
| `surfaceControlHover` | `rgba(255, 255, 255, 0.14)` | `rgba(255, 255, 255, 0.98)` | Compact pill button hover |
| `specularTopEdge` | `rgba(255, 255, 255, 0.15)` | `rgba(255, 255, 255, 0.90)` | `0.75 pt` top specular highlight on tiles, cards, keycaps |
| `trackFill` | `rgba(255, 255, 255, 0.12)` | `rgba(0, 0, 0, 0.09)` | Hairline slider track & off-state switch track |
| `hairline` | `rgba(255, 255, 255, 0.085)` | `rgba(0, 0, 0, 0.08)` | `1 px` dividers & card borders (boosted `+0.09` with Increase Contrast) |
| `hairlineStrong` | `rgba(255, 255, 255, 0.18)` | `rgba(0, 0, 0, 0.15)` | Hovered border & keycap outline |
| `nominal` | `#30D158` | `#248A3D` | Settings permission granted dot, toast checkmarks |
| `caution` | `#FF9F0A` | `#B85E00` | Active Lid-Closed Awake, menu bar icon, warm thermal (`≥ 80°C`), update badge |
| `control` | `#0A84FF` | `#007AFF` | Keyboard-only focus ring (`LittySwitch`) |
| `danger` | `#FF453A` | `#D70015` | Critical thermal ceiling (`≥ 90°C`), destructive hover (`Quit`, `Uninstall`) |

---

## 4. Typography Scale (`SF Pro` + Tabular Numerals)

| Token | Font | Size | Weight | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `heroMetricFont` | `monospacedDigitSystemFont` | `26 pt` | Light | Optical Battery `%` (`93%`) & exact full integer Fan RPM (`4519`), `-0.7 pt` kern |
| `blockTitleFont` | `systemFont` | `12.5 pt` | Semibold | Settings section titles |
| `rowTitleMediumFont` | `systemFont` | `12.5 pt` | Medium | Primary Workspace & Awake titles (`Capture`, `Window Tiling`, `Clean Mode`) |
| `rowTitleFont` | `systemFont` | `12.5 pt` | Regular | Settings rows |
| `monoValueFont` | `monospacedDigitSystemFont` | `11.5 pt` | Medium | Tabular numeric values |
| `shortcutFont` | `systemFont` | `11.5 pt` | Regular | Inline hints & trailing labels (`⌃⌥ Arrows`, `Start →`) |
| `rowSubFont` | `systemFont` | `11 pt` | Medium | Hardware column headers (`Battery`, `Fans`) & SoC thermal (`68°`) |
| `compactShortcutFont` | `systemFont` | `10.5 pt` | Regular | Capture tile shortcuts (`⌘⇧2`, `⌘⇧1`, `⌃⌥⌘O`) with `1.0 pt` kern |

---

## 5. Pure AppKit Component Catalog (`Sources/LittyApp/UI/DesignSystem.swift`)

1. **`LittySwitch`**: `30 × 17 pt` elastic monochrome pill toggle (`13 pt` knob stretching to `15.5 pt` on press, `180 ms` ease-out glide, keyboard-only focus ring, `.generic` haptic).
2. **`LittyHairlineSlider`**: `18 pt` hit target (`3.5 pt` track + `10.6–12.2 pt` circular thumb) supporting Battery Cap (`60–90%` in 5% haptic snaps with etched `60/70/80/90` ticks and soft rubber-band edge resistance) and Fan Speed (`0–100%` with magnetic `0% → Auto` snap).
3. **`LittyModeSegmentControl`**: Recessed `21 pt` segmented track (`Auto | Max`) with a `220 ms` gliding frosted glass thumb (`rgba(255,255,255,0.18)` dark / `#FFFFFF` light) and unselected custom-manual state while dragging the slider.
4. **`LittyCaptureTileButton`**: `62 pt` machined specular tile (`Area`, `Screen`, `Text`) with a `16 × 15 pt` monochrome SF Symbol box, `1.0 pt` kerned shortcut subtitle, `0.965` press scale, and disabled dimmed state (`0.38` alpha) when Capture is switched off.
5. **`LittyDurationPillButton`**: `21 pt` hover-pill displaying live remaining Awake time (`47m left`, `∞`) or saved preset (`1h`), popping a native `NSMenu`.
6. **`LittyGhostActionRow`**: `29 pt` frameless hover row with optional leading SF Symbol (`sparkles` Clean Mode / `Start →`) mounted with `6 pt` negative horizontal bleed so content aligns flush on the `18 pt` rail.
7. **`LittySegmentedTabs`**: `26 pt` gliding frosted monochrome tab bar (`General | Shortcuts | Safety`) for Settings.
8. **`LittyKeycapClusterView`**: Honest keycap grammar supporting `.key` (machined `19 pt` keycap with top specular edge), `.separator` (`/`), and `.text` (`arrow`, `2 arrows`, `Hold`, `2.5s`) tokens.
9. **`LittyFloatingToast`**: Shared `34 pt` floating HUD pill (max `380 pt`, tail-truncating) used for OCR snippet previews, screenshot copy/save confirmations, and permission ready notices.
10. **`LittyInfoButton`**, **`LittyCardView`**, **`LittyTactileButton`** (`compactPill`, `primaryPill`, `plainText` with optional leading icon, red hover accent, or pill background), **`LittyHairlineDivider`** (horizontal & vertical).

---

## 6. Surface Architecture

### A. Menu Bar Popover: Pure Instrument + Workspace Deck (`348 pt` wide, Zero Layout Shift)
- **Safety Notice Banner (conditional):** Appears calmly at the top when `SafetyWatchdog` auto-reverts an override (thermal/battery cutoff or timer finish), with timestamp and dismiss button.
- **Hardware Zone (Adaptive to MacBook Pro, Fanless MacBook Air, and Desktop Macs):**
  - Two frameless hero columns divided by a `1 px` vertical hairline (or full-width `Fans & Thermals` on Desktop Macs; balanced `CPU / GPU` bottom rail on Fanless Airs), with live dynamic Battery SF Symbol (`battery.100.bolt` / `100` / `75` / `50` / `25` / `0`), `fan` / `thermometer.medium` header icons, zero-shift `ⓘ` tooltips, and locked `31 pt` metric rows keeping both sliders dead-level.
  - **`Lid-Closed Awake`** row with ambient warm radial LED wash when active (or calm **Unlock Hardware Controls [Set Up]** card prior to opt-in, opening `HelperOptInWindowController`).
- **Workspace Zone (separated by 1 crisp hairline):**
  - **Capture:** Header row (`Capture` + `LittySwitch`) over 3 machined specular tiles (`Area ⌘⇧2`, `Screen ⌘⇧1`, `Text ⌃⌥⌘O`). Switching Capture off unregisters global capture hotkeys and dims/disables all 3 tiles.
  - **Window Tiling:** `Window Tiling` `⌃⌥ Arrows` + `LittySwitch` (or `Grant AX` pill if missing Accessibility, auto-activating once granted).
  - **Clean Mode:** Flush action row (`sparkles` `Clean Mode` / `Start →`).
- **Footer (3-slot, zero shift):** `⚙ Settings…` (`⌘,`) on the left, muted `vX.Y.Z` (swapping in-place to an amber `Update X.Y.Z ↗` pill when a newer release exists) centered, and `⏻ Quit` (subtle danger red on hover) on the right.

### B. Settings Window (`446 pt` wide, Top-Anchored Dynamic Height, Esc-Closable, Active-Space Aware)
- Gliding frosted monochrome `LittySegmentedTabs` (`General | Shortcuts | Safety`) and centered `vX.Y.Z   Open Source (MIT)   GitHub ↗` footer.
- **General:** Pure app plumbing grouped into **App** (`Launch at Login`, `Check Updates Daily`, `Updates`) and **Permissions** (`Accessibility`, `Screen Recording`, `Hardware Helper` with aligned `Open` buttons and red-hover `Uninstall`).
- **Shortcuts:** Three grouped cards (**Window Tiling**, **Capture**, **Annotator & Clean Mode**) rendered with honest keycap tokens (`LittyKeycapClusterView`).
- **Safety:** Dead-Man's Switch, Thermal & Battery Cutoffs, Standing Cap vs. Session Override contract, and Boot Recovery.

### C. Screenshot Annotator (`AnnotatorWindowController.swift`)
- Standard macOS transparent titlebar (`Litty`) above a dedicated `42 pt` HUD toolbar (`12 pt` margins: left `[V L A R D B T C] | [Undo Redo Delete]`, right `[W × H] [Save ⌘S] [Copy ↵]`) over an obsidian `#101115` `16 pt` studio dot-grid canvas with a crisp `1 px` specular capture frame, zoom (`⌘+`/`⌘-`/`⌘0`/pinch), and a **floating frosted contextual bottom property capsule** (Colors + `S M L XL` for stroke/text, `Blur | Solid` + blur strength for redaction, auto-hidden for Crop and empty Select). `↵` copies & closes with floating HUD toast; `Esc` safely discards without touching the clipboard.

### D. Physical Clean Mode Overlay (`CleanOverlayWindow.swift`)
- Pure `#000000` full-screen overlay with centered **Snap** mark that fills from bottom to top and emits a smooth center-to-edge radial white bloom (`startRadius: 0`) while holding `Esc` (`2.5s`) and fires a `.generic` haptic pulse on unlock, backed by a silent 5-minute tap-thread safety failsafe.
