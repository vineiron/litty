import Foundation
import LittyCore
import OSLog
import ServiceManagement

struct HardwareControlState: Equatable {
    var helperStatus: SMAppService.Status
    var helperAvailability: HelperAvailability
    var lidAwakeEnabled: Bool
    var lidAwakeDurationSeconds: Int
    var lidAwakeRemainingSeconds: Int
    var fanManualEnabled: Bool
    var fanManualPercent: Double
    var batteryLimitEnabled: Bool
    var batteryLimitPercent: Int
    var persistentHelperMessage: String?
    var statusMessage: String?
    var lastSafetyEventMessage: String?
    var lastSafetyEventTimestamp: Date?
    var hasUnacknowledgedSafetyEvent: Bool

    var isHelperInteractive: Bool {
        helperAvailability.isInteractive
    }
}

final class HardwareControlModule {
    private let logger = Logger(subsystem: "dev.litty.app", category: "hw-control")
    private let xpcClient: HelperXPCClient
    private let permissionManager: PermissionManager
    private let safetyLimits: SafetyLimits

    private var probeOutcome: HelperProbeOutcome = .unknown
    private var isProbeInFlight: Bool = false
    private var pendingProbeCompletions: [(Bool) -> Void] = []

    private var pendingMutationCount: Int = 0
    private var lidMutationGeneration: UInt64 = 0
    private var fanMutationGeneration: UInt64 = 0
    private var batteryMutationGeneration: UInt64 = 0
    private var statusClearWorkItem: DispatchWorkItem?
    private var wakeResyncWorkItem: DispatchWorkItem?
    private var localLidDeadlineUptime: TimeInterval?
    private var desiredBatteryLimitEnabled: Bool
    private var lastSeenSafetyEventTimestamp: Double = 0

    private(set) var state: HardwareControlState
    var onStateChanged: (() -> Void)?

    init(
        xpcClient: HelperXPCClient,
        permissionManager: PermissionManager,
        config: AppConfig
    ) {
        self.xpcClient = xpcClient
        self.permissionManager = permissionManager
        self.safetyLimits = config.safetyLimits
        self.desiredBatteryLimitEnabled = config.batteryLimitEnabled
        let initialAvailability = HelperAvailability.resolve(
            registration: xpcClient.registrationState,
            signing: xpcClient.signingDisposition,
            probe: .unknown
        )
        self.state = HardwareControlState(
            helperStatus: xpcClient.daemonStatus,
            helperAvailability: initialAvailability,
            lidAwakeEnabled: false,
            lidAwakeDurationSeconds: config.lidAwakeDurationSeconds,
            lidAwakeRemainingSeconds: 0,
            fanManualEnabled: false,
            fanManualPercent: 40.0,
            batteryLimitEnabled: false,
            batteryLimitPercent: config.batteryLimitPercent,
            persistentHelperMessage: nil,
            statusMessage: nil,
            lastSafetyEventMessage: nil,
            lastSafetyEventTimestamp: nil,
            hasUnacknowledgedSafetyEvent: false
        )
        self.xpcClient.onHeartbeatTick = { [weak self] in
            self?.syncFromHelper()
        }
        self.xpcClient.onConnectionLost = { [weak self] reason in
            self?.handleConnectionLost(reason: reason)
        }
    }

    func applyStandingPreferencesOnLaunch() {
        refreshHelperStatus()
        guard xpcClient.registrationState == .enabled else {
            onStateChanged?()
            return
        }
        verifyHelperReachability(restoreStandingBattery: true)
    }

    func refreshHelperStatus() {
        let reg = xpcClient.registrationState
        state.helperStatus = xpcClient.daemonStatus
        if reg != .enabled {
            probeOutcome = .unknown
            isProbeInFlight = false
            resetOverrideStates()
        }
        state.helperAvailability = HelperAvailability.resolve(
            registration: reg,
            signing: xpcClient.signingDisposition,
            probe: probeOutcome
        )
        if state.helperAvailability == .ready {
            state.persistentHelperMessage = nil
        }
    }

    func verifyHelperReachability(
        restoreStandingBattery: Bool = false,
        completion: ((Bool) -> Void)? = nil
    ) {
        if let completion {
            pendingProbeCompletions.append(completion)
        }
        let reg = xpcClient.registrationState
        state.helperStatus = xpcClient.daemonStatus
        guard reg == .enabled else {
            probeOutcome = .unknown
            isProbeInFlight = false
            resetOverrideStates()
            state.helperAvailability = HelperAvailability.resolve(
                registration: reg,
                signing: xpcClient.signingDisposition,
                probe: .unknown
            )
            onStateChanged?()
            completePendingProbes(false)
            return
        }

        if isProbeInFlight {
            return
        }

        isProbeInFlight = true
        probeOutcome = .verifying
        state.helperAvailability = HelperAvailability.resolve(
            registration: reg,
            signing: xpcClient.signingDisposition,
            probe: .verifying
        )
        onStateChanged?()

        xpcClient.ping(timeoutSeconds: 2.0) { [weak self] ok, msg in
            guard let self else { return }
            self.isProbeInFlight = false
            let currentReg = self.xpcClient.registrationState
            self.state.helperStatus = self.xpcClient.daemonStatus

            guard currentReg == .enabled else {
                self.probeOutcome = .unknown
                self.resetOverrideStates()
                self.state.helperAvailability = HelperAvailability.resolve(
                    registration: currentReg,
                    signing: self.xpcClient.signingDisposition,
                    probe: .unknown
                )
                self.onStateChanged?()
                self.completePendingProbes(false)
                return
            }

            if ok {
                self.probeOutcome = .reachable
                self.state.persistentHelperMessage = nil
                self.state.helperAvailability = .ready
                self.onStateChanged?()
                self.completePendingProbes(true)
                if restoreStandingBattery && self.desiredBatteryLimitEnabled {
                    self.logger.notice("Restoring standing Battery Charge Limit (\(self.state.batteryLimitPercent)%)")
                    self.setBatteryChargeLimit(enabled: true, limitPercent: self.state.batteryLimitPercent)
                } else {
                    self.syncFromHelper()
                }
            } else {
                self.logger.warning("LittyHelper ping failed: \(msg, privacy: .public)")
                self.probeOutcome = .unreachable(reason: msg)
                self.resetOverrideStates()
                self.state.statusMessage = nil
                self.state.helperAvailability = HelperAvailability.resolve(
                    registration: currentReg,
                    signing: self.xpcClient.signingDisposition,
                    probe: self.probeOutcome
                )
                self.onStateChanged?()
                self.completePendingProbes(false)
            }
        }
    }

    func retryHelperConnection() {
        probeOutcome = .unknown
        verifyHelperReachability(restoreStandingBattery: desiredBatteryLimitEnabled)
    }

    func syncFromHelper() {
        let previousAvailability = state.helperAvailability
        refreshHelperStatus()
        if state.helperAvailability != previousAvailability {
            onStateChanged?()
        }

        guard xpcClient.registrationState == .enabled else { return }

        if probeOutcome == .unknown {
            verifyHelperReachability(restoreStandingBattery: desiredBatteryLimitEnabled)
            return
        }

        guard probeOutcome == .reachable, pendingMutationCount == 0 else { return }

        xpcClient.getHelperStatus { [weak self] lidAwake, fanManual, batteryEnabled, batteryLimit, _ in
            guard let self, self.probeOutcome == .reachable, self.pendingMutationCount == 0 else { return }
            let wasLidAwake = self.state.lidAwakeEnabled
            let wasFanManual = self.state.fanManualEnabled

            let computedRemaining: Int
            if !lidAwake {
                self.localLidDeadlineUptime = nil
                computedRemaining = 0
            } else if let deadline = self.localLidDeadlineUptime {
                computedRemaining = max(1, Int(ceil(deadline - ProcessInfo.processInfo.systemUptime)))
            } else {
                computedRemaining = -1
            }

            let oldMin = (self.state.lidAwakeRemainingSeconds + 59) / 60
            let newMin = (computedRemaining + 59) / 60
            let changed =
                self.state.lidAwakeEnabled != lidAwake
                || oldMin != newMin
                || self.state.fanManualEnabled != fanManual
                || self.state.batteryLimitEnabled != batteryEnabled

            self.state.lidAwakeEnabled = lidAwake
            self.state.lidAwakeRemainingSeconds = computedRemaining
            self.state.fanManualEnabled = fanManual
            self.state.batteryLimitEnabled = batteryEnabled
            if batteryEnabled {
                self.desiredBatteryLimitEnabled = true
            }
            if batteryEnabled && batteryLimit >= 50 && batteryLimit <= 95 {
                self.state.batteryLimitPercent = batteryLimit
            }
            self.updateHeartbeatState()
            if changed {
                self.onStateChanged?()
            }

            if (wasLidAwake && !lidAwake) || (wasFanManual && !fanManual) {
                self.fetchLastSafetyEvent(markUnacknowledged: true)
            }

            if lidAwake {
                self.xpcClient.getLidAwakeRemainingSeconds { [weak self] helperRemaining in
                    guard let self, self.state.lidAwakeEnabled, self.pendingMutationCount == 0 else { return }
                    if helperRemaining > 0 {
                        self.localLidDeadlineUptime = ProcessInfo.processInfo.systemUptime + TimeInterval(helperRemaining)
                    } else if helperRemaining < 0 {
                        self.localLidDeadlineUptime = nil
                    }
                    let prevMin = (self.state.lidAwakeRemainingSeconds + 59) / 60
                    let nextMin = (helperRemaining + 59) / 60
                    self.state.lidAwakeRemainingSeconds = helperRemaining
                    if prevMin != nextMin {
                        self.onStateChanged?()
                    }
                }
            }
        }
    }

