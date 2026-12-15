# Litty — System Architecture & Design *(v2 — Final)*

> **Status:** Locked & Approved (Decisions documented in [07-architecture-options.md](research/07-architecture-options.md))
> **Project:** Litty (`MIT` License)
> **Platform:** macOS 14.0+ (Sonoma / Sequoia / Tahoe), Apple Silicon primary (`arm64`), Universal-friendly
> **Locked Stack:** `1A` Pure Swift 6.3 + Thin C (`IOKit`) · `2A + 3C` Opt-in `SMAppService` XPC Helper (CLI-ready) · `4A` 100% Pure AppKit (zero SwiftUI runtime) · `5B` Raw Carbon `RegisterEventHotKey` + Lazy `CGEventTap` · `6A` AppKit `NSView` + Metal `CIContext` 2-Layer Canvas · `7A` Pure SwiftPM + `scripts/bundle.sh` · `8A` Static Concrete Modules

---

## 1. High-Level System Overview

Litty is split into **two strictly isolated processes** and **four clean SwiftPM targets**:
- **Process 1 — `Litty` (Unprivileged Menu Bar App — 100% Pure AppKit):** Owns all UI (`NSStatusItem`, `NSPopover`, Settings, Overlays, Annotator Canvas), unprivileged hardware telemetry reading, Window Tiling, Physical Clean Mode, and Screenshot/Annotator. Zero SwiftUI runtime, zero heavy dependencies, targeting **~15–22 MB idle RAM and ~0.0% idle CPU**.
- **Process 2 — `LittyHelper` (Opt-In Privileged Daemon via `SMAppService.daemon`):** Ultra-minimal headless root binary embedded at `Contents/Resources/LittyHelper`. Installed **only** if the user enables Battery Charge Limiting, Manual Fan Control, or Lid-Closed Keep-Awake. Enforces hardware safety watchdogs independently of the UI process. *(Future-ready for an optional signed `Litty.app/Contents/MacOS/litty` CLI sharing the exact same XPC service.)*

```mermaid
flowchart TB
    subgraph UserSpace["Litty.app (Unprivileged — 100% Pure AppKit, MainActor UI)"]
        Shell["MenuBarController (NSStatusItem + NSPopover + Pure NSView Dashboard)"]
        Settings["SettingsWindowController (Pure AppKit Preferences)"]
        Perms["PermissionManager (Lazy TCC + SMAppService)"]
        CarbonHK["CarbonHotkeyEngine (RegisterEventHotKey — ZERO Accessibility Needed!)"]
        TapEngine["InputTapEngine (Lazy Dedicated-Thread CGEventTap)"]
        Telemetry["TelemetryReader (Unprivileged IOKit / AppleSMC Read / IOHID)"]

        subgraph Modules["6 Static Concrete Modules (Zero Cost When Off)"]
            M1["WindowTilingModule (AXUIElement)"]
            M2["CleanModeModule (Overlay + Lock Mask)"]
            M3["ScreenshotModule (ScreenCaptureKit + Metal CIContext)"]
            M4["AwakeModule (Lid-Closed UI & Policy)"]
            M5["FanModule (RPM / Curves UI)"]
            M6["BatteryModule (Charge Limit UI)"]
        end

        XPCClient["HelperXPCClient (NSXPCConnection)"]
    end

    subgraph RootSpace["LittyHelper (Opt-In SMAppService.daemon — Root)"]
        XPCServer["XPCListener (setCodeSigningRequirement)"]
        Watchdog["SafetyWatchdog (95°C Fan Override + 42°C/20% Clamshell Cutoff + Heartbeat)"]
        SMCDriver["SMCWriteDriver (Dynamic CHTE/CH0B/ACLC + F*Md/F*Tg)"]
        PmsetDriver["PowerSleepDriver (/usr/bin/pmset disablesleep)"]
    end

    Shell --> Modules
    Settings --> Modules
    Perms --> Modules
    CarbonHK -->|"Zero-Accessibility Global Triggers"| M3
    CarbonHK -->|"Optional Trigger"| M2
    TapEngine -->|"Ctrl+Opt Arrow Chording"| M1
    TapEngine -->|"Full Input Lock + Hold-to-Unlock"| M2
    Telemetry --> Shell
    Telemetry --> M4
    Telemetry --> M5
    Telemetry --> M6
    M4 --> XPCClient
    M5 --> XPCClient
    M6 --> XPCClient
    XPCClient <-->|"Kernel-Verified Mach XPC"| XPCServer
    XPCServer --> Watchdog
    Watchdog --> SMCDriver
    Watchdog --> PmsetDriver
```

