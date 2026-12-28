# Changelog

All notable changes to Litty are documented in this file.

## [0.1.5]

### Updates
- **Quiet Update Dot:** Show a small, still dot on the menu bar icon when a new version is available. It clears when you open Litty and stays away for that version.
- **Check After Wake:** With `Check Updates Daily` on, Litty also checks shortly after your Mac wakes, at most once every 24 hours after a successful check and without a background timer.
- **Remember Found Updates:** An available update now stays visible after Litty restarts, until you install it.
- **Always the Latest Release:** The update button now always opens the newest release page.

## [0.1.4]

### Brand
- **New Snap Mark:** Replace the gauge arc with a monochrome `L` and snapped tile across the app icon, menu bar, Helper Opt-In sheet, Clean Mode, README, and design docs.
- **Clean Mode Unlock:** The mark now fills from bottom to top while holding `Esc`.
- **Simpler Menu Bar States:** The icon is plain monochrome, or fully amber while Lid-Closed Awake is active. The amber safety dot is removed; safety cutoff notices still appear in the popover.

## [0.1.3]

### Battery Charge Limit & Settings Fixes
- **Enforce Battery Cap Across Clamshell Sleep:** Schedule adaptive silent Dark Wakes (`IOPMSchedulePowerEvent` / `kIOPMAutoWake`) when entering sleep plugged in below the Battery Charge Limit, narrowing smoothly down to 60s steps near the cap to latch `CHTE = 1` on time, then purging all channel-scoped wake schedules on cap reached, unplug, full wake, disable, revert, and launch.
- **Pre-Sleep Wake Commit Ordering:** Invoke the IOKit `WILL_SLEEP` handler before `IOAllowPowerChange` so scheduled charge-cap wakes are guaranteed to register before the kernel suspends the CPU.
- **Isolate Thermal/Clamshell Timeouts During Dark Wake:** Revert Manual Fans or Lid-Closed Awake on Dark Wake heartbeat expiry without dropping an active Battery Charge Limit, while keeping strict 10s/15s awake dead-man's switches unchanged.
- **Persistent Settings Version & Cooldown Settlement:** Show the installed version (`vX.Y.Z`) permanently in the Settings footer across all tabs, keep the Updates row focused on live update status, and automatically settle `Checked just now` after the 60s cooldown without background timers.

## [0.1.2]

### Battery Charge Limit & Settings Fixes
- **Prevent Idle-Sleep Overshoot While Charging:** Hold a temporary user-idle system sleep assertion while plugged in, lid open, and actively charging below the Battery Charge Limit (within safe battery and SoC thermal bounds), releasing immediately at the cap, on unplug, on lid close, or on disable/revert.
- **Preserve Battery Cap Across Dark Wake / Power Nap:** Monitor IOKit `IORegisterForSystemPower` sleep and full-wake transitions in `LittyHelper` so battery-only caps are not dropped by background Dark Wake uptime while keeping strict 10s Manual Fan and 15s Lid-Closed Awake timeouts intact.
- **Resume Charging Immediately on Cap Raise:** Explicitly raising the Battery Charge Limit slider above the current charge inside the 5% sailing band immediately unblocks charging up to the new target while keeping wake re-assertions hysteresis-safe.
- **Launch at Login Status Sync:** Keep Settings Launch at Login hints synced with `SMAppService` status and automatically refresh when returning focus to Settings.

## [0.1.1]

### Hardware Helper & Safety Fixes
- **Verified Helper Reachability:** Verify `LittyHelper` with a live XPC `ping` before unlocking Battery Charge Limit, Fan Speed Control, and Lid-Closed Awake, instead of relying only on `SMAppService.status == .enabled`.
- **No Fake "ON" States on Hung/Blocked Daemons:** Add bounded XPC timeouts, `NSXPCConnection` interruption handling, and immediate optimistic state rollback when the helper fails to launch or stops responding.
- **Honest Ad-Hoc Signing Handling:** Detect ad-hoc signed builds (which macOS AMFI blocks from launching `SMAppService` root daemons), prevent doomed daemon registration loops, and surface clear `Remove`, `Retry`, and `Guide` actions in the popover and Settings.
- **Instant Lid-Closed Awake Preflight & Readable Cutoff Reasons:** Run client-side battery/thermal preflight alongside the helper watchdog and display human-readable cutoff reasons (such as `<=20%` unplugged) instead of raw enum descriptions.
- **Intel Battery Percentage Normalization:** Normalize `AppleSmartBattery` `CurrentCapacity` against `MaxCapacity` when `MaxCapacity != 100`.

