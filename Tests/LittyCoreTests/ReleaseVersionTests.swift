import Foundation
import Testing
@testable import LittyCore

@Suite("Release Version & Update Check Policy")
struct ReleaseVersionTests {
    @Test func `Parses standard semver tags with and without leading v`() {
        let v1 = ReleaseVersion(parsing: "v0.2.0")
        let v2 = ReleaseVersion(parsing: "0.2.0")
        let v3 = ReleaseVersion(parsing: "1.10")
        #expect(v1 == ReleaseVersion(major: 0, minor: 2, patch: 0))
        #expect(v1 == v2)
        #expect(v3 == ReleaseVersion(major: 1, minor: 10, patch: 0))
        #expect(ReleaseVersion(parsing: "latest") == nil)
        #expect(ReleaseVersion(parsing: "") == nil)
    }

    @Test func `Compares versions numerically and ranks stable above prerelease`() {
        let a = ReleaseVersion(parsing: "0.1.0")!
        let b = ReleaseVersion(parsing: "0.2.0-beta.1")!
        let c = ReleaseVersion(parsing: "0.2.0")!
        let d = ReleaseVersion(parsing: "0.10.0")!
        #expect(a < b)
        #expect(b < c)
        #expect(c < d)
    }

    @Test func `Extracts version from GitHub latest release redirect URL`() {
        let tagURL = URL(string: "https://github.com/vineiron/litty/releases/tag/v0.2.1")!
        let parsed = ReleaseVersion.parseFromGitHubReleaseURL(tagURL)
        #expect(parsed?.version == ReleaseVersion(major: 0, minor: 2, patch: 1))
        #expect(parsed?.tag == "v0.2.1")

        let noReleaseURL = URL(string: "https://github.com/vineiron/litty/releases")!
        #expect(ReleaseVersion.parseFromGitHubReleaseURL(noReleaseURL) == nil)
    }

    @Test func `Auto check respects 24h interval and disabled flag`() {
        let now: TimeInterval = 1_800_000_000
        #expect(UpdateCheckPolicy.isAutoCheckDue(autoEnabled: false, lastCheckedTimestamp: nil, nowTimestamp: now) == false)
        #expect(UpdateCheckPolicy.isAutoCheckDue(autoEnabled: true, lastCheckedTimestamp: nil, nowTimestamp: now) == true)
        #expect(UpdateCheckPolicy.isAutoCheckDue(autoEnabled: true, lastCheckedTimestamp: now - 3600, nowTimestamp: now) == false)
        #expect(UpdateCheckPolicy.isAutoCheckDue(autoEnabled: true, lastCheckedTimestamp: now - 86_400, nowTimestamp: now) == true)
        #expect(UpdateCheckPolicy.isAutoCheckDue(autoEnabled: true, lastCheckedTimestamp: now + 3600, nowTimestamp: now) == true)
    }

    @Test func `Manual check enforces 60s anti-spam cooldown and 3s failure retry debounce`() {
        let now: TimeInterval = 1_800_000_000
        #expect(UpdateCheckPolicy.remainingManualCooldownSeconds(lastAttemptTimestamp: nil, nowTimestamp: now) == 0)
        #expect(UpdateCheckPolicy.remainingManualCooldownSeconds(lastAttemptTimestamp: now - 15, nowTimestamp: now) == 45)
        #expect(UpdateCheckPolicy.remainingManualCooldownSeconds(lastAttemptTimestamp: now - 60, nowTimestamp: now) == 0)
        #expect(
            UpdateCheckPolicy.remainingManualCooldownSeconds(
                lastAttemptTimestamp: now - 1,
                nowTimestamp: now,
                cooldownSeconds: UpdateCheckPolicy.failureRetryDebounceSeconds
            ) == 2
        )
        #expect(
            UpdateCheckPolicy.remainingManualCooldownSeconds(
                lastAttemptTimestamp: now - 3,
                nowTimestamp: now,
                cooldownSeconds: UpdateCheckPolicy.failureRetryDebounceSeconds
            ) == 0
        )
    }
}
