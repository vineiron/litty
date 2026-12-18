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

    static func setHandlers(
        on connection: NSXPCConnection,
        onInterruption: @escaping @Sendable () -> Void,
        onInvalidation: @escaping @Sendable () -> Void
    ) {
        connection.interruptionHandler = {
            onInterruption()
        }
        connection.invalidationHandler = {
            onInvalidation()
        }
    }
}

final class HelperXPCClient {
    private struct PendingRequest {
        let timeoutTask: Task<Void, Never>
        let onSuccess: (Any) -> Void
        let onFailure: (String) -> Void
    }

    private let channel = LittyChannel.currentMainBundle
    private let logger = Logger(subsystem: LittyChannel.currentMainBundle.appBundleIdentifier, category: "xpc-client")
    let signingDisposition: HelperSigningDisposition = HelperSigningDisposition.inspectCurrentProcess()

    private var connection: NSXPCConnection?
    private var connectionGeneration: UInt64 = 0
    private var inFlightRequests: [UUID: PendingRequest] = [:]
    private var heartbeatTimer: Timer?
    private var activeOverrideActivity: NSObjectProtocol?
    private nonisolated(unsafe) var wakeObserver: NSObjectProtocol?

    var onHeartbeatTick: (() -> Void)?
    var onSystemWake: (() -> Void)?
    var onConnectionLost: ((String) -> Void)?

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

    var registrationState: HelperRegistrationState {
        switch daemonService.status {
        case .enabled:
            .enabled
        case .requiresApproval:
            .requiresApproval
        case .notRegistered, .notFound:
            .notRegistered
        @unknown default:
            .notRegistered
        }
    }

    var isDaemonEnabled: Bool {
        daemonService.status == .enabled
    }

