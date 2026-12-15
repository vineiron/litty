import Foundation
import Testing
@testable import LittyCore

@Suite("Clean Mode Hold-to-Unlock Machine")
struct CleanModeUnlockMachineTests {
    private let mods: KeyModifiers = [.control, .option]
    private let esc = CleanModeUnlockMachine.escapeKeyCode

    @Test func `Holding Ctrl+Opt+Esc reaches full progress at 2 seconds`() {
        var machine = CleanModeUnlockMachine(holdDurationSeconds: 2.0)

        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: false, timestamp: 100.0)
        #expect(machine.isHolding)
        #expect(abs(machine.progress(at: 100.5) - 0.25) < 0.001)
        #expect(abs(machine.progress(at: 101.0) - 0.50) < 0.001)
        #expect(!machine.shouldUnlock(at: 101.9))
        #expect(machine.shouldUnlock(at: 102.0))
        #expect(machine.progress(at: 103.0) == 1.0)
    }

    @Test func `Auto-repeat events do not reset hold timer`() {
        var machine = CleanModeUnlockMachine(holdDurationSeconds: 2.0)

        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: false, timestamp: 10.0)
        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: true, timestamp: 10.5)
        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: true, timestamp: 11.2)

        #expect(abs(machine.progress(at: 11.5) - 0.75) < 0.001)
        #expect(machine.shouldUnlock(at: 12.0))
    }

    @Test func `Releasing Esc or modifiers immediately cancels hold`() {
        var machine = CleanModeUnlockMachine(holdDurationSeconds: 2.0)

        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: false, timestamp: 50.0)
        #expect(machine.isHolding)

        machine.handleKeyUp(keyCode: esc)
        #expect(!machine.isHolding)
        #expect(machine.progress(at: 52.5) == 0.0)

        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: false, timestamp: 60.0)
        machine.handleFlagsChanged(modifiers: [.control])
        #expect(!machine.isHolding)
        #expect(!machine.shouldUnlock(at: 63.0))
    }

    @Test func `Stray key press while wiping cancels accidental unlock`() {
        var machine = CleanModeUnlockMachine(holdDurationSeconds: 2.0)

        machine.handleKeyDown(keyCode: esc, modifiers: mods, isAutoRepeat: false, timestamp: 10.0)
        // Cloth brushes keyCode 0 ('A')
        machine.handleKeyDown(keyCode: 0, modifiers: mods, isAutoRepeat: false, timestamp: 11.0)

        #expect(!machine.isHolding)
        #expect(machine.progress(at: 12.5) == 0.0)
    }
}
