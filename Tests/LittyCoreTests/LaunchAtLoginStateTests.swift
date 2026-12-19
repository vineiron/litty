import Testing
@testable import LittyCore

@Suite("Launch at Login Presentation")
struct LaunchAtLoginStateTests {
    @Test func `Enabled service turns switch on and clears approval hint`() {
        let presentation = LaunchAtLoginPresentation.resolve(status: .enabled)
        #expect(presentation.isSwitchOn == true)
        #expect(presentation.hintMessage == nil)
        #expect(presentation.hintTone == nil)
    }

    @Test func `Requires approval turns switch off and shows caution hint even when register throws`() {
        let fromRefresh = LaunchAtLoginPresentation.resolve(status: .requiresApproval)
        #expect(fromRefresh.isSwitchOn == false)
        #expect(fromRefresh.hintMessage == LaunchAtLoginPresentation.approvalMessage)
        #expect(fromRefresh.hintTone == .caution)

        let fromThrow = LaunchAtLoginPresentation.resolve(
            status: .requiresApproval,
            actionError: "Operation not permitted"
        )
        #expect(fromThrow.isSwitchOn == false)
        #expect(fromThrow.hintMessage == LaunchAtLoginPresentation.approvalMessage)
        #expect(fromThrow.hintTone == .caution)
    }

    @Test func `Unregistered and not found statuses stay off and clear hints on refresh`() {
        for status in [LaunchAtLoginServiceStatus.notRegistered, .notFound] {
            let presentation = LaunchAtLoginPresentation.resolve(status: status)
            #expect(presentation.isSwitchOn == false)
            #expect(presentation.hintMessage == nil)
            #expect(presentation.hintTone == nil)
        }
    }

    @Test func `Non-approval errors show danger hint without losing real switch state`() {
        let registerError = LaunchAtLoginPresentation.resolve(
            status: .notRegistered,
            actionError: "Service registration failed"
        )
        #expect(registerError.isSwitchOn == false)
        #expect(registerError.hintMessage == "Service registration failed")
        #expect(registerError.hintTone == .danger)

        let unregisterError = LaunchAtLoginPresentation.resolve(
            status: .enabled,
            actionError: "Could not unregister"
        )
        #expect(unregisterError.isSwitchOn == true)
        #expect(unregisterError.hintMessage == "Could not unregister")
        #expect(unregisterError.hintTone == .danger)

        let blankError = LaunchAtLoginPresentation.resolve(
            status: .notRegistered,
            actionError: "   \n  "
        )
        #expect(blankError.hintMessage == nil)
        #expect(blankError.hintTone == nil)
    }
}
