import Foundation
import LittyCore
import OSLog

/// Unified hardware safety watchdog inside `LittyHelper`.
/// Runs a low-power 3-second DispatchSourceTimer ONLY while at least one hardware override is active (0% idle CPU).
/// All mutable state is strictly serialized on `queue`.
final class SafetyWatchdog: @unchecked Sendable {
    private let logger = Logger(subsystem: "dev.litty.helper", category: "watchdog")
    private let queue = DispatchQueue(label: "dev.litty.helper.watchdog", qos: .utility)

    private let telemetryReader = HardwareTelemetryReader()
    private let smcController: SMCController
    private let sleepController: SleepController

    private var timer: DispatchSourceTimer?

    // Active override state (accessed strictly on `queue`)
    private var lidAwakeActive: Bool = false
    private var lidAwakeDeadlineUptime: TimeInterval?
    private var lidSafetyLimits: SafetyLimits = .default

    private var fanManualActive: Bool = false
    private var lastHeartbeatUptime: TimeInterval = ProcessInfo.processInfo.systemUptime

    private var batteryPolicy = BatteryLimitPolicy(isEnabled: false)
    private var isChargingInhibited: Bool = false

    init(smcController: SMCController, sleepController: SleepController) {
        self.smcController = smcController
        self.sleepController = sleepController
    }

    /// Startup hygiene: if a previous crash left macOS `SleepDisabled == true`, revert immediately.
    func sanitizeStaleStateOnLaunch() {
        queue.sync {
            let snap = telemetryReader.readSnapshot()
            if snap.clamshell?.isSleepDisabled == true {
                logger.warning("Detected stale SleepDisabled=1 on daemon launch — restoring normal sleep")
                _ = sleepController.setSleepDisabled(false)
            }
        }
    }

    func recordHeartbeat() {
        queue.async {
            self.lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
        }
    }

    func status() -> (Bool, Bool, Bool, Int, String) {
        queue.sync {
            (
                lidAwakeActive,
                fanManualActive,
                batteryPolicy.isEnabled,
                batteryPolicy.limitPercent,
                smcController.batteryBackend.displayName
            )
        }
    }

    func setLidClosedAwake(
        enabled: Bool,
        durationSeconds: Int,
        batteryFloorPercent: Int,
        maxBatteryTempC: Double,
        maxSoCTempC: Double
    ) -> (ok: Bool, message: String) {
        queue.sync {
            guard enabled else {
                lidAwakeActive = false
                lidAwakeDeadlineUptime = nil
                let res = sleepController.setSleepDisabled(false)
                updateTimerState()
                return res
            }

            let limits = SafetyLimits(
                fanThermalCutoffC: 95.0,
                fanHeartbeatTimeoutSeconds: 10.0,
                clamshellBatteryFloorPercent: min(max(batteryFloorPercent, 10), 80),
                clamshellMaxBatteryTempC: min(max(maxBatteryTempC, 35.0), 45.0),
                clamshellMaxSoCTempC: min(max(maxSoCTempC, 80.0), 100.0)
            )

            // Pre-flight safety check before enabling!
            let snap = telemetryReader.readSnapshot()
            let preflight = SafetyEvaluator.evaluateClamshellAwake(
                battery: snap.battery,
                socPeakC: snap.thermals.socPeakC,
                limits: limits
            )
            if case let .disableKeepAwake(reason) = preflight {
                return (false, "Blocked by safety policy: \(reason)")
            }

            let res = sleepController.setSleepDisabled(true)
            if res.ok {
                lidAwakeActive = true
                lidSafetyLimits = limits
                lidAwakeDeadlineUptime = durationSeconds > 0
                    ? ProcessInfo.processInfo.systemUptime + TimeInterval(durationSeconds)
                    : nil
                updateTimerState()
            }
            return res
        }
    }

    func setFanManual(fanIndex: Int, targetRPM: Double) -> (ok: Bool, message: String) {
        queue.sync {
            let snap = telemetryReader.readSnapshot()
            if let peak = snap.thermals.socPeakC, peak >= SafetyLimits.default.fanThermalCutoffC {
                _ = smcController.restoreAutoFans()
                fanManualActive = false
                updateTimerState()
                return (false, "SoC temperature (\(Int(peak))°C) exceeds 95°C safety ceiling — keeping Auto")
            }

            let res = smcController.setFanManual(fanIndex: fanIndex, targetRPM: targetRPM)
            if res.ok {
                fanManualActive = true
                lastHeartbeatUptime = ProcessInfo.processInfo.systemUptime
                updateTimerState()
            }
            return res
        }
    }

    func restoreAutoFans() -> (ok: Bool, message: String) {
        queue.sync {
            fanManualActive = false
            let res = smcController.restoreAutoFans()
            updateTimerState()
            return res
        }
    }

