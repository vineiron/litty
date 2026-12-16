## Summary

<!-- Describe the specific bug fixed or pre-discussed change. -->

## Related Issue / Discussion

<!-- Link the issue or discussion (required for anything beyond a small bug fix). -->

## Verification

- [ ] Read [`CONTRIBUTING.md`](CONTRIBUTING.md) (bug fix or pre-approved in Issues/Discussions)
- [ ] `swift test` passes with zero warnings
- [ ] `./scripts/bundle.sh prod` builds and passes `codesign --verify --deep --strict`
- [ ] Verified zero code comments in `Sources/` and `Tests/` (`grep -rnE '(^|[[:space:]])//|/\*' Sources Tests`)
- [ ] Zero third-party dependencies, zero SwiftUI, zero private frameworks
- [ ] Hardware Safety Contract preserved (dead-man's switch, thermal/battery ceilings, XPC compatibility)
- [ ] Updated `docs/design-system.md` & `docs/design-system/index.html` if UI changed
