import Foundation
import Testing
@testable import LittyCore

@Suite("Battery Charge Limit Sailing Policy")
struct BatteryChargePolicyTests {
    @Test func `Sailing hysteresis inhibits at cap and holds until resume threshold`() {
        let policy = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, hysteresisPercent: 5)
        #expect(policy.resumePercent == 75)

        #expect(policy.evaluate(currentChargePercent: 79, isCurrentlyInhibited: false) == .keepCurrent)

        #expect(policy.evaluate(currentChargePercent: 80, isCurrentlyInhibited: false) == .inhibitCharging)

        #expect(policy.evaluate(currentChargePercent: 80, isCurrentlyInhibited: true) == .keepCurrent)

        #expect(
            policy.evaluate(
                currentChargePercent: 80,
                isCurrentlyInhibited: true,
                isHardwareCharging: true
            ) == .inhibitCharging
        )

        #expect(policy.evaluate(currentChargePercent: 77, isCurrentlyInhibited: true) == .keepCurrent)

        #expect(policy.evaluate(currentChargePercent: 75, isCurrentlyInhibited: true) == .allowCharging)
    }

    @Test func `Raising charge limit while inhibited inside deadband immediately resumes charging`() {
        let policy = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, hysteresisPercent: 5)

        #expect(
            policy.evaluate(
                currentChargePercent: 77,
                isCurrentlyInhibited: true,
                didRaiseLimit: true
            ) == .allowCharging
        )

        #expect(
            policy.evaluate(
                currentChargePercent: 77,
                isCurrentlyInhibited: true,
                didRaiseLimit: false
            ) == .keepCurrent
        )

        #expect(
            policy.evaluate(
                currentChargePercent: 82,
                isCurrentlyInhibited: true,
                didRaiseLimit: true
            ) == .keepCurrent
        )
    }

    @Test func `Idle sleep prevention holds only while actively charging below cap with lid open and safe thermals`() {
        let policy = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, hysteresisPercent: 5)
        let lidOpen = ClamshellSnapshot(isLidClosed: false, isSleepDisabled: false)
        let lidClosed = ClamshellSnapshot(isLidClosed: true, isSleepDisabled: false)

        func makeBattery(percent: Int, pluggedIn: Bool = true, tempC: Double = 32.0) -> BatterySnapshot {
            BatterySnapshot(
                isInstalled: true,
                isExternalConnected: pluggedIn,
                isCharging: pluggedIn && percent < 80,
                chargePercent: percent,
                rawMaxCapacitymAh: 7000,
                designCapacitymAh: 8000,
                cycleCount: 100,
                designCycleCount: 1000,
                voltageVolts: 12.0,
                currentAmps: 2.0,
                temperatureC: tempC,
                systemLoadWatts: 15.0
            )
        }

        #expect(
            policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 79),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 80),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 77),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: true
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25, pluggedIn: false),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25),
                clamshell: lidClosed,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false,
                isSystemSleepingOrDarkWake: true
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25, tempC: 42.0),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
        #expect(
            !policy.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25),
                clamshell: lidOpen,
                socPeakC: 95.0,
                isChargingInhibited: false
            )
        )

        let disabled = BatteryLimitPolicy(isEnabled: false, limitPercent: 80, hysteresisPercent: 5)
        #expect(
            !disabled.shouldPreventIdleSleep(
                battery: makeBattery(percent: 25),
                clamshell: lidOpen,
                socPeakC: 60.0,
                isChargingInhibited: false
            )
        )
    }

    @Test func `Scheduled sleep wake delay adapts to remaining charge and fast-charge current`() throws {
        let policy = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, hysteresisPercent: 5)

        func makeBattery(percent: Int, pluggedIn: Bool = true, amps: Double = 2.0, capmAh: Int = 7000) -> BatterySnapshot {
            BatterySnapshot(
                isInstalled: true,
                isExternalConnected: pluggedIn,
                isCharging: pluggedIn && percent < 80,
                chargePercent: percent,
                rawMaxCapacitymAh: capmAh,
                designCapacitymAh: 8000,
                cycleCount: 100,
                designCycleCount: 1000,
                voltageVolts: 12.0,
                currentAmps: amps,
                temperatureC: 32.0,
                systemLoadWatts: 15.0
            )
        }

        let fromLow = try #require(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 20), isChargingInhibited: false)
        )
        #expect(fromLow == 900.0)

        let from53 = try #require(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 53), isChargingInhibited: false)
        )
        #expect(from53 == 810.0)

        let from77 = try #require(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 77), isChargingInhibited: false)
        )
        #expect(from77 == 90.0)

        let from79 = try #require(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 79), isChargingInhibited: false)
        )
        #expect(from79 == 60.0)

        let fastCharger70 = try #require(
            policy.scheduledSleepWakeDelaySeconds(
                battery: makeBattery(percent: 70, amps: 10.5, capmAh: 7000),
                isChargingInhibited: false
            )
        )
        #expect(fastCharger70 == 180.0)

        #expect(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 80), isChargingInhibited: false) == nil
        )
        #expect(
            policy.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 77), isChargingInhibited: true) == nil
        )
        #expect(
            policy.scheduledSleepWakeDelaySeconds(
                battery: makeBattery(percent: 53, pluggedIn: false),
                isChargingInhibited: false
            ) == nil
        )
        #expect(
            policy.scheduledSleepWakeDelaySeconds(battery: nil, isChargingInhibited: false) == nil
        )

        let disabled = BatteryLimitPolicy(isEnabled: false, limitPercent: 80, hysteresisPercent: 5)
        #expect(
            disabled.scheduledSleepWakeDelaySeconds(battery: makeBattery(percent: 53), isChargingInhibited: false) == nil
        )
    }

    @Test func `Sleep wake reschedule policy avoids churn while tightening or renewing expired wakes`() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        #expect(
            BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: nil,
                desiredWakeDate: now.addingTimeInterval(300),
                now: now
            )
        )
        #expect(
            BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: now.addingTimeInterval(-5),
                desiredWakeDate: now.addingTimeInterval(300),
                now: now
            )
        )
        #expect(
            BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: now.addingTimeInterval(10),
                desiredWakeDate: now.addingTimeInterval(120),
                now: now
            )
        )
        #expect(
            BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: now.addingTimeInterval(300),
                desiredWakeDate: now.addingTimeInterval(240),
                now: now
            )
        )
        #expect(
            !BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: now.addingTimeInterval(300),
                desiredWakeDate: now.addingTimeInterval(315),
                now: now
            )
        )
        #expect(
            !BatteryLimitPolicy.shouldRescheduleSleepWake(
                existingWakeDate: now.addingTimeInterval(300),
                desiredWakeDate: now.addingTimeInterval(280),
                now: now
            )
        )
    }

    @Test func `Disabling charge limit immediately releases charging inhibit`() {
        let disabled = BatteryLimitPolicy(isEnabled: false, limitPercent: 80, hysteresisPercent: 5)
        #expect(disabled.evaluate(currentChargePercent: 85, isCurrentlyInhibited: true) == .allowCharging)
        #expect(disabled.evaluate(currentChargePercent: 85, isCurrentlyInhibited: false) == .keepCurrent)
    }

    @Test func `MagSafe LED mode turns green when capped and returns to auto when charging`() {
        let synced = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, syncMagSafeLED: true)
        #expect(synced.desiredLEDMode(isChargingInhibited: true) == .green)
        #expect(synced.desiredLEDMode(isChargingInhibited: false) == .systemAuto)

        let unsynced = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, syncMagSafeLED: false)
        #expect(unsynced.desiredLEDMode(isChargingInhibited: true) == nil)
    }

    @Test func `LittyChannel isolates Prod and Dev bundle IDs, helpers, and preferences`() {
        let prod = LittyChannel.from(identifier: "dev.litty.app")
        let dev = LittyChannel.from(identifier: "dev.litty.app.dev")
        let helperDev = LittyChannel.from(identifier: "dev.litty.helper.dev")

        #expect(prod == .prod)
        #expect(dev == .dev)
        #expect(helperDev == .dev)

        #expect(prod.appBundleIdentifier != dev.appBundleIdentifier)
        #expect(prod.machServiceName != dev.machServiceName)
        #expect(prod.daemonPlistName != dev.daemonPlistName)
        #expect(prod.configPrefix != dev.configPrefix)
    }
}
