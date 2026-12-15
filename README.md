# Litty

> Raw, fast, lightweight, open-source macOS hardware & workflow utility — built in pure Swift 6 + AppKit + C/IOKit.

## Philosophy
- **Official Apple Policy Compliant** — Zero private frameworks, zero SIP bypasses, zero TCC tampering, clean Hardened Runtime & Developer ID notarization ready.
- **Raw & Light** — 100% Pure AppKit UI (zero Electron, zero WebViews, zero SwiftUI runtime overhead), zero third-party dependencies, ~0% idle CPU.
- **Lazy Permissions** — Every module requests its macOS permission only when enabled/used.
- **Hardware Safety First** — Hard thermal & battery cutoffs and crash-safe auto-revert watchdogs.

## Planned Modules
- **M0 (Done):** Menu bar shell (`NSStatusItem` + `NSPopover`) + unprivileged live telemetry (Battery %, health, watts, battery/SoC temps, Fan RPMs, Clamshell/Sleep state) + lazy Permission Manager
- **M1 (Done):** Window Tiling (`Ctrl+Opt` halves, simultaneous/chained quarters, `Enter` fill/restore)
- **M2 (Done):** Physical Clean Mode (lock keyboard, media keys, trackpad + pure-black dust-check overlay + hold `Esc` 2.5s to unlock)
- **M3 (Done):** Screenshot & Fast Annotator (zero-Accessibility Carbon hotkeys, `ScreenCaptureKit` freeze overlay, Metal blur + Line/Arrow/Draw, `Esc` Retina PNG clipboard copy, `Cmd+S` save)
- **M4 (Done):** Opt-In Privileged Hardware Core (`LittyHelper` via `SMAppService` + signed XPC + `SafetyWatchdog`) — Lid-Closed Keep-Awake, Fan Control, Battery Charge Limit

## Build & Run

```bash
# Run unit tests (Swift Testing)
swift test

# Build Development channel (dist/Litty Dev.app — isolated bundle ID, prefs & helper)
./scripts/bundle.sh dev
open "dist/Litty Dev.app"

# Build Production release (dist/Litty.app — optimized release build)
./scripts/bundle.sh prod
open dist/Litty.app
```

## Documentation
- [System Architecture (v2 Final)](docs/architecture.md)
- [Research & Live Hardware Probe](docs/research/)

## License
MIT — see [LICENSE](LICENSE).
