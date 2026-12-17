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
    var statusMessage: String?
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
    private var desiredBatteryLimitEnabled: Bool = false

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
        self.state = HardwareControlState(
            helperStatus: xpcClient.daemonStatus,
            lidAwakeEnabled: false,
            lidAwakeDurationSeconds: config.lidAwakeDurationSeconds,
            lidAwakeRemainingSeconds: 0,
            fanManualEnabled: false,
            fanManualPercent: 40.0,
            batteryLimitEnabled: false,
            batteryLimitPercent: config.batteryLimitPercent,
            statusMessage: nil
        )
        self.xpcClient.onHeartbeatTick = { [weak self] in
            self?.syncFromHelper()
        }
    }

    func refreshHelperStatus() {
        state.helperStatus = xpcClient.daemonStatus
    }

    func syncFromHelper() {
        refreshHelperStatus()
        guard xpcClient.isDaemonEnabled, pendingMutationCount == 0 else { return }
        xpcClient.getHelperStatus { [weak self] lidAwake, fanManual, batteryEnabled, batteryLimit, _ in
            guard let self, self.pendingMutationCount == 0 else { return }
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

    func enableHelper() {
        let result = xpcClient.registerDaemon()
        state.helperStatus = result.status
        setStatusMessage(result.status == .enabled ? nil : result.message)
        if result.status == .requiresApproval {
            permissionManager.openLoginItemsSettings()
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
            self.setStatusMessage(res.ok ? nil : res.message)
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: work)
    }

    private func updateHeartbeatState() {
        let anyOverrideActive = state.fanManualEnabled || state.lidAwakeEnabled || state.batteryLimitEnabled
        xpcClient.setHeartbeatActive(anyOverrideActive)
    }
}
