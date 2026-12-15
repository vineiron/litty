import Foundation
import LittyCore

struct AppConfig: Sendable, Equatable {
    var windowTilingEnabled: Bool
    var screenshotEnabled: Bool
    var batteryLimitPercent: Int
    var lidAwakeDurationSeconds: Int
    var safetyLimits: SafetyLimits

    static var defaultsKeyPrefix: String {
        LittyChannel.currentMainBundle.configPrefix
    }

    static func load(from defaults: UserDefaults = .standard) -> AppConfig {
        let savedLimit = defaults.integer(forKey: defaultsKeyPrefix + "batteryLimitPercent")
        let limit = (savedLimit >= 60 && savedLimit <= 90) ? savedLimit : 80

        let hasDuration = defaults.object(forKey: defaultsKeyPrefix + "lidAwakeDurationSeconds") != nil
        let duration = hasDuration ? defaults.integer(forKey: defaultsKeyPrefix + "lidAwakeDurationSeconds") : 3600

        let hasScreenshotKey = defaults.object(forKey: defaultsKeyPrefix + "screenshotEnabled") != nil
        let screenshotEnabled = hasScreenshotKey ? defaults.bool(forKey: defaultsKeyPrefix + "screenshotEnabled") : true

        return AppConfig(
            windowTilingEnabled: defaults.bool(forKey: defaultsKeyPrefix + "windowTilingEnabled"),
            screenshotEnabled: screenshotEnabled,
            batteryLimitPercent: limit,
            lidAwakeDurationSeconds: duration,
            safetyLimits: .default
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(windowTilingEnabled, forKey: Self.defaultsKeyPrefix + "windowTilingEnabled")
        defaults.set(screenshotEnabled, forKey: Self.defaultsKeyPrefix + "screenshotEnabled")
        defaults.set(batteryLimitPercent, forKey: Self.defaultsKeyPrefix + "batteryLimitPercent")
        defaults.set(lidAwakeDurationSeconds, forKey: Self.defaultsKeyPrefix + "lidAwakeDurationSeconds")
    }
}
