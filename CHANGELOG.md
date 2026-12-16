# Changelog

All notable changes to Litty are documented in this file.

## [0.1.0] (Initial Open-Source Release)

### Workspace Tools (100% Unprivileged)
- **Window Tiling:** `⌃⌥` halves (`← → ↑ ↓`), simultaneous or chained two-arrow quarters (`↑← ↑→ ↓← ↓→`), and `⌃⌥ ↵` fill/restore preserving the original floating window frame (with centered 75% fallback for already-maximized windows).
- **Physical Clean Mode:** Pure `#000000` multi-monitor overlay locking keyboard, media/brightness keys, and trackpad. Hold `Esc` for `2.5s` to unlock, backed by a silent 5-minute tap-thread failsafe.
- **Screenshot, Vision OCR & Fast Annotator:** Zero-Accessibility Carbon hotkeys (`⌘⇧2` Area, `⌘⇧1` Screen, `⌃⌥⌘O` on-device Apple Vision OCR straight to clipboard). Metal-backed hybrid canvas with Select/Move/Resize (`V`), Line (`L`), Arrow (`A`), Rectangle (`R`), Freehand (`D`), adjustable Blur (`B`), undo/redo (`⌘Z` / `⇧⌘Z` / `⌘Y`), `Esc` to copy Retina PNG & close, and `⌘S` to save & close without touching the clipboard.

### MacBook Hardware Controls (Opt-In `SMAppService` Root Helper)
- **Battery Charge Limit:** Custom `60%–90%` draggable cap with 5% sailing hysteresis, dynamic `CHTE` / `CH0B+CH0C` probing, graceful read-only fallback, and `ACLC` MagSafe LED sync.
- **Fan Speed Control:** Exact integer per-fan RPM + SoC peak temperature, recessed `Auto | Max` segmented control, draggable slider clamped to `[F*Mn, F*Mx]`, and `F*Md = 0` restore for true macOS `thermalmonitord` Auto control.
- **Lid-Closed Keep-Awake:** `1h`, `2h`, `4h`, or `∞` sessions with live remaining countdown, full-amber menu bar icon indicator, automatic heartbeat expiry sync, and mandatory backpack thermal/battery cutoffs.
- **Universal Safety Contract:** Immediate revert on quit, `10s`/`15s` dead-man's switch on app crash, `≥ 95 °C` thermal ceiling, and channel-scoped hard-power-cut `pmset` recovery.

### Design System & Architecture
- **100% Pure AppKit + Swift 6.2 + Thin C (`IOKit`):** Zero third-party dependencies, zero SwiftUI runtime, Icon-Only menu bar with 0% idle CPU.
- **Design System v3.0:** Frameless `328 pt` popover, custom `28 × 16 pt` monochrome switches, Force Touch trackpad haptics, active-Space-aware Settings & Annotator windows, isolated Dev/Prod bundle channels, and interactive HTML design showcase (`docs/design-system/index.html`).