    func fetchLastSafetyEvent(markUnacknowledged: Bool = true) {
        guard state.helperAvailability == .ready else { return }
        xpcClient.getLastSafetyEvent { [weak self] message, timestamp in
            guard let self else { return }
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, timestamp > 0 else { return }
            if timestamp > self.lastSeenSafetyEventTimestamp {
                self.lastSeenSafetyEventTimestamp = timestamp
                self.state.lastSafetyEventMessage = trimmed
                self.state.lastSafetyEventTimestamp = Date(timeIntervalSince1970: timestamp)
                if markUnacknowledged {
                    self.state.hasUnacknowledgedSafetyEvent = true
                }
                self.onStateChanged?()
            }
        }
    }

    func acknowledgeSafetyEventBadge() {
        if state.hasUnacknowledgedSafetyEvent {
            state.hasUnacknowledgedSafetyEvent = false
            onStateChanged?()
        }
    }

    func dismissSafetyEvent() {
        state.lastSafetyEventMessage = nil
        state.lastSafetyEventTimestamp = nil
        state.hasUnacknowledgedSafetyEvent = false
        if state.helperAvailability == .ready {
            xpcClient.clearLastSafetyEvent()
        }
        onStateChanged?()
    }

    func enableHelper(onVerified: ((Bool) -> Void)? = nil) {
        guard xpcClient.signingDisposition.canRunSMAppServiceDaemon else {
            refreshHelperStatus()
            onStateChanged?()
            onVerified?(false)
            return
        }
        let result = xpcClient.registerDaemon()
        state.helperStatus = result.status
        if result.status == .enabled {
            state.persistentHelperMessage = nil
            state.statusMessage = nil
            verifyHelperReachability(restoreStandingBattery: desiredBatteryLimitEnabled, completion: onVerified)
            return
        } else if result.status == .requiresApproval {
            state.persistentHelperMessage = "Approve Litty in System Settings → Login Items"
            refreshHelperStatus()
            permissionManager.openLoginItemsSettings()
        } else {
            state.persistentHelperMessage = result.message
            refreshHelperStatus()
        }
        onStateChanged?()
    }

