# Litty System Architecture

> **License:** MIT  
> **Platform:** macOS 14.0+ (Sonoma and later), Apple Silicon primary (`arm64`), Intel untested  
> **Stack:** Swift 6.2+, Thin C (`IOKit`), 100% Pure AppKit (zero SwiftUI runtime), zero third-party dependencies, SwiftPM + `scripts/bundle.sh`

---

## 1. High-Level Process Isolation

Litty is split into **two strictly isolated processes** and **four SwiftPM targets**:

- **Process 1: `Litty` (Unprivileged Menu Bar App, Pure AppKit):** Owns all UI (`NSStatusItem`, `NSPopover`, Settings, Overlays, Annotator Canvas), unprivileged hardware telemetry reading, Window Tiling, Physical Clean Mode, and Screenshot / Vision OCR / Fast Annotator. Targets ~15-22 MB idle RAM and **0% idle CPU** (Icon-Only menu bar with zero closed-popover polling).
- **Process 2: `LittyHelper` (Opt-In Privileged `SMAppService.daemon`):** Minimal headless root binary embedded at `Contents/Resources/LittyHelper`. Registered **only** if the user explicitly opts into hardware controls (Battery Charge Limit, Fan Speed Control, Lid-Closed Keep-Awake). Enforces independent hardware safety watchdogs outside the UI process.

```mermaid
flowchart TB
    subgraph UserSpace["Litty.app (Unprivileged, Pure AppKit, MainActor UI)"]
        Shell["MenuBarController + DashboardViewController"]
        Settings["SettingsWindowController"]
        Perms["PermissionManager (Lazy TCC + SMAppService)"]
        CarbonHK["CarbonHotkeyEngine (RegisterEventHotKey, Zero AX)"]
        TapEngine["InputTapEngine (Dedicated-Thread CGEventTap)"]
        Telemetry["HardwareTelemetryReader (Unprivileged IOKit / AppleSMC)"]

        subgraph Modules["Static Concrete Modules (Zero Cost When Off)"]
            M1["WindowTilingModule (AXUIElement)"]
            M2["CleanModeModule (Overlay + Lock Mask)"]
            M3["ScreenshotModule (ScreenCaptureKit + Metal CIContext + Vision OCR)"]
            M4["HardwareControlModule (Battery Limit, Fan Control, Lid-Closed Awake)"]
        end

        XPCClient["HelperXPCClient (NSXPCConnection + nonisolated XPCBridge)"]
    end

    subgraph RootSpace["LittyHelper (Opt-In SMAppService.daemon, Root)"]
        XPCServer["HelperServer (NSXPCListener + setCodeSigningRequirement)"]
        Watchdog["SafetyWatchdog (95C Fan Ceiling, 42C/20% Clamshell Cutoff, 10s/15s Heartbeat)"]
        SMCDriver["SMCController (Dynamic CHTE/CH0B+CH0C, ACLC LED, F*Md/F*Tg)"]
        PmsetDriver["SleepController (/usr/bin/pmset disablesleep + ownership marker)"]
    end

    Shell --> Modules
    Settings --> Modules
    Perms --> Modules
    CarbonHK -->|"Global Capture & OCR Hotkeys"| M3
    TapEngine -->|"Ctrl+Opt Arrow Chording"| M1
    TapEngine -->|"Input Lock + 2.5s Hold Esc"| M2
    Telemetry --> Shell
    Telemetry --> M4
    M4 --> XPCClient
    XPCClient <-->|"Code-Signature-Verified Mach XPC"| XPCServer
    XPCServer --> Watchdog
    Watchdog --> SMCDriver
    Watchdog --> PmsetDriver
```

---

## 2. Repository & SwiftPM Layout

```text
litty/
├── Package.swift
├── LICENSE
├── README.md
├── CONTRIBUTING.md
├── SECURITY.md
├── CHANGELOG.md
├── .github/
│   ├── workflows/
│   │   ├── ci.yml                      # swift test, release build, bundle verification
│   │   └── release.yml                 # Tag release (.dmg / .zip + optional Developer ID notarization)
│   ├── ISSUE_TEMPLATE/
│   │   ├── bug_report.yml
│   │   ├── hardware_compatibility.yml
│   │   └── config.yml
│   └── PULL_REQUEST_TEMPLATE.md
├── docs/
│   ├── architecture.md                 # System architecture (this file)
│   └── design-system/
│       └── index.html                  # Interactive zero-dependency HTML Design System showcase
├── docs/design-system.md               # Design System v3.1 specification
├── scripts/
│   ├── bundle.sh                       # swift build -> Litty.app / Litty Dev.app + inside-out codesign
│   ├── generate-icon.swift             # Programmatic Snap mark vector SVG + AppIcon.icns generator
│   └── notarize.sh                     # Developer ID sign, Apple notarytool, staple, DMG packaging
├── Resources/
│   ├── AppIcon.icns
│   ├── litty-mark.svg
│   ├── Info.plist                      # Prod bundle (dev.litty.app, LSUIElement = true)
│   ├── Info.dev.plist                  # Isolated Dev bundle (dev.litty.app.dev)
│   ├── Litty.entitlements
│   ├── LittyHelper.entitlements
│   ├── dev.litty.helper.plist          # Prod SMAppService LaunchDaemon plist
│   └── dev.litty.helper.dev.plist      # Isolated Dev SMAppService LaunchDaemon plist
├── Sources/
│   ├── CLittyIOKit/                    # Thin public-API C wrapper over IOKit (zero private frameworks)
│   │   ├── include/
│   │   │   ├── litty_smc.h
│   │   │   └── litty_power.h
│   │   ├── litty_smc.c
│   │   └── litty_power.c
│   ├── LittyCore/                      # Pure nonisolated Swift 6 library (unit-tested)
│   │   ├── Annotator/
│   │   │   ├── AnnotationModels.swift
│   │   │   ├── AnnotationDocument.swift
│   │   │   └── AnnotationRenderer.swift
│   │   ├── Hardware/
│   │   │   ├── HardwareModels.swift
│   │   │   ├── HardwareTelemetryReader.swift
│   │   │   ├── SMCKeySchema.swift
│   │   │   ├── BatteryChargePolicy.swift
│   │   │   └── SafetyPolicy.swift
│   │   ├── Input/
│   │   │   ├── ArrowChordMachine.swift
│   │   │   └── CleanModeUnlockMachine.swift
│   │   ├── Windowing/
│   │   │   ├── WindowAction.swift
│   │   │   ├── WindowGeometry.swift
│   │   │   └── WindowRestoreState.swift
│   │   ├── Updates/
│   │   │   ├── ReleaseVersion.swift
│   │   │   └── UpdateNotice.swift
│   │   └── XPC/
│   │       └── LittyHelperProtocol.swift
│   ├── LittyHelper/                    # Headless root executable (Contents/Resources/LittyHelper)
│   │   ├── main.swift
│   │   ├── HelperServer.swift
│   │   ├── SafetyWatchdog.swift
│   │   ├── SMCController.swift
│   │   └── SleepController.swift
│   └── LittyApp/                       # MainActor-by-default Pure AppKit menu bar app
│       ├── App/
│       │   ├── main.swift
│       │   ├── AppCoordinator.swift
│       │   ├── AppConfig.swift
│       │   └── PermissionManager.swift
│       ├── UI/
│       │   ├── DesignSystem.swift
│       │   ├── HelperOptInWindowController.swift
│       │   ├── MenuBarController.swift
│       │   ├── DashboardViewController.swift
│       │   └── SettingsWindowController.swift
│       ├── Services/
│       │   ├── CarbonHotkeyEngine.swift
│       │   ├── InputTapEngine.swift
│       │   ├── HelperXPCClient.swift
│       │   └── UpdateChecker.swift
│       └── Modules/
│           ├── WindowTiling/
│           │   ├── WindowTilingModule.swift
│           │   └── AXWindowController.swift
│           ├── CleanMode/
│           │   ├── CleanModeModule.swift
│           │   └── CleanOverlayWindow.swift
│           ├── Screenshot/
│           │   ├── ScreenshotModule.swift
│           │   ├── ScreenCaptureService.swift
│           │   ├── RegionOverlayWindow.swift
│           │   ├── AnnotatorWindowController.swift
│           │   ├── AnnotatorCanvasView.swift
│           │   ├── ClipboardExporter.swift
│           │   └── TextOCRService.swift
│           └── Hardware/
│               └── HardwareControlModule.swift
└── Tests/
    └── LittyCoreTests/                 # Swift Testing (@Test + #expect)
        ├── AnnotationDocumentTests.swift
        ├── ArrowChordMachineTests.swift
        ├── BatteryChargePolicyTests.swift
        ├── CleanModeUnlockMachineTests.swift
        ├── ReleaseVersionTests.swift
        ├── SMCKeySchemaTests.swift
        ├── SafetyPolicyTests.swift
        ├── UpdateNoticeTests.swift
        └── WindowGeometryTests.swift
```