---

## 2. Repository & SwiftPM Target Structure (`7A`)

Zero external build generators; instant `swift test` and auditable `.app` packaging:

```text
litty/
├── Package.swift                       # Swift 6.3, macOS 14.0+, 4 clean targets + Swift Testing
├── LICENSE                             # MIT
├── .gitignore
├── README.md
├── docs/
│   ├── architecture.md                 # This document (Final v2)
│   └── research/                       # 01–07 ground-truth research, probe, & options
├── scripts/
│   ├── bundle.sh                       # swift build -> Litty.app layout + inside-out codesign
│   └── notarize.sh                     # Developer ID release notarization + stapling
├── Resources/
│   ├── Info.plist                      # LSUIElement = true (menu bar accessory)
│   ├── Litty.entitlements              # Hardened Runtime (minimal)
│   ├── LittyHelper.entitlements        # Hardened Runtime (minimal)
│   └── dev.litty.helper.plist          # SMAppService daemon plist (BundleProgram: Resources/LittyHelper)
├── Sources/
│   ├── CLittyIOKit/                    # Thin raw C target (zero abstraction overhead)
│   │   ├── include/
│   │   │   ├── litty_smc.h             # AppleSMC read/write/keyinfo structs & functions
│   │   │   └── litty_hid_thermal.h     # IOHIDEventSystemClient Apple Silicon thermal sensors
│   │   ├── litty_smc.c
│   │   └── litty_hid_thermal.c
│   ├── LittyCore/                      # Pure nonisolated Swift library (100% unit-testable)
│   │   ├── Hardware/
│   │   │   ├── HardwareModels.swift    # BatterySnapshot, FanSnapshot, ThermalSnapshot, ClamshellState
│   │   │   ├── SMCKeySchema.swift      # Typed 4CC keys, flt/fpe2/ui8/ui32 codecs, dynamic backend probe
│   │   │   └── SafetyPolicy.swift      # Pure thermal/battery cutoff evaluation logic
│   │   ├── Input/
│   │   │   ├── Hotkey.swift            # KeyCode, Modifiers, Shortcut
│   │   │   └── ArrowChordMachine.swift # Pure state machine for Ctrl+Opt halves + two-arrow quarters
│   │   ├── Windowing/
│   │   │   ├── WindowAction.swift      # leftHalf, rightHalf, topHalf, bottomHalf, 4 quarters, toggleFill
│   │   │   └── WindowGeometry.swift    # Pure Cocoa <-> AX multi-monitor coordinate & frame math
│   │   ├── Annotator/
│   │   │   ├── AnnotationModels.swift  # Value-type Line, Arrow, Freehand, BlurRegion, StrokeStyle
│   │   │   └── AnnotationDocument.swift # Immutable snapshot Undo/Redo stack
│   │   └── XPC/
│   │       └── LittyHelperProtocol.swift # Shared @objc NSXPCInterface contract
│   ├── LittyHelper/                    # Headless root executable (embedded in Contents/Resources/)
│   │   ├── main.swift                  # Signal handling (SIGTERM/SIGINT cleanup) + RunLoop
│   │   ├── HelperServer.swift          # NSXPCListener + setCodeSigningRequirement validation
│   │   ├── SafetyWatchdog.swift        # 95°C fan override, 42°C/20% lid-closed cutoff, heartbeat timeout
│   │   ├── SMCController.swift         # Dynamic CHTE/CH0B+CH0C battery & F*Md/F*Tg fan writes
│   │   └── SleepController.swift       # Safe /usr/bin/pmset -a disablesleep 1/0 wrapper
│   └── LittyApp/                       # MainActor-by-default Pure AppKit Menu Bar App
│       ├── App/
│       │   ├── main.swift              # Pure AppKit entry (NSApplication.shared, .accessory policy)
│       │   ├── AppCoordinator.swift    # Owns 6 concrete module controllers + clean shutdown hooks
│       │   ├── AppConfig.swift         # Typed UserDefaults persistence (value struct)
│       │   └── PermissionManager.swift # Lazy Accessibility, ScreenRecording, SMAppService checks
│       ├── UI/
│       │   ├── MenuBarController.swift # NSStatusItem + NSPopover (deterministic teardown)
│       │   ├── DashboardViewController.swift # Pure AppKit popover UI (telemetry + quick controls)
│       │   └── SettingsWindowController.swift # Pure AppKit tabbed preferences window
│       ├── Services/
│       │   ├── CarbonHotkeyEngine.swift # ~60-line raw Carbon RegisterEventHotKey (ZERO Accessibility!)
│       │   ├── InputTapEngine.swift    # Lazy dedicated-thread CGEventTap + timeout recovery
│       │   ├── TelemetryReader.swift   # Unprivileged AppleSmartBattery, IOPMrootDomain, SMC/HID reads
│       │   └── HelperXPCClient.swift   # Lazy XPC connection + heartbeat sender
│       └── Modules/
│           ├── WindowTiling/
│           │   ├── WindowTilingModule.swift
│           │   └── AXWindowController.swift # AXEnhancedUserInterface toggle + 2-pass + restore map
│           ├── CleanMode/
│           │   ├── CleanModeModule.swift
│           │   └── CleanOverlayWindow.swift # Per-screen pure black overlay + hold-to-unlock ring
│           ├── Screenshot/
│           │   ├── ScreenshotModule.swift
│           │   ├── ScreenCaptureService.swift # SCScreenshotManager (area freeze, fullscreen, window)
│           │   ├── RegionOverlayWindow.swift  # Multi-monitor freeze-frame selection crosshair
│           │   ├── AnnotatorWindow.swift      # Fast floating editor (Esc -> copy & close, Cmd+S -> save)
│           │   ├── AnnotatorCanvasView.swift  # AppKit NSView + Metal CIContext cached blur + vectors
│           │   └── ClipboardExporter.swift    # ImageIO Retina PNG -> NSPasteboard + File save
│           └── Hardware/
│               ├── AwakeModule.swift
│               ├── FanModule.swift
│               └── BatteryModule.swift
└── Tests/
    └── LittyCoreTests/                 # Swift Testing (@Test + #expect)
        ├── WindowGeometryTests.swift
        ├── ArrowChordMachineTests.swift
        ├── AnnotationDocumentTests.swift
        ├── SMCKeySchemaTests.swift
        └── SafetyPolicyTests.swift
```

