import Foundation

/// The opt-in automatic update check's memory: when the last attempt ran, and
/// the newest release it saw. This is runtime state rather than user
/// configuration — a cache that rebuilds itself — so it lives in UserDefaults
/// and not in the config file.
public final class UpdateState {
    /// The gap between automatic checks. Failed attempts count too, so an
    /// unreachable feed is not retried on every launch.
    public static let checkInterval: TimeInterval = 24 * 60 * 60

    private enum Keys {
        static let lastCheck = "updateCheck.lastCheck"
        static let latestVersion = "updateCheck.latestVersion"
        static let latestURL = "updateCheck.latestURL"
    }

    private let defaults: UserDefaults

    /// Injected so tests never touch the standard defaults.
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// True when no check has run yet, or the last attempt was at least
    /// `checkInterval` ago.
    public func isCheckDue(now: Date) -> Bool {
        guard let last = defaults.object(forKey: Keys.lastCheck) as? Double else { return true }
        return now.timeIntervalSince1970 - last >= Self.checkInterval
    }

    /// Records an attempt before its request starts. Counting the attempt
    /// early closes the window between deciding a check is due and writing the
    /// timestamp: a second caller in that window is already throttled.
    public func recordAttempt(at date: Date) {
        defaults.set(date.timeIntervalSince1970, forKey: Keys.lastCheck)
    }

    /// Records a successful check. An up-to-date result clears any cached
    /// release; an available one stays until a later check says otherwise.
    public func record(_ result: UpdateCheckResult, at date: Date) {
        recordAttempt(at: date)
        if case .updateAvailable(let release) = result {
            defaults.set(release.version, forKey: Keys.latestVersion)
            defaults.set(release.url.absoluteString, forKey: Keys.latestURL)
        } else {
            defaults.removeObject(forKey: Keys.latestVersion)
            defaults.removeObject(forKey: Keys.latestURL)
        }
    }

    /// Records a failed attempt; the next check waits out the full interval.
    public func recordFailure(at date: Date) {
        recordAttempt(at: date)
    }

    /// The cached release when it is newer than `currentVersion`. Nil once the
    /// running version catches up, so callers can keep showing the item until
    /// the user installs it without needing another check.
    public func availableRelease(currentVersion: String) -> ReleaseInfo? {
        guard let version = defaults.string(forKey: Keys.latestVersion),
              let urlString = defaults.string(forKey: Keys.latestURL),
              let url = URL(string: urlString),
              let latest = AppVersion(version),
              let current = AppVersion(currentVersion),
              latest > current
        else { return nil }
        return ReleaseInfo(version: version, url: url)
    }
}