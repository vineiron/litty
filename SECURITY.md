# Security Policy & Trust Model

Litty includes an **opt-in privileged root daemon (`LittyHelper`)** for MacBook hardware controls. Because root privileges on macOS deserve strict scrutiny, this document explains Litty's exact privilege boundaries, security guarantees, and how to report vulnerabilities privately.

---

## Trust Model & Privilege Boundaries

Litty separates unprivileged user-space features from privileged hardware mutations across two binaries:

### 1. Unprivileged Surface (`Litty.app`)
Runs strictly as the logged-in macOS user with **zero root privileges**:
- **Window Tiling** (Accessibility API, requested lazily only when enabled)
- **Physical Clean Mode** (isolated `CGEventTap` thread, requested lazily only when enabled)
- **Screenshot, Vision OCR & Fast Annotator** (Screen Recording, requested lazily only when capturing; hotkeys use Carbon `RegisterEventHotKey` with zero Accessibility)
- **Live Hardware Telemetry** (read-only `IOKit` / `AppleSmartBattery` / `AppleSMC` reads)

Users who never click **Set Up** and confirm **Enable Helper** never install or run any privileged code.

### 2. Privileged Surface (`LittyHelper`, Opt-In `SMAppService.daemon`)
Installed exclusively via Apple's modern `SMAppService.daemon` API (embedded at `Contents/Resources/LittyHelper`) and subject to user approval in **System Settings → Login Items & Extensions**.

- **Code-Signature Caller Authentication:** `HelperServer` validates every incoming Mach XPC connection via `NSXPCConnection.setCodeSigningRequirement(...)`, requiring the caller's code signature to match Litty's exact bundle identifier and signing authority. Unauthorized local processes cannot talk to the daemon.
- **Strictly Typed Intent Protocol (`LittyHelperProtocol`):** The daemon exposes **zero** generic shell execution, arbitrary file write, or raw arbitrary SMC key write endpoints. Every XPC method is a bounded, typed hardware intent:
  - Battery charging inhibit + MagSafe LED state (`CHTE` / `CH0B+CH0C` / `ACLC`)
  - Manual fan target strictly clamped to probed hardware bounds `[F*Mn, F*Mx]` (`F*Md` / `F*Tg`)
  - Clamshell sleep override via `/usr/bin/pmset -a disablesleep 1|0` only
  - Heartbeat & read-only status queries
- **Independent Hardware Watchdogs (`SafetyWatchdog`):** Safety enforcement lives inside the daemon, independent of UI hangs or crashes:
  - Immediate revert on app termination
  - Automatic revert of Manual Fans after `10s` of missed heartbeats and all overrides after `15s`
  - Automatic revert of Manual Fans at `≥ 95 °C` SoC peak
  - Automatic disable of Lid-Closed Keep-Awake at `≤ 20%` battery (unplugged), `≥ 42 °C` battery temperature, or `≥ 95 °C` SoC peak
  - Channel-scoped `pmset` ownership marker so a hard power loss restores normal sleep on next boot without disturbing third-party `pmset` settings
- **Zero Telemetry & Minimal Network Access:** Litty collects zero analytics or usage data. Its only outbound request is a lightweight `HEAD` check to `https://github.com/vineiron/litty/releases/latest` (ephemeral session, no cookies, no user data) at most once every 24 hours to detect new releases (can be disabled in Settings) or when you click **Check Now**.

### Out of Scope / Non-Goals
- `Litty.app` is a local desktop utility, not a sandboxed multi-tenant boundary against an already-compromised root account.
- Physical access attacks (e.g., pressing Touch ID / Power button during Clean Mode; macOS hardware interrupts cannot and should not be blocked by user-space software).
- Gatekeeper warnings on unsigned ad-hoc local builds when built without an Apple Developer ID certificate.

---

## Reporting a Vulnerability

**Please do not report security vulnerabilities in public GitHub Issues or Discussions.**

Report vulnerabilities privately using **GitHub Private Vulnerability Reporting**:

1. Go to [github.com/vineiron/litty/security/advisories/new](https://github.com/vineiron/litty/security/advisories/new)
2. Include:
   - Affected component (e.g., `LittyHelper` XPC validation, `SMCController`, `SleepController`, `InputTapEngine`)
   - Steps to reproduce or proof of concept
   - macOS version, Mac model, and Litty version/commit SHA
   - Impact assessment

We will acknowledge reports as quickly as possible, work with you on a verified fix, and credit reporters in the release advisory unless anonymity is requested.
