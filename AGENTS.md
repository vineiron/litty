# AGENTS.md

Instructions for coding agents working in the Litty repository.

## Commands

Run from repository root:

```bash
swift test                                        # Run all Swift Testing unit tests
./scripts/bundle.sh dev                           # Build isolated Dev bundle -> dist/Litty Dev.app
./scripts/bundle.sh prod                          # Build Release bundle -> dist/Litty.app
codesign --verify --deep --strict dist/Litty.app  # Verify bundle code signature
grep -rnE '(^|[[:space:]])//|/\*' Sources Tests   # Must exit 1 (zero code comments in Sources/ & Tests/)
```

## Git & Release Workflow

- **Never commit or push directly to `main`.** Always create a scoped branch (`fix/<slug>`, `feat/<slug>`, `docs/<slug>`, `chore/<slug>`) from up-to-date `main`.
- **Always ship changes through a Pull Request** targeting `main` using `.github/PULL_REQUEST_TEMPLATE.md` and wait for `Build, Test & Bundle (macOS)` CI to pass before merging.
- **Releases:** Only tag and push `vX.Y.Z` after the version-bump PR (`Resources/Info.plist`, `Resources/Info.dev.plist`, `Sources/LittyHelper/HelperServer.swift`, `CHANGELOG.md`) is merged into `main`. Tagging triggers `.github/workflows/release.yml`.
- **Commit messages & PR titles:** Outcome-focused Conventional Commits (`fix(scope):`, `feat(scope):`, `perf(scope):`, `refactor(scope):`, `docs(scope):`, `test(scope):`, `chore(scope):`), lowercase after the colon.

## PR Description Format

Write concise, evidence-first PR descriptions (no boilerplate checkbox lists):

- **Opening (`## Problem` / `## Solution`, or 1-2 crisp prose paragraphs):** State the exact root cause, what changed, what intentionally stayed unchanged, and any safety or scope limits (`Fixes #...` at the top if applicable). Include a `| Before | After |` table with screenshots for UI changes (or a short clip for motion).
- **`## Verification`:** Give concrete proof: before -> after repro or measurements, exact checks run with test counts (`swift test`, `./scripts/bundle.sh prod`, `codesign --verify`, zero-comment check), `Tests kept:` listing added regression tests, and an explicit note of anything **not** verified (e.g., untested Mac models or signing modes).
- **Attribution footer:** End AI-assisted PRs with a plain one-line footer (e.g., `Created with Gemini 4 Neon in Antigravity.`).

## Dev / Prod Isolation

- **Do not overwrite or kill `/Applications/Litty.app`** unless the user explicitly asks to install/replace their production app.
- Use `./scripts/bundle.sh dev` (`dev.litty.app.dev` + `dev.litty.helper.dev`) for local testing alongside a daily-driver production install.

## Architecture Map

- `Sources/CLittyIOKit/`: Thin C IOKit/AppleSMC/AppleSmartBattery bridge.
- `Sources/LittyCore/`: Pure, testable value types, safety policies, geometry, annotator model/renderer, XPC protocol, and helper availability logic. Add new unit tests in `Tests/LittyCoreTests/`.
- `Sources/LittyHelper/`: Opt-in privileged `SMAppService.daemon` binary (`Contents/Resources/LittyHelper`) enforcing hardware safety watchdogs.
- `Sources/LittyApp/`: 100% Pure AppKit menu bar app (Swift 6.2, `@MainActor` default isolation).

## Non-Negotiable Rules

1. **Zero third-party dependencies, zero SwiftUI, zero private frameworks.** Public Apple frameworks only.
2. **Zero code comments in `Sources/` and `Tests/`** (CI fails if `//` or `/*` appears; `// swift-tools-version: 6.2` in `Package.swift` is the only exception). Keep code self-documenting.
3. **Zero em-dashes or middots in docs and release notes** (`README.md`, `CHANGELOG.md`, `docs/`).
4. **Hardware Safety Contract is sacred:** Preserve immediate revert on quit, `10s` Manual Fan / `15s` universal dead-man's switch, `>= 95 C` SoC ceiling, `<= 20%` unplugged and `>= 42 C` battery cutoffs, and channel-scoped `pmset` ownership markers.
5. **Backwards-compatible XPC:** Never break existing `LittyHelperProtocol` signatures; add methods additively.
6. **Honest hardware state:** Never keep hardware override controls optimistically ON if `LittyHelper` is unreachable, ad-hoc blocked, or times out.
7. **Design System parity:** Mirror any UI token or component change in `docs/design-system.md` and `docs/design-system/index.html`.
8. **Swift Testing by default:** Write new tests with `@Test` and `#expect` in `Tests/LittyCoreTests/`.

## Before Opening a PR

- Run `swift test` and confirm zero warnings and zero failures.
- Run the zero-comment check (`grep -rnE '(^|[[:space:]])//|/\*' Sources Tests`).
- Run `./scripts/bundle.sh prod` and `codesign --verify --deep --strict dist/Litty.app` when touching Swift/C/Resources, then clean `dist/`.
