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

    /// Queries the live helper daemon (only if already enabled) so UI toggles always reflect ground truth.
    func syncFromHelper() {
        refreshHelperStatus()
        guard xpcClient.isDaemonEnabled else { return }
        xpcClient.getHelperStatus { [weak self] lidAwake, fanManual, batteryEnabled, batteryLimit, _ in
            guard let self else { return }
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
        state.statusMessage = result.message
        if result.status == .requiresApproval {
            permissionManager.openLoginItemsSettings()
        }
        onStateChanged?()
    }

    func uninstallHelper() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let res = await self.xpcClient.unregisterDaemon()
            self.state.helperStatus = self.xpcClient.daemonStatus
            self.state.lidAwakeEnabled = false
            self.state.fanManualEnabled = false
            self.state.batteryLimitEnabled = false
            self.state.statusMessage = res.message
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    // MARK: - Lid-Closed Keep-Awake

    func setLidClosedAwake(enabled: Bool, durationSeconds: Int) {
        state.lidAwakeDurationSeconds = durationSeconds
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
        xpcClient.setLidClosedAwake(
            enabled: enabled,
            durationSeconds: durationSeconds,
            limits: safetyLimits
        ) { [weak self] ok, msg in
            guard let self else { return }
            self.state.lidAwakeEnabled = ok ? enabled : false
            self.state.statusMessage = msg
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    // MARK: - Fan Speed Control

    func setFansAuto() {
        state.fanManualEnabled = false
        updateHeartbeatState()
        xpcClient.restoreAutoFans { [weak self] ok, msg in
            guard let self else { return }
            self.state.statusMessage = ok ? msg : "Auto restore: \(msg)"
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
            xpcClient.setFanManual(fanIndex: fan.index, targetRPM: targetRPM) { [weak self] ok, msg in
                guard let self else { return }
                if !ok {
                    self.state.fanManualEnabled = false
                }
                self.state.statusMessage = msg
                self.updateHeartbeatState()
                self.onStateChanged?()
            }
        }
    }

    // MARK: - Battery Charge Limit

    func setBatteryChargeLimit(enabled: Bool, limitPercent: Int) {
        let clamped = min(max(limitPercent, 50), 95)
        state.batteryLimitPercent = clamped
        if enabled {
            xpcClient.setHeartbeatActive(true)
        }
        xpcClient.setBatteryChargeLimit(
            enabled: enabled,
            limitPercent: clamped,
            hysteresisPercent: 5,
            syncMagSafeLED: true
        ) { [weak self] ok, msg in
            guard let self else { return }
            self.state.batteryLimitEnabled = ok ? enabled : false
            self.state.statusMessage = msg
            self.updateHeartbeatState()
            self.onStateChanged?()
        }
    }

    func shutdown() {
        if state.lidAwakeEnabled || state.fanManualEnabled || state.batteryLimitEnabled {
            logger.notice("Reverting active hardware overrides on Litty exit")
            xpcClient.revertAllOverridesSync()
        } else {
            xpcClient.stopHeartbeat()
        }
    }

    private func updateHeartbeatState() {
        let anyOverrideActive = state.fanManualEnabled || state.lidAwakeEnabled || state.batteryLimitEnabled
        xpcClient.setHeartbeatActive(anyOverrideActive)
    }
}