## [0.1.0] (Initial Open-Source Release)

### Workspace Tools (100% Unprivileged)
- **Window Tiling:** `⌃⌥` halves (`← → ↑ ↓`, repeat `←`/`→` to cycle `50% → 66% → 33%`), simultaneous or chained two-arrow quarters (`↑← ↑→ ↓← ↓→`), center (`⌃⌥ C`), fill/restore (`⌃⌥ ↵`) preserving the original floating window frame (with centered 75% fallback for already-maximized windows), and cross-display moves (`⌃⌥⌘ ←/→`).
- **Physical Clean Mode:** Pure `#000000` multi-monitor overlay locking keyboard, media/brightness keys, and trackpad. Hold `Esc` for `2.5s` to unlock with a smooth radial bloom and haptic confirmation, backed by a silent 5-minute tap-thread failsafe.
- **Screenshot, Vision OCR & Fast Annotator:** Zero-Accessibility Carbon hotkeys (`⌘⇧2` Area, `⌘⇧1` Screen, `⌃⌥⌘O` on-device Apple Vision OCR straight to clipboard with a floating snippet toast) plus a popover **Capture** master toggle. Separate native titlebar + `42 pt` HUD toolbar + floating bottom contextual capsule over a Metal-backed obsidian dot-grid canvas with Select (`V`), Line (`L`), Arrow (`A`), Rectangle (`R`), Freehand (`D`), Gaussian Blur / Solid Redact (`B`), Text (`T`), Crop (`C`), zoom (`⌘+`/`⌘-`/`⌘0`/pinch), undo/redo (`⌘Z` / `⇧⌘Z` / `⌘Y`), `↵` to copy Retina PNG & close, `Esc` to discard safely without overwriting the clipboard, and `⌘S` to save & close.

### MacBook Hardware Controls (Opt-In `SMAppService` Root Helper)
- **Calm Opt-In Flow:** Dedicated `HelperOptInWindowController` sheet explaining capabilities, safety watchdogs, and MIT terms before registering `LittyHelper`, plus bounded permission watchers that auto-activate controls upon approval.
- **Battery Charge Limit:** Draggable `60%–90%` notched slider (5% haptic snaps with soft rubber-band edge resistance), standing cap persisted across launches and wakes with 5% sailing hysteresis, dynamic `CHTE` / `CH0B+CH0C` probing, graceful read-only fallback, and `ACLC` MagSafe LED sync.
- **Fan Speed Control:** Exact integer per-fan RPM + SoC peak temperature, gliding `Auto | Max` segmented control, draggable slider clamped to `[F*Mn, F*Mx]` with magnetic `0% → Auto` snap, and `F*Md = 0` restore for true macOS `thermalmonitord` Auto control.
- **Lid-Closed Keep-Awake:** `1h`, `2h`, `4h`, or `∞` sessions with live remaining countdown, ambient warm LED wash, full-amber menu bar icon indicator, and mandatory backpack thermal/battery cutoffs.
- **Universal Safety Contract:** Immediate revert on quit, `10s`/`15s` dead-man's switch on app crash, `≥ 95 °C` thermal ceiling, surfaced safety cutoff notice banner + amber orbit dot indicator, and channel-scoped hard-power-cut `pmset` recovery.

### Design System & Architecture
- **100% Pure AppKit + Swift 6.2 + Thin C (`IOKit`):** Zero third-party dependencies, zero SwiftUI runtime, Icon-Only menu bar with 0% idle CPU.
- **Design System v3.1:** Frameless `348 pt` adaptive popover (MacBook Pro, Fanless Air, Desktop Macs), elastic `30 × 17 pt` monochrome switches, `62 pt` machined capture tiles, Force Touch trackpad haptics, top-anchored dynamic Settings window with honest shortcut keycaps, isolated Dev/Prod bundle channels, and interactive HTML design showcase (`docs/design-system/index.html`).
