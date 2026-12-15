import AppKit
import ApplicationServices
import LittyCore
import OSLog

/// Hashable wrapper around an `AXUIElement` using 100% public CoreFoundation identity (`CFHash` / `CFEqual`).
private struct AXWindowKey: Hashable {
    let element: AXUIElement

    func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(element))
    }

    static func == (lhs: AXWindowKey, rhs: AXWindowKey) -> Bool {
        CFEqual(lhs.element, rhs.element)
    }
}

/// Pure public-API Accessibility window mover/resizer with:
/// - `AXEnhancedUserInterface` temporary disable (fixes Chrome / Electron / animated apps)
/// - Multi-monitor Cocoa <-> AX coordinate conversion
/// - Two-pass frame commit (position -> size -> position)
/// - Per-window pre-fill restore cache for `Ctrl + Opt + Enter`
final class AXWindowController {
    private let logger = Logger(subsystem: "dev.litty.app", category: "window-ax")
    private var savedPreFillFrames: [AXWindowKey: CGRect] = [:]
    private let maxCachedWindows = 64

    func perform(_ action: WindowAction) {
        guard AXIsProcessTrusted() else {
            logger.warning("Skipping window action \(action.rawValue): Accessibility not trusted")
            return
        }

        guard let (appElement, windowElement) = focusedWindowElement() else {
            logger.debug("No focused standard window found for action \(action.rawValue)")
            return
        }

        guard let primaryScreen = NSScreen.screens.first else { return }
        let primaryHeight = primaryScreen.frame.height

        guard let currentAXRect = readAXFrame(of: windowElement) else {
            logger.debug("Focused window does not expose readable position/size")
            return
        }

        let currentCocoaRect = WindowGeometry.axToCocoa(currentAXRect, primaryScreenHeight: primaryHeight)
        let screenFrames = NSScreen.screens.map(\.frame)
        let screenIndex = WindowGeometry.selectScreenIndex(
            forCocoaWindow: currentCocoaRect,
            screenFrames: screenFrames
        )
        let targetScreen = NSScreen.screens[screenIndex]
        let visibleFrame = targetScreen.visibleFrame

        let key = AXWindowKey(element: windowElement)
        let targetCocoaRect: CGRect

        if action == .toggleFill {
            let fullRect = WindowGeometry.targetCocoaFrame(for: .toggleFill, visibleFrame: visibleFrame)
            if WindowGeometry.isApproximatelyEqual(currentCocoaRect, fullRect),
               let previousRect = savedPreFillFrames[key]
            {
                targetCocoaRect = previousRect
                savedPreFillFrames.removeValue(forKey: key)
            } else {
                storePreFillFrame(currentCocoaRect, for: key)
                targetCocoaRect = fullRect
            }
        } else {
            // Any explicit directional snap clears stale pre-fill restore state for this window.
            savedPreFillFrames.removeValue(forKey: key)
            targetCocoaRect = WindowGeometry.targetCocoaFrame(for: action, visibleFrame: visibleFrame)
        }

        let targetAXRect = WindowGeometry.cocoaToAX(targetCocoaRect, primaryScreenHeight: primaryHeight)
        applyAXFrame(targetAXRect, to: windowElement, appElement: appElement)
    }

    // MARK: - AX Queries & Safe Mutation

    private func focusedWindowElement() -> (AXUIElement, AXUIElement)? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var focusedRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedWindowAttribute as CFString,
            &focusedRef
        )
        guard err == .success, let ref = focusedRef, CFGetTypeID(ref) == AXUIElementGetTypeID() else {
            return nil
        }

        let windowElement = unsafeDowncast(ref, to: AXUIElement.self)

        // Ensure window is movable/resizable (skip menu popovers / non-standard overlays).
        var posSettable = DarwinBoolean(false)
        var sizeSettable = DarwinBoolean(false)
        AXUIElementIsAttributeSettable(windowElement, kAXPositionAttribute as CFString, &posSettable)
        AXUIElementIsAttributeSettable(windowElement, kAXSizeAttribute as CFString, &sizeSettable)
        guard posSettable.boolValue || sizeSettable.boolValue else {
            return nil
        }

        return (appElement, windowElement)
    }

    private func readAXFrame(of window: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?

        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posVal = posRef, CFGetTypeID(posVal) == AXValueGetTypeID(),
              let sizeVal = sizeRef, CFGetTypeID(sizeVal) == AXValueGetTypeID()
        else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posVal, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(sizeVal, to: AXValue.self), .cgSize, &size)
        else {
            return nil
        }

        return CGRect(origin: origin, size: size)
    }

    private func applyAXFrame(_ targetAX: CGRect, to window: AXUIElement, appElement: AXUIElement) {
        let enhancedAttr = "AXEnhancedUserInterface" as CFString
        let wasEnhanced = readBoolAttribute(enhancedAttr, on: appElement)
        if wasEnhanced {
            AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanFalse)
        }
        defer {
            if wasEnhanced {
                AXUIElementSetAttributeValue(appElement, enhancedAttr, kCFBooleanTrue)
            }
        }

        // Two-pass placement (Position -> Size -> Position) prevents cross-monitor & Electron clamping.
        setAXPosition(targetAX.origin, on: window)
        setAXSize(targetAX.size, on: window)
        setAXPosition(targetAX.origin, on: window)
    }

    private func setAXPosition(_ origin: CGPoint, on window: AXUIElement) {
        var point = origin
        if let value = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
        }
    }

    private func setAXSize(_ size: CGSize, on window: AXUIElement) {
        var cgSize = size
        if let value = AXValueCreate(.cgSize, &cgSize) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
        }
    }

    private func readBoolAttribute(_ attr: CFString, on element: AXUIElement) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attr, &ref) == .success,
              let boolVal = ref as? Bool
        else {
            return false
        }
        return boolVal
    }

    private func storePreFillFrame(_ rect: CGRect, for key: AXWindowKey) {
        if savedPreFillFrames.count >= maxCachedWindows {
            savedPreFillFrames.removeAll(keepingCapacity: true)
        }
        savedPreFillFrames[key] = rect
    }
}
