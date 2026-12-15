import AppKit
import CoreGraphics
import OSLog
import ScreenCaptureKit

struct CapturedImage {
    let cgImage: CGImage
    let scaleFactor: CGFloat
}

struct FrozenScreenBuffer {
    let screen: NSScreen
    let displayID: CGDirectDisplayID
    let image: CGImage
    let scaleFactor: CGFloat
}

/// Pure ScreenCaptureKit (`SCScreenshotManager`, macOS 14+) capture engine.
/// Strictly complies with Apple TCC Screen Recording (never tampers with replayd).
final class ScreenCaptureService {
    private let logger = Logger(subsystem: "dev.litty.app", category: "capture")

    func captureActiveDisplay(excludeOwnApp: Bool = false) async throws -> CapturedImage? {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        let cursorScreen = screenContainingCursor() ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen = cursorScreen,
              let displayID = displayID(for: screen),
              let scDisplay = content.displays.first(where: { $0.displayID == displayID })
        else {
            return nil
        }

        let excluded: [SCWindow]
        if excludeOwnApp {
            let ownPID = ProcessInfo.processInfo.processIdentifier
            excluded = content.windows.filter { $0.owningApplication?.processID == ownPID }
        } else {
            excluded = []
        }
        let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)

        let scale = screen.backingScaleFactor
        let config = SCStreamConfiguration()
        config.width = Int((screen.frame.width * scale).rounded())
        config.height = Int((screen.frame.height * scale).rounded())
        config.showsCursor = false
        config.capturesAudio = false

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )
        logger.info("Captured fullscreen display \(displayID): \(image.width)x\(image.height) @\(Int(scale))x")
        return CapturedImage(cgImage: image, scaleFactor: scale)
    }

    /// Captures all connected screens simultaneously for freeze-frame area or OCR text selection.
    func captureFrozenScreens(excludeOwnApp: Bool = false) async throws -> [FrozenScreenBuffer] {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let excluded: [SCWindow] = excludeOwnApp
            ? content.windows.filter { $0.owningApplication?.processID == ownPID }
            : []

        var buffers: [FrozenScreenBuffer] = []
        for screen in NSScreen.screens {
            guard let id = displayID(for: screen),
                  let scDisplay = content.displays.first(where: { $0.displayID == id })
            else {
                continue
            }

            let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)
            let scale = screen.backingScaleFactor
            let config = SCStreamConfiguration()
            config.width = Int((screen.frame.width * scale).rounded())
            config.height = Int((screen.frame.height * scale).rounded())
            config.showsCursor = false
            config.capturesAudio = false

            let image = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            buffers.append(
                FrozenScreenBuffer(screen: screen, displayID: id, image: image, scaleFactor: scale)
            )
        }
        return buffers
    }

    private func screenContainingCursor() -> NSScreen? {
        let loc = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(loc) })
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
