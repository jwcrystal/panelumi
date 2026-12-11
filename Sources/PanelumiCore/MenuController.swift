import AppKit
import Combine
import PanelumiKit

/// Builds and owns the status-bar menu.
@MainActor
final class MenuController: NSObject, NSMenuDelegate, NSMenuItemValidation {
    private final class ItemBox: NSObject {
        let item: SwitchItem
        init(_ item: SwitchItem) { self.item = item }
    }

    private final class ActionBox: NSObject {
        let run: () throws -> Void
        let isChecked: () -> Bool
        let isEnabled: () -> Bool
        init(_ run: @escaping () throws -> Void, isChecked: @escaping () -> Bool, isEnabled: @escaping () -> Bool) {
            self.run = run
            self.isChecked = isChecked
            self.isEnabled = isEnabled
        }
    }

    private let statusItem: NSStatusItem
    private let model: AppModel
    private let permissions: PermissionCenter
    private let updateState: UpdateState
    private var cancellables: Set<AnyCancellable> = []
    private var isMenuOpen = false
    private var needsRebuild = false
    private var isRebuilding = false
    /// The permission count the menu was built with, so the setup window's
    /// periodic refresh only rebuilds when something actually changed.
    private var builtMissingPermissionCount = -1

    /// The menu currently attached to the status item.
    var currentMenu: NSMenu? { statusItem.menu }

    var openSettings: () -> Void = {}
    var openPermissions: () -> Void = {}

    init(model: AppModel, permissions: PermissionCenter, updateState: UpdateState = UpdateState()) {
        self.model = model
        self.permissions = permissions
        self.updateState = updateState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        let button = statusItem.button
        button?.image = NSImage(
            systemSymbolName: "switch.2",
            accessibilityDescription: "Panelumi"
        ) ?? NSImage(systemSymbolName: "power", accessibilityDescription: "Panelumi")
        button?.image?.isTemplate = true
        button?.toolTip = "Panelumi"

        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        model.$config
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuild() }
            .store(in: &cancellables)

