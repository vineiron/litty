import Foundation
import LittyCore
import OSLog
import ServiceManagement

struct HardwareControlState: Equatable {
    var helperStatus: SMAppService.Status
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
}

final class HardwareControlModule {
    private let logger = Logger(subsystem: "dev.litty.app", category: "hw-control")
    private let xpcClient: HelperXPCClient
    private let permissionManager: PermissionManager
    private let safetyLimits: SafetyLimits

    private var pendingMutationCount: Int = 0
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
        self.state = HardwareControlState(
            helperStatus: xpcClient.daemonStatus,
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
    }

    func applyStandingPreferencesOnLaunch() {
        refreshHelperStatus()
        guard xpcClient.isDaemonEnabled else { return }
        if desiredBatteryLimitEnabled {
            logger.notice("Restoring standing Battery Charge Limit (\(self.state.batteryLimitPercent)%) on launch")
            setBatteryChargeLimit(enabled: true, limitPercent: state.batteryLimitPercent)
        } else {
            syncFromHelper()
        }
    }

    func refreshHelperStatus() {
        let newStatus = xpcClient.daemonStatus
        state.helperStatus = newStatus
        if newStatus == .enabled {
            state.persistentHelperMessage = nil
        }
    }

    func syncFromHelper() {
        refreshHelperStatus()
        guard xpcClient.isDaemonEnabled, pendingMutationCount == 0 else { return }
        xpcClient.getHelperStatus { [weak self] lidAwake, fanManual, batteryEnabled, batteryLimit, _ in
            guard let self, self.pendingMutationCount == 0 else { return }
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
        guard xpcClient.isDaemonEnabled else { return }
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
        xpcClient.clearLastSafetyEvent()
        onStateChanged?()
    }

    func enableHelper() {
        let result = xpcClient.registerDaemon()
        state.helperStatus = result.status
        if result.status == .enabled {
            state.persistentHelperMessage = nil
            state.statusMessage = nil
            if desiredBatteryLimitEnabled {
                setBatteryChargeLimit(enabled: true, limitPercent: state.batteryLimitPercent)
            }
        } else if result.status == .requiresApproval {
            state.persistentHelperMessage = "Approve Litty in System Settings → Login Items"
            permissionManager.openLoginItemsSettings()
        } else {
            state.persistentHelperMessage = result.message
        }
        onStateChanged?()
    }

    func uninstallHelper() {
        pendingMutationCount += 1
        desiredBatteryLimitEnabled = false
        wakeResyncWorkItem?.cancel()
        wakeResyncWorkItem = nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            let res = await self.xpcClient.unregisterDaemon()
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.state.helperStatus = self.xpcClient.daemonStatus
            self.state.lidAwakeEnabled = false
            self.state.lidAwakeRemainingSeconds = 0
            self.state.fanManualEnabled = false
            self.state.batteryLimitEnabled = false
            self.state.persistentHelperMessage = res.ok ? nil : res.message
            self.state.lastSafetyEventMessage = nil
            self.state.hasUnacknowledgedSafetyEvent = false
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setLidClosedAwake(enabled: Bool, durationSeconds: Int) {
        let wasEnabled = state.lidAwakeEnabled
        state.lidAwakeDurationSeconds = durationSeconds
        if !enabled && !wasEnabled {
            onStateChanged?()
            return
        }
        state.lidAwakeEnabled = enabled
        if enabled {
            if durationSeconds > 0 {
                localLidDeadlineUptime = ProcessInfo.processInfo.systemUptime + TimeInterval(durationSeconds)
                state.lidAwakeRemainingSeconds = durationSeconds
            } else {
                localLidDeadlineUptime = nil
                state.lidAwakeRemainingSeconds = -1
            }
            dismissSafetyEvent()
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
            self.state.lidAwakeEnabled = ok ? enabled : false
            if !self.state.lidAwakeEnabled {
                self.state.lidAwakeRemainingSeconds = 0
            }
            self.setStatusMessage(ok ? nil : msg)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setFansAuto() {
        state.fanManualEnabled = false
        state.statusMessage = nil
        updateHeartbeatState()
        onStateChanged?()
        pendingMutationCount += 1
        xpcClient.restoreAutoFans { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.setStatusMessage(ok ? nil : "Auto restore: \(msg)")
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setFansManual(percent: Double, fans: [FanSnapshot]) {
        guard !fans.isEmpty else { return }
        let clampedPct = min(max(percent, 0.0), 100.0)
        state.fanManualEnabled = true
        state.fanManualPercent = clampedPct
        state.statusMessage = nil
        xpcClient.setHeartbeatActive(true)
        onStateChanged?()

        for fan in fans {
            let targetRPM = fan.minRPM + ((fan.maxRPM - fan.minRPM) * (clampedPct / 100.0))
            pendingMutationCount += 1
            xpcClient.setFanManual(fanIndex: fan.index, targetRPM: targetRPM) { [weak self] ok, msg in
                guard let self else { return }
                self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
                if !ok {
                    self.state.fanManualEnabled = false
                }
                self.setStatusMessage(ok ? nil : msg)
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
        guard xpcClient.isDaemonEnabled else { return }

        if desiredBatteryLimitEnabled {
            let targetLimit = state.batteryLimitPercent
            logger.notice("System woke from sleep; re-asserting Battery Charge Limit (\(targetLimit)%)")
            setBatteryChargeLimit(enabled: true, limitPercent: targetLimit)
            let delayed = DispatchWorkItem { [weak self] in
                guard let self, self.desiredBatteryLimitEnabled, self.xpcClient.isDaemonEnabled else { return }
                self.setBatteryChargeLimit(enabled: true, limitPercent: self.state.batteryLimitPercent)
            }
            wakeResyncWorkItem = delayed
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: delayed)
        } else {
            syncFromHelper()
        }
    }

    func shutdown() {
        statusClearWorkItem?.cancel()
        wakeResyncWorkItem?.cancel()
        desiredBatteryLimitEnabled = false
        if state.lidAwakeEnabled || state.fanManualEnabled || state.batteryLimitEnabled {
            logger.notice("Reverting active hardware overrides on Litty exit")
            xpcClient.revertAllOverridesSync()
        } else {
            xpcClient.stopHeartbeat()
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
        let anyOverrideActive = state.fanManualEnabled || state.lidAwakeEnabled || state.batteryLimitEnabled
        xpcClient.setHeartbeatActive(anyOverrideActive)
    }
}
