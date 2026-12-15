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

/// Strictly lazy permission checker — never triggers macOS prompts during read-only inspection.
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

    /// Explicitly triggers the system Accessibility trust prompt.
    /// Called ONLY when the user opts into Window Tiling or Clean Mode.
    func requestAccessibilityPrompt() {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue!] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Explicitly requests Screen Recording access ONLY when the user triggers a screenshot.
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
