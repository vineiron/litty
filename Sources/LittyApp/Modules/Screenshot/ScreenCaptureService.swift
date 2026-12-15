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

struct PickableWindow {
    let scWindow: SCWindow
    /// Window frame converted to AppKit Cocoa screen coordinates (bottom-left origin).
    let cocoaFrame: CGRect
    let title: String
}

/// Pure ScreenCaptureKit (`SCScreenshotManager`, macOS 14+) capture engine.
/// Strictly complies with Apple TCC Screen Recording (never tampers with replayd).
final class ScreenCaptureService {
    private let logger = Logger(subsystem: "dev.litty.app", category: "capture")

    func captureActiveDisplay() async throws -> CapturedImage? {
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

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }
        let filter = SCContentFilter(display: scDisplay, excludingWindows: ownWindows)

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

    /// Captures all connected screens simultaneously for freeze-frame area or window selection.
    func captureFrozenScreensAndWindows() async throws -> (screens: [FrozenScreenBuffer], windows: [PickableWindow]) {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }

        var buffers: [FrozenScreenBuffer] = []
        for screen in NSScreen.screens {
            guard let id = displayID(for: screen),
                  let scDisplay = content.displays.first(where: { $0.displayID == id })
            else {
                continue
            }

            let filter = SCContentFilter(display: scDisplay, excludingWindows: ownWindows)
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

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let pickable: [PickableWindow] = content.windows.compactMap { win in
            guard win.isOnScreen,
                  win.windowLayer == 0,
                  win.owningApplication?.processID != ownPID,
                  win.frame.width >= 40,
                  win.frame.height >= 40
            else {
                return nil
            }
            // SCWindow.frame uses top-left origin (Quartz); convert to Cocoa bottom-left.
            let cocoaY = primaryHeight - (win.frame.origin.y + win.frame.size.height)
            let cocoaFrame = CGRect(
                x: win.frame.origin.x,
                y: cocoaY,
                width: win.frame.size.width,
                height: win.frame.size.height
            )
            let appName = win.owningApplication?.applicationName ?? "Window"
            let label = (win.title?.isEmpty == false) ? "\(appName) — \(win.title!)" : appName
            return PickableWindow(scWindow: win, cocoaFrame: cocoaFrame, title: label)
        }

        return (buffers, pickable)
    }

    func captureWindow(_ window: SCWindow) async throws -> CapturedImage {
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0

        let config = SCStreamConfiguration()
        config.width = Int((window.frame.width * scale).rounded())
        config.height = Int((window.frame.height * scale).rounded())
        config.showsCursor = false
        config.capturesAudio = false
        config.ignoreShadowsSingleWindow = false

        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: config
        )
        logger.info("Captured window '\(window.title ?? "")': \(image.width)x\(image.height)")
        return CapturedImage(cgImage: image, scaleFactor: scale)
    }

    private func screenContainingCursor() -> NSScreen? {
        let loc = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(loc) })
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
