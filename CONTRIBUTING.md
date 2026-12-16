# Contributing to Litty

Thank you for caring enough about Litty to read this before opening a PR.

Litty is intentionally small, opinionated, and fast. Like many focused open-source tools today, **our bottleneck is review and maintenance bandwidth, not code generation.** Please read this policy so nobody wastes time on a PR that cannot be merged.

---

## What We Welcome

- **Bug reports with clear repro steps:** especially macOS version quirks, multi-monitor edge cases, and Apple Silicon / Intel SMC behavior on untested Mac models.
- **Targeted bug fixes from daily users:** small, focused PRs that fix a specific broken behavior and include a unit test in `Tests/LittyCoreTests/` where applicable.
- **Hardware / SMC compatibility reports:** use the **Hardware Compatibility** issue form to report how Battery Charge Limit, Fan Control, and Lid-Closed Awake behave on your Mac model and macOS version.
- **Ideas & product feedback:** start a [GitHub Discussion](https://github.com/vineiron/litty/discussions) instead of opening a PR first.

## What We Close Without Merging

Unless discussed and explicitly approved in an Issue or Discussion beforehand, we will close unsolicited PRs that introduce:

- **Net-new modules or features** outside Litty's 6 core modules
- **UI/UX redesigns or visual overhauls**
- **Third-party dependencies** (SPM packages, CocoaPods, embedded frameworks)
- **SwiftUI views or Combine pipelines** (Litty is 100% Pure AppKit by design)
- **Large AI-generated refactors or drive-by rewrites** without a concrete bug and human verification on real macOS hardware

---

## Non-Negotiable Engineering Rules

If you submit a bug-fix PR, it must satisfy every rule below:

1. **Zero third-party dependencies & zero private frameworks.** Public Apple frameworks (`AppKit`, `IOKit`, `ScreenCaptureKit`, `Vision`, `CoreImage`, `Metal`, `ServiceManagement`, `Carbon`) only.
2. **100% Pure AppKit.** No SwiftUI runtime, no heavy abstractions.
3. **Code is ground truth (zero code comments).** Do not leave `//`, `///`, or `/* */` comments in `Sources/` or `Tests/` (other than `// swift-tools-version: 6.2` in `Package.swift`). Write clear, self-documenting code instead.
4. **Hardware Safety Contract is sacred.** Any change touching `LittyHelper`, `SMCController`, `SleepController`, or `SafetyWatchdog` must preserve:
   - Immediate override revert on quit
   - `10s` (Manual Fans) / `15s` (all overrides) dead-man's switch timeout
   - `≥ 95 °C` SoC thermal ceiling and `≤ 20%` unplugged / `≥ 42 °C` battery clamshell cutoffs
   - Channel-scoped `pmset` ownership isolation (never clobber another app's `pmset` state)
5. **Backwards-compatible XPC protocol.** Never break existing method signatures in `LittyHelperProtocol`; add new queries additively.
6. **1:1 Design System parity.** Any UI token or component change in `DesignSystem.swift` / `DashboardViewController.swift` must be mirrored in `docs/design-system.md` and `docs/design-system/index.html`.
7. **Conventional Commits.** Use `feat(scope):`, `fix(scope):`, `refactor(scope):`, `docs(scope):`, or `chore:` (lowercase after colon).

---

## Local Development Setup

Litty isolates **Dev** (`dev.litty.app.dev`) and **Prod** (`dev.litty.app`) channels so you can develop safely alongside your daily driver:

```bash
# Run unit tests (Swift Testing)
swift test

# Build Dev bundle (dist/Litty Dev.app)
./scripts/bundle.sh dev

# Build Release Prod bundle (dist/Litty.app)
./scripts/bundle.sh prod
```

To test the privileged `SMAppService` Hardware Helper locally, you need a Keychain Code Signing identity (`Apple Development`, `Developer ID Application`, or a self-signed local Code Signing certificate). `scripts/bundle.sh` auto-detects Keychain signing identities and falls back to ad-hoc `-` for unprivileged modules.

Before opening a PR, verify:

```bash
swift test
./scripts/bundle.sh prod
grep -rnE '(^|[[:space:]])//|/\*' Sources Tests || true
```
