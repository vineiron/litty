<p align="center">
  <img src="Resources/litty-mark.svg" width="84" height="84" alt="Litty mark" />
</p>

<h1 align="center">Litty</h1>

<p align="center">
  Raw, fast, lightweight macOS menu bar utility — pure AppKit + Swift 6 + thin C (<code>IOKit</code>).<br/>
  Zero SwiftUI runtime · Zero third-party dependencies · 0% idle CPU.
</p>

---

## Features (6 Modules in One ~1 MB Binary)

### Workspace Tools (100% Unprivileged)
- **Window Tiling** — `⌃⌥` halves (`← → ↑ ↓`), simultaneous or chained two-arrow quarters (`↑← ↑→ ↓← ↓→`), and `⌃⌥ ↵` fill/restore that preserves your original floating window size (with centered fallback for already-maximized windows).
- **Physical Clean Mode** — Locks keyboard, media keys, and trackpad behind a pure-black dust-check overlay. Hold `Esc` for 2.5s to unlock (or `⌘⌥⌃ Esc` for instant exit) — stays locked as long as you need with no surprise auto-timeout.
- **Screenshot, OCR & Fast Annotator** — Zero-Accessibility Carbon hotkeys (`⌘⇧2` Area, `⌘⇧1` Screen, `⌃⌥⌘O` Instant OCR). Area & Screen open a Metal-backed canvas with Select/Move/Resize (`V`), Line (`L`), Arrow (`A`), Rectangle (`R`), Freehand (`D`), adjustable Blur (`B`), undo/redo (`⌘Z` / `⇧⌘Z`), `Esc` to copy Retina PNG & close, and `⌘S` to save & close without touching the clipboard. `⌃⌥⌘O` runs on-device Apple Vision OCR (`VNRecognizeTextRequest`) on the Neural Engine and copies recognized text straight to your clipboard.

### MacBook Hardware Controls (Opt-In `SMAppService` Root Helper)
- **Battery Charge Limit** — Custom 60%–90% charge cap with 5% sailing hysteresis and automatic MagSafe LED sync (dynamically probes `CHTE` / `CH0B+CH0C` and degrades gracefully on gated Macs).
- **Fan Speed Control** — Live per-fan RPM & AppleSMC CPU/GPU thermal telemetry with Auto/Manual slider strictly clamped to probed hardware bounds (`F*Mn`–`F*Mx`).
- **Lid-Closed Keep-Awake** — Keep background workloads and AI agents running with the lid closed (`1h`, `2h`, `4h`, or `∞`) with mandatory backpack safety cutoffs and a full-amber menu bar icon indicator while active.

---

## Non-Negotiable Hardware Safety Contract

Litty follows one rule: **if you can't see Litty running, Litty isn't touching your Mac.**

- **Universal Dead-Man's Switch:** Quitting Litty immediately reverts all active overrides (Fans → Auto, Battery Limit → Normal charging + Auto LED, Lid-Closed Awake → `pmset disablesleep 0`). If `Litty.app` crashes or hangs, `LittyHelper` automatically reverts **all** overrides within 15s (10s for Manual Fans).
- **Thermal & Battery Ceilings:** Manual Fans revert to macOS Auto at `≥ 95 °C` SoC peak. Lid-Closed Keep-Awake automatically disables at `≤ 20%` battery (unplugged), `≥ 42 °C` battery temp, or `≥ 95 °C` SoC peak.
- **Hard Power-Cut Recovery:** AppleSMC fan/battery registers are volatile and reset on power loss. For `pmset disablesleep 1` (which macOS saves to disk), `LittyHelper` tracks a channel-scoped ownership marker and automatically restores normal sleep on next boot if a kernel panic or hard power-off occurred.
- **Lazy, Opt-In Permissions:** Zero permissions requested on launch. Accessibility is requested only for Window Tiling / Clean Mode, Screen Recording only for Screenshots, and the `SMAppService` root helper only if you explicitly click **Enable Helper** (secured by Mach XPC `setCodeSigningRequirement`).

---

## Requirements

- **macOS 14.0+** (Apple Silicon primary; Intel compatible)
- **Swift 6.0+** (Xcode Command Line Tools)

---

## Build from Source

Litty ships with isolated **Dev** (`dev.litty.app.dev`) and **Prod** (`dev.litty.app`) channels so you can develop safely alongside your daily driver:

```bash
# Run unit tests
swift test

# Build & sign Dev bundle (dist/Litty Dev.app)
./scripts/bundle.sh dev

# Build & sign Release Prod bundle (dist/Litty.app)
./scripts/bundle.sh prod

# Regenerate Resources/AppIcon.icns and Resources/litty-mark.svg
swift scripts/generate-icon.swift
```

> **Note on `SMAppService` Hardware Helper:** macOS requires a valid Code Signing identity (an `Apple Development`, `Developer ID Application`, or local Keychain Code Signing certificate) to register a privileged `SMAppService.daemon`. `scripts/bundle.sh` automatically detects your Keychain signing identity, or falls back to ad-hoc `-` for testing unprivileged modules.

For public Developer ID distribution & Apple Notarization, see [`scripts/notarize.sh`](scripts/notarize.sh).

---

## Architecture

- **`Sources/CLittyIOKit`** — Thin public-API C wrapper over `IOKit` (`AppleSMC`, `AppleSmartBattery`, `IOPMrootDomain`). Zero private frameworks.
- **`Sources/LittyCore`** — Pure, side-effect-free Swift 6 core (`SMCKeySchema`, `SafetyPolicy`, `BatteryChargePolicy`, `WindowGeometry`, `WindowRestoreState`, `ArrowChordMachine`, `CleanModeUnlockMachine`, `AnnotationDocument`, `LittyChannel`).
- **`Sources/LittyApp`** — 100% Pure AppKit menu bar app (`NSStatusItem`, `NSPopover`, Metal `CIContext` annotator, Carbon hotkeys, isolated `CGEventTap` thread).
- **`Sources/LittyHelper`** — Minimal opt-in `SMAppService.daemon` speaking strictly typed Mach XPC (`LittyHelperProtocol`) with zero arbitrary shell/SMC endpoints.

Full research notes, architecture decisions, and the interactive Design System ([`docs/design-system/index.html`](docs/design-system/index.html)) live in [`docs/`](docs/).

---

## Disclaimer & License

Litty is open-source software released under the [**MIT License**](LICENSE).

Hardware controls (SMC battery charge limiting, manual fan targets, and `pmset` sleep overrides) are strictly opt-in, best-effort features provided **"AS IS", WITHOUT WARRANTY OF ANY KIND**, as stated in the MIT License. While Litty includes multiple independent safety watchdogs, thermal ceilings, and automatic revert mechanisms, you use privileged hardware controls at your own discretion and responsibility.
