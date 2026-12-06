import AppKit
import SwiftUI
import CodexSwoopCore
import AgentSwoopCore

#if !SETUP_UI_CHECKS
@main
struct AgentSwoopApp {
    @MainActor static func main() {
        if ProcessInfo.processInfo.arguments.contains("--pid-opening-trial") {
            print(L10n.text("message.4fe12ddf22"))
            exit(2)
        }
        if ProcessInfo.processInfo.arguments.contains("--window-ownership-preflight") {
            let arguments = Array(ProcessInfo.processInfo.arguments.dropFirst())
            // A separate diagnostics process with this installed bundle's AX identity. No app UI,
            // metadata load/mutation, permission prompt or activation coordinator is started.
            Task {
                guard arguments.first == "--window-ownership-preflight" else { exit(2) }
                exit(await EnvironmentWindowPreflight.run(arguments: Array(arguments.dropFirst())))
            }
            dispatchMain()
        }
        if ProcessInfo.processInfo.arguments.contains("--diagnostics") {
            let detector = CodexDetector()
            let configuration = ProfileManager.storageConfiguration()
            let preferredPath = configuration.isTest ? nil : UserDefaults.standard.string(forKey: "codexApplicationPath")
            let installation = detector.detect(preferredPath: preferredPath)
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? L10n.text("message.d7b589254c")
            let store = ProfileStore(root: configuration.root)
            Task {
                // Deliberate allowlist: no profile names, paths, environment, or user file contents.
                print(L10n.text("message.9fffb9bda0", version))
                print(L10n.text("message.63b8a0d3a4", ProcessInfo.processInfo.operatingSystemVersionString))
                print(L10n.text("message.a9a56b6644", installation != nil))
                print(L10n.text("message.76aa43e568", installation?.version ?? L10n.text("common.none")))
                do {
                    let catalog = try await store.inspect()
                    print(L10n.text("message.bd13d1307f", catalog.profiles.count))
                    print(L10n.text("message.c6e5a682a1"))
                } catch {
                    print(L10n.text("message.68b9f4aa0d"))
                    print(L10n.text("message.05d6c12c8e", (error as? ProfileError)?.errorDescription ?? L10n.text("diagnostics.storageUnavailable")))
                }
                print(L10n.text("message.4479980b60"))
                print(L10n.text("message.177d857991"))
                print(L10n.text("message.79df49e4c0", loadMenuBarIcon() != nil ? L10n.text("diagnostics.iconAvailable") : L10n.text("common.none")))
                // Provider state only: install status and capability labels, no profile names or user paths.
                let registry = ProviderRegistry.standard()
                for id in registry.registryProviderIDs {
                    guard let provider = registry.registryProvider(id) else { continue }
                    let installation = provider.detectInstallation()
                    print("\(provider.descriptor.displayName): \(installation.isInstalled ? "installed \(installation.version ?? "?")" : "not installed")")
                }
                let migrated = (try? MigrationService(layout: StorageLayout(root: StorageLayout.defaultRoot)).currentState()) != nil
                print("Migration from CodexSwoop: \(migrated ? "completed" : "not completed")")
                exit(0)
            }
            dispatchMain()
        }
        runGUI()
    }

    @MainActor private static func runGUI() {
        precondition(Thread.isMainThread, "AppKit must run on the original main thread")
        let application = NSApplication.shared
        let configuration = ProfileManager.storageConfiguration()
        // One production manager at a time: a newer copy hands over to the running one and exits
        // before touching any storage. Disposable test-storage instances are exempt.
        if !configuration.isTest, DuplicateManagerGuard.shouldYield() {
            DistributedNotificationCenter.default().postNotificationName(DuplicateManagerGuard.reopenNotification, object: nil,
                                                                         userInfo: nil, deliverImmediately: true)
            exit(0)
        }
        // Migration must finish before the Codex store and preferences are read.
        let startup = configuration.isTest ? nil : AgentStartup.run(layout: StorageLayout(root: StorageLayout.defaultRoot), defaults: .standard)
        let manager = ProfileManager()
        let layout = StorageLayout(root: configuration.isTest
            ? configuration.root.appendingPathComponent("AgentSwoop", isDirectory: true) : StorageLayout.defaultRoot)
        let delegate = AppDelegate(manager: manager, workspace: AgentWorkspace(manager: manager, layout: layout, startup: startup))
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { application.run() }
    }
}

