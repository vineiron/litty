import AppKit
import ApplicationServices
import CoreGraphics
import LittyCore
import ServiceManagement

enum PermissionState: Equatable {
    case granted
    case notGranted
    case requiresApproval

    var label: String {
        switch self {
        case .granted: "Granted"
        case .notGranted: "Not Granted"
        case .requiresApproval: "Needs Approval"
        }
    }
}

struct PermissionSnapshot: Equatable {
    let accessibility: PermissionState
    let screenRecording: PermissionState
    let privilegedHelper: PermissionState
}

final class PermissionManager {
    private var helperPlistName: String {
        LittyChannel.currentMainBundle.daemonPlistName
    }

    private var activeWatchTimer: Timer?
    private var activeWatchDeadline: TimeInterval = 0
    private var activeWatchCheck: (() -> Bool)?
    private var activeWatchOnGranted: (() -> Void)?
    private nonisolated(unsafe) var activeWatchAppObserver: NSObjectProtocol?

    deinit {
        if let obs = activeWatchAppObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func watchForGrant(
        timeoutSeconds: TimeInterval = 90.0,
        check: @escaping () -> Bool,
        onGranted: @escaping () -> Void
    ) {
        stopWatching()
        if check() {
            onGranted()
            return
        }
        activeWatchCheck = check
        activeWatchOnGranted = onGranted
        activeWatchDeadline = ProcessInfo.processInfo.systemUptime + timeoutSeconds

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluateWatch()
            }
        }
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        activeWatchTimer = timer

        activeWatchAppObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.evaluateWatch()
            }
        }
    }

    func stopWatching() {
        activeWatchTimer?.invalidate()
        activeWatchTimer = nil
        activeWatchCheck = nil
        activeWatchOnGranted = nil
        if let obs = activeWatchAppObserver {
            NotificationCenter.default.removeObserver(obs)
            activeWatchAppObserver = nil
        }
    }

    private func evaluateWatch() {
        guard let check = activeWatchCheck, let onGranted = activeWatchOnGranted else {
            stopWatching()
            return
        }
        if check() {
            stopWatching()
            onGranted()
            return
        }
        if ProcessInfo.processInfo.systemUptime >= activeWatchDeadline {
            stopWatching()
        }
    }

    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    var isScreenRecordingGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    var launchAtLoginStatus: LaunchAtLoginServiceStatus {
        switch SMAppService.mainApp.status {
        case .notRegistered: .notRegistered
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        @unknown default: .notRegistered
        }
    }

    var isLaunchAtLoginEnabled: Bool {
        launchAtLoginStatus == .enabled
    }

    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> LaunchAtLoginPresentation {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
            return LaunchAtLoginPresentation.resolve(status: launchAtLoginStatus)
        } catch {
            return LaunchAtLoginPresentation.resolve(
                status: launchAtLoginStatus,
                actionError: error.localizedDescription
            )
        }
    }

    func requestAccessibilityPrompt() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue!] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func requestScreenRecordingPrompt() {
        _ = CGRequestScreenCaptureAccess()
    }

    func currentSnapshot() -> PermissionSnapshot {
        let axState: PermissionState = AXIsProcessTrusted() ? .granted : .notGranted
        let screenState: PermissionState = CGPreflightScreenCaptureAccess() ? .granted : .notGranted

        let helperService = SMAppService.daemon(plistName: helperPlistName)
        let helperState: PermissionState = switch helperService.status {
        case .enabled: .granted
        case .requiresApproval: .requiresApproval
        case .notRegistered, .notFound: .notGranted
        @unknown default: .notGranted
        }

        return PermissionSnapshot(
            accessibility: axState,
            screenRecording: screenState,
            privilegedHelper: helperState
        )
    }

    func openAccessibilitySettings() {
        openPrivacyPane(anchor: "Privacy_Accessibility")
    }

    func openScreenRecordingSettings() {
        if !isScreenRecordingGranted {
            let key = AppConfig.defaultsKeyPrefix + "pendingScreenRecordingReopenAt"
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: key)
        }
        openPrivacyPane(anchor: "Privacy_ScreenCapture")
    }

    func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func openPrivacyPane(anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }
}