---

## 3. Core Subsystems & Invariants

### 3.1 Lazy Lifecycle & 0% Idle CPU
- **Icon-Only Menu Bar:** No background text polling. When the popover is closed and no hardware override is active, Litty runs zero timers and uses 0% idle CPU.
- **Update Checks (`UpdateChecker`, `UpdateNotice`):** With `Check Updates Daily` on, Litty checks GitHub at most once per 24 hours after a successful check, and only on launch, popover open, turning the switch on, or system wake. Wake schedules a single delayed check (`10s`, so the network can reconnect); there is no repeating timer or polling. The available and seen versions are saved, so an unseen update keeps its menu bar dot across restarts and a seen one stays quiet.
- **Popover Telemetry Polling:** Polls hardware telemetry at `1.5s` cadence **only while `NSPopover` is open**; stops immediately on `popoverDidClose`.
- **Active-Space Discipline:** Settings, Hardware Helper opt-in, and Annotator windows use `[.moveToActiveSpace, .fullScreenAuxiliary]` and center on the active screen without forcing Desktop Space switches.
- **Deterministic Memory Cleanup:** Closing the Annotator releases all `CGImage`/`CIImage` buffers and calls `CIContext.clearCaches()`.

### 3.2 Split Input Layer: Carbon Hotkeys + Dedicated-Thread `CGEventTap`
- **Zero-Accessibility Capture Hotkeys (`CarbonHotkeyEngine`):** `⌘⇧2` (Area), `⌘⇧1` (Screen), and `⌃⌥⌘O` (Vision OCR) use Carbon `RegisterEventHotKey`, requiring zero Accessibility permissions. Turning **Capture** off in the popover unregisters all three hotkeys and disables the capture tiles.
- **Isolated `CGEventTap` Thread (`InputTapEngine`):** Active only when Window Tiling or Clean Mode is enabled. Every `start()` creates an isolated session with its own `CFMachPort`, `CFRunLoop`, and exit semaphore (`stop()` waits for clean thread exit so zombie taps cannot linger). Clean Mode uses an explicit user-input event mask (never `~0`) and enforces its 2.5s `Esc` unlock + silent 5-minute safety deadline directly on the tap thread.

### 3.3 Window Tiling (`AXWindowController`)
- Computes halves (`⌃⌥ ← → ↑ ↓`, repeated `← / →` cycles `50% → 66% → 33%`), simultaneous or chained two-arrow quarters (`↑← ↑→ ↓← ↓→`), center (`⌃⌥ C`), fill/restore (`⌃⌥ ↵`), and cross-display moves (`⌃⌥⌘ ← →`) in pure `WindowGeometry`.
- Preserves the original floating frame across directional snaps (`WindowRestoreState`), with a centered 75% floating fallback when un-filling a window that opened already maximized.
- Temporarily disables `AXEnhancedUserInterface` via `defer` and applies a two-pass position → size → position write to prevent Electron/Chrome/multi-monitor clamping glitches.

