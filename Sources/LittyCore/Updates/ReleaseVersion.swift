import Foundation

public struct ReleaseVersion: Sendable, Equatable, Comparable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let isPrerelease: Bool

    public init(major: Int, minor: Int, patch: Int, isPrerelease: Bool = false) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.isPrerelease = isPrerelease
    }

    public init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let stripped = (trimmed.hasPrefix("v") || trimmed.hasPrefix("V"))
            ? String(trimmed.dropFirst())
            : trimmed
        let withoutBuild = stripped.split(separator: "+", maxSplits: 1).first.map(String.init) ?? stripped
        let dashParts = withoutBuild.split(separator: "-", maxSplits: 1)
        let corePart = String(dashParts[0])
        let prerelease = dashParts.count > 1

        let nums = corePart.split(separator: ".")
        guard (2...3).contains(nums.count) else { return nil }
        guard let maj = Int(nums[0]), let min = Int(nums[1]), maj >= 0, min >= 0 else { return nil }
        let pat: Int
        if nums.count == 3 {
            guard let parsedPatch = Int(nums[2]), parsedPatch >= 0 else { return nil }
            pat = parsedPatch
        } else {
            pat = 0
        }

        self.major = maj
        self.minor = min
        self.patch = pat
        self.isPrerelease = prerelease
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        if lhs.isPrerelease != rhs.isPrerelease { return lhs.isPrerelease && !rhs.isPrerelease }
        return false
    }

    public static func parseFromGitHubReleaseURL(_ url: URL) -> (version: ReleaseVersion, tag: String)? {
        let components = url.pathComponents
        guard let tagIdx = components.firstIndex(of: "tag"),
              tagIdx > 0,
              components[tagIdx - 1] == "releases",
              components.indices.contains(tagIdx + 1)
        else {
            return nil
        }
        let tag = components[tagIdx + 1]
        guard let version = ReleaseVersion(parsing: tag) else { return nil }
        return (version, tag)
    }
}

public enum UpdateCheckPolicy {
    public static let autoIntervalSeconds: TimeInterval = 24 * 60 * 60
    public static let manualCooldownSeconds: TimeInterval = 60
    public static let failureRetryDebounceSeconds: TimeInterval = 3

    public static func isAutoCheckDue(
        autoEnabled: Bool,
        lastCheckedTimestamp: TimeInterval?,
        nowTimestamp: TimeInterval,
        intervalSeconds: TimeInterval = autoIntervalSeconds
    ) -> Bool {
        guard autoEnabled else { return false }
        guard let last = lastCheckedTimestamp, last > 0 else { return true }
        let elapsed = nowTimestamp - last
        return elapsed < 0 || elapsed >= intervalSeconds
    }

    public static func remainingManualCooldownSeconds(
        lastAttemptTimestamp: TimeInterval?,
        nowTimestamp: TimeInterval,
        cooldownSeconds: TimeInterval = manualCooldownSeconds
    ) -> Int {
        guard let last = lastAttemptTimestamp, last > 0 else { return 0 }
        let elapsed = nowTimestamp - last
        if elapsed < 0 || elapsed >= cooldownSeconds {
            return 0
        }
        return Int(ceil(cooldownSeconds - elapsed))
    }
}
