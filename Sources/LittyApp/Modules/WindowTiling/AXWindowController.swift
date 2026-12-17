import AppKit
import ApplicationServices
import LittyCore
import OSLog

private struct AXWindowKey: Hashable {
    let element: AXUIElement

    func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(element))
    }

    static func == (lhs: AXWindowKey, rhs: AXWindowKey) -> Bool {
        CFEqual(lhs.element, rhs.element)
    }
}

final class AXWindowController {
    private let logger = Logger(subsystem: "dev.litty.app", category: "window-ax")
    private var restoreEntries: [AXWindowKey: WindowRestoreEntry] = [:]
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

        let screens = NSScreen.screens
        guard let primaryScreen = screens.first else { return }
        let primaryHeight = primaryScreen.frame.height

        guard let currentAXRect = readAXFrame(of: windowElement) else {
            logger.debug("Focused window does not expose readable position/size")
            return
        }

        let currentCocoaRect = WindowGeometry.axToCocoa(currentAXRect, primaryScreenHeight: primaryHeight)
        let screenFrames = screens.map(\.frame)
        let screenIndex = WindowGeometry.selectScreenIndex(
            forCocoaWindow: currentCocoaRect,
            screenFrames: screenFrames
        )
        guard screens.indices.contains(screenIndex) else { return }
        let targetScreen = screens[screenIndex]
        let visibleFrame = targetScreen.visibleFrame

        let key = AXWindowKey(element: windowElement)

        if action == .nextDisplay || action == .previousDisplay {
            guard screens.count > 1 else { return }
            let nextIndex = WindowGeometry.adjacentScreenIndex(
                currentIndex: screenIndex,
                count: screens.count,
                forward: action == .nextDisplay
            )
            let destVisible = screens[nextIndex].visibleFrame
            let movedCocoa = WindowGeometry.frameMoved(
                from: currentCocoaRect,
                sourceVisible: visibleFrame,
                targetVisible: destVisible
            )
            let targetAXRect = WindowGeometry.cocoaToAX(movedCocoa, primaryScreenHeight: primaryHeight)
            applyAXFrame(targetAXRect, to: windowElement, appElement: appElement)
            restoreEntries.removeValue(forKey: key)
            return
        }

        let resolved = WindowRestorePlanner.resolve(
            action: action,
            currentCocoaFrame: currentCocoaRect,
            visibleFrame: visibleFrame,
            existingEntry: restoreEntries[key]
        )

        let targetAXRect = WindowGeometry.cocoaToAX(resolved.targetCocoaFrame, primaryScreenHeight: primaryHeight)
        applyAXFrame(targetAXRect, to: windowElement, appElement: appElement)

        if var updated = resolved.updatedEntry {
            if let actualAX = readAXFrame(of: windowElement) {
                updated.lastActualTileFrame = WindowGeometry.axToCocoa(actualAX, primaryScreenHeight: primaryHeight)
            }
            storeRestoreEntry(updated, for: key)
        } else {
            restoreEntries.removeValue(forKey: key)
        }
    }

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

        if readBoolAttribute("AXFullScreen" as CFString, on: windowElement) {
            return nil
        }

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

    private func storeRestoreEntry(_ entry: WindowRestoreEntry, for key: AXWindowKey) {
        if restoreEntries.count >= maxCachedWindows {
            restoreEntries.removeAll(keepingCapacity: true)
        }
        restoreEntries[key] = entry
    }
}
