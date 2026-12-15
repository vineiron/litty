import Foundation
import LittyCore
import OSLog
import ServiceManagement

struct HardwareControlState: Equatable {
    var helperStatus: SMAppService.Status
    var lidAwakeEnabled: Bool
    var lidAwakeDurationSeconds: Int
    var fanManualEnabled: Bool
    var fanManualPercent: Double
    var batteryLimitEnabled: Bool
    var batteryLimitPercent: Int
    var statusMessage: String?
}

/// Coordinates Lid-Closed Keep-Awake, Fan Speed Control, and Battery Charge Limit
/// via the opt-in `LittyHelper` privileged daemon.
final class HardwareControlModule {
    private let logger = Logger(subsystem: "dev.litty.app", category: "hw-control")
    private let xpcClient: HelperXPCClient
    private let permissionManager: PermissionManager
    private let safetyLimits: SafetyLimits

    private var pendingMutationCount: Int = 0
    private var statusClearWorkItem: DispatchWorkItem?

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
            fanManualEnabled: false,
            fanManualPercent: 40.0,
            batteryLimitEnabled: false,
            batteryLimitPercent: config.batteryLimitPercent,
            statusMessage: nil
        )
    }

    func refreshHelperStatus() {
        state.helperStatus = xpcClient.daemonStatus
    }

    /// Queries the live helper daemon (only if already enabled and no user mutation is in flight)
    /// so UI toggles always reflect ground truth without ever racing a user click.
    func syncFromHelper() {
        refreshHelperStatus()
        guard xpcClient.isDaemonEnabled, pendingMutationCount == 0 else { return }
        xpcClient.getHelperStatus { [weak self] lidAwake, fanManual, batteryEnabled, batteryLimit, _ in
            guard let self, self.pendingMutationCount == 0 else { return }
            let changed =
                self.state.lidAwakeEnabled != lidAwake
                || self.state.fanManualEnabled != fanManual
                || self.state.batteryLimitEnabled != batteryEnabled
            self.state.lidAwakeEnabled = lidAwake
            self.state.fanManualEnabled = fanManual
            self.state.batteryLimitEnabled = batteryEnabled
            if batteryEnabled && batteryLimit >= 50 && batteryLimit <= 95 {
                self.state.batteryLimitPercent = batteryLimit
            }
            self.updateHeartbeatState()
            if changed {
                self.onStateChanged?()
            }
        }
    }

    func enableHelper() {
        let result = xpcClient.registerDaemon()
        state.helperStatus = result.status
        setStatusMessage(result.message, autoClear: result.status == .enabled)
        if result.status == .requiresApproval {
            permissionManager.openLoginItemsSettings()
        }
        onStateChanged?()
    }

    func uninstallHelper() {
        pendingMutationCount += 1
        Task { @MainActor [weak self] in
            guard let self else { return }
            let res = await self.xpcClient.unregisterDaemon()
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.state.helperStatus = self.xpcClient.daemonStatus
            self.state.lidAwakeEnabled = false
            self.state.fanManualEnabled = false
            self.state.batteryLimitEnabled = false
            self.setStatusMessage(res.message, autoClear: res.ok)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    // MARK: - Lid-Closed Keep-Awake

    func setLidClosedAwake(enabled: Bool, durationSeconds: Int) {
        let wasEnabled = state.lidAwakeEnabled
        state.lidAwakeDurationSeconds = durationSeconds
        if !enabled && !wasEnabled {
            onStateChanged?()
            return
        }
        state.lidAwakeEnabled = enabled
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
        pendingMutationCount += 1
        xpcClient.setLidClosedAwake(
            enabled: enabled,
            durationSeconds: durationSeconds,
            limits: safetyLimits
        ) { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.state.lidAwakeEnabled = ok ? enabled : false
            self.setStatusMessage(msg, autoClear: ok)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    // MARK: - Fan Speed Control

    func setFansAuto() {
        state.fanManualEnabled = false
        updateHeartbeatState()
        pendingMutationCount += 1
        xpcClient.restoreAutoFans { [weak self] ok, msg in
            guard let self else { return }
            self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
            self.setStatusMessage(ok ? msg : "Auto restore: \(msg)", autoClear: ok)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func setFansManual(percent: Double, fans: [FanSnapshot]) {
        guard !fans.isEmpty else { return }
        let clampedPct = min(max(percent, 0.0), 100.0)
        state.fanManualEnabled = true
        state.fanManualPercent = clampedPct
        xpcClient.setHeartbeatActive(true)

        for fan in fans {
            let targetRPM = fan.minRPM + ((fan.maxRPM - fan.minRPM) * (clampedPct / 100.0))
            pendingMutationCount += 1
            xpcClient.setFanManual(fanIndex: fan.index, targetRPM: targetRPM) { [weak self] ok, msg in
                guard let self else { return }
                self.pendingMutationCount = max(0, self.pendingMutationCount - 1)
                if !ok {
                    self.state.fanManualEnabled = false
                }
                self.setStatusMessage(msg, autoClear: ok)
                self.updateHeartbeatState()
                self.onStateChanged?()
            }
        }
    }

    // MARK: - Battery Charge Limit

    func setBatteryChargeLimit(enabled: Bool, limitPercent: Int) {
        let clamped = min(max(limitPercent, 50), 95)
        let wasEnabled = state.batteryLimitEnabled
        state.batteryLimitPercent = clamped
        if !enabled && !wasEnabled {
            onStateChanged?()
            return
        }
        state.batteryLimitEnabled = enabled
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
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
            self.setStatusMessage(msg, autoClear: ok)
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func shutdown() {
        statusClearWorkItem?.cancel()
        if state.lidAwakeEnabled || state.fanManualEnabled || state.batteryLimitEnabled {
            logger.notice("Reverting active hardware overrides on Litty exit")
            xpcClient.revertAllOverridesSync()
        } else {
            xpcClient.stopHeartbeat()
        }
    }

    private func setStatusMessage(_ message: String?, autoClear: Bool) {
        statusClearWorkItem?.cancel()
        statusClearWorkItem = nil
        state.statusMessage = message
        guard autoClear, let message, !message.isEmpty else { return }

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.state.statusMessage == message else { return }
            self.state.statusMessage = nil
            self.onStateChanged?()
        }
        statusClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    private func updateHeartbeatState() {
        let anyOverrideActive = state.fanManualEnabled || state.lidAwakeEnabled || state.batteryLimitEnabled
        xpcClient.setHeartbeatActive(anyOverrideActive)
    }
}
