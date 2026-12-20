import AppKit
import Foundation
import LittyCore
import OSLog

enum UpdateStatus: Equatable {
    case idle
    case checking
    case upToDate
    case checkedRecently
    case available(version: String, url: URL)
    case failed(String)

    var availableVersion: String? {
        if case let .available(version, _) = self {
            return version
        }
        return nil
    }
}

private final class RedirectCaptureDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

private nonisolated enum LatestReleaseFetcher {
    static let latestURL = URL(string: "https://github.com/vineiron/litty/releases/latest")!

    static func fetchLatestRelease() async throws -> (version: ReleaseVersion, url: URL)? {
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never

        let delegate = RedirectCaptureDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var request = URLRequest(url: latestURL)
        request.httpMethod = "HEAD"
        request.setValue("Litty-UpdateChecker", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            return nil
        }

        if (300...399).contains(http.statusCode),
           let location = http.value(forHTTPHeaderField: "Location"),
           let redirectURL = URL(string: location, relativeTo: latestURL)?.absoluteURL
        {
            guard redirectURL.host?.lowercased() == "github.com",
                  let parsed = ReleaseVersion.parseFromGitHubReleaseURL(redirectURL)
            else {
                return nil
            }
            return (parsed.version, redirectURL)
        }

        if let finalURL = http.url,
           finalURL.host?.lowercased() == "github.com",
           let parsed = ReleaseVersion.parseFromGitHubReleaseURL(finalURL)
        {
            return (parsed.version, finalURL)
        }

        return nil
    }
}

final class UpdateChecker {
    private let logger = Logger(subsystem: "dev.litty.app", category: "updates")
    private let defaults: UserDefaults
    private let lastCheckKey: String
    private var lastAttemptTimestamp: TimeInterval?
    private var lastCheckFailed: Bool = false
    private var statusBeforeCooldown: UpdateStatus = .idle

    private(set) var status: UpdateStatus = .idle
    var onStatusChanged: (() -> Void)?

    var displayStatus: UpdateStatus {
        guard status == .checkedRecently else { return status }
        let cooldown = lastCheckFailed
            ? UpdateCheckPolicy.failureRetryDebounceSeconds
            : UpdateCheckPolicy.manualCooldownSeconds
        let remaining = UpdateCheckPolicy.remainingManualCooldownSeconds(
            lastAttemptTimestamp: lastAttemptTimestamp,
            nowTimestamp: Date().timeIntervalSince1970,
            cooldownSeconds: cooldown
        )
        return remaining > 0 ? .checkedRecently : statusBeforeCooldown
    }

    var currentVersionString: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.1.3"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.lastCheckKey = LittyChannel.currentMainBundle.configPrefix + "lastUpdateCheckTimestamp"
    }

    func checkIfDue(autoEnabled: Bool) {
        guard status != .checking else { return }
        let now = Date().timeIntervalSince1970
        let last = defaults.object(forKey: lastCheckKey) as? TimeInterval
        guard UpdateCheckPolicy.isAutoCheckDue(
            autoEnabled: autoEnabled,
            lastCheckedTimestamp: last,
            nowTimestamp: now
        ) else {
            return
        }
        performCheck(isManual: false)
    }

    func checkManually() {
        guard status != .checking else { return }
        let now = Date().timeIntervalSince1970
        let cooldown = lastCheckFailed
            ? UpdateCheckPolicy.failureRetryDebounceSeconds
            : UpdateCheckPolicy.manualCooldownSeconds
        let remaining = UpdateCheckPolicy.remainingManualCooldownSeconds(
            lastAttemptTimestamp: lastAttemptTimestamp,
            nowTimestamp: now,
            cooldownSeconds: cooldown
        )
        if remaining > 0 {
            if case .idle = status {
                statusBeforeCooldown = .idle
                status = .checkedRecently
            } else if case .upToDate = status {
                statusBeforeCooldown = .upToDate
                status = .checkedRecently
            }
            onStatusChanged?()
            return
        }
        performCheck(isManual: true)
    }

    func openReleasePage() {
        let target: URL
        if case let .available(_, url) = status {
            target = url
        } else {
            target = LatestReleaseFetcher.latestURL
        }
        NSWorkspace.shared.open(target)
    }

    private func performCheck(isManual: Bool) {
        let now = Date().timeIntervalSince1970
        lastAttemptTimestamp = now
        let previousStatus = status
        if isManual {
            status = .checking
            onStatusChanged?()
        }

        let currentVersion = ReleaseVersion(parsing: currentVersionString) ?? ReleaseVersion(major: 0, minor: 1, patch: 3)

        Task { [weak self] in
            do {
                let latest = try await LatestReleaseFetcher.fetchLatestRelease()
                await MainActor.run {
                    guard let self else { return }
                    let completedAt = Date().timeIntervalSince1970
                    self.defaults.set(completedAt, forKey: self.lastCheckKey)
                    self.lastAttemptTimestamp = completedAt
                    self.lastCheckFailed = false
                    if let latest, latest.version > currentVersion {
                        self.status = .available(version: latest.version.description, url: latest.url)
                    } else {
                        self.status = .upToDate
                    }
                    self.onStatusChanged?()
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.logger.debug("Update check failed: \(error.localizedDescription, privacy: .public)")
                    self.lastAttemptTimestamp = Date().timeIntervalSince1970
                    self.lastCheckFailed = true
                    if isManual {
                        self.status = .failed("Check failed")
                    } else {
                        self.status = previousStatus
                    }
                    self.onStatusChanged?()
                }
            }
        }
    }
}
