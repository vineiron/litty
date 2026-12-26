<p align="center">
  <img src="Resources/litty-mark.svg" width="76" height="76" alt="Litty mark" />
</p>

<h1 align="center">Litty</h1>

<p align="center">
  Lightweight macOS menu bar utility for window tiling, screenshots, OCR, clean mode, battery limits, fan control, and lid-closed awake.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-111111" alt="MIT License" /></a>
</p>

<p align="center">
  <img src="docs/assets/hero.png" width="840" alt="Litty menu bar popover in idle and Lid-Closed Awake states" />
</p>

---

## What You Get

Everything lives in one Icon-Only menu bar app. Workspace tools need **no root privileges**; hardware controls use an **opt-in** `SMAppService` root helper.

| Module | Shortcut / Control | What it does |
| :--- | :--- | :--- |
| **Window Tiling** | `⌃⌥` + arrows / `↵` / `C` | Snap halves (`← → ↑ ↓`, repeat `←`/`→` to cycle `50% → 66% → 33%`), simultaneous or chained quarters (`↑← ↑→ ↓← ↓→`), center (`C`), fill/restore (`↵`), and move across displays (`⌃⌥⌘ ←/→`). |
| **Screenshot & Annotator** | `⌘⇧2` Area, `⌘⇧1` Screen | Retina capture into a fast studio editor (`V` Select, `L` Line, `A` Arrow, `R` Rect, `D` Draw, `B` Blur / Solid Redact, `T` Text, `C` Crop) with zoom, `↵` Copy & Close, `Esc` safe discard, `⌘S` Save & Close. |
| **Instant Vision OCR** | `⌃⌥⌘O` | Select any region on screen to run on-device Apple Vision OCR, copy text straight to clipboard, and verify via a floating text-preview toast. |
| **Physical Clean Mode** | Popover → **Clean Mode** | Pure-black overlay locking keyboard, media keys, and trackpad for wiping. Hold `Esc` for `2.5s` to unlock with radial bloom & haptic confirmation (silent 5-minute failsafe). |
| **Battery Charge Limit** *(opt-in)* | Draggable `60%–90%` notched slider | Standing cap persisted across launches with 5% sailing hysteresis, automatic MagSafe LED sync, and honest live wattage readout. |
| **Fan Speed Control** *(opt-in)* | `Auto \| Max` + slider (`0%` → Auto) | Live exact RPM and SoC temperature with hardware-clamped manual speed control and magnetic Auto return at `0%`. |
| **Lid-Closed Awake** *(opt-in)* | `1h / 2h / 4h / ∞` | Keep background workloads running with the lid closed, live countdown, ambient amber LED wash, full-amber menu bar icon, and surfaced safety cutoff notices. |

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

> [!WARNING]
> **Use hardware controls at your own risk.** Battery Charge Limit, Fan Speed Control, and Lid-Closed Awake write directly to AppleSMC registers and `pmset` sleep settings, which can behave differently across Mac models and macOS versions. All hardware features are strictly opt-in and provided **"AS IS", without warranty of any kind** under the [MIT License](LICENSE). The author and contributors accept no liability for hardware damage, overheating, battery wear, data loss, or system crashes.

Full privilege boundaries and XPC caller verification are documented in [`SECURITY.md`](SECURITY.md).

---

## Install

Requires **macOS 14.0+** (Apple Silicon; Intel untested).

### Build & Install Locally (Recommended, Full Features)

Requires **Swift 6.2+** (`xcode-select --install`; full Xcode is not required).

```bash
git clone https://github.com/vineiron/litty.git
cd litty
./scripts/install.sh
```

`./scripts/install.sh` builds a Release bundle, auto-detects any Keychain Code Signing certificate, cleanly quits any running Litty instance, installs to `/Applications/Litty.app`, and launches it.

**Updating later (preserves all macOS permissions and Hardware Helper when using the same certificate):**

```bash
git pull && ./scripts/install.sh
```

<details>
<summary><strong>Unlock Hardware Controls with a Free Local Code Signing Certificate (30s, No Paid Apple Account)</strong></summary>

<br/>

macOS requires a real Code Signing certificate (not ad-hoc `-`) to run `SMAppService` root daemons (`LittyHelper`). You can create a free local certificate in 30 seconds:

1. Open **Keychain Access** (`⌘Space` -> `Keychain Access`).
2. In the menu bar, choose **Keychain Access -> Certificate Assistant -> Create a Certificate...**
3. Enter a name (for example `Litty Local`), keep Identity Type as **Self Signed Root**, set Certificate Type to **Code Signing**, and click **Create**.
4. Run `./scripts/install.sh`. It automatically detects and signs with your new certificate, unlocking Battery Charge Limit, Fan Speed Control, and Lid-Closed Awake.

</details>

> **Development note:** For isolated local testing alongside your daily-driver `/Applications/Litty.app`, run `./scripts/bundle.sh dev` (`Litty Dev.app`). For Developer ID notarization, see [`scripts/notarize.sh`](scripts/notarize.sh).

### Prebuilt Release (Workspace Tools Only)

Download the latest `.dmg` or `.zip` from [GitHub Releases](https://github.com/vineiron/litty/releases/latest), drag `Litty.app` to `/Applications`, and clear the macOS quarantine attribute once (required for ad-hoc signed builds without Apple notarization):

```bash
xattr -cr /Applications/Litty.app
open /Applications/Litty.app
```

> **Note:** Prebuilt GitHub Releases are ad-hoc signed (`-`). All unprivileged Workspace tools (Window Tiling, Screenshot & Annotator, Vision OCR, Clean Mode) work immediately, while Hardware Controls require building locally above with a Keychain certificate. If you already built Litty locally with a Keychain certificate, upgrade with `git pull && ./scripts/install.sh` rather than overwriting with the ad-hoc DMG (switching signing identities resets macOS Accessibility/Screen Recording permissions and blocks `LittyHelper`).

---

## Docs & Contributing

- [`docs/architecture.md`](docs/architecture.md): process isolation, modules, and internals
- [`docs/design-system.md`](docs/design-system.md) / [`docs/design-system/index.html`](docs/design-system/index.html): tokens and interactive showcase
- [`SECURITY.md`](SECURITY.md): root-helper trust model and private vulnerability reporting
- [`CONTRIBUTING.md`](CONTRIBUTING.md): bug fixes and hardware reports welcome; discuss features first in [Discussions](https://github.com/vineiron/litty/discussions)
- [`CHANGELOG.md`](CHANGELOG.md): release history

---

## License & Branding

- **Code:** [MIT License](LICENSE).
- **Name & Mark:** The **Litty** name and custom **Snap** mark (`Resources/litty-mark.svg`, `Resources/AppIcon.icns`) are not covered by the MIT grant for third-party redistribution. If you fork and distribute your own build, use a distinct name and icon.
- **Disclaimer:** Litty and its opt-in hardware controls are provided **"AS IS", without warranty of any kind** under the MIT License. The author and contributors are not responsible for any hardware damage, system crashes, or data loss.
