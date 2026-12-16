<p align="center">
  <img src="Resources/litty-mark.svg" width="76" height="76" alt="Litty mark" />
</p>

<h1 align="center">Litty</h1>

<p align="center">
  Lightweight macOS menu bar utility in pure AppKit, Swift 6, and thin C (<code>IOKit</code>).<br/>
  Zero SwiftUI · Zero third-party dependencies · 1.9 MB <code>.app</code> · 0% idle CPU.
</p>

<p align="center">
  <a href="https://github.com/vineiron/litty/actions/workflows/ci.yml"><img src="https://github.com/vineiron/litty/actions/workflows/ci.yml/badge.svg" alt="CI" /></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-111111" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.2%2B-111111" alt="Swift 6.2+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-111111" alt="MIT License" /></a>
</p>

<p align="center">
  <img src="docs/assets/hero.png" width="840" alt="Litty menu bar popover in idle and Lid-Closed Awake states" />
</p>

---

## What You Get

Six utilities in one Icon-Only menu bar app. Workspace tools need **no root privileges**; hardware controls use an **opt-in** `SMAppService` root helper.

| Module | Shortcut / Control | What it does |
| :--- | :--- | :--- |
| **Window Tiling** | `⌃⌥` + arrows / `↵` | Snap halves (`← → ↑ ↓`), simultaneous or chained quarters (`↑← ↑→ ↓← ↓→`), and fill/restore preserving your original window frame. |
| **Screenshot & Annotator** | `⌘⇧2` Area · `⌘⇧1` Screen | Retina capture into a fast dark editor (`V` Select, `L` Line, `A` Arrow, `R` Rect, `D` Draw, `B` Blur). `Esc` copies PNG & closes; `⌘S` saves & closes. |
| **Instant Vision OCR** | `⌃⌥⌘O` | Select any region on screen to run on-device Apple Vision OCR and copy text straight to clipboard. |
| **Physical Clean Mode** | Popover → **Start** | Pure-black overlay locking keyboard, media keys, and trackpad for wiping. Hold `Esc` for `2.5s` to unlock (silent 5-minute failsafe). |
| **Battery Charge Limit** *(opt-in)* | Draggable `60%–90%` slider | Caps charging with 5% sailing hysteresis and automatic MagSafe LED sync. |
| **Fan Control & Lid-Closed Awake** *(opt-in)* | `Auto \| Max` + slider · `1h / 2h / 4h / ∞` | Live exact RPM & SoC temperature, hardware-clamped manual fan control, and timed clamshell keep-awake with amber menu bar indicator. |

<details>
<summary><strong>Preview: Popover Demo & Fast Annotator</strong></summary>

<br/>

<p align="center">
  <img src="docs/assets/popover-demo.gif" width="380" alt="Litty popover interactive demo" />
</p>

<p align="center">
  <img src="docs/assets/annotator.png" width="820" alt="Litty screenshot annotator with blur, arrow, and rectangle tools" />
</p>

</details>

---

## Hardware Safety

If you can't see Litty running, Litty isn't touching your Mac.

- **Dead-Man's Switch:** Quitting Litty immediately reverts every override (Fans → macOS Auto, Battery → Normal charging + Auto LED, Lid-Closed Awake → normal sleep). If `Litty.app` crashes or hangs, `LittyHelper` reverts Manual Fans within `10s` and all overrides within `15s`.
- **Thermal & Battery Ceilings:** Manual Fans auto-revert at `≥ 95 °C` SoC peak. Lid-Closed Awake auto-disables at `≤ 20%` unplugged, `≥ 42 °C` battery temp, or `≥ 95 °C` SoC peak.
- **Power-Loss Recovery:** SMC fan/battery state is volatile; for `pmset disablesleep`, `LittyHelper` tracks a channel-scoped marker and restores normal sleep on next boot without touching third-party `pmset` overrides.
- **Lazy, Opt-In Permissions:** Zero permission prompts on launch. Capture hotkeys use Carbon (`RegisterEventHotKey`) and require no Accessibility permission.

Full privilege boundaries and XPC caller verification are documented in [`SECURITY.md`](SECURITY.md).

---

## Build from Source

Requires **macOS 14.0+** (Apple Silicon; Intel untested) and **Swift 6.2+** (Xcode Command Line Tools).

```bash
git clone https://github.com/vineiron/litty.git
cd litty

swift test                # Run unit tests
./scripts/bundle.sh prod  # Build Release bundle -> dist/Litty.app (1.9 MB)
./scripts/bundle.sh dev   # Build isolated Dev bundle -> dist/Litty Dev.app
open "dist/Litty.app"
```

> **Signing note:** Unprivileged modules work with ad-hoc signing (`-`). Registering the opt-in `SMAppService` Hardware Helper requires a Keychain Code Signing identity (`Apple Development`, `Developer ID Application`, or a local Code Signing certificate), which `scripts/bundle.sh` auto-detects. For Developer ID notarization, see [`scripts/notarize.sh`](scripts/notarize.sh).

---

## Docs & Contributing

- [`docs/architecture.md`](docs/architecture.md) — process isolation, modules, and internals
- [`docs/design-system.md`](docs/design-system.md) · [`docs/design-system/index.html`](docs/design-system/index.html) — tokens & interactive showcase
- [`SECURITY.md`](SECURITY.md) — root-helper trust model & private vulnerability reporting
- [`CONTRIBUTING.md`](CONTRIBUTING.md) — bug fixes & hardware reports welcome; discuss features first in [Discussions](https://github.com/vineiron/litty/discussions)
- [`CHANGELOG.md`](CHANGELOG.md) — release history

---

## License & Branding

- **Code:** [MIT License](LICENSE).
- **Name & Mark:** The **Litty** name and custom **I-1** mark (`Resources/litty-mark.svg`, `Resources/AppIcon.icns`) are not covered by the MIT grant for third-party redistribution. If you fork and distribute your own build, use a distinct name and icon.
- **Disclaimer:** Opt-in hardware controls are provided **"AS IS", WITHOUT WARRANTY OF ANY KIND** under the MIT License.
