import AppKit
import Foundation
import LittyCore
import OSLog
import ServiceManagement

/// Lazy Mach XPC client talking to the opt-in `LittyHelper` root daemon (`SMAppService.daemon`).
final class HelperXPCClient {
    private let channel = LittyChannel.currentMainBundle
    private let logger = Logger(subsystem: LittyChannel.currentMainBundle.appBundleIdentifier, category: "xpc-client")
    private var connection: NSXPCConnection?
    private var heartbeatTimer: Timer?
    private var activeOverrideActivity: NSObjectProtocol?
    private nonisolated(unsafe) var wakeObserver: NSObjectProtocol?

    init() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.heartbeatTimer != nil else { return }
                self.sendHeartbeat()
            }
        }
    }

    deinit {
        if let obs = wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
    }

    private var daemonService: SMAppService {
        SMAppService.daemon(plistName: channel.daemonPlistName)
    }

    var daemonStatus: SMAppService.Status {
        daemonService.status
    }

    var isDaemonEnabled: Bool {
        daemonService.status == .enabled
    }

    /// Explicitly registers the opt-in LaunchDaemon. Only called when the user clicks "Enable Helper".
    func registerDaemon() -> (status: SMAppService.Status, message: String) {
        let service = daemonService
        do {
            try service.register()
            let current = service.status
            switch current {
            case .enabled:
                logger.notice("LittyHelper daemon registered and enabled")
                return (current, "Hardware Helper enabled")
            case .requiresApproval:
                logger.notice("LittyHelper requires user approval in System Settings -> Login Items")
                return (current, "Approve Litty in System Settings -> Login Items")
            default:
                return (current, "Helper status: \(current.rawValue)")
            }
        } catch {
            logger.error("SMAppService.register() failed: \(error.localizedDescription)")
            return (service.status, "Sign Litty with a Keychain certificate to register Helper (\(error.localizedDescription))")
        }
    }

    func unregisterDaemon() async -> (ok: Bool, message: String) {
        // Always revert any active overrides BEFORE unregistering the daemon.
        revertAllOverridesSync()
        do {
            try await daemonService.unregister()
            logger.notice("LittyHelper daemon unregistered cleanly")
            return (true, "Hardware Helper uninstalled")
        } catch {
            logger.error("SMAppService.unregister() failed: \(error.localizedDescription)")
            return (false, error.localizedDescription)
        }
    }

    // MARK: - Universal Dead-Man's Switch Heartbeat (Active ONLY While Any Override Is Engaged)

    func setHeartbeatActive(_ active: Bool) {
        if active {
            if activeOverrideActivity == nil {
                // Prevent macOS App Nap from throttling our 4s heartbeat and prevent
                // Sudden Termination from bypassing clean hardware revert on quit.
                activeOverrideActivity = ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiatedAllowingIdleSystemSleep, .suddenTerminationDisabled],
                    reason: "Litty active hardware override safety heartbeat"
                )
            }
            guard heartbeatTimer == nil else { return }
            let timer = Timer(timeInterval: 4.0, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.sendHeartbeat()
                }
            }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)
            heartbeatTimer = timer
            sendHeartbeat()
        } else {
            stopHeartbeat()
        }
    }

    func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        if let token = activeOverrideActivity {
            ProcessInfo.processInfo.endActivity(token)
            activeOverrideActivity = nil
        }
    }

    // MARK: - Typed XPC Calls

    func getHelperStatus(
        completion: @escaping @MainActor @Sendable (Bool, Bool, Bool, Int, String) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.getHelperStatus { lidAwake, fanManual, batteryEnabled, batteryLimit, backend in
            Task { @MainActor in
                completion(lidAwake, fanManual, batteryEnabled, batteryLimit, backend)
            }
        }
    }

    func setLidClosedAwake(
        enabled: Bool,
        durationSeconds: Int,
        limits: SafetyLimits,
        completion: @escaping @MainActor @Sendable (Bool, String) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { msg in completion(false, msg) }) else {
            completion(false, "Hardware Helper not enabled")
            return
        }
        proxy.setLidClosedAwake(
            enabled,
            durationSeconds: durationSeconds,
            batteryFloorPercent: limits.clamshellBatteryFloorPercent,
            maxBatteryTempC: limits.clamshellMaxBatteryTempC,
            maxSoCTempC: limits.clamshellMaxSoCTempC
        ) { ok, msg in
            Task { @MainActor in
                completion(ok, msg)
            }
        }
    }

    func setFanManual(
        fanIndex: Int,
        targetRPM: Double,
        completion: @escaping @MainActor @Sendable (Bool, String) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { msg in completion(false, msg) }) else {
            completion(false, "Hardware Helper not enabled")
            return
        }
        proxy.setFanManual(fanIndex: fanIndex, targetRPM: targetRPM) { ok, msg in
            Task { @MainActor in
                completion(ok, msg)
            }
        }
    }

    func restoreAutoFans(completion: @escaping @MainActor @Sendable (Bool, String) -> Void) {
        guard let proxy = remoteProxy(onError: { msg in completion(false, msg) }) else {
            completion(false, "Hardware Helper not enabled")
            return
        }
        proxy.restoreAutoFans { ok, msg in
            Task { @MainActor in
                completion(ok, msg)
            }
        }
    }

    func setBatteryChargeLimit(
        enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int = 5,
        syncMagSafeLED: Bool = true,
        completion: @escaping @MainActor @Sendable (Bool, String) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { msg in completion(false, msg) }) else {
            completion(false, "Hardware Helper not enabled")
            return
        }
        proxy.setBatteryChargeLimit(
            enabled,
            limitPercent: limitPercent,
            hysteresisPercent: hysteresisPercent,
            syncMagSafeLED: syncMagSafeLED
        ) { ok, msg in
            Task { @MainActor in
                completion(ok, msg)
            }
        }
    }

    func revertAllOverridesSync() {
        stopHeartbeat()
        guard isDaemonEnabled, let conn = activeConnection() else { return }
        let sem = DispatchSemaphore(value: 0)
        let proxy = conn.remoteObjectProxyWithErrorHandler { _ in
            sem.signal()
        } as? LittyHelperProtocol
        proxy?.revertAllOverrides { _ in
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 0.5)
        invalidateConnection()
    }

    // MARK: - Connection Lifecycle

    private func sendHeartbeat() {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.heartbeat { _ in }
    }

    private func remoteProxy(onError: @escaping @MainActor @Sendable (String) -> Void) -> LittyHelperProtocol? {
        guard isDaemonEnabled, let conn = activeConnection() else { return nil }
        return conn.remoteObjectProxyWithErrorHandler { [weak self] error in
            self?.logger.error("XPC error: \(error.localizedDescription)")
            Task { @MainActor in
                onError("Helper connection error: \(error.localizedDescription)")
            }
        } as? LittyHelperProtocol
    }

    private func activeConnection() -> NSXPCConnection? {
        if let existing = connection {
            return existing
        }
        let conn = NSXPCConnection(
            machServiceName: channel.machServiceName,
            options: .privileged
        )
        conn.remoteObjectInterface = NSXPCInterface(with: LittyHelperProtocol.self)
        conn.invalidationHandler = { [weak self] in
            Task { @MainActor in
                self?.connection = nil
            }
        }
        conn.resume()
        self.connection = conn
        return conn
    }

    private func invalidateConnection() {
        connection?.invalidate()
        connection = nil
    }
}