    func setBatteryChargeLimit(
        enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int,
        syncMagSafeLED: Bool
    ) -> (ok: Bool, message: String) {
        queue.sync {
            if enabled && smcController.batteryBackend == .readOnlyNativeFallback {
                batteryPolicy = BatteryLimitPolicy(isEnabled: false)
                updateTimerState()
                return (
                    false,
                    "Direct SMC battery control is gated on this Mac/macOS; use native System Settings > Battery Charge Limit"
                )
            }

            batteryPolicy = BatteryLimitPolicy(
                isEnabled: enabled,
                limitPercent: limitPercent,
                hysteresisPercent: hysteresisPercent,
                syncMagSafeLED: syncMagSafeLED
            )

            let snap = telemetryReader.readSnapshot()
            let applyMsg = applyBatteryPolicy(battery: snap.battery)
            updateTimerState()
            return (true, applyMsg)
        }
    }

    func revertAllOverrides() {
        queue.sync {
            logger.notice("Reverting ALL privileged hardware overrides")
            if lidAwakeActive || sleepController.isSleepDisabled {
                lidAwakeActive = false
                lidAwakeDeadlineUptime = nil
                _ = sleepController.setSleepDisabled(false)
            }
            if fanManualActive {
                fanManualActive = false
                _ = smcController.restoreAutoFans()
            }
            if batteryPolicy.isEnabled || isChargingInhibited {
                batteryPolicy = BatteryLimitPolicy(isEnabled: false)
                _ = smcController.setChargingInhibited(false)
                smcController.setMagSafeLED(.systemAuto)
                isChargingInhibited = false
            }
            stopTimer()
        }
    }

    // MARK: - Watchdog Loop (Runs on `queue` ONLY while an override is active)

    private func updateTimerState() {
        let needsWatchdog = lidAwakeActive || fanManualActive || batteryPolicy.isEnabled
        if needsWatchdog {
            startTimerIfNeeded()
        } else {
            stopTimer()
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 3.0, repeating: 3.0, leeway: .milliseconds(300))
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        t.resume()
        timer = t
        logger.info("SafetyWatchdog timer started (3s cadence)")
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let snap = telemetryReader.readSnapshot()

        // 1. Fan thermal & heartbeat watchdog
        if fanManualActive {
            let elapsed = max(0, now - lastHeartbeatUptime)
            let verdict = SafetyEvaluator.evaluateFanOverride(
                socPeakC: snap.thermals.socPeakC,
                secondsSinceLastHeartbeat: elapsed
            )
            if case let .forceRestoreAuto(reason) = verdict {
                logger.warning("SafetyWatchdog restoring Auto fans: \(String(describing: reason), privacy: .public)")
                fanManualActive = false
                _ = smcController.restoreAutoFans()
            }
        }

        // 2. Lid-Closed Keep-Awake session timer & backpack thermal/battery watchdog
        if lidAwakeActive {
            if let deadline = lidAwakeDeadlineUptime, now >= deadline {
                logger.notice("Lid-Closed Keep-Awake session timer finished — restoring normal sleep")
                lidAwakeActive = false
                lidAwakeDeadlineUptime = nil
                _ = sleepController.setSleepDisabled(false)
            } else {
                let verdict = SafetyEvaluator.evaluateClamshellAwake(
                    battery: snap.battery,
                    socPeakC: snap.thermals.socPeakC,
                    limits: lidSafetyLimits
                )
                if case let .disableKeepAwake(reason) = verdict {
                    logger.warning("SafetyWatchdog disabling Lid-Closed Awake: \(String(describing: reason), privacy: .public)")
                    lidAwakeActive = false
                    lidAwakeDeadlineUptime = nil
                    _ = sleepController.setSleepDisabled(false)
                }
            }
        }

        // 3. Battery Charge Limit sailing hysteresis loop
        if batteryPolicy.isEnabled {
            _ = applyBatteryPolicy(battery: snap.battery)
        }

        updateTimerState()
    }

    private func applyBatteryPolicy(battery: BatterySnapshot?) -> String {
        guard let pct = battery?.chargePercent else {
            return "Battery telemetry unavailable"
        }

        let action = batteryPolicy.evaluate(
            currentChargePercent: pct,
            isCurrentlyInhibited: isChargingInhibited
        )

        switch action {
        case .inhibitCharging:
            let res = smcController.setChargingInhibited(true)
            if res.ok {
                isChargingInhibited = true
                if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: true) {
                    smcController.setMagSafeLED(led)
                }
            }
            return res.message

        case .allowCharging:
            let res = smcController.setChargingInhibited(false)
            if res.ok {
                isChargingInhibited = false
                if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: false) {
                    smcController.setMagSafeLED(led)
                }
            }
            return res.message

        case .keepCurrent:
            if let led = batteryPolicy.desiredLEDMode(isChargingInhibited: isChargingInhibited) {
                smcController.setMagSafeLED(led)
            }
            return batteryPolicy.isEnabled
                ? "Charge limit active (\(batteryPolicy.limitPercent)%, resume \(batteryPolicy.resumePercent)%)"
                : "Charge limit off"
        }
    }
}