#endif

/// Sheets and alerts opened from the menu. The menu is a status-level popover: a dialog below it
/// or hidden with it leaves the menu blocked and unresponsive (reported on 2.1.1).
@MainActor
enum MenuDialogs {
    /// Above the status-bar popover (level 25) so a dialog is never hidden under the menu.
    static let level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)

    /// The sheet attached to the menu, or the application-modal window, if one is open.
    static func pendingDialog(for popover: NSPopover) -> NSWindow? {
        popover.contentViewController?.view.window?.attachedSheet ?? NSApplication.shared.modalWindow
    }

    /// Brings an open dialog in front of everything and returns true; false when none is open.
    @discardableResult
    static func bringPendingDialogToFront(for popover: NSPopover) -> Bool {
        guard let dialog = pendingDialog(for: popover) else { return false }
        NSApplication.shared.activate()
        dialog.orderFrontRegardless()
        dialog.makeKey()
        return true
    }

    /// Prepares an alert that is run modally from the menu: above the menu, visible even while
    /// AgentSwoop is not the active application, and in front.
    static func prepare(_ alert: NSAlert) {
        alert.layout()
        alert.window.level = level
        alert.window.hidesOnDeactivate = false
        alert.window.collectionBehavior.insert(.moveToActiveSpace)
        NSApplication.shared.activate()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var indicatorController: MenuBarIndicatorController?
    private let popover = NSPopover()
    private let manager: ProfileManager
    private let workspace: AgentWorkspace
    private lazy var popoverAnchor = StatusPopoverAnchor(popover: popover) { [weak self] in self?.statusItem?.button }
    private lazy var settingsController = SettingsWindowController(manager: manager, workspace: workspace)

    init(manager: ProfileManager, workspace: AgentWorkspace) { self.manager = manager; self.workspace = workspace; super.init() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = loadMenuBarIcon()
            button.toolTip = "AgentSwoop"
            button.setAccessibilityLabel("AgentSwoop")
            button.target = self
            button.action = #selector(togglePopover)
        }
        var testColorScheme: ColorScheme?
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "--appearance"), args.indices.contains(index + 1) {
            testColorScheme = args[index + 1] == "dark" ? .dark : .light
        } else if manager.isTestStorage, let appearance = Bundle.main.object(forInfoDictionaryKey: "CodexSwoopTestAppearance") as? String {
            testColorScheme = appearance == "dark" ? .dark : .light
        }
        if let testColorScheme {
            popover.appearance = NSAppearance(named: testColorScheme == .dark ? .darkAqua : .aqua)
            NSApplication.shared.appearance = popover.appearance
        }
        #endif
        manager.presentSettings = { [weak self] diagnostics in
            guard let self else { return }
            self.closePopover()
            self.settingsController.present(diagnostics: diagnostics)
        }
        manager.languageChanged = { [weak self] in
            self?.settingsController.window?.title = L10n.text("settings.title")
            self?.configureApplicationMenu()
        }
        configureApplicationMenu()
        statusItem = item
        indicatorController = MenuBarIndicatorController(item: item, usage: workspace.usage)
        popover.behavior = .transient
        popover.animates = false
        popoverAnchor.onWillClose = { [weak self] in
            self?.lastClosedTimestamp = CACurrentMediaTime()
            self?.stopEventMonitoring()
        }
        let closeEvents = [NSPopover.willCloseNotification, NSPopover.didCloseNotification]
        for name in closeEvents {
            NotificationCenter.default.addObserver(forName: name, object: popover, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.lastClosedTimestamp = CACurrentMediaTime()
                    self?.stopEventMonitoring()
                }
            }
        }
        let hosting = NSHostingController(rootView: MenuBarView(manager: manager, workspace: workspace).preferredColorScheme(testColorScheme))
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        if !manager.isTestStorage {
            // A second copy that yielded asks this instance to show its menu instead.
            DistributedNotificationCenter.default().addObserver(forName: DuplicateManagerGuard.reopenNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.showPopover() }
            }
        }
        workspace.usage.start()
        Task {
            await manager.reload()
            workspace.refresh()
            #if DEBUG
            if manager.isTestStorage, Bundle.main.object(forInfoDictionaryKey: "CodexSwoopTestPreviewError") as? Bool == true {
                manager.show(EnvironmentError.readinessTimedOut)
            }
            #endif
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--show-menu") || (manager.isTestStorage && Bundle.main.object(forInfoDictionaryKey: "CodexSwoopTestShowMenu") as? Bool == true) { showPopover() }
        // Only an isolated debug session can preview the real conservative warning; no switching occurs.
        if ProfileManager.storageConfiguration().isTest,
           ProcessInfo.processInfo.arguments.contains("--preview-switch-warning") {
            Task {
                let activity = (try? await ConservativeActivityChecker().checkActivity()) ?? .unknown(.checkFailed)
                _ = await NativeSwitchingConfirmation.confirm(activity)
            }
        }
        #endif
    }

    /// Standard AppKit commands must also work while the Settings window owns the responder chain.
    private func configureApplicationMenu() {
        let menu = NSMenu(), applicationItem = NSMenuItem(), applicationMenu = NSMenu()
        let settings = NSMenuItem(title: L10n.text("settings.title"), action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self; applicationMenu.addItem(settings)
        applicationMenu.addItem(NSMenuItem(title: L10n.text("onboarding.closeWindow"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        applicationMenu.addItem(.separator())
        let quit = NSMenuItem(title: L10n.text("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApplication.shared; applicationMenu.addItem(quit)
        applicationItem.submenu = applicationMenu; menu.addItem(applicationItem)
        NSApplication.shared.mainMenu = menu
    }
    @objc private func showSettings() { manager.openSettings() }

    func applicationDidBecomeActive(_ notification: Notification) {
        manager.refreshLoginStatus(); manager.refreshPermissionStatus(); manager.refreshDetection()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPopover()
        return false
    }

    private var lastClosedTimestamp: CFTimeInterval = 0
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?

    @objc private func togglePopover() {
        let now = CACurrentMediaTime()
        // A dialog opened from the menu blocks it until answered: show the dialog instead of
        // toggling, so the menu can never sit there frozen with its dialog out of sight.
        if MenuDialogs.bringPendingDialogToFront(for: popover) { return }
        if popover.isShown {
            closePopover()
            return
        }
        if now - lastClosedTimestamp < 0.35 {
            return
        }
        showPopover()
    }

    private func closePopover() {
        // Never hide the menu under an open sheet or alert: the dialog would vanish with it while
        // still blocking the menu, and the next time the menu opened it would ignore every click.
        if MenuDialogs.bringPendingDialogToFront(for: popover) { return }
        stopEventMonitoring()
        lastClosedTimestamp = CACurrentMediaTime()
        popover.close()
    }

    private func showPopover() {
        guard !popover.isShown else { return }
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard popoverAnchor.show() else { return }
        let window = popover.contentViewController?.view.window
        if MenuDialogs.bringPendingDialogToFront(for: popover) { return }
        window?.makeKey()
        window?.makeFirstResponder(nil)
        startEventMonitoring()
        workspace.refresh()
        Task { await manager.reload(); workspace.refresh() }
    }

    private func startEventMonitoring() {
        stopEventMonitoring()
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.popover.isShown else { return }
                self.closePopover()
            }
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.popover.isShown else { return event }
            let popWindow = self.popover.contentViewController?.view.window
            let statusWindow = self.statusItem?.button?.window
            if event.window !== popWindow && event.window !== statusWindow {
                self.closePopover()
            }
            return event
        }
    }

    private func stopEventMonitoring() {
        if let monitor = globalEventMonitor {
            NSEvent.removeMonitor(monitor)
            globalEventMonitor = nil
        }
        if let monitor = localEventMonitor {
            NSEvent.removeMonitor(monitor)
            localEventMonitor = nil
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

/// AppKit tracks the positioning view. A status button can also move with its *window*
/// while its local bounds remain unchanged. Reassert the current view on those events.
/// No stored screen coordinates, timer, content replacement, or close/reopen cycle.
@MainActor
final class StatusPopoverAnchor: NSObject, NSPopoverDelegate {
    private let popover: NSPopover
    private let currentButton: () -> NSView?
    private weak var observedButton: NSView?
    private weak var observedWindow: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var pendingRefresh: Task<Void, Never>?
    private var previousFrameNotifications = false
    private var previousBoundsNotifications = false

    init(popover: NSPopover, currentButton: @escaping () -> NSView?) {
        self.popover = popover; self.currentButton = currentButton
        super.init()
        popover.delegate = self
    }

    var onWillClose: (() -> Void)?

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        if MenuDialogs.bringPendingDialogToFront(for: popover) { return false }
        onWillClose?()
        return true
    }

    @discardableResult func show() -> Bool {
        guard let button = currentButton(), let window = button.window,
              window.isVisible, !button.isHiddenOrHasHiddenAncestor, !button.bounds.isEmpty else { return false }
        button.layoutSubtreeIfNeeded()
        if let contentVC = popover.contentViewController {
            _ = contentVC.view
            contentVC.view.layoutSubtreeIfNeeded()
            let fitting = contentVC.view.fittingSize
            if fitting.width > 0 && fitting.height > 0 {
                // Never larger than the visible area of the screen the menu bar item is on (small MacBooks,
                // external displays); the provider list scrolls instead.
                let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
                popover.contentSize = NSSize(width: min(fitting.width, visible.map { $0.width - 16 } ?? fitting.width),
                                             height: min(fitting.height, visible.map { $0.height - 16 } ?? fitting.height))
            }
        }
        observe(button, window: window)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        return popover.isShown
    }

    private func observe(_ button: NSView, window: NSWindow) {
        guard observedButton !== button || observedWindow !== window else { return }
        stopObserving()
        observedButton = button; observedWindow = window
        previousFrameNotifications = button.postsFrameChangedNotifications
        previousBoundsNotifications = button.postsBoundsChangedNotifications
        button.postsFrameChangedNotifications = true
        button.postsBoundsChangedNotifications = true
        let events: [(Notification.Name, AnyObject?)] = [
            (NSView.frameDidChangeNotification, button), (NSView.boundsDidChangeNotification, button),
            (NSWindow.didMoveNotification, window), (NSWindow.didResizeNotification, window),
            (NSWindow.didChangeScreenNotification, window),
            (NSApplication.didChangeScreenParametersNotification, nil)
        ]
        for (name, object) in events {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleRefresh() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.popover.close()
                self?.stopObserving()
            }
        })
    }

    private func scheduleRefresh() {
        guard popover.isShown, pendingRefresh == nil else { return }
        // Coalesce a layout burst, then read the actual button after AppKit finishes layout.
        pendingRefresh = Task { @MainActor [weak self] in
            await Task.yield()
            guard !Task.isCancelled, let self else { return }
            self.pendingRefresh = nil
            self.refresh()
        }
    }

    func refresh() {
        guard popover.isShown else { stopObserving(); return }
        guard let button = currentButton(), let window = button.window,
              window.isVisible, !button.isHiddenOrHasHiddenAncestor, !button.bounds.isEmpty else {
            popover.close()
            stopObserving()
            return
        }
        button.layoutSubtreeIfNeeded()
        observe(button, window: window)
        // On an already visible popover this updates its anchor; it does not reopen it.
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func popoverDidClose(_ notification: Notification) { stopObserving() }

    private func stopObserving() {
        pendingRefresh?.cancel(); pendingRefresh = nil
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        observedButton?.postsFrameChangedNotifications = previousFrameNotifications
        observedButton?.postsBoundsChangedNotifications = previousBoundsNotifications
        observedButton = nil; observedWindow = nil
    }
}

@MainActor
private func loadMenuBarIcon() -> NSImage? {
    let image = NSImage(named: "MenuBarIcon")
    image?.isTemplate = true
    image?.size = NSSize(width: 18, height: 18)
    return image
}

/// Bound to the coordinator; each environment operation receives specific consent.
@MainActor
enum NativeSwitchingConfirmation {
    static func confirm(_ activity: CodexActivityStatus) async -> Bool {
        guard let warning = SwitchingWarning(activity: activity) else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = warning.message
        alert.informativeText = warning.detail
        alert.addButton(withTitle: SwitchingWarning.cancelTitle).keyEquivalent = "\r"
        alert.addButton(withTitle: SwitchingWarning.continueTitle).keyEquivalent = ""
        // Cancel is the default and Escape action. Closing the warning never authorizes a switch.
        alert.buttons[0].keyEquivalentModifierMask = []
        NSApplication.shared.activate(ignoringOtherApps: true)
        return NativeModalPresentation.run(alert) == .alertSecondButtonReturn
    }
}


extension NativeSwitchingConfirmation {
    @MainActor static func confirmOpening(_ plan: AccountOpeningPlan) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("message.ecdf29e1bb", plan.target.name)
        let action = plan.targetInstance.map { L10n.text("message.327af4e2b1", $0.main.pid) }
            ?? L10n.text("message.c422428afb")
        alert.informativeText = action + L10n.text("message.c27e7f0170", plan.association.kind == .standardExternal ? "Standard External" : "Managed Environment", plan.association.codexHome, plan.association.electronData)
        let cancel = alert.addButton(withTitle: L10n.text("common.cancel")); cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text("message.47c40f7547")).keyEquivalent = ""
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        guard !Task.isCancelled else { return false }
        return NativeModalPresentation.run(alert) == .alertSecondButtonReturn && !Task.isCancelled
    }

    @MainActor static func confirmPIDEnvironment(_ plan: PIDEnvironmentOpeningPlan) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("message.f0d7f42301", plan.profile.name)
        alert.informativeText = EnvironmentOpeningPolicy.explanation
            + L10n.text("message.5a767395c3")
        let cancel = alert.addButton(withTitle: L10n.text("common.cancel"))
        cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text("message.47c40f7547")).keyEquivalent = ""
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        guard !Task.isCancelled else { return false }
        return NativeModalPresentation.run(alert) == .alertSecondButtonReturn && !Task.isCancelled
    }

    @MainActor static func confirmEnvironment(_ plan: EnvironmentOpeningPlan) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("message.f0d7f42301", plan.profile.name)
        alert.informativeText = EnvironmentOpeningPolicy.explanation + L10n.text("message.f8baba2ae8")
        let cancel = alert.addButton(withTitle: L10n.text("common.cancel"))
        cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text("message.47c40f7547")).keyEquivalent = ""
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        guard !Task.isCancelled else { return false }
        return NativeModalPresentation.run(alert) == .alertSecondButtonReturn && !Task.isCancelled
    }

    @MainActor static func confirmClose(_ confirmation: AccountCloseConfirmation) -> AccountCloseDecision {
        let ui = makeCloseConfirmationUI(detail: confirmation.detail,
            primaryNames: confirmation.affected.filter(\.isPrimary).map(\.displayName))
        guard !Task.isCancelled, ui.run(), !Task.isCancelled else { return .cancel }
        return .confirm(allowPrimary: confirmation.requiresPrimaryConsent)
    }

    @MainActor static func makeCloseConfirmationUI(detail: String, primaryNames: [String]) -> AccountSetupConfirmationUI {
        AccountSetupConfirmationUI(title: L10n.text("message.6ac8869344"), detail: detail,
            button: L10n.text("message.b9c00fd9e0"), additionalConsent: !primaryNames.isEmpty,
            consentTitle: L10n.text("message.1c0410c771", primaryNames.joined(separator: ", ")))
    }
}

