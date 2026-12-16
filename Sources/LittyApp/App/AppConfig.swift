import Foundation
import LittyCore

struct AppConfig: Sendable, Equatable {
    var windowTilingEnabled: Bool
    var screenshotEnabled: Bool
    var autoCheckUpdates: Bool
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

        let hasAutoUpdateKey = defaults.object(forKey: defaultsKeyPrefix + "autoCheckUpdates") != nil
        let autoCheckUpdates = hasAutoUpdateKey ? defaults.bool(forKey: defaultsKeyPrefix + "autoCheckUpdates") : true

        return AppConfig(
            windowTilingEnabled: defaults.bool(forKey: defaultsKeyPrefix + "windowTilingEnabled"),
            screenshotEnabled: screenshotEnabled,
            autoCheckUpdates: autoCheckUpdates,
            batteryLimitPercent: limit,
            lidAwakeDurationSeconds: duration,
            safetyLimits: .default
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(windowTilingEnabled, forKey: Self.defaultsKeyPrefix + "windowTilingEnabled")
        defaults.set(screenshotEnabled, forKey: Self.defaultsKeyPrefix + "screenshotEnabled")
        defaults.set(autoCheckUpdates, forKey: Self.defaultsKeyPrefix + "autoCheckUpdates")
        defaults.set(batteryLimitPercent, forKey: Self.defaultsKeyPrefix + "batteryLimitPercent")
        defaults.set(lidAwakeDurationSeconds, forKey: Self.defaultsKeyPrefix + "lidAwakeDurationSeconds")
    }
}