    func registerDaemon() -> (status: SMAppService.Status, message: String) {
        let service = daemonService
        guard signingDisposition.canRunSMAppServiceDaemon else {
            logger.warning("Blocked SMAppService.register() on ad-hoc/unsigned build")
            return (
                service.status,
                "Ad-hoc builds cannot run macOS root daemons. Build locally with a Keychain signing certificate."
            )
        }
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

    func unregisterDaemon(shouldRevertOverrides: Bool) async -> (ok: Bool, message: String) {
        if shouldRevertOverrides {
            revertAllOverridesSync()
        } else {
            stopHeartbeat()
            invalidateConnection()
        }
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

    func ping(
        timeoutSeconds: TimeInterval = 2.0,
        completion: @escaping @MainActor (Bool, String) -> Void
    ) {
        executeRequest(
            timeoutSeconds: timeoutSeconds,
            notifyDropOnFailure: false,
            invoke: { proxy, reply in
                proxy.ping { ok, msg in
                    reply((ok, msg))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { reason in
                completion(false, reason)
            }
        )
    }

    func getHelperStatus(
        completion: @escaping @MainActor (Bool, Bool, Bool, Int, String) -> Void,
        onFailure: (@MainActor (String) -> Void)? = nil
    ) {
        executeRequest(
            timeoutSeconds: 2.5,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.getHelperStatus { lidAwake, fanManual, batteryEnabled, batteryLimit, backend in
                    reply((lidAwake, fanManual, batteryEnabled, batteryLimit, backend))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1, result.2, result.3, result.4)
            },
            onFailure: { reason in
                onFailure?(reason)
            }
        )
    }

    func getLidAwakeRemainingSeconds(
        completion: @escaping @MainActor (Int) -> Void
    ) {
        executeRequest(
            timeoutSeconds: 2.5,
            notifyDropOnFailure: false,
            invoke: { proxy, reply in
                proxy.getLidAwakeRemainingSeconds { remaining in
                    reply(remaining)
                }
            },
            onSuccess: { remaining in
                completion(remaining)
            },
            onFailure: { _ in }
        )
    }

    func getLastSafetyEvent(
        completion: @escaping @MainActor (String, Double) -> Void
    ) {
        executeRequest(
            timeoutSeconds: 2.5,
            notifyDropOnFailure: false,
            invoke: { proxy, reply in
                proxy.getLastSafetyEvent { message, timestamp in
                    reply((message, timestamp))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { _ in }
        )
    }

    func clearLastSafetyEvent() {
        executeRequest(
            timeoutSeconds: 2.0,
            notifyDropOnFailure: false,
            invoke: { proxy, reply in
                proxy.clearLastSafetyEvent { ok in
                    reply(ok)
                }
            },
            onSuccess: { _ in },
            onFailure: { _ in }
        )
    }

    func setLidClosedAwake(
        enabled: Bool,
        durationSeconds: Int,
        limits: SafetyLimits,
        completion: @escaping @MainActor (Bool, String) -> Void
    ) {
        executeRequest(
            timeoutSeconds: 3.0,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.setLidClosedAwake(
                    enabled,
                    durationSeconds: durationSeconds,
                    batteryFloorPercent: limits.clamshellBatteryFloorPercent,
                    maxBatteryTempC: limits.clamshellMaxBatteryTempC,
                    maxSoCTempC: limits.clamshellMaxSoCTempC
                ) { ok, msg in
                    reply((ok, msg))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { reason in
                completion(false, reason)
            }
        )
    }

    func setFanManual(
        fanIndex: Int,
        targetRPM: Double,
        completion: @escaping @MainActor (Bool, String) -> Void
    ) {
        executeRequest(
            timeoutSeconds: 3.0,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.setFanManual(fanIndex: fanIndex, targetRPM: targetRPM) { ok, msg in
                    reply((ok, msg))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { reason in
                completion(false, reason)
            }
        )
    }

    func restoreAutoFans(completion: @escaping @MainActor (Bool, String) -> Void) {
        executeRequest(
            timeoutSeconds: 3.0,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.restoreAutoFans { ok, msg in
                    reply((ok, msg))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { reason in
                completion(false, reason)
            }
        )
    }

    func setBatteryChargeLimit(
        enabled: Bool,
        limitPercent: Int,
        hysteresisPercent: Int = 5,
        syncMagSafeLED: Bool = true,
        completion: @escaping @MainActor (Bool, String) -> Void
    ) {
        executeRequest(
            timeoutSeconds: 3.0,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.setBatteryChargeLimit(
                    enabled,
                    limitPercent: limitPercent,
                    hysteresisPercent: hysteresisPercent,
                    syncMagSafeLED: syncMagSafeLED
                ) { ok, msg in
                    reply((ok, msg))
                }
            },
            onSuccess: { result in
                completion(result.0, result.1)
            },
            onFailure: { reason in
                completion(false, reason)
            }
        )
    }

    func revertAllOverridesSync() {
        stopHeartbeat()
        guard isDaemonEnabled, let conn = activeConnection() else {
            invalidateConnection()
            return
        }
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
        executeRequest(
            timeoutSeconds: 2.5,
            notifyDropOnFailure: true,
            invoke: { proxy, reply in
                proxy.heartbeat { ok in
                    reply(ok)
                }
            },
            onSuccess: { [weak self] _ in
                self?.onHeartbeatTick?()
            },
            onFailure: { _ in }
        )
    }

    private func executeRequest<Value: Sendable>(
        timeoutSeconds: TimeInterval,
        notifyDropOnFailure: Bool,
        invoke: (LittyHelperProtocol, @escaping @Sendable (Value) -> Void) -> Void,
        onSuccess: @escaping (Value) -> Void,
        onFailure: @escaping (String) -> Void
    ) {
        guard isDaemonEnabled, let conn = activeConnection() else {
            onFailure("Hardware Helper not enabled")
            return
        }

        let callID = UUID()
        let log = self.logger
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(timeoutSeconds))
            guard !Task.isCancelled, let self else { return }
            guard let pending = self.inFlightRequests.removeValue(forKey: callID) else { return }
            let reason = "Hardware Helper did not respond"
            log.error("XPC request timed out after \(timeoutSeconds, privacy: .public)s")
            self.invalidateConnection()
            pending.onFailure(reason)
            self.failAllInFlightRequests(reason: reason)
            if notifyDropOnFailure {
                self.stopHeartbeat()
                self.onConnectionLost?(reason)
            }
        }

        inFlightRequests[callID] = PendingRequest(
            timeoutTask: timeoutTask,
            onSuccess: { raw in
                if let typed = raw as? Value {
                    onSuccess(typed)
                }
            },
            onFailure: onFailure
        )

        guard let proxy = XPCBridge.makeProxy(connection: conn, onError: { [weak self] error in
            let desc = error.localizedDescription
            log.error("XPC error: \(desc, privacy: .public)")
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let pending = self.inFlightRequests.removeValue(forKey: callID) else { return }
                pending.timeoutTask.cancel()
                let reason = "Hardware Helper unreachable"
                self.invalidateConnection()
                pending.onFailure(reason)
                self.failAllInFlightRequests(reason: reason)
                if notifyDropOnFailure {
                    self.stopHeartbeat()
                    self.onConnectionLost?(reason)
                }
            }
        }) else {
            if let pending = inFlightRequests.removeValue(forKey: callID) {
                pending.timeoutTask.cancel()
                pending.onFailure("Hardware Helper unavailable")
            }
            return
        }

        invoke(proxy) { [weak self] value in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard let pending = self.inFlightRequests.removeValue(forKey: callID) else { return }
                pending.timeoutTask.cancel()
                pending.onSuccess(value)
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
        connectionGeneration &+= 1
        let gen = connectionGeneration
        let log = self.logger
        XPCBridge.setHandlers(
            on: conn,
            onInterruption: { [weak self] in
                log.warning("XPC connection to LittyHelper interrupted")
                Task { @MainActor [weak self] in
                    guard let self, self.connectionGeneration == gen else { return }
                    self.handleConnectionDropped(reason: "Hardware Helper stopped responding")
                }
            },
            onInvalidation: { [weak self] in
                log.info("XPC connection to LittyHelper invalidated")
                Task { @MainActor [weak self] in
                    guard let self, self.connectionGeneration == gen else { return }
                    self.handleConnectionDropped(reason: "Hardware Helper connection closed")
                }
            }
        )
        conn.resume()
        self.connection = conn
        return conn
    }

    private func handleConnectionDropped(reason: String) {
        let hadActiveOverridesOrRequests = !inFlightRequests.isEmpty || heartbeatTimer != nil
        invalidateConnection()
        stopHeartbeat()
        failAllInFlightRequests(reason: reason)
        if hadActiveOverridesOrRequests {
            onConnectionLost?(reason)
        }
    }

    private func failAllInFlightRequests(reason: String) {
        let pending = Array(inFlightRequests.values)
        inFlightRequests.removeAll()
        for req in pending {
            req.timeoutTask.cancel()
            req.onFailure(reason)
        }
    }

    private func invalidateConnection() {
        connectionGeneration &+= 1
        let existing = connection
        connection = nil
        existing?.invalidate()
    }
}
