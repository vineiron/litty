import Foundation
import Testing
@testable import LittyCore

@Suite("Hardware Helper Signing & Availability")
struct HelperAvailabilityTests {
    @Test func `Ad-hoc signature flag blocks SMAppService daemon regardless of metadata`() {
        let adHoc = HelperSigningDisposition.assess(
            teamIdentifier: nil,
            certificateCommonName: nil,
            isAdHocFlagSet: true
        )
        #expect(adHoc == .adHoc)
        #expect(adHoc.canRunSMAppServiceDaemon == false)

        let adHocWithCN = HelperSigningDisposition.assess(
            teamIdentifier: "TEAM123",
            certificateCommonName: "Dev Cert",
            isAdHocFlagSet: true
        )
        #expect(adHocWithCN == .adHoc)
        #expect(adHocWithCN.canRunSMAppServiceDaemon == false)
    }

    @Test func `Developer Team ID and Keychain leaf certificate allow SMAppService daemon`() {
        let devID = HelperSigningDisposition.assess(
            teamIdentifier: "A1B2C3D4E5",
            certificateCommonName: "Developer ID Application: Litty",
            isAdHocFlagSet: false
        )
        #expect(devID == .signed(authority: "A1B2C3D4E5"))
        #expect(devID.canRunSMAppServiceDaemon == true)

        let selfSigned = HelperSigningDisposition.assess(
            teamIdentifier: nil,
            certificateCommonName: "Litty Local Code Signing",
            isAdHocFlagSet: false
        )
        #expect(selfSigned == .signed(authority: "Litty Local Code Signing"))
        #expect(selfSigned.canRunSMAppServiceDaemon == true)

        let missing = HelperSigningDisposition.assess(
            teamIdentifier: "   ",
            certificateCommonName: "",
            isAdHocFlagSet: false
        )
        #expect(missing == .unsignedOrUnknown)
        #expect(missing.canRunSMAppServiceDaemon == false)
    }

    @Test func `Ad-hoc build never unlocks controls when daemon is unreachable or unregistered`() {
        let unregistered = HelperAvailability.resolve(
            registration: .notRegistered,
            signing: .adHoc,
            probe: .unknown
        )
        #expect(unregistered == .signingRequired(isRegisteredInLoginItems: false))
        #expect(unregistered.isInteractive == false)
        #expect(unregistered.isRegisteredInLoginItems == false)

        let pendingApproval = HelperAvailability.resolve(
            registration: .requiresApproval,
            signing: .adHoc,
            probe: .unknown
        )
        #expect(pendingApproval == .signingRequired(isRegisteredInLoginItems: true))
        #expect(pendingApproval.isInteractive == false)
        #expect(pendingApproval.isRegisteredInLoginItems == true)

        let verifying = HelperAvailability.resolve(
            registration: .enabled,
            signing: .adHoc,
            probe: .verifying
        )
        #expect(verifying == .verifying)
        #expect(verifying.isInteractive == false)

        let blockedAtRuntime = HelperAvailability.resolve(
            registration: .enabled,
            signing: .adHoc,
            probe: .unreachable(reason: "Hardware Helper did not respond")
        )
        #expect(blockedAtRuntime == .signingRequired(isRegisteredInLoginItems: true))
        #expect(blockedAtRuntime.isInteractive == false)
        #expect(blockedAtRuntime.isRegisteredInLoginItems == true)
    }

    @Test func `Signed build requires live reachability before unlocking controls`() {
        let signed = HelperSigningDisposition.signed(authority: "TEAM123")

        #expect(
            HelperAvailability.resolve(registration: .notRegistered, signing: signed, probe: .unknown)
                == .notInstalled
        )
        #expect(
            HelperAvailability.resolve(registration: .requiresApproval, signing: signed, probe: .unknown)
                == .requiresApproval
        )

        let beforePing = HelperAvailability.resolve(registration: .enabled, signing: signed, probe: .unknown)
        #expect(beforePing == .verifying)
        #expect(beforePing.isInteractive == false)

        let ready = HelperAvailability.resolve(registration: .enabled, signing: signed, probe: .reachable)
        #expect(ready == .ready)
        #expect(ready.isInteractive == true)

        let crashed = HelperAvailability.resolve(
            registration: .enabled,
            signing: signed,
            probe: .unreachable(reason: "Hardware Helper stopped responding")
        )
        #expect(crashed == .unreachable(reason: "Hardware Helper stopped responding"))
        #expect(crashed.isInteractive == false)
        #expect(crashed.isRegisteredInLoginItems == true)
    }

    @Test func `Successful runtime ping always marks helper ready`() {
        let ready = HelperAvailability.resolve(
            registration: .enabled,
            signing: .adHoc,
            probe: .reachable
        )
        #expect(ready == .ready)
        #expect(ready.isInteractive == true)
    }
}