/// Prevents two production AgentSwoop managers (for example the installed app and a copy in
/// another folder) from running at once. Only processes with AgentSwoop's bundle identifier are
/// considered, and nothing is terminated: the newer instance simply exits.
enum DuplicateManagerGuard {
    static let reopenNotification = Notification.Name("io.github.cbrwvy.agentswoop.reopen")

    @MainActor static func shouldYield() -> Bool {
        let me = getpid()
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: ManagerInstances.agentBundleIdentifier)
            .filter { $0.processIdentifier != me && !$0.isTerminated }
        guard !others.isEmpty else { return false }
        let pids = Set(others.map(\.processIdentifier) + [me])
        let table = SystemProcessInspector().processes { $0.hasSuffix(".app/Contents/MacOS/AgentSwoop") }.filter { pids.contains($0.pid) }
        guard let current = table.first(where: { $0.pid == me }) else { return false }
        let rivals = table.filter { $0.pid != me && !ManagerInstances.isTestInstance($0) && !isTestBundle($0.executablePath) }
        return ManagerInstances.shouldYield(selfPID: me, selfStart: current.startTime, others: rivals)
    }

    /// Fixture bundles built by the UI checks carry a test-storage key in their Info.plist.
    private static func isTestBundle(_ executablePath: String) -> Bool {
        let plist = URL(fileURLWithPath: executablePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plist), data.count <= 1_048_576,
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return true }
        return info["CodexSwoopTestStorageRoot"] != nil
    }
}