        // objectWillChange fires before the value lands, so read the count a turn
        // later. The setup window refreshes every two seconds; an unchanged count
        // must not rebuild the menu.
        permissions.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.permissions.missingCount != self.builtMissingPermissionCount else { return }
                self.rebuild()
            }
            .store(in: &cancellables)

        model.runSwitch = { [weak self] id in
            self?.performSwitch(id: id)
        }

        rebuild()

        for provider in model.itemProviders {
            provider.bind { [weak self] in self?.rebuild() }
        }

        checkForUpdatesIfDue()
    }

    /// Subtitle column: live state first, then the shortcut, so the menu says
    /// "Until 18:30  ⌃⌥K" the way the original does.
    private func menuSubtitle(for item: SwitchItem) -> String? {
        let parts = [
            item.subtitle(),
            model.shortcutLabel(for: item.id),
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "  ")
    }

    // MARK: - Menu construction

    /// The Permissions… title, carrying the count so the menu itself says what
    /// is still missing.
    private func permissionsMenuTitle() -> String {
        let missing = permissions.missingCount
        return missing > 0 ? tf("Permissions… (%d missing)", missing) : t("Permissions…")
    }

    private func rebuild() {
        // A provider that calls its rebuild closure from `items` would recurse.
        guard !isRebuilding else { return }
        isRebuilding = true
        defer { isRebuilding = false }

        // Never mutate a menu that is on screen: AppKit keeps painting the old
        // rows and the list looks duplicated. Defer until the menu closes.
        guard !isMenuOpen else {
            needsRebuild = true
            return
        }

        let menu = NSMenu()
        menu.delegate = self

        // Belt and braces: even if a config ever lists an id twice, the menu
        // shows each switch once.
        let items = model.menuItems
        model.syncHotkeys(with: items)
        var seen = Set<String>()
        for item in items where seen.insert(item.id).inserted {
            let menuItem = NSMenuItem(title: item.title, action: #selector(runItem(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.representedObject = ItemBox(item)
            menuItem.image = symbol(item.symbolName)
            menuItem.attributedTitle = MenuTitle.make(item.title, subtitle: menuSubtitle(for: item), enabled: item.isEnabled())

            let actions = item.actions()
            if !actions.isEmpty {
                menuItem.submenu = makeSubmenu(actions)
            }

            menu.addItem(menuItem)
        }

        menu.addItem(.separator())

        let missingPermissions = permissions.missingCount
        builtMissingPermissionCount = missingPermissions
        let permissionsItem = NSMenuItem(
            title: permissionsMenuTitle(),
            action: #selector(showPermissions),
            keyEquivalent: ""
        )
        permissionsItem.target = self
        permissionsItem.image = symbol("checkmark.shield")
        menu.addItem(permissionsItem)

        if let release = availableUpdateRelease() {
            let updateItem = NSMenuItem(
                title: tf("Panelumi %@ is available", release.version),
                action: #selector(openUpdatePage(_:)),
                keyEquivalent: ""
            )
            updateItem.target = self
            updateItem.image = symbol("square.and.arrow.down")
            updateItem.representedObject = release.url
            menu.addItem(updateItem)
        }

        let checkForUpdatesItem = NSMenuItem(
            title: t("Check for Updates…"),
            action: #selector(checkForUpdates),
            keyEquivalent: ""
        )
        checkForUpdatesItem.target = self
        checkForUpdatesItem.image = symbol("arrow.down.circle")
        menu.addItem(checkForUpdatesItem)

        let build = BuildInfo.current
        let versionTitle = build.edition.isEmpty
            ? tf("Version %@", build.version)
            : tf("Version %@ (%@)", build.version, build.edition)
        let versionItem = NSMenuItem(title: versionTitle, action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)

        let settings = NSMenuItem(title: t("Settings…"), action: #selector(showSettings), keyEquivalent: "")
        settings.target = self
        settings.image = symbol("gearshape")
        menu.addItem(settings)

        let quit = NSMenuItem(title: t("Quit Panelumi"), action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    private func makeSubmenu(_ actions: [SwitchItem.MenuAction]) -> NSMenu {
        let submenu = NSMenu()
        for action in actions {
            if action.startsSection, !submenu.items.isEmpty {
                submenu.addItem(.separator())
            }
            let menuItem = NSMenuItem(title: action.title, action: #selector(runAction(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.representedObject = ActionBox(action.perform, isChecked: action.isChecked, isEnabled: action.isEnabled)
            menuItem.state = action.isChecked() ? .on : .off
            submenu.addItem(menuItem)
        }
        return submenu
    }

    private func symbol(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    // MARK: - NSMenuDelegate

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true

        // A grant can change in System Settings while no permission view is
        // monitoring, so read it now: the title is otherwise baked in at rebuild.
        permissions.refresh()
        builtMissingPermissionCount = permissions.missingCount
        for menuItem in menu.items where menuItem.action == #selector(showPermissions) {
            menuItem.title = permissionsMenuTitle()
        }

        for menuItem in menu.items {
            guard let box = menuItem.representedObject as? ItemBox else { continue }
            let item = box.item
            menuItem.state = (item.kind == .toggle && item.state()) ? .on : .off
            menuItem.attributedTitle = MenuTitle.make(item.title, subtitle: menuSubtitle(for: item), enabled: item.isEnabled())
            // Submenus are built once per rebuild, so refresh their checkmarks here.
            for subitem in menuItem.submenu?.items ?? [] {
                guard let action = subitem.representedObject as? ActionBox else { continue }
                subitem.state = action.isChecked() ? .on : .off
            }
        }

        checkForUpdatesIfDue()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if let box = menuItem.representedObject as? ItemBox { return box.item.isEnabled() }
        if let box = menuItem.representedObject as? ActionBox { return box.isEnabled() }
        return true
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
        if needsRebuild {
            needsRebuild = false
            rebuild()
        }
    }

    // MARK: - Actions

    @objc private func runItem(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? ItemBox else { return }
        perform { try box.item.perform() }
    }

    /// Entry point for a global shortcut: same path as clicking the row.
    func performSwitch(id: String) {
        guard let item = model.menuItems.first(where: { $0.id == id }), item.isEnabled() else { return }
        perform { try item.perform() }
    }

    /// Debug only (`--show-menu`): opens the menu so a screenshot can check it.
    func openMenuForDebug() {
        NSApp.activate(ignoringOtherApps: true)
        guard let menu = statusItem.menu, let button = statusItem.button else { return }
        menu.popUp(
            positioning: nil,
            at: NSPoint(x: 0, y: button.bounds.height + 4),
            in: button
        )
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let box = sender.representedObject as? ActionBox else { return }
        perform { try box.run() }
    }

    /// `swift build` bundles carry no Info.plist version; treat that as 0.0.0.
    private func currentVersionString() -> String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
    }

    /// The release the automatic check last saw, while the user has opted in.
    /// Nil once the running version catches up, so the menu item hides itself
    /// after an install without waiting for another check.
    private func availableUpdateRelease() -> ReleaseInfo? {
        guard model.config.autoUpdateEnabled else { return nil }
        return updateState.availableRelease(currentVersion: currentVersionString())
    }

    /// The opt-in automatic check: silent, at most once a day, run at launch
    /// and whenever the menu opens. A newer release lands as a menu item on
    /// the next rebuild. Failures stay quiet but count against the interval,
    /// so an unreachable feed is not retried on every launch.
    private func checkForUpdatesIfDue() {
        guard model.config.autoUpdateEnabled, updateState.isCheckDue(now: Date()) else { return }
        // Recorded before the request starts, so opening the menu again while
        // it is in flight already sees the throttle applied.
        updateState.recordAttempt(at: Date())
        let checker = UpdateChecker(currentVersion: currentVersionString())
        Task { [weak self] in
            do {
                let result = try await checker.check()
                guard let self else { return }
                self.updateState.record(result, at: Date())
                if case .updateAvailable = result {
                    self.rebuild()
                }
            } catch {
                // The attempt already counts against the interval.
            }
        }
    }

    @objc private func checkForUpdates() {
        let current = currentVersionString()
        let checker = UpdateChecker(currentVersion: current)

        Task {
            do {
                let result = try await checker.check()
                updateState.record(result, at: Date())
                if case .updateAvailable = result {
                    // Keep the release visible after the alert is dismissed
                    // with Later, instead of waiting for an unrelated rebuild.
                    rebuild()
                }
                switch result {
                case .updateAvailable(let release):
                    showUpdateAvailable(release, currentVersion: current)
                case .upToDate:
                    showUpToDate(currentVersion: current)
                }
            } catch {
                updateState.recordFailure(at: Date())
                showUpdateFailure(error)
            }
        }
    }

    @objc private func openUpdatePage(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NSWorkspace.shared.open(url)
    }

    private func showUpdateAvailable(_ release: ReleaseInfo, currentVersion: String) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = tf("Panelumi %@ is available", release.version)
        alert.informativeText = tf("You have %@.", currentVersion)
        alert.addButton(withTitle: t("Download"))
        alert.addButton(withTitle: t("Later"))

        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(release.url)
        }
    }

    private func showUpToDate(currentVersion: String) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = t("Panelumi is up to date")
        alert.informativeText = tf("Version %@ is the latest.", currentVersion)
        alert.addButton(withTitle: t("OK"))
        alert.runModal()
    }

    private func showUpdateFailure(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = t("Couldn't check for updates")
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: t("OK"))
        alert.runModal()
    }

    @objc private func showSettings() {
        openSettings()
    }

    @objc private func showPermissions() {
        openPermissions()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func perform(_ body: () throws -> Void) {
        do {
            try body()
        } catch {
            present(error)
        }
    }

    private func present(_ error: Error) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = t("Panelumi")
        var text = error.localizedDescription
        if let hint = (error as? PanelumiError)?.recoveryHint {
            text += "\n\n" + hint
        }
        alert.informativeText = text
        alert.addButton(withTitle: t("OK"))

        let needsAutomation: Bool
        if case .automation = (error as? PanelumiError) ?? .message("") {
            needsAutomation = true
        } else {
            needsAutomation = false
        }

        if needsAutomation {
            alert.addButton(withTitle: t("Open Privacy Settings"))
            if alert.runModal() == .alertSecondButtonReturn {
                let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!
                NSWorkspace.shared.open(url)
            }
        } else {
            alert.runModal()
        }
    }
}
