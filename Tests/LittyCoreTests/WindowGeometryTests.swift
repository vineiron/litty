import CoreGraphics
import Testing
@testable import LittyCore

@Suite("Window Geometry & Multi-Monitor Coordinates")
struct WindowGeometryTests {
    private let visible = CGRect(x: 0, y: 70, width: 1728, height: 1010)

    @Test func `Halves split visibleFrame flush without seam`() {
        let left = WindowGeometry.targetCocoaFrame(for: .leftHalf, visibleFrame: visible)
        let right = WindowGeometry.targetCocoaFrame(for: .rightHalf, visibleFrame: visible)
        #expect(left == CGRect(x: 0, y: 70, width: 864, height: 1010))
        #expect(right == CGRect(x: 864, y: 70, width: 864, height: 1010))
        #expect(left.maxX == right.minX)

        let top = WindowGeometry.targetCocoaFrame(for: .topHalf, visibleFrame: visible)
        let bottom = WindowGeometry.targetCocoaFrame(for: .bottomHalf, visibleFrame: visible)
        #expect(bottom == CGRect(x: 0, y: 70, width: 1728, height: 505))
        #expect(top == CGRect(x: 0, y: 575, width: 1728, height: 505))
        #expect(bottom.maxY == top.minY)
    }

    @Test func `Odd pixel dimensions distribute remainder cleanly`() {
        let oddVisible = CGRect(x: 10, y: 20, width: 1001, height: 501)
        let left = WindowGeometry.targetCocoaFrame(for: .leftHalf, visibleFrame: oddVisible)
        let right = WindowGeometry.targetCocoaFrame(for: .rightHalf, visibleFrame: oddVisible)
        #expect(left.width == 500)
        #expect(right.width == 501)
        #expect(left.width + right.width == oddVisible.width)
        #expect(left.maxX == right.minX)
    }

    @Test func `Quarters cover all four corners seamlessly`() {
        let tl = WindowGeometry.targetCocoaFrame(for: .topLeftQuarter, visibleFrame: visible)
        let tr = WindowGeometry.targetCocoaFrame(for: .topRightQuarter, visibleFrame: visible)
        let bl = WindowGeometry.targetCocoaFrame(for: .bottomLeftQuarter, visibleFrame: visible)
        let br = WindowGeometry.targetCocoaFrame(for: .bottomRightQuarter, visibleFrame: visible)

        #expect(tl == CGRect(x: 0, y: 575, width: 864, height: 505))
        #expect(tr == CGRect(x: 864, y: 575, width: 864, height: 505))
        #expect(bl == CGRect(x: 0, y: 70, width: 864, height: 505))
        #expect(br == CGRect(x: 864, y: 70, width: 864, height: 505))
    }

    @Test func `Cocoa to AX coordinate conversion handles monitors above primary (negative AX Y)`() {
        let primaryHeight: CGFloat = 1117

        let primaryTop = CGRect(x: 0, y: 575, width: 864, height: 505)
        let axPrimary = WindowGeometry.cocoaToAX(primaryTop, primaryScreenHeight: primaryHeight)
        #expect(axPrimary == CGRect(x: 0, y: 37, width: 864, height: 505))
        #expect(WindowGeometry.axToCocoa(axPrimary, primaryScreenHeight: primaryHeight) == primaryTop)

        let upperMonitorWindow = CGRect(x: 0, y: 1117, width: 960, height: 1080)
        let axUpper = WindowGeometry.cocoaToAX(upperMonitorWindow, primaryScreenHeight: primaryHeight)
        #expect(axUpper.origin.y == -1080)
        #expect(WindowGeometry.axToCocoa(axUpper, primaryScreenHeight: primaryHeight) == upperMonitorWindow)
    }

    @Test func `Selects correct screen by center and overlap fallback`() {
        let primary = CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let leftExternal = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let screens = [primary, leftExternal]

        let onLeft = CGRect(x: -1500, y: 200, width: 800, height: 600)
        #expect(WindowGeometry.selectScreenIndex(forCocoaWindow: onLeft, screenFrames: screens) == 1)

        let onPrimary = CGRect(x: 200, y: 200, width: 800, height: 600)
        #expect(WindowGeometry.selectScreenIndex(forCocoaWindow: onPrimary, screenFrames: screens) == 0)
    }