    func uninstallHelper(onComplete: ((Bool) -> Void)? = nil) {
        let shouldRevert = state.helperAvailability == .ready
            && (state.lidAwakeEnabled || state.fanManualEnabled || state.batteryLimitEnabled)
        pendingMutationCount += 1
        desiredBatteryLimitEnabled = false
        wakeResyncWorkItem?.cancel()
        wakeResyncWorkItem = nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            let res = await self.xpcClient.unregisterDaemon(shouldRevertOverrides: shouldRevert)
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.probeOutcome = .unknown
            self.isProbeInFlight = false
            self.resetOverrideStates()
            self.state.persistentHelperMessage = res.ok ? nil : res.message
            self.state.statusMessage = nil
            self.state.lastSafetyEventMessage = nil
            self.state.hasUnacknowledgedSafetyEvent = false
            self.refreshHelperStatus()
            self.onStateChanged?()
            onComplete?(res.ok)
        }
    }

    func setLidClosedAwake(enabled: Bool, durationSeconds: Int, telemetry: HardwareTelemetry? = nil) {
        let wasEnabled = state.lidAwakeEnabled
        state.lidAwakeDurationSeconds = durationSeconds
        if !enabled && !wasEnabled {
            onStateChanged?()
            return
        }
        guard state.helperAvailability == .ready else {
            state.lidAwakeEnabled = false
            state.lidAwakeRemainingSeconds = 0
            localLidDeadlineUptime = nil
            setStatusMessage("Hardware Helper is not active")
            onStateChanged?()
            return
        }
        if enabled, let telemetry {
            let preflight = SafetyEvaluator.evaluateClamshellAwake(
                battery: telemetry.battery,
                socPeakC: telemetry.thermals.socPeakC,
                limits: safetyLimits
            )
            if case let .disableKeepAwake(reason) = preflight {
                state.lidAwakeEnabled = false
                state.lidAwakeRemainingSeconds = 0
                localLidDeadlineUptime = nil
                setStatusMessage(reason.preflightMessage)
                onStateChanged?()
                return
            }
        }

        lidMutationGeneration &+= 1
        let gen = lidMutationGeneration
        state.lidAwakeEnabled = enabled
        if enabled {
            if durationSeconds > 0 {
                localLidDeadlineUptime = ProcessInfo.processInfo.systemUptime + TimeInterval(durationSeconds)
                state.lidAwakeRemainingSeconds = durationSeconds
            } else {
                localLidDeadlineUptime = nil
                state.lidAwakeRemainingSeconds = -1
            }
        } else {
            localLidDeadlineUptime = nil
            state.lidAwakeRemainingSeconds = 0
        }
        state.statusMessage = nil
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
        onStateChanged?()
        pendingMutationCount += 1
        xpcClient.setLidClosedAwake(
            enabled: enabled,
            durationSeconds: durationSeconds,
            limits: safetyLimits
        ) { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            guard self.state.helperAvailability == .ready else {
                self.state.lidAwakeEnabled = false
                self.state.lidAwakeRemainingSeconds = 0
                self.localLidDeadlineUptime = nil
                self.onStateChanged?()
                return
            }
            guard self.lidMutationGeneration == gen else { return }
            self.state.lidAwakeEnabled = ok ? enabled : false
            if self.state.lidAwakeEnabled {
                self.dismissSafetyEvent()
            } else {
                self.localLidDeadlineUptime = nil
                self.state.lidAwakeRemainingSeconds = 0
            }
            self.setStatusMessage(ok ? nil : msg)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setFansAuto() {
        guard state.helperAvailability == .ready else {
            state.fanManualEnabled = false
            onStateChanged?()
            return
        }
        fanMutationGeneration &+= 1
        let gen = fanMutationGeneration
        state.fanManualEnabled = false
        state.statusMessage = nil
        updateHeartbeatState()
        onStateChanged?()
        pendingMutationCount += 1
        xpcClient.restoreAutoFans { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            guard self.state.helperAvailability == .ready, self.fanMutationGeneration == gen else { return }
            self.setStatusMessage(ok ? nil : "Auto restore: \(msg)")
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setFansManual(percent: Double, fans: [FanSnapshot]) {
        guard !fans.isEmpty else { return }
        guard state.helperAvailability == .ready else {
            state.fanManualEnabled = false
            setStatusMessage("Hardware Helper is not active")
            onStateChanged?()
            return
        }
        fanMutationGeneration &+= 1
        let gen = fanMutationGeneration
        let clampedPct = min(max(percent, 0.0), 100.0)
        state.fanManualEnabled = true
        state.fanManualPercent = clampedPct
        state.statusMessage = nil
        xpcClient.setHeartbeatActive(true)
        onStateChanged?()

        var batchFailed = false
        for fan in fans {
            let targetRPM = fan.minRPM + ((fan.maxRPM - fan.minRPM) * (clampedPct / 100.0))
            pendingMutationCount += 1
            xpcClient.setFanManual(fanIndex: fan.index, targetRPM: targetRPM) { [weak self] ok, msg in
                guard let self else { return }
                self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
                guard self.state.helperAvailability == .ready else {
                    self.state.fanManualEnabled = false
                    self.onStateChanged?()
                    return
                }
                guard self.fanMutationGeneration == gen else { return }
                if !ok {
                    batchFailed = true
                    self.state.fanManualEnabled = false
                    self.setStatusMessage(msg)
                } else if !batchFailed {
                    self.setStatusMessage(nil)
                }
                self.updateHeartbeatState()
                self.onStateChanged?()
            }
        }
    }

    func setBatteryChargeLimit(enabled: Bool, limitPercent: Int) {
        let clamped = min(max(limitPercent, 50), 95)
        let wasEnabled = state.batteryLimitEnabled
        state.batteryLimitPercent = clamped
        desiredBatteryLimitEnabled = enabled
        if !enabled && !wasEnabled {
            onStateChanged?()
            return
        }
        guard state.helperAvailability == .ready else {
            state.batteryLimitEnabled = false
            if enabled {
                setStatusMessage("Hardware Helper is not active")
            }
            onStateChanged?()
            return
        }
        batteryMutationGeneration &+= 1
        let gen = batteryMutationGeneration
        state.batteryLimitEnabled = enabled
        state.statusMessage = nil
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
        onStateChanged?()
        pendingMutationCount += 1
        xpcClient.setBatteryChargeLimit(
            enabled: enabled,
            limitPercent: clamped,
            hysteresisPercent: 5,
            syncMagSafeLED: true
        ) { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            guard self.state.helperAvailability == .ready else {
                self.state.batteryLimitEnabled = false
                self.onStateChanged?()
                return
            }
            guard self.batteryMutationGeneration == gen else { return }
            self.state.batteryLimitEnabled = ok ? enabled : false
            if !ok {
                self.desiredBatteryLimitEnabled = false
            }
            self.setStatusMessage(ok ? nil : msg)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func handleSystemWake() {
        wakeResyncWorkItem?.cancel()
        wakeResyncWorkItem = nil
        refreshHelperStatus()
        guard xpcClient.registrationState == .enabled else {
            onStateChanged?()
            return
        }

        verifyHelperReachability(restoreStandingBattery: false) { [weak self] reachable in
            guard let self, reachable else { return }
            if self.desiredBatteryLimitEnabled {
                let targetLimit = self.state.batteryLimitPercent
                self.logger.notice("System woke from sleep; re-asserting Battery Charge Limit (\(targetLimit)%)")
                self.setBatteryChargeLimit(enabled: true, limitPercent: targetLimit)
                let delayed = DispatchWorkItem { [weak self] in
                    guard let self,
                          self.desiredBatteryLimitEnabled,
                          self.state.helperAvailability == .ready
                    else { return }
                    self.setBatteryChargeLimit(enabled: true, limitPercent: self.state.batteryLimitPercent)
                }
                self.wakeResyncWorkItem = delayed
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: delayed)
            } else {
                self.syncFromHelper()
            }
        }
    }

    func shutdown() {
        statusClearWorkItem?.cancel()
        wakeResyncWorkItem?.cancel()
        desiredBatteryLimitEnabled = false
        if state.helperAvailability == .ready
            && (state.lidAwakeEnabled || state.fanManualEnabled || state.batteryLimitEnabled)
        {
            logger.notice("Reverting active hardware overrides on Litty exit")
            xpcClient.revertAllOverridesSync()
        } else {
            xpcClient.stopHeartbeat()
        }
    }

    private func handleConnectionLost(reason: String) {
        logger.warning("Hardware Helper connection lost: \(reason, privacy: .public)")
        wakeResyncWorkItem?.cancel()
        wakeResyncWorkItem = nil
        probeOutcome = .unreachable(reason: reason)
        resetOverrideStates()
        state.statusMessage = nil
        refreshHelperStatus()
        onStateChanged?()
    }

    private func resetOverrideStates() {
        state.lidAwakeEnabled = false
        state.lidAwakeRemainingSeconds = 0
        localLidDeadlineUptime = nil
        state.fanManualEnabled = false
        state.batteryLimitEnabled = false
        xpcClient.stopHeartbeat()
    }

    private func completePendingProbes(_ ok: Bool) {
        let callbacks = pendingProbeCompletions
        pendingProbeCompletions.removeAll()
        for cb in callbacks {
            cb(ok)
        }
    }

    private func setStatusMessage(_ message: String?) {
        statusClearWorkItem?.cancel()
        statusClearWorkItem = nil
        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        state.statusMessage = (trimmed?.isEmpty == false) ? trimmed : nil
        guard let shown = state.statusMessage else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state.statusMessage == shown else { return }
            self.state.statusMessage = nil
            self.onStateChanged?()
        }
        statusClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0, execute: work)
    }

    private func updateHeartbeatState() {
        let anyOverrideActive = state.helperAvailability == .ready
            && (state.fanManualEnabled || state.lidAwakeEnabled || state.batteryLimitEnabled)
        xpcClient.setHeartbeatActive(anyOverrideActive)
    }
}
