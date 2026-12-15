import AppKit
import LittyCore
import OSLog

final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "dev.litty.app", category: "lifecycle")
    private let telemetryReader = HardwareTelemetryReader()
    private let permissionManager = PermissionManager()
    private var config = AppConfig.load()

    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.notice("Litty starting (M0 Core Shell — Pure AppKit)")

        let menuBar = MenuBarController(
            config: config,
            readTelemetry: { [weak self] in
                self?.telemetryReader.readSnapshot()
            },
            readPermissions: { [weak self] in
                self?.permissionManager.currentSnapshot()
            },
            onOpenSettings: { [weak self] in
                self?.showSettings()
            },
            onQuit: {
                NSApplication.shared.terminate(nil)
            }
        )
        self.menuBarController = menuBar
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.notice("Litty terminating cleanly")
        menuBarController?.shutdown()
    }

    private func showSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                config: config,
                permissionManager: permissionManager,
                onConfigChanged: { [weak self] updated in
                    guard let self else { return }
                    self.config = updated
                    updated.save()
                    self.menuBarController?.applyConfig(updated)
                }
            )
        }
        settingsWindowController?.showAndRefresh()
    }
}
