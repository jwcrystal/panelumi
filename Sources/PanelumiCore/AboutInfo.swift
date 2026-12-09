import Foundation
import PanelumiKit

/// What the About pane shows, read from an Info.plist dictionary so tests can
/// supply one instead of building an app.
///
/// A build that embeds PanelumiCore in another product sets
/// `PanelumiBundledCoreVersion`; the pane then names the core and says its
/// links point at the core rather than the whole app. Without the key the pane
/// looks exactly like the app's own.
struct AboutInfo: Equatable {
    let build: BuildInfo
    let coreVersion: String?
    let copyright: String?

    init(build: BuildInfo, coreVersion: String? = nil, copyright: String? = nil) {
        self.build = build
        self.coreVersion = Self.nonEmpty(coreVersion)
        self.copyright = Self.nonEmpty(copyright)
    }

    init(info: [String: Any]?) {
        self.init(
            build: BuildInfo(info: info),
            coreVersion: info?["PanelumiBundledCoreVersion"] as? String,
            copyright: info?["NSHumanReadableCopyright"] as? String
        )
    }

    static var current: AboutInfo {
        AboutInfo(info: Bundle.main.infoDictionary)
    }

    var isEmbeddedCore: Bool {
        coreVersion != nil
    }

    /// "Version 0.15.3", or "Version 0.15.3 · Core 0.15.3" when a core is
    /// bundled, so the two numbers share one line and one text size.
    var versionLine: String {
        let version = tf("Version %@", build.version)
        guard let coreVersion else { return version }
        return "\(version) · \(tf("Core %@", coreVersion))"
    }

    var repositoryTitle: String {
        isEmbeddedCore ? t("Core source") : t("Repository")
    }

    var issuesTitle: String {
        isEmbeddedCore ? t("Report a core issue") : t("Report an Issue")
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }
}
