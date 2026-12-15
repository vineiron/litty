import Foundation
import LittyCore

enum MenuBarDisplayMode: String, CaseIterable, Sendable {
    case iconOnly
    case batteryPercent
    case socTemp

    var label: String {
        switch self {
        case .iconOnly: "Icon Only (0% idle CPU)"
        case .batteryPercent: "Icon + Battery %"
        case .socTemp: "Icon + SoC Temp"
        }
    }
}

struct AppConfig: Sendable, Equatable {
    var menuBarMode: MenuBarDisplayMode
    var windowTilingEnabled: Bool
    var screenshotEnabled: Bool
    var batteryLimitPercent: Int
    var lidAwakeDurationSeconds: Int
    var safetyLimits: SafetyLimits

    static var defaultsKeyPrefix: String {
        LittyChannel.currentMainBundle.configPrefix
    }

    static func load(from defaults: UserDefaults = .standard) -> AppConfig {
        let modeRaw = defaults.string(forKey: defaultsKeyPrefix + "menuBarMode") ?? MenuBarDisplayMode.iconOnly.rawValue
        let mode = MenuBarDisplayMode(rawValue: modeRaw) ?? .iconOnly

        let savedLimit = defaults.integer(forKey: defaultsKeyPrefix + "batteryLimitPercent")
        let limit = (savedLimit >= 50 && savedLimit <= 95) ? savedLimit : 80

        let hasDuration = defaults.object(forKey: defaultsKeyPrefix + "lidAwakeDurationSeconds") != nil
        let duration = hasDuration ? defaults.integer(forKey: defaultsKeyPrefix + "lidAwakeDurationSeconds") : 7200

        let hasScreenshotKey = defaults.object(forKey: defaultsKeyPrefix + "screenshotEnabled") != nil
        let screenshotEnabled = hasScreenshotKey ? defaults.bool(forKey: defaultsKeyPrefix + "screenshotEnabled") : true

        return AppConfig(
            menuBarMode: mode,
            windowTilingEnabled: defaults.bool(forKey: defaultsKeyPrefix + "windowTilingEnabled"),
            screenshotEnabled: screenshotEnabled,
            batteryLimitPercent: limit,
            lidAwakeDurationSeconds: duration,
            safetyLimits: .default
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(menuBarMode.rawValue, forKey: Self.defaultsKeyPrefix + "menuBarMode")
        defaults.set(windowTilingEnabled, forKey: Self.defaultsKeyPrefix + "windowTilingEnabled")
        defaults.set(screenshotEnabled, forKey: Self.defaultsKeyPrefix + "screenshotEnabled")
        defaults.set(batteryLimitPercent, forKey: Self.defaultsKeyPrefix + "batteryLimitPercent")
        defaults.set(lidAwakeDurationSeconds, forKey: Self.defaultsKeyPrefix + "lidAwakeDurationSeconds")
    }
}
