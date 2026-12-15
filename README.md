<p align="center">
  <img src="Resources/litty-mark.svg" width="84" height="84" alt="Litty mark" />
</p>

<h1 align="center">Litty</h1>

<p align="center">
  Raw, fast, lightweight macOS menu bar utility — pure AppKit + Swift 6 + thin C (<code>IOKit</code>).<br/>
  Zero SwiftUI runtime · Zero third-party dependencies · 0% idle CPU.
</p>

<p align="center">
  <a href="https://github.com/vineiron/litty/actions/workflows/ci.yml"><img src="https://github.com/vineiron/litty/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-111111" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.2%2B-111111" alt="Swift 6.2+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-111111" alt="MIT License" /></a>
</p>

---

## Why Litty

Most MacBook setups end up juggling 5–6 separate menu bar utilities for window snapping, screenshots, OCR, keyboard cleaning, battery limiting, fan control, and clamshell keep-awake — each running its own background daemon, Electron/SwiftUI runtime, and menu bar polling loop.

**Litty replaces all six with a single ~1 MB Pure AppKit binary** that stays Icon-Only at **0% idle CPU**, requests zero permissions on launch, and enforces a strict hardware dead-man's switch if you opt into root hardware controls.

---

## Features (6 Modules in One ~1 MB Binary)

### Workspace Tools (100% Unprivileged)
- **Window Tiling** — `⌃⌥` halves (`← → ↑ ↓`), simultaneous or chained two-arrow quarters (`↑← ↑→ ↓← ↓→`), and `⌃⌥ ↵` fill/restore that preserves your original floating window size (with a centered 75% fallback for already-maximized windows).
- **Physical Clean Mode** — Locks keyboard, media keys, and trackpad behind a pure-black dust-check overlay. Hold `Esc` for `2.5s` to unlock (backed by a silent 5-minute safety failsafe).
- **Screenshot, Vision OCR & Fast Annotator** — Zero-Accessibility Carbon hotkeys (`⌘⇧2` Area, `⌘⇧1` Screen, `⌃⌥⌘O` Instant OCR). Area & Screen open a Metal-backed canvas with Select/Move/Resize (`V`), Line (`L`), Arrow (`A`), Rectangle (`R`), Freehand (`D`), adjustable Blur (`B`), undo/redo (`⌘Z` / `⇧⌘Z` / `⌘Y`), `Esc` to copy Retina PNG & close, and `⌘S` to save & close without touching the clipboard. `⌃⌥⌘O` runs on-device Apple Vision OCR (`VNRecognizeTextRequest`) on the Neural Engine and copies recognized text straight to your clipboard.

### MacBook Hardware Controls (Opt-In `SMAppService` Root Helper)
- **Battery Charge Limit** — Custom `60%–90%` draggable cap with 5% sailing hysteresis and automatic MagSafe LED sync (dynamically probes `CHTE` / `CH0B+CH0C` and degrades gracefully on gated Macs).
- **Fan Speed Control** — Exact integer per-fan RPM & AppleSMC CPU/GPU thermal telemetry with recessed `Auto | Max` control and draggable slider strictly clamped to probed hardware bounds (`F*Mn`–`F*Mx`).
- **Lid-Closed Keep-Awake** — Keep background workloads and AI agents running with the lid closed (`1h`, `2h`, `4h`, or `∞`) with live remaining countdown, mandatory backpack safety cutoffs, and a full-amber menu bar icon while active.

---

## Non-Negotiable Hardware Safety Contract

Litty follows one rule: **if you can't see Litty running, Litty isn't touching your Mac.**

- **Universal Dead-Man's Switch:** Quitting Litty immediately reverts all active overrides (Fans → Auto `F*Md=0`, Battery Limit → Normal charging + Auto LED, Lid-Closed Awake → `pmset disablesleep 0`). If `Litty.app` crashes or hangs, `LittyHelper` automatically reverts Manual Fans within `10s` and **all** overrides within `15s`.
- **Thermal & Battery Ceilings:** Manual Fans revert to macOS Auto at `≥ 95 °C` SoC peak. Lid-Closed Keep-Awake automatically disables at `≤ 20%` battery (unplugged), `≥ 42 °C` battery temp, or `≥ 95 °C` SoC peak.
- **Hard Power-Cut Recovery:** AppleSMC fan/battery registers are volatile and reset on power loss. For `pmset disablesleep 1`, `LittyHelper` tracks a channel-scoped ownership marker and restores normal sleep on next boot after a kernel panic or hard power-off — without touching other apps' `pmset` overrides.
- **Lazy, Opt-In Permissions:** Zero permissions requested on launch. Accessibility is requested only for Window Tiling / Clean Mode, Screen Recording only for Screenshots, and the `SMAppService` root helper only if you explicitly click **Enable** (caller-verified via Mach XPC `setCodeSigningRequirement`).

See [`SECURITY.md`](SECURITY.md) for the full privilege boundary and threat model.

---

## Requirements

- **macOS 14.0+** (Apple Silicon primary; Intel compatible)
- **Swift 6.2+** (Xcode Command Line Tools)

---

## Build from Source

Litty ships with isolated **Dev** (`dev.litty.app.dev`) and **Prod** (`dev.litty.app`) channels so you can develop safely alongside your daily driver:

```bash
git clone https://github.com/vineiron/litty.git
cd litty

# Run unit tests
swift test

# Build & sign Dev bundle (dist/Litty Dev.app)
./scripts/bundle.sh dev

# Build & sign Release Prod bundle (dist/Litty.app)
./scripts/bundle.sh prod

# Launch
open "dist/Litty.app"
```

> **Note on `SMAppService` Hardware Helper:** macOS requires a valid Code Signing identity (`Apple Development`, `Developer ID Application`, or a local Keychain Code Signing certificate) to register a privileged `SMAppService.daemon`. `scripts/bundle.sh` automatically detects your Keychain signing identity, or falls back to ad-hoc `-` for testing unprivileged modules.

To regenerate `Resources/AppIcon.icns` and `Resources/litty-mark.svg`, run `swift scripts/generate-icon.swift`. For public Developer ID distribution & Apple Notarization, see [`scripts/notarize.sh`](scripts/notarize.sh).

---

## Documentation & Contributing

- **Architecture:** [`docs/architecture.md`](docs/architecture.md)
- **Design System (v3.0):** [`docs/design-system.md`](docs/design-system.md) · Interactive HTML showcase: [`docs/design-system/index.html`](docs/design-system/index.html)
- **Security & Trust Model:** [`SECURITY.md`](SECURITY.md)
- **Changelog:** [`CHANGELOG.md`](CHANGELOG.md)
- **Contributing:** Read [`CONTRIBUTING.md`](CONTRIBUTING.md) before opening a PR (bug fixes & hardware reports welcome; new features and UI changes start in [Discussions](https://github.com/vineiron/litty/discussions)).

---

## License, Branding & Disclaimer

- **Source Code:** Released under the [**MIT License**](LICENSE).
- **Name & Branding:** The **Litty** name and custom **I-1** gauge mark (`Resources/litty-mark.svg`, `Resources/AppIcon.icns`) are not covered by the MIT grant for third-party redistribution. If you fork and distribute your own build, please give it a distinct name and icon.
- **Hardware Disclaimer:** Hardware controls (SMC battery charge limiting, manual fan targets, and `pmset` sleep overrides) are strictly opt-in, best-effort features provided **"AS IS", WITHOUT WARRANTY OF ANY KIND**, as stated in the MIT License. While Litty includes multiple independent safety watchdogs, thermal ceilings, and automatic revert mechanisms, you use privileged hardware controls at your own discretion and responsibility.
