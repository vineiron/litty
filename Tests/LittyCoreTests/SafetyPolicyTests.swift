import Foundation
import Testing
@testable import LittyCore

@Suite("Hardware Safety Policy")
struct SafetyPolicyTests {
    private func sampleBattery(
        percent: Int = 50,
        externalConnected: Bool = false,
        tempC: Double = 32.0
    ) -> BatterySnapshot {
        BatterySnapshot(
            isInstalled: true,
            isExternalConnected: externalConnected,
            isCharging: false,
            chargePercent: percent,
            rawMaxCapacitymAh: 6982,
            designCapacitymAh: 8694,
            cycleCount: 322,
            designCycleCount: 1000,
            voltageVolts: 11.04,
            currentAmps: -1.465,
            temperatureC: tempC,
            systemLoadWatts: 15.34
        )
    }

    @Test func `Fan override remains safe within thermal and heartbeat bounds`() {
        let verdict = SafetyEvaluator.evaluateFanOverride(
            socPeakC: 78.0,
            secondsSinceLastHeartbeat: 2.0
        )
        #expect(verdict == .safe)
    }

    @Test(arguments: [95.0, 98.5, 105.0])
    func `Fan override reverts to Auto at or above 95C`(tempC: Double) {
        let verdict = SafetyEvaluator.evaluateFanOverride(
            socPeakC: tempC,
            secondsSinceLastHeartbeat: 1.0
        )
        #expect(verdict == .forceRestoreAuto(reason: .thermalCeilingExceeded(tempC: tempC, limitC: 95.0)))
    }

    @Test func `Fan override reverts to Auto when heartbeat expires`() {
        let verdict = SafetyEvaluator.evaluateFanOverride(
            socPeakC: 60.0,
            secondsSinceLastHeartbeat: 12.5
        )
        #expect(verdict == .forceRestoreAuto(reason: .heartbeatExpired(elapsedSeconds: 12.5)))
    }

    @Test(arguments: [19, 20])
    func `Clamshell awake disables when unplugged at or below battery floor`(percent: Int) {
        let lowBattery = sampleBattery(percent: percent, externalConnected: false, tempC: 33.0)
        let verdict = SafetyEvaluator.evaluateClamshellAwake(battery: lowBattery, socPeakC: 65.0)
        let expectedReason = ClamshellRevertReason.batteryBelowFloor(percent: percent, floorPercent: 20)
        #expect(verdict == .disableKeepAwake(reason: expectedReason))
        #expect(expectedReason.preflightMessage == "Blocked: battery is \(percent)% unplugged (≤20% cutoff)")
        #expect(expectedReason.cutoffEventMessage == "Lid-Closed Awake stopped: battery dropped to \(percent)% unplugged")
    }

    @Test func `Clamshell awake stays safe at low battery when plugged into AC`() {
        let pluggedLow = sampleBattery(percent: 15, externalConnected: true, tempC: 35.0)
        let verdict = SafetyEvaluator.evaluateClamshellAwake(battery: pluggedLow, socPeakC: 65.0)
        #expect(verdict == .safe)
    }

    @Test func `Clamshell awake disables if battery overheats even when plugged in`() {
        let hotBattery = sampleBattery(percent: 80, externalConnected: true, tempC: 42.5)
        let verdict = SafetyEvaluator.evaluateClamshellAwake(battery: hotBattery, socPeakC: 70.0)
        #expect(verdict == .disableKeepAwake(reason: .batteryOverheated(tempC: 42.5, limitC: 42.0)))
    }

    @Test func `Universal dead-man switch stays alive inside 15s and reverts all overrides past 15s`() {
        let alive = SafetyEvaluator.evaluateUniversalHeartbeat(secondsSinceLastHeartbeat: 8.0)
        #expect(alive == .alive)

        let expired = SafetyEvaluator.evaluateUniversalHeartbeat(secondsSinceLastHeartbeat: 16.5)
        #expect(expired == .revertAllOverrides(elapsedSeconds: 16.5))
    }

    @Test func `Battery limit survives Dark Wake while thermal overrides revert independently and awake timeouts revert all`() {
        let batteryDuringDarkWake = SafetyEvaluator.evaluateUniversalHeartbeat(
            secondsSinceLastHeartbeat: 45.0,
            isSystemSleepingOrDarkWake: true,
            hasThermalOrClamshellOverride: false
        )
        #expect(batteryDuringDarkWake == .alive)

        let thermalDuringDarkWake = SafetyEvaluator.evaluateUniversalHeartbeat(
            secondsSinceLastHeartbeat: 16.5,
            isSystemSleepingOrDarkWake: true,
            hasThermalOrClamshellOverride: true
        )
        #expect(thermalDuringDarkWake == .revertThermalAndClamshellOverrides(elapsedSeconds: 16.5))

        let thermalWhileAwake = SafetyEvaluator.evaluateUniversalHeartbeat(
            secondsSinceLastHeartbeat: 16.5,
            isSystemSleepingOrDarkWake: false,
            hasThermalOrClamshellOverride: true
        )
        #expect(thermalWhileAwake == .revertAllOverrides(elapsedSeconds: 16.5))

        let batteryWhileAwake = SafetyEvaluator.evaluateUniversalHeartbeat(
            secondsSinceLastHeartbeat: 16.5,
            isSystemSleepingOrDarkWake: false,
            hasThermalOrClamshellOverride: false
        )
        #expect(batteryWhileAwake == .revertAllOverrides(elapsedSeconds: 16.5))
    }

    @Test func `Battery health and signed power math match real hardware probe`() throws {
        let signedAmps = Double(Int64(bitPattern: 18446744073709550151)) / 1000.0
        #expect(abs(signedAmps - (-1.465)) < 0.0001)

        let snap = sampleBattery()
        let health = try #require(snap.healthPercent)
        #expect(abs(health - 80.308) < 0.01)
        #expect(snap.batteryPowerWatts < 0)
    }
}