    @Test func `Approximate equality tolerates grid-snapped terminals`() {
        let filled = CGRect(x: 0, y: 70, width: 1728, height: 1010)
        let terminalSnap = CGRect(x: 0, y: 74, width: 1726, height: 1004)
        let half = CGRect(x: 0, y: 70, width: 864, height: 1010)

        #expect(WindowGeometry.isApproximatelyEqual(filled, terminalSnap))
        #expect(!WindowGeometry.isApproximatelyEqual(filled, half))
    }

    @Test func `Restore preserves original floating frame across Left -> Fill -> Unfill sequence`() {
        let original = CGRect(x: 150, y: 140, width: 1400, height: 860)
        var entry: WindowRestoreEntry? = nil

        let step1 = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: original, visibleFrame: visible, existingEntry: entry)
        entry = step1.updatedEntry
        #expect(step1.targetCocoaFrame == visible)

        let step2 = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: step1.targetCocoaFrame, visibleFrame: visible, existingEntry: entry)
        entry = step2.updatedEntry
        #expect(step2.targetCocoaFrame == original)

        let step3 = WindowRestorePlanner.resolve(action: .leftHalf, currentCocoaFrame: step2.targetCocoaFrame, visibleFrame: visible, existingEntry: entry)
        entry = step3.updatedEntry
        #expect(step3.targetCocoaFrame == WindowGeometry.targetCocoaFrame(for: .leftHalf, visibleFrame: visible))

        let step4 = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: step3.targetCocoaFrame, visibleFrame: visible, existingEntry: entry)
        entry = step4.updatedEntry
        #expect(step4.targetCocoaFrame == visible)

        let step5 = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: step4.targetCocoaFrame, visibleFrame: visible, existingEntry: entry)
        #expect(step5.targetCocoaFrame == original)
    }

    @Test func `Manual drag after tiling updates original floating frame`() {
        let original = CGRect(x: 150, y: 140, width: 1400, height: 860)
        let manualCustom = CGRect(x: 320, y: 200, width: 900, height: 600)

        let leftStep = WindowRestorePlanner.resolve(action: .leftHalf, currentCocoaFrame: original, visibleFrame: visible, existingEntry: nil)
        let fillStep = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: manualCustom, visibleFrame: visible, existingEntry: leftStep.updatedEntry)
        #expect(fillStep.targetCocoaFrame == visible)

        let restoreStep = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: fillStep.targetCocoaFrame, visibleFrame: visible, existingEntry: fillStep.updatedEntry)
        #expect(restoreStep.targetCocoaFrame == manualCustom)
    }

    @Test func `Min-width clamped Left Half still restores original floating frame after Fill`() {
        let original = CGRect(x: 150, y: 140, width: 1400, height: 860)

        let leftStep = WindowRestorePlanner.resolve(action: .leftHalf, currentCocoaFrame: original, visibleFrame: visible, existingEntry: nil)
        let clampedLeft = CGRect(x: 0, y: 70, width: 920, height: 1010)

        let fillStep = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: clampedLeft, visibleFrame: visible, existingEntry: leftStep.updatedEntry)
        #expect(fillStep.targetCocoaFrame == visible)

        let restoreStep = WindowRestorePlanner.resolve(action: .toggleFill, currentCocoaFrame: fillStep.targetCocoaFrame, visibleFrame: visible, existingEntry: fillStep.updatedEntry)
        #expect(restoreStep.targetCocoaFrame == original)
    }

    @Test func `Already-filled window with no history un-fills to centered 75% floating frame`() {
        let step1 = WindowRestorePlanner.resolve(
            action: .toggleFill,
            currentCocoaFrame: visible,
            visibleFrame: visible,
            existingEntry: nil
        )
        let expectedCentered = WindowGeometry.defaultCenteredFloatingFrame(in: visible)
        #expect(step1.targetCocoaFrame == expectedCentered)
        #expect(step1.updatedEntry == nil)

        let step2 = WindowRestorePlanner.resolve(
            action: .toggleFill,
            currentCocoaFrame: expectedCentered,
            visibleFrame: visible,
            existingEntry: step1.updatedEntry
        )
        #expect(step2.targetCocoaFrame == visible)
    }
}