### 3.4 Physical Clean Mode (`CleanModeModule`)
- Covers every connected display with a borderless `#000000` `CleanOverlayWindow` at `.screenSaver` level and hides the cursor.
- Swallows keyboard, media/brightness (`CGEventType(14)`), and trackpad/mouse events.
- Unlocks by holding `Esc` alone for `2.5s` with the Snap mark filling from bottom to top, backed by a silent 5-minute safety failsafe on the tap thread.

### 3.5 Screenshot, Vision OCR & Fast Annotator (`ScreenshotModule`)
- **Capture (`ScreenCaptureService`):** Uses `SCScreenshotManager` at native Retina scale; Area capture freezes all connected displays first so menus and hover states stay crisp.
- **Instant OCR (`TextOCRService`):** `⌃⌥⌘O` freezes for region selection, runs on-device `VNRecognizeTextRequest` (accurate level + language correction) on the Neural Engine, copies recognized text directly to `NSPasteboard`, and flashes a floating HUD toast with a snippet preview.
- **Two-Layer Hybrid Canvas (`AnnotatorCanvasView` & `AnnotatorWindowController`):** Standard macOS titlebar above a dedicated `42 pt` HUD toolbar and a floating bottom contextual property capsule over an obsidian `16 pt` dot-grid canvas. Metal-backed `CIContext` caches blur/redact regions while CoreGraphics renders crisp vectors (`Select/Move/Resize`, `Line`, `Arrow`, `Rectangle`, `Freehand`, `Text`, `Blur / Solid Redact`, `Crop`) from immutable value-type `AnnotationDocument` snapshots. Opens on `Select (V)`; single-placement tools auto-return to `Select` after committing, while `Freehand` and `Blur / Solid Redact` stay active for multi-stroke work.
- **Fast Exit & Export:** `↵` (Return) / `Copy` flattens Retina PNG to clipboard and closes (with a floating confirmation toast); `Esc` discards safely without overwriting the clipboard; `⌘C` copies and stays open; `⌘S` saves to disk and closes.

### 3.6 Privileged Hardware Core (`LittyHelper`)
- **Isolated Dev & Prod Channels (`LittyChannel`):** `dev.litty.app` + `dev.litty.helper` vs `dev.litty.app.dev` + `dev.litty.helper.dev` use isolated Mach services, UserDefaults suites, and `pmset` ownership markers.
- **XPC Security & Isolation:** `HelperServer` enforces `setCodeSigningRequirement` matching the exact main bundle ID and signing authority. `HelperXPCClient` wraps `NSXPCConnection` error and invalidation handlers inside a `nonisolated` `XPCBridge` so Swift 6.2's `@MainActor` default isolation never traps on background XPC queues.
- **Hardware Watchdogs (`SafetyWatchdog`):**
  - **Dead-Man's Switch:** All overrides revert immediately on app quit, within `10s` (Manual Fans) / `15s` (all overrides) if `Litty.app` crashes or hangs.
  - **Fans (`SMCController`):** Clamps RPM to probed `[F*Mn, F*Mx]`, writes `F*Md = 0` on Auto to return full control to `thermalmonitord`, and forces Auto at `≥ 95 °C` SoC peak.
  - **Battery (`SMCController`):** Dynamically probes `CHTE` → `CH0B+CH0C` → read-only native fallback, enforces 5% sailing hysteresis, and syncs MagSafe LED (`ACLC`).
  - **Lid-Closed Awake (`SleepController`):** Manages `/usr/bin/pmset -a disablesleep 1/0` with a channel-scoped marker file so unexpected power loss restores normal sleep on next boot without touching third-party `pmset` overrides; auto-disables at `≤ 20%` unplugged, `≥ 42 °C` battery temp, or `≥ 95 °C` SoC peak.
