import AppKit
import Foundation
import LittyCore
import OSLog
import ServiceManagement

private nonisolated enum XPCBridge {
    static func makeProxy(
        connection: NSXPCConnection,
        onError: @escaping @Sendable (Error) -> Void
    ) -> LittyHelperProtocol? {
        connection.remoteObjectProxyWithErrorHandler { error in
            onError(error)
        } as? LittyHelperProtocol
    }

    static func setInvalidationHandler(
        on connection: NSXPCConnection,
        handler: @escaping @Sendable () -> Void
    ) {
        connection.invalidationHandler = {
            handler()
        }
    }
}

final class HelperXPCClient {
    private let channel = LittyChannel.currentMainBundle
    private let logger = Logger(subsystem: LittyChannel.currentMainBundle.appBundleIdentifier, category: "xpc-client")
    private var connection: NSXPCConnection?
    private var heartbeatTimer: Timer?
    private var activeOverrideActivity: NSObjectProtocol?
    private nonisolated(unsafe) var wakeObserver: NSObjectProtocol?
    var onHeartbeatTick: (() -> Void)?
    var onSystemWake: (() -> Void)?

    init() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.heartbeatTimer != nil {
                    self.sendHeartbeat()
                }
                self.onSystemWake?()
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

    func setHeartbeatActive(_ active: Bool) {
        if active {
            if activeOverrideActivity == nil {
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

    func getLidAwakeRemainingSeconds(
        completion: @escaping @MainActor @Sendable (Int) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.getLidAwakeRemainingSeconds { remaining in
            Task { @MainActor in
                completion(remaining)
            }
        }
    }

    func getLastSafetyEvent(
        completion: @escaping @MainActor @Sendable (String, Double) -> Void
    ) {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.getLastSafetyEvent { message, timestamp in
            Task { @MainActor in
                completion(message, timestamp)
            }
        }
    }

    func clearLastSafetyEvent() {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.clearLastSafetyEvent { _ in }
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
        guard let proxy = XPCBridge.makeProxy(connection: conn, onError: { _ in
            sem.signal()
        }) else {
            invalidateConnection()
            return
        }
        proxy.revertAllOverrides { _ in
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 0.5)
        invalidateConnection()
    }

    private func sendHeartbeat() {
        guard let proxy = remoteProxy(onError: { _ in }) else { return }
        proxy.heartbeat { [weak self] _ in
            Task { @MainActor in
                self?.onHeartbeatTick?()
            }
        }
    }

    private func remoteProxy(onError: @escaping @MainActor @Sendable (String) -> Void) -> LittyHelperProtocol? {
        guard isDaemonEnabled, let conn = activeConnection() else { return nil }
        let log = self.logger
        return XPCBridge.makeProxy(connection: conn) { error in
            let desc = error.localizedDescription
            log.error("XPC error: \(desc, privacy: .public)")
            Task { @MainActor in
                onError("Helper connection error: \(desc)")
            }
        }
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
        XPCBridge.setInvalidationHandler(on: conn) { [weak self] in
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
