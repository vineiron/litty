import AppKit
import Carbon.HIToolbox
import Foundation
import LittyCore
import OSLog

final class ScreenshotModule {
    enum CaptureKind {
        case area
        case fullscreen
        case ocr
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "screenshot")
    private let permissionManager: PermissionManager
    private let carbonHotkeys = CarbonHotkeyEngine()
    private let captureService = ScreenCaptureService()
    private let overlayController = RegionOverlayController()
    private let ocrService = TextOCRService()

    private var activeEditor: AnnotatorWindowController?
    private var isCapturing: Bool = false
    private(set) var hotkeysActive: Bool = false
    var shouldSuppressCapture: (() -> Bool)?

    init(permissionManager: PermissionManager) {
        self.permissionManager = permissionManager
    }

    func setHotkeysEnabled(_ enabled: Bool) {
        guard enabled else {
            carbonHotkeys.unregisterAll()
            hotkeysActive = false
            logger.info("Capture global hotkeys disabled")
            return
        }

        let shotMods = UInt32(cmdKey | shiftKey)
        carbonHotkeys.register(id: .captureFullscreen, keyCode: UInt32(kVK_ANSI_1), carbonModifiers: shotMods) { [weak self] in
            self?.triggerCapture(.fullscreen, delayMilliseconds: 0)
        }
        carbonHotkeys.register(id: .captureArea, keyCode: UInt32(kVK_ANSI_2), carbonModifiers: shotMods) { [weak self] in
            self?.triggerCapture(.area, delayMilliseconds: 0)
        }

        let ocrMods = UInt32(controlKey | optionKey | cmdKey)
        carbonHotkeys.register(id: .captureOCR, keyCode: UInt32(kVK_ANSI_O), carbonModifiers: ocrMods) { [weak self] in
            self?.triggerCapture(.ocr, delayMilliseconds: 0)
        }

        hotkeysActive = true
        logger.notice("Capture hotkeys active (⌘⇧2 Area, ⌘⇧1 Screen, ⌃⌥⌘O OCR)")
    }

    func triggerCapture(
        _ kind: CaptureKind,
        delayMilliseconds: UInt64 = 120,
        excludeOwnApp: Bool = false
    ) {
        guard !isCapturing else { return }
        guard shouldSuppressCapture?() != true else { return }

        guard permissionManager.isScreenRecordingGranted else {
            permissionManager.requestScreenRecordingPrompt()
            permissionManager.openScreenRecordingSettings()
            LittyFloatingToast.shared.show(
                message: "Allow Screen Recording in System Settings (relaunch if macOS prompts)",
                symbolName: "rectangle.dashed.badge.record",
                accent: .caution,
                duration: 3.2
            )
            logger.notice("Capture waiting for Screen Recording permission")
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
        ocrService.dismissToast()
        activeEditor?.close()
        activeEditor = nil
        hotkeysActive = false
    }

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
                let buffers = try await captureService.captureFrozenScreens(excludeOwnApp: excludeOwnApp)
                guard !buffers.isEmpty else {
                    isCapturing = false
                    return
                }
                overlayController.present(buffers: buffers, mode: .areaSelection) { [weak self] result in
                    guard let self else { return }
                    self.isCapturing = false
                    if case let .cropped(captured, _) = result {
                        self.openEditor(with: captured)
                    }
                }

            case .ocr:
                let buffers = try await captureService.captureFrozenScreens(excludeOwnApp: excludeOwnApp)
                guard !buffers.isEmpty else {
                    isCapturing = false
                    return
                }
                overlayController.present(buffers: buffers, mode: .ocrSelection) { [weak self] result in
                    guard let self else { return }
                    self.isCapturing = false
                    if case let .cropped(captured, screen) = result {
                        Task { @MainActor [weak self] in
                            await self?.ocrService.recognizeAndCopy(image: captured.cgImage, on: screen)
                        }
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

        weak var createdEditor: AnnotatorWindowController?
        let editor = AnnotatorWindowController(
            captured: captured
        ) { [weak self] in
            if self?.activeEditor === createdEditor {
                self?.activeEditor = nil
            }
        }
        createdEditor = editor
        self.activeEditor = editor
        editor.present()
    }
}
