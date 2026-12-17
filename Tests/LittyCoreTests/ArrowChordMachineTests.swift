import Foundation
import Testing
@testable import LittyCore

@Suite("Ctrl+Opt Arrow Chord State Machine")
struct ArrowChordMachineTests {
    @Test func `Single arrows produce halves and Enter produces toggleFill`() {
        var machine = ArrowChordMachine()
        let mods = KeyModifiers.tilingDefault

        #expect(machine.handleKeyDown(keyCode: ArrowDirection.left.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 1.0) == .leftHalf)
        machine.handleKeyUp(keyCode: ArrowDirection.left.rawValue)

        #expect(machine.handleKeyDown(keyCode: ArrowDirection.right.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 2.0) == .rightHalf)
        machine.handleKeyUp(keyCode: ArrowDirection.right.rawValue)

        #expect(machine.handleKeyDown(keyCode: ArrowDirection.up.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 3.0) == .topHalf)
        machine.handleKeyUp(keyCode: ArrowDirection.up.rawValue)

        #expect(machine.handleKeyDown(keyCode: ArrowDirection.down.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 4.0) == .bottomHalf)
        machine.handleKeyUp(keyCode: ArrowDirection.down.rawValue)

        #expect(machine.handleKeyDown(keyCode: ArrowChordMachine.returnKeyCode, modifiers: mods, isAutoRepeat: false, timestamp: 5.0) == .toggleFill)
    }

    @Test func `Simultaneously held orthogonal arrows resolve to quarter`() {
        var machine = ArrowChordMachine()
        let mods = KeyModifiers.tilingDefault

        let first = machine.handleKeyDown(keyCode: ArrowDirection.up.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 10.00)
        let second = machine.handleKeyDown(keyCode: ArrowDirection.right.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 10.02)

        #expect(first == .topHalf)
        #expect(second == .topRightQuarter)
    }

    @Test func `Sequential orthogonal arrows within chord window resolve to quarter`() {
        var machine = ArrowChordMachine(chordWindowSeconds: 0.30)
        let mods = KeyModifiers.tilingDefault

        let first = machine.handleKeyDown(keyCode: ArrowDirection.down.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 20.00)
        machine.handleKeyUp(keyCode: ArrowDirection.down.rawValue)
        let second = machine.handleKeyDown(keyCode: ArrowDirection.left.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 20.15)

        #expect(first == .bottomHalf)
        #expect(second == .bottomLeftQuarter)
    }

    @Test func `Expired chord window or released modifiers reset cleanly`() {
        var machine = ArrowChordMachine(chordWindowSeconds: 0.30)
        let mods = KeyModifiers.tilingDefault

        _ = machine.handleKeyDown(keyCode: ArrowDirection.up.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 30.00)
        machine.handleKeyUp(keyCode: ArrowDirection.up.rawValue)

        let afterWindow = machine.handleKeyDown(keyCode: ArrowDirection.right.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 30.50)
        #expect(afterWindow == .rightHalf)

        machine.handleFlagsChanged(modifiers: [.control])
        let fresh = machine.handleKeyDown(keyCode: ArrowDirection.down.rawValue, modifiers: mods, isAutoRepeat: false, timestamp: 30.55)
        #expect(fresh == .bottomHalf)
    }

    @Test func `Auto-repeat and wrong modifiers are ignored`() {
        var machine = ArrowChordMachine()

        #expect(machine.handleKeyDown(keyCode: ArrowDirection.left.rawValue, modifiers: [.command], isAutoRepeat: false, timestamp: 1.0) == nil)
        #expect(machine.handleKeyDown(keyCode: ArrowDirection.left.rawValue, modifiers: .tilingDefault, isAutoRepeat: true, timestamp: 1.1) == nil)
    }

    @Test func `Center and Next/Previous Display shortcuts resolve with default and custom modifiers`() {
        var machine = ArrowChordMachine(requiredModifiers: [.control, .option])
        #expect(machine.handleKeyDown(keyCode: ArrowChordMachine.centerKeyCode, modifiers: [.control, .option], isAutoRepeat: false, timestamp: 1.0) == .center)
        #expect(machine.handleKeyDown(keyCode: ArrowDirection.right.rawValue, modifiers: [.control, .option, .command], isAutoRepeat: false, timestamp: 2.0) == .nextDisplay)
        #expect(machine.handleKeyDown(keyCode: ArrowDirection.left.rawValue, modifiers: [.control, .option, .command], isAutoRepeat: false, timestamp: 3.0) == .previousDisplay)

        var customMachine = ArrowChordMachine(requiredModifiers: [.control, .option, .command])
        #expect(customMachine.displaySwitchModifiers == [.control, .option, .command, .shift])
        #expect(customMachine.handleKeyDown(keyCode: ArrowDirection.right.rawValue, modifiers: [.control, .option, .command, .shift], isAutoRepeat: false, timestamp: 4.0) == .nextDisplay)
    }
}