---

## 3. Core Subsystems & Design Contracts

### 3.1 Lazy Lifecycle & Zero-Idle-Cost Guarantee
- **Disabled module:** Zero background timers, zero event taps, zero windows, zero permission prompts.
- **Popover telemetry polling:** Active at `1.5s` cadence **only while `NSPopover` is visible** (or if user explicitly pins a live menu-bar readout); stops immediately in `popoverDidClose` -> **~0.0% idle CPU**.
- **Pure AppKit UI (`4A`):** Zero SwiftUI runtime loaded; popover opens instantaneously on first click with stable ~15–22 MB baseline RAM.
- **Screenshot editor:** Releases all `CGImage`/`CIImage` buffers and calls `CIContext.clearCaches()` on window close -> returns to baseline RAM immediately.

---

### 3.2 Split Input Layer (`5B`): Carbon Hotkeys + Lazy `CGEventTap`

```mermaid
flowchart LR
    OS["macOS Event Stream"] --> Carbon["CarbonHotkeyEngine (RegisterEventHotKey — ZERO Accessibility!)"]
    Carbon -->|"Area / Fullscreen / Window"| Screenshot["ScreenshotModule"]
    Carbon -->|"Activate Clean Mode"| Clean["CleanModeModule"]

    OS --> Tap["InputTapEngine (Dedicated Thread CFRunLoop — Active ONLY if Window Tiling or Clean Mode ON)"]
    Tap --> Check{"Event Type?"}
    Check -->|".tapDisabledByTimeout / UserInput"| Recover["CGEvent.tapEnable (or recreate if invalid)"]
    Check -->|"Clean Mode Active"| Lock["Track 2s Hold-to-Unlock -> Return nil (Swallow ALL keys, mouse, CGEventType(14))"]
    Check -->|"Window Tiling Active (Key/Flag)"| Chord["ArrowChordMachine (Ctrl+Opt Halves, Quarters, Fill/Restore)"]
    Chord -->|"Matched"| Dispatch["Dispatch WindowAction to MainActor -> Return nil"]
    Chord -->|"Not Matched"| Pass["Return Unmanaged.passUnretained(event)"]
```

