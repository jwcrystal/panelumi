import AppKit
import SwiftUI
import PanelumiKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let screenshot: ScreenshotCoordinator
    private lazy var model: AppModel = {
        AppModel(catalog: AppCatalog.make(screenshot: screenshot), itemProviders: menuItemProviders)
    }()
    private let menuItemProviders: [any MenuItemProvider]
    private let settingsPageProviders: [any SettingsPageProvider]
    private let permissions = PermissionCenter()
    private var menuController: MenuController?
    private lazy var settingsHost = SettingsWindowHost(
        pages: { [settingsPageProviders] in Self.settingsPages(from: settingsPageProviders) },
        // The delegate owns the host, which owns this closure; the delegate lives for the
        // whole app run, so unowned breaks the cycle safely.
        makeView: { [unowned self] pages, initialPage in
            AnyView(SettingsView(model: model, permissions: permissions, pages: pages, initialPage: initialPage))
        }
    )
    private var setupWindow: NSWindow?
    private var instanceLockFD: Int32 = -1

    /// Creates the delegate; extensions are handed to the screenshot coordinator,
    /// menu item providers to the model that builds the status-bar menu, and
    /// settings page providers to the Settings window.
    init(
        captureExtensions: [any CaptureExtension] = [],
        menuItemProviders: [any MenuItemProvider] = [],
        settingsPageProviders: [any SettingsPageProvider] = [],
        selectionAppearance: (@MainActor @Sendable () -> SelectionAppearance)? = nil,
        captureHandoffProvider: (any CaptureHandoffProvider)? = nil,
        pinnedFrameAppearance: (@MainActor @Sendable () -> PinnedFrameAppearance?)? = nil
    ) {
        self.menuItemProviders = menuItemProviders
        self.settingsPageProviders = settingsPageProviders
        screenshot = ScreenshotCoordinator(
            captureExtensions: captureExtensions,
            selectionAppearance: selectionAppearance,
            captureHandoffProvider: captureHandoffProvider,
            pinnedFrameAppearance: pinnedFrameAppearance
        )
        super.init()
    }

    /// The coordinator built from the launch options, for tests that check the
    /// injection chain without starting the app.
    var screenshotForDebug: ScreenshotCoordinator { screenshot }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // One menu-bar icon per user: a second instance would add a duplicate
        // status item with an identical menu. The flock also covers a race
        // between two launches started at the same moment.
        guard acquireInstanceLock() else {
            NSApp.terminate(nil)
            return
        }

        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if let other = others.first {
                other.activate()
                NSApp.terminate(nil)
                return
            }
        }

        let controller = MenuController(model: model, permissions: permissions)
        controller.openSettings = { [weak self] in self?.showSettings() }
        controller.openPermissions = { [weak self] in self?.showSetup() }
        menuController = controller

        // A capture that failed on a missing grant sends the user to the
        // checklist, which explains the relaunch rule and offers it.
        screenshot.onPermissionFailure = { [weak self] in self?.showSetup() }

        // Load the text-recognition models in the background as soon as the
        // app is up, so the first recognition does not wait for them.
        if model.config.isEnabled(ScreenshotCoordinator.recognizeTextID) {
            Task.detached(priority: .utility) {
                TextRecognizer.warmUp()
            }
        }

        permissions.refresh()
        let launchingForScreenshot = CommandLine.arguments.contains("--show-settings")
        if !model.config.didCompleteSetup && !launchingForScreenshot {
            showSetup()
        }

        if launchingForScreenshot {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.showSettings()
            }
        }

        if CommandLine.arguments.contains("--show-menu") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak controller] in
                controller?.openMenuForDebug()
            }
        }

        if CommandLine.arguments.contains("--editor-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginEditorDemo()
            }
        }
        if CommandLine.arguments.contains("--ocr-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginRecognitionDemo()
            }
        }
        if CommandLine.arguments.contains("--selection-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginDemo()
            }
        }

        if CommandLine.arguments.contains("--timed-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginTimedDemo()
            }
        }

        if CommandLine.arguments.contains("--watermark-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginWatermarkDemo()
            }
        }

        if CommandLine.arguments.contains("--save-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginDemoSave()
            }
        }

        if CommandLine.arguments.contains("--copy-demo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginDemoCopy()
            }
        }

        if CommandLine.arguments.contains("--capture-compare") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.screenshot.beginDemo()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                self?.screenshot.compareCaptures()
            }
        }
    }

    /// The single place the app asks for permissions: shown at launch while
    /// something is missing, and reachable later from the menu.
    func showSetup() {
        if let window = setupWindow {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let view = SetupView(permissions: permissions) { [weak self] in
            self?.model.markSetupComplete()
            self?.setupWindow?.close()
        }
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = t("Set up Panelumi")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        setupWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// The menu's rules apply: a repeated provider identifier is skipped and a
    /// taken page id is dropped. The ids of the built-in panes count as taken.
    static func settingsPages(from providers: [any SettingsPageProvider]) -> [SettingsPage] {
        var seenProviders = Set<String>()
        var seenPages = Set(SettingsView.Pane.allCases.map(\.rawValue))
        var result: [SettingsPage] = []
        for provider in providers {
            guard seenProviders.insert(provider.identifier).inserted else {
                reportRepeatedProvider(provider.identifier)
                continue
            }
            for page in provider.pages {
                if seenPages.insert(page.id).inserted {
                    result.append(page)
                } else {
                    reportDroppedPage(page.id, provider: provider.identifier)
                }
            }
        }
        return result
    }

    private static var reportedProviderIDs = Set<String>()
    private static var reportedPageIDs = Set<String>()

    private static func reportRepeatedProvider(_ identifier: String) {
        #if DEBUG
        guard reportedProviderIDs.insert(identifier).inserted else { return }
        NSLog("Panelumi: %@", "settings page provider \(identifier) is listed more than once; only the first is used.")
        #endif
    }

    private static func reportDroppedPage(_ id: String, provider: String) {
        #if DEBUG
        guard reportedPageIDs.insert(id).inserted else { return }
        NSLog("Panelumi: %@", "settings page provider \(provider) returned id \(id), which is already taken; the page is dropped.")
        #endif
    }

    private func acquireInstanceLock() -> Bool {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(AppIdentity.current.supportFolderName)
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)

        let fd = open(support.appendingPathComponent("instance.lock").path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return true }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return false
        }
        instanceLockFD = fd
        return true
    }

    func showSettings() {
        let window = settingsHost.prepareWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
