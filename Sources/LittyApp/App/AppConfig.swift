import Foundation
import LittyCore

struct AppConfig: Sendable, Equatable {
    var windowTilingEnabled: Bool
    var screenshotEnabled: Bool
    var autoCheckUpdates: Bool
    var batteryLimitEnabled: Bool
    var batteryLimitPercent: Int
    var lidAwakeDurationSeconds: Int
    var safetyLimits: SafetyLimits

    static var defaultsKeyPrefix: String {
        LittyChannel.currentMainBundle.configPrefix
    }

    static func load(from defaults: UserDefaults = .standard) -> AppConfig {
        let p = defaultsKeyPrefix

        let savedLimit = defaults.integer(forKey: p + "batteryLimitPercent")
        let limit = (savedLimit >= 60 && savedLimit <= 90) ? savedLimit : 80

        let hasDuration = defaults.object(forKey: p + "lidAwakeDurationSeconds") != nil
        let duration = hasDuration ? defaults.integer(forKey: p + "lidAwakeDurationSeconds") : 3600

        let hasScreenshotKey = defaults.object(forKey: p + "screenshotEnabled") != nil
        let screenshotEnabled = hasScreenshotKey ? defaults.bool(forKey: p + "screenshotEnabled") : true

        let hasAutoUpdateKey = defaults.object(forKey: p + "autoCheckUpdates") != nil
        let autoCheckUpdates = hasAutoUpdateKey ? defaults.bool(forKey: p + "autoCheckUpdates") : true

        return AppConfig(
            windowTilingEnabled: defaults.bool(forKey: p + "windowTilingEnabled"),
            screenshotEnabled: screenshotEnabled,
            autoCheckUpdates: autoCheckUpdates,
            batteryLimitEnabled: defaults.bool(forKey: p + "batteryLimitEnabled"),
            batteryLimitPercent: limit,
            lidAwakeDurationSeconds: duration,
            safetyLimits: .default
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        let p = Self.defaultsKeyPrefix
        defaults.set(windowTilingEnabled, forKey: p + "windowTilingEnabled")
        defaults.set(screenshotEnabled, forKey: p + "screenshotEnabled")
        defaults.set(autoCheckUpdates, forKey: p + "autoCheckUpdates")
        defaults.set(batteryLimitEnabled, forKey: p + "batteryLimitEnabled")
        defaults.set(batteryLimitPercent, forKey: p + "batteryLimitPercent")
        defaults.set(lidAwakeDurationSeconds, forKey: p + "lidAwakeDurationSeconds")
    }
}
