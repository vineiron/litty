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
    var cleanModeEnabled: Bool
    var screenshotEnabled: Bool
    var safetyLimits: SafetyLimits

    static let defaultsKeyPrefix = "dev.litty.config."

    static func load(from defaults: UserDefaults = .standard) -> AppConfig {
        let modeRaw = defaults.string(forKey: defaultsKeyPrefix + "menuBarMode") ?? MenuBarDisplayMode.iconOnly.rawValue
        let mode = MenuBarDisplayMode(rawValue: modeRaw) ?? .iconOnly

        return AppConfig(
            menuBarMode: mode,
            windowTilingEnabled: defaults.bool(forKey: defaultsKeyPrefix + "windowTilingEnabled"),
            cleanModeEnabled: defaults.bool(forKey: defaultsKeyPrefix + "cleanModeEnabled"),
            screenshotEnabled: defaults.bool(forKey: defaultsKeyPrefix + "screenshotEnabled"),
            safetyLimits: .default
        )
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(menuBarMode.rawValue, forKey: Self.defaultsKeyPrefix + "menuBarMode")
        defaults.set(windowTilingEnabled, forKey: Self.defaultsKeyPrefix + "windowTilingEnabled")
        defaults.set(cleanModeEnabled, forKey: Self.defaultsKeyPrefix + "cleanModeEnabled")
        defaults.set(screenshotEnabled, forKey: Self.defaultsKeyPrefix + "screenshotEnabled")
    }
}