**Key Invariants:**
- **Zero-Accessibility Screenshot Hotkeys:** A user who only enables Screenshot never sees an Accessibility prompt!
- **Per-Session Isolated Tap & Zero-Freeze Guarantee:** Every `start()` allocates an isolated `TapSession` owning its own `CFMachPort`, `CFRunLoop`, and `exitSemaphore` (`stop()` waits for clean thread exit so zombie taps are impossible). Clean Mode uses an **explicit user-input event mask only** (never `~0`) and checks its hard deadline + `Esc` unlock directly on the tap thread (independent of `MainActor`).
- **Smart Quarter Chording (`ArrowChordMachine`):** Holding `Ctrl+Opt` and pressing `Up+Right` either simultaneously *or* chained within ~300ms resolves cleanly to **Top-Right 25%** (same for all 4 corners), while single arrows snap 50% halves and `Enter` toggles Fill / Restore.

---

### 3.3 Window Tiling (`AXWindowController`)
1. Resolve frontmost app PID -> `AXUIElementCreateApplication(pid)` -> `kAXFocusedWindowAttribute`.
2. Compute target Cocoa rect in pure `WindowGeometry` against `screen.visibleFrame` (respecting Menu Bar & Dock across multi-monitor setups).
3. **Fill / Restore Toggle (`Ctrl + Opt + Enter`):** If current window frame matches `visibleFrame` within `±4pt` and a saved pre-fill rect exists, restore it; otherwise store current frame and fill `visibleFrame`.
4. **Safe Commit:** Temporarily disable `AXEnhancedUserInterface` (restored via `defer`) -> convert Cocoa bottom-left rect to AX top-left rect anchored to `NSScreen.screens[0].frame.height` -> **two-pass set** (`kAXPositionAttribute` -> `kAXSizeAttribute` -> `kAXPositionAttribute`) so Chrome/Electron/cross-monitor windows land cleanly without clamping glitches.

---

### 3.4 Physical Clean Mode (`CleanModeModule`)
- Spawns one borderless pure-black (`#000000`) `CleanOverlayWindow` per `NSScreen` at `.screenSaver` level, hides cursor (`NSCursor.hide()`), shows minimal translucent instructions + *"Avoid pressing Touch ID / Power button"* note.
- Switches `InputTapEngine` to full Lock Mask swallowing keyboard (`keyDown`/`keyUp`/`flagsChanged`), media/brightness keys (`CGEventType(14)`), and trackpad/mouse/scroll events.
- **Foolproof Unlock:** 2.0-second hold on deliberate combo (`Ctrl + Opt + Esc`) with visual progress ring + configurable max safety timeout (default 5 min) + `atexit`/termination cleanup.

---

### 3.5 Screenshot & Fast Annotator (`ScreenshotModule` — `6A`)
- **Capture (`SCScreenshotManager` — macOS 14+):**
  - **Area Selection:** Captures all connected displays at native `pointPixelScale` first -> shows frozen buffers in per-screen `.screenSaver` overlays -> crosshair drag crops exact Retina pixels -> discards full-screen buffers immediately.
  - **Immediate Fullscreen / Window:** Single hotkey -> native Retina capture -> opens floating `AnnotatorWindow`.
- **Two-Layer Hybrid Canvas (`AnnotatorCanvasView`):**
  - **Layer 1 (Cached GPU Raster):** Metal-backed `CIContext(mtlDevice:)` renders blur/pixelate regions *only* when a blur item changes, caching the `CGImage`.
  - **Layer 2 (Live CoreGraphics Vectors):** Draws `Line`, `Arrow`, and smoothed `Freehand` from immutable value-type `AnnotationDocument` (instant copy-on-write Undo/Redo stack). Exact same renderer powers live preview AND full-res Retina export (zero WYSIWYG drift!).
- **Fast Exit:**
  - **`Esc`:** Flattens at native Retina resolution -> encodes PNG via `ImageIO` (`kCGImagePropertyDPIWidth/Height = 72 * scale`) -> writes crisp `.png` to `NSPasteboard.general` -> closes window & frees all image/CIContext memory.
  - **`Cmd + S`:** Saves PNG to disk. **`Cmd + C`:** Copies without closing.

---

