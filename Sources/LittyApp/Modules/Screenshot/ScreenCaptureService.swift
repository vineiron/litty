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
    /// True for transient popover/menu surfaces that may close once the picker overlay activates.
    let isTransientPopover: Bool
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

    /// Captures all connected screens simultaneously for freeze-frame area or window selection.
    func captureFrozenScreensAndWindows(excludeOwnApp: Bool = false) async throws -> (screens: [FrozenScreenBuffer], windows: [PickableWindow]) {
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

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let pickable: [PickableWindow] = content.windows.compactMap { win in
            guard win.isOnScreen else { return nil }

            let isOwn = (win.owningApplication?.processID == ownPID)
            if excludeOwnApp && isOwn { return nil }

            // Allow normal layer-0 windows (including Litty Settings) AND visible popovers (>= 160x160,
            // which cleanly excludes 24pt menu bar status items).
            let isNormalWindow = (win.windowLayer == 0 && win.frame.width >= 40 && win.frame.height >= 40)
            let isOwnPopover = (isOwn && win.windowLayer != 0 && win.frame.width >= 160 && win.frame.height >= 160)
            guard isNormalWindow || isOwnPopover else {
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
            let label = isOwnPopover
                ? "\(appName) Popover"
                : ((win.title?.isEmpty == false) ? "\(appName) — \(win.title!)" : appName)
            return PickableWindow(
                scWindow: win,
                cocoaFrame: cocoaFrame,
                title: label,
                isTransientPopover: isOwnPopover
            )
        }

        return (buffers, pickable)
    }

    /// Crops a Cocoa screen-space rectangle directly from its matching frozen Retina screen buffer.
    /// Used as a crisp, zero-failure capture path for transient popovers that close when picker focus changes.
    func cropFromFrozenBuffers(cocoaRect: CGRect, buffers: [FrozenScreenBuffer]) -> CapturedImage? {
        guard let buffer = buffers.first(where: { $0.screen.frame.intersects(cocoaRect) }) else {
            return nil
        }
        let clipped = cocoaRect.intersection(buffer.screen.frame)
        guard !clipped.isEmpty else { return nil }

        let scale = buffer.scaleFactor
        let localX = clipped.origin.x - buffer.screen.frame.origin.x
        let localTopY = buffer.screen.frame.maxY - clipped.maxY
        let pixelRect = CGRect(
            x: (localX * scale).rounded(),
            y: (localTopY * scale).rounded(),
            width: (clipped.width * scale).rounded(),
            height: (clipped.height * scale).rounded()
        )
        guard let cropped = buffer.image.cropping(to: pixelRect) else { return nil }
        return CapturedImage(cgImage: cropped, scaleFactor: scale)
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
