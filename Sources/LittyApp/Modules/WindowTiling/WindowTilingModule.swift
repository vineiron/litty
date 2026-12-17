import Foundation
import LittyCore
import OSLog

final class WindowTilingModule {
    enum StartResult: Equatable {
        case active
        case inactive
        case missingAccessibilityPermission
        case tapCreationFailed
    }

    private let logger = Logger(subsystem: "dev.litty.app", category: "window-tiling")
    private let inputTapEngine: InputTapEngine
    private let permissionManager: PermissionManager
    private let windowController = AXWindowController()

    private(set) var isActive: Bool = false
    private(set) var tilingModifiers: KeyModifiers = .tilingDefault

    init(
        inputTapEngine: InputTapEngine,
        permissionManager: PermissionManager,
        onCleanModeUnlocked: @escaping @MainActor () -> Void,
        onTapFailed: (@MainActor () -> Void)? = nil
    ) {
        self.inputTapEngine = inputTapEngine
        self.permissionManager = permissionManager

        inputTapEngine.setCallbacks(
            onWindowAction: { [weak self] action in
                Task { @MainActor in
                    self?.windowController.perform(action)
                }
            },
            onCleanModeUnlocked: {
                Task { @MainActor in
                    onCleanModeUnlocked()
                }
            },
            onTapFailed: { [weak self] in
                Task { @MainActor in
                    self?.isActive = false
                    onTapFailed?()
                }
            }
        )
    }

    func setModifiers(_ modifiers: KeyModifiers) {
        tilingModifiers = modifiers
        if isActive {
            _ = setEnabled(true, promptIfNeeded: false)
        }
    }

    @discardableResult
    func setEnabled(_ enabled: Bool, promptIfNeeded: Bool) -> StartResult {
        guard enabled else {
            inputTapEngine.stop()
            isActive = false
            logger.info("Window Tiling disabled")
            return .inactive
        }

        if !permissionManager.isAccessibilityGranted {
            if promptIfNeeded {
                permissionManager.requestAccessibilityPrompt()
            }
            isActive = false
            logger.notice("Window Tiling waiting for Accessibility permission")
            return .missingAccessibilityPermission
        }

        let started = inputTapEngine.start(mode: .windowTiling(modifiers: tilingModifiers))
        isActive = started
        if started {
            logger.notice("Window Tiling active")
            return .active
        } else {
            logger.error("Window Tiling failed to start CGEventTap")
            return .tapCreationFailed
        }
    }

    func shutdown() {
        inputTapEngine.stop()
        isActive = false
    }
}