### 3.6 Privileged Hardware Core (`LittyHelper` — `2A + 3C`)
- Embedded at `Contents/Resources/LittyHelper` with `Contents/Library/LaunchDaemons/dev.litty.helper.plist` (`BundleProgram: Contents/Resources/LittyHelper`), registered via `SMAppService.daemon` **only on opt-in**.
- `NSXPCListenerDelegate` enforces `newConnection.setCodeSigningRequirement(...)` matching Litty's exact Bundle ID + Team ID (and future bundled signed CLI `dev.litty.cli`).
- **Strictly Typed XPC Surface (`LittyHelperProtocol`):** No arbitrary shell/key execution — only bounded typed intents (`setLidClosedAwake`, `setFanManual`, `restoreAutoFans`, `setBatteryChargingInhibit`, `heartbeat`, `getStatus`).
- **Unified `SafetyWatchdog` Inside `LittyHelper`:**
  - **Fans:** Preserves initial hardware auto mode byte (`F{i}Md`, e.g., `3` on M1 Pro macOS 26.5), clamps RPM to `[F{i}Mn, F{i}Mx]`, forces Auto on **>= 95°C** SoC temp or **> 10s** lost heartbeat, hides cleanly when `FNum == 0`.
  - **Lid-Closed Awake:** Uses `/usr/bin/pmset -a disablesleep 1/0`; auto-reverts to `0` if unplugged & battery <= floor (`20%`), battery temp >= `42°C`, SoC temp >= `95°C`, or daemon receives `SIGTERM`/`SIGINT`.
  - **Battery Charge Limit:** Dynamically probes SMC backend at startup (`CHTE` -> `CH0B`/`CH0C` -> graceful native/read-only fallback), supports hysteresis (sailing mode) and optional `ACLC` MagSafe LED sync.

---

## 4. Vertical Build Milestones

| Milestone | Scope | Done Criteria |
|---|---|---|
| **M0 — Core Shell & Live Telemetry** | Repo setup (`LICENSE`, `Package.swift`, `scripts/bundle.sh`), `CLittyIOKit`, `LittyCore` hardware/safety models + Swift Testing, Pure AppKit `NSStatusItem` + `NSPopover` dashboard + Settings shell + `PermissionManager` + live unprivileged telemetry | `swift test` green; `Litty.app` runs in menu bar (<22 MB RAM, ~0% idle CPU) showing live battery %, health, watts, temp, fan RPMs, lid state |
| **M1 — Window Tiling** | `InputTapEngine` (dedicated thread), `ArrowChordMachine`, `WindowGeometry`, `AXWindowController` (`AXEnhancedUserInterface` toggle + 2-pass + Fill/Restore) | All `Ctrl+Opt` halves, simultaneous/chained quarters, and Enter Fill/Restore verified across Chrome, VS Code, Terminal, and multi-monitor |
| **M2 — Physical Clean Mode** | `CleanModeModule`, multi-monitor black `CleanOverlayWindow`, full Lock Mask (incl. `CGEventType(14)`), 2s hold-to-unlock ring + failsafe timer | Keyboard, media keys, and trackpad completely blocked; 2s hold unlocks cleanly; zero stuck states |
| **M3 — Screenshot & Fast Annotator** | `CarbonHotkeyEngine`, `ScreenCaptureService`, freeze-screen `RegionOverlayWindow`, `AnnotatorWindow` + Metal `CIContext` blur + Line/Arrow/Freehand/Color/Weight/Undo + `Esc` Retina PNG copy + `Cmd+S` | Zero-Accessibility screenshot hotkeys; crisp Retina freeze crop; 120Hz vector drawing; `Esc` copies crisp PNG & drops RAM back to baseline |
| **M4 — Privileged Hardware Core** | `LittyHelper` (`SMAppService` + XPC `setCodeSigningRequirement`) + `SafetyWatchdog` -> **M4a: Lid-Closed Awake** -> **M4b: Fan Control** -> **M4c: Battery Limit** | Opt-in registration; verified `disablesleep` + thermal/battery cutoffs; verified fan control + 95°C/crash revert; verified `CHTE` charge limit + `ACLC` LED |
| **M5 — Polish & Release Pipeline** | App icon, onboarding/empty states, optional `litty` CLI, `scripts/notarize.sh`, GitHub Releases + Homebrew Cask, `README.md` | Notarized `.dmg` passes Gatekeeper cleanly on macOS 14–26 |
