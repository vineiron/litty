import Testing
@testable import LittyCore

@Suite("Battery Charge Limit Sailing Policy")
struct BatteryChargePolicyTests {
    @Test func `Sailing hysteresis inhibits at cap and holds until resume threshold`() {
        let policy = BatteryLimitPolicy(isEnabled: true, limitPercent: 80, hysteresisPercent: 5)
        #expect(policy.resumePercent == 75)

        // Charging up to 79% -> keep allowing
        #expect(policy.evaluate(currentChargePercent: 79, isCurrentlyInhibited: false) == .keepCurrent)

        // Hits 80% -> inhibit charging
        #expect(policy.evaluate(currentChargePercent: 80, isCurrentlyInhibited: false) == .inhibitCharging)

        // Already inhibited at 80% -> no redundant SMC write
        #expect(policy.evaluate(currentChargePercent: 80, isCurrentlyInhibited: true) == .keepCurrent)

        // Drifts to 77% inside sailing band -> stay inhibited (avoid micro-cycling!)
        #expect(policy.evaluate(currentChargePercent: 77, isCurrentlyInhibited: true) == .keepCurrent)

        // Drops to 75% -> allow charging back to 80%
        #expect(policy.evaluate(currentChargePercent: 75, isCurrentlyInhibited: true) == .allowCharging)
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
