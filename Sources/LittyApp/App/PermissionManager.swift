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

    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    var isScreenRecordingGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    func setLaunchAtLogin(_ enabled: Bool) -> (ok: Bool, message: String?) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval {
                    return (true, "Approve in System Settings -> Login Items")
                }
                return (true, nil)
            } else {
                try SMAppService.mainApp.unregister()
                return (true, nil)
            }
        } catch {
            return (false, error.localizedDescription)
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
