public struct UpdateNotice: Sendable, Equatable {
    public let runningVersion: ReleaseVersion
    public private(set) var availableVersion: ReleaseVersion?
    public private(set) var seenVersion: ReleaseVersion?

    public init(
        runningVersion: ReleaseVersion,
        savedAvailableVersion: String? = nil,
        savedSeenVersion: String? = nil
    ) {
        self.runningVersion = runningVersion
        self.availableVersion = savedAvailableVersion
            .flatMap(ReleaseVersion.init(parsing:))
            .flatMap { $0 > runningVersion ? $0 : nil }
        self.seenVersion = savedSeenVersion.flatMap(ReleaseVersion.init(parsing:))
    }

    public mutating func recordLatest(_ latest: ReleaseVersion?, isVisibleToUser: Bool) {
        if let latest {
            availableVersion = latest > runningVersion ? latest : nil
        }
        if isVisibleToUser {
            markSeen()
        }
    }

    public mutating func markSeen() {
        guard let availableVersion else { return }
        seenVersion = max(availableVersion, seenVersion ?? availableVersion)
    }

    public func showsDot(autoCheckEnabled: Bool) -> Bool {
        guard autoCheckEnabled, let availableVersion else { return false }
        guard let seenVersion else { return true }
        return availableVersion > seenVersion
    }
}
