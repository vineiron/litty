import AppKit
import Carbon.HIToolbox
import Foundation
import OSLog

/// Coordinates Screenshot & Fast Annotator:
/// - Zero-Accessibility Carbon hotkeys (`⌘⇧2` Area, `⌘⇧1` Fullscreen, `⌘⇧6` Window)
/// - Lazy Screen Recording permission check (only on first capture)
/// - Deterministic memory teardown when Annotator window closes
final class ScreenshotModule {
    enum CaptureKind {
        case area
        case fullscreen
        case window
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "screenshot")
    private let permissionManager: PermissionManager
    private let carbonHotkeys = CarbonHotkeyEngine()
    private let captureService = ScreenCaptureService()
    private let overlayController = RegionOverlayController()

    private var activeEditor: AnnotatorWindowController?
    private var isCapturing: Bool = false
    private(set) var hotkeysActive: Bool = false

    init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
    }

    func setHotkeysEnabled(_ enabled: Bool) {
        guard enabled else {
            carbonHotkeys.unregisterAll()
            hotkeysActive = false
            logger.info("Screenshot global hotkeys disabled")
            return
        }

        let mods = UInt32(cmdKey | shiftKey)
        carbonHotkeys.register(id: .captureFullscreen, keyCode: UInt32(kVK_ANSI_1), carbonModifiers: mods) { [weak self] in
            self?.triggerCapture(.fullscreen, delayMilliseconds: 0)
        }
        carbonHotkeys.register(id: .captureArea, keyCode: UInt32(kVK_ANSI_2), carbonModifiers: mods) { [weak self] in
            self?.triggerCapture(.area, delayMilliseconds: 0)
        }
        carbonHotkeys.register(id: .captureWindow, keyCode: UInt32(kVK_ANSI_6), carbonModifiers: mods) { [weak self] in
            self?.triggerCapture(.window, delayMilliseconds: 0)
        }
        hotkeysActive = true
        logger.notice("Screenshot hotkeys active (⌘⇧2 Area · ⌘⇧1 Screen · ⌘⇧6 Window)")
    }

    func triggerCapture(
        _ kind: CaptureKind,
        delayMilliseconds: UInt64 = 120,
        excludeOwnApp: Bool = false
    ) {
        guard !isCapturing else { return }

        guard permissionManager.isScreenRecordingGranted else {
            permissionManager.requestScreenRecordingPrompt()
            permissionManager.openScreenRecordingSettings()
            logger.notice("Screenshot waiting for Screen Recording permission")
            return
        }

        isCapturing = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            if delayMilliseconds > 0 {
                try? await Task.sleep(nanoseconds: delayMilliseconds * 1_000_000)
            }
            await self.runCapture(kind, excludeOwnApp: excludeOwnApp)
        }
    }

    func shutdown() {
        carbonHotkeys.unregisterAll(removeHandler: true)
        overlayController.dismiss()
        activeEditor?.close()
        activeEditor = nil
        hotkeysActive = false
    }

    // MARK: - Capture Pipelines

    private func runCapture(_ kind: CaptureKind, excludeOwnApp: Bool) async {
        do {
            switch kind {
            case .fullscreen:
                let captured = try await captureService.captureActiveDisplay(excludeOwnApp: excludeOwnApp)
                isCapturing = false
                if let captured {
                    openEditor(with: captured)
                }

            case .area:
                let (buffers, _) = try await captureService.captureFrozenScreensAndWindows(excludeOwnApp: excludeOwnApp)
                guard !buffers.isEmpty else {
                    isCapturing = false
                    return
                }
                overlayController.present(buffers: buffers, mode: .areaSelection) { [weak self] result in
                    guard let self else { return }
                    self.isCapturing = false
                    if case let .cropped(captured) = result {
                        self.openEditor(with: captured)
                    }
                }

            case .window:
                let (buffers, windows) = try await captureService.captureFrozenScreensAndWindows(excludeOwnApp: excludeOwnApp)
                guard !buffers.isEmpty else {
                    isCapturing = false
                    return
                }
                overlayController.present(buffers: buffers, mode: .windowPicker(windows: windows)) { [weak self] result in
                    guard let self else { return }
                    switch result {
                    case let .pickedWindow(picked):
                        // Transient popovers dismiss when the picker activates, so crop directly from the frozen Retina buffer!
                        if picked.isTransientPopover,
                           let cropped = self.captureService.cropFromFrozenBuffers(cocoaRect: picked.cocoaFrame, buffers: buffers)
                        {
                            self.isCapturing = false
                            self.openEditor(with: cropped)
                            return
                        }
                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            defer { self.isCapturing = false }
                            do {
                                let captured = try await self.captureService.captureWindow(picked.scWindow)
                                self.openEditor(with: captured)
                            } catch {
                                // Fallback to frozen Retina buffer if the target window closed mid-pick.
                                if let fallback = self.captureService.cropFromFrozenBuffers(cocoaRect: picked.cocoaFrame, buffers: buffers) {
                                    self.openEditor(with: fallback)
                                } else {
                                    self.logger.error("Window capture failed: \(error.localizedDescription)")
                                }
                            }
                        }
                    case .cropped, .cancelled:
                        self.isCapturing = false
                    }
                }
            }
        } catch {
            isCapturing = false
            logger.error("ScreenCaptureKit failed: \(error.localizedDescription)")
        }
    }

    private func openEditor(with captured: CapturedImage) {
        activeEditor?.close()
        activeEditor = nil

        let editor = AnnotatorWindowController(captured: captured) { [weak self] in
            self?.activeEditor = nil
        }
        self.activeEditor = editor
        editor.present()
    }
}
