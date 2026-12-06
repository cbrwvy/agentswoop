import AppKit
import Combine
import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Startup migration from CodexSwoop. Runs once per launch before the Codex store is opened.
enum AgentStartup {
    private struct UncheckedDefaults: @unchecked Sendable {
        let value: UserDefaults
        init(_ value: UserDefaults) { self.value = value }
    }

    struct Result {
        let codexRoot: URL
        let migration: MigrationResult?
        let failure: String?
    }

    /// Resolved once; later calls (diagnostics, settings) reuse it.
    @MainActor private(set) static var current: Result?

    /// Blocks only until the small metadata migration finishes. Never touches Codex environments.
    @MainActor static func run(layout: StorageLayout, defaults: UserDefaults) -> Result {
        if let current { return current }
        let service = MigrationService(layout: layout)
        let box = ResultBox()
        let semaphore = DispatchSemaphore(value: 0)
        // UserDefaults is documented as thread-safe; it is only written by the migration here.
        let target = UncheckedDefaults(defaults)
        Task.detached {
            do {
                let migration = try await service.run(newDefaults: target.value, seedProviders: [.claudeDesktop, .claudeCode])
                box.set(.success(migration))
            } catch { box.set(.failure(error)) }
            semaphore.signal()
        }
        let result: Result
        if semaphore.wait(timeout: .now() + 20) == .timedOut {
            result = Result(codexRoot: fallbackRoot(service), migration: nil, failure: "timed out")
        } else {
            switch box.get() {
            case let .success(migration)?:
                result = Result(codexRoot: URL(fileURLWithPath: migration.state.codexStoreRoot, isDirectory: true), migration: migration, failure: nil)
            case let .failure(error)?:
                let detail = (error as? LocalizedError)?.errorDescription ?? String(describing: type(of: error))
                result = Result(codexRoot: fallbackRoot(service), migration: nil, failure: Redaction.redact(detail))
            case nil:
                result = Result(codexRoot: fallbackRoot(service), migration: nil, failure: "no result")
            }
        }
        current = result
        return result
    }

    /// A failed migration must never hide existing Codex profiles: keep reading the CodexSwoop store.
    private static func fallbackRoot(_ service: MigrationService) -> URL {
        if let state = try? service.currentState() { return URL(fileURLWithPath: state.codexStoreRoot, isDirectory: true) }
        return service.legacyRoot
    }

    private final class ResultBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Swift.Result<MigrationResult, Error>?
        func set(_ newValue: Swift.Result<MigrationResult, Error>) { lock.withLock { value = newValue } }
        func get() -> Swift.Result<MigrationResult, Error>? { lock.withLock { value } }
    }
}

/// Fixture UI checks never reach Launch Services, Terminal or the window server.
private struct DisabledSystemActions: SystemActions {
    func runOpen(arguments: [String]) async throws { throw ProviderError.unsupported("Disabled in test storage.") }
    func writeScript(_ contents: String, to url: URL) throws { throw ProviderError.unsupported("Disabled in test storage.") }
    func activate(pid: Int32) async -> Bool { false }
    func hasVisibleWindow(pid: Int32) async -> Bool { false }
    func sleep(_ duration: Duration) async {}
}

/// Main-actor model for every provider section of the menu. Codex profile records stay in
/// ProfileManager; Claude profiles live in the AgentSwoop registry.
@MainActor
final class AgentWorkspace: ObservableObject {
    struct ProviderState: Identifiable {
        let provider: any RegistryProfileProvider
        var installation: ProviderInstallation
        var profiles: [ProviderProfile]
        var id: ProviderID { provider.descriptor.id }
    }

    @Published private(set) var sections: [ProviderState] = []
    @Published private(set) var statuses: [UUID: ProfileRuntimeStatus] = [:]
    @Published private(set) var opening: Set<UUID> = []
    @Published private(set) var notice: String?
    @Published private(set) var problem: String?
    @Published private(set) var registryError: String?
    @Published private(set) var codexInstallation: ProviderInstallation = .missing("")
    @Published private(set) var codexStatuses: [UUID: ProfileRuntimeStatus] = [:]
    /// Shell startup files that set variables affecting Claude Code profiles (names only).
    @Published private(set) var shellFindings: [ShellEnvironmentAudit.Finding] = []
    /// Watched variables present in AgentSwoop's own environment (names only).
    @Published private(set) var inheritedVariables: [String] = []
    /// Running legacy CodexSwoop managers (exact bundle and executable match).
    @Published private(set) var legacyManagers: [ManagerInstances.Instance] = []
    /// Provider sections the owner collapsed in the menu. Display only: Open is never reachable-through-state.
    @Published private(set) var collapsedSections: Set<ProviderID> = []
    private static let collapsedKey = "collapsedProviderSections"

    let layout: StorageLayout
    let registry: ProviderRegistry
    let startup: AgentStartup.Result?
    let isTestStorage: Bool
    /// Per-profile usage monitoring. Independent of launching: nothing in Open reads from it.
    let usage: UsageMonitor
    private let profiles: ProfileRegistry
    private let launcher: LaunchService
    private let codex: CodexProvider
    private let defaults: UserDefaults
    private weak var manager: ProfileManager?
    private var refreshTask: Task<Void, Never>?
    private var signInGuideWindow: NSWindow?
    private let managers: ManagerInstances
    /// Profiles whose sign-in guide was shown once on first Open (identifiers only).
    private static let guideShownKey = "claudeDesktopSignInGuideShownProfiles"

    init(manager: ProfileManager, layout: StorageLayout, startup: AgentStartup.Result?, defaults: UserDefaults = .standard) {
        self.manager = manager
        self.layout = layout
        self.startup = startup
        self.defaults = defaults
        self.isTestStorage = manager.isTestStorage
        self.usage = UsageMonitor(layout: layout, defaults: defaults, isTestStorage: manager.isTestStorage)
        let inspector = SystemProcessInspector()
        self.registry = ProviderRegistry.standard(inspector: inspector)
        self.codex = CodexProvider(inspector: inspector)
        self.profiles = ProfileRegistry(layout: layout)
        self.managers = ManagerInstances(inspector: inspector)
        self.launcher = LaunchService(actions: manager.isTestStorage ? DisabledSystemActions() : NativeSystemActions())
        sections = registry.registryProviderIDs.compactMap { id in
            registry.registryProvider(id).map { ProviderState(provider: $0, installation: .missing(""), profiles: []) }
        }
        if let failure = startup?.failure { problem = L10n.text("agent.migration.failed", failure) }
        if !manager.isTestStorage {
            collapsedSections = Set((defaults.stringArray(forKey: Self.collapsedKey) ?? []).compactMap { ProviderID(rawValue: $0) })
        }
    }

    func toggleCollapsed(_ id: ProviderID) {
        if collapsedSections.contains(id) { collapsedSections.remove(id) } else { collapsedSections.insert(id) }
        if !isTestStorage { defaults.set(collapsedSections.map(\.rawValue).sorted(), forKey: Self.collapsedKey) }
    }

    // MARK: Refresh

    /// Re-detects installations and running instances. Read-only; called when the menu opens.
    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            if !self.isTestStorage { await self.adoptInstalledDefaults() }
            do {
                let catalog = try await self.profiles.load()
                self.registryError = nil
                for index in self.sections.indices {
                    self.sections[index].profiles = catalog.profiles(for: self.sections[index].id)
                }
            } catch {
                self.registryError = L10n.text("agent.error.registry", Self.describe(error))
            }
            // A newer refresh may have cancelled this one while it waited for storage: skip the process scan.
            guard !Task.isCancelled else { return }
            SystemProcessInspector.withSharedTable { self.refreshRuntime() }
        }
    }

    /// Registers the existing account of each installed application that asks for it (Antigravity,
    /// Cursor) as a "Main account" profile. Recorded once per application, so a profile the owner
    /// removed is not recreated; an application that is not installed yet is retried on the next refresh.
    private func adoptInstalledDefaults() async {
        let ids = sections.filter { $0.provider.adoptsDefaultAccountAutomatically && $0.provider.detectInstallation().isInstalled }.map(\.id)
        guard !ids.isEmpty else { return }
        _ = try? await profiles.adoptDefaultProfiles(ids, name: "Main account")
    }

    private func refreshRuntime() {
        let codexPreferred = manager?.isTestStorage == true ? nil : defaults.string(forKey: "codexApplicationPath")
        codexInstallation = codex.detectInstallation(preferredPath: codexPreferred)
        var next: [UUID: ProfileRuntimeStatus] = [:]
        for index in sections.indices {
            let provider = sections[index].provider
            sections[index].installation = isTestStorage ? .missing("") : provider.detectInstallation()
            for profile in sections[index].profiles {
                next[profile.id] = isTestStorage ? .notRunning
                    : provider.runtimeStatus(for: profile, layout: layout, installation: sections[index].installation)
            }
        }
        statuses = next
        var codexNext: [UUID: ProfileRuntimeStatus] = [:]
        if !isTestStorage, let manager, let installation = manager.installation {
            for profile in manager.profiles {
                if let association = manager.association(for: profile) {
                    codexNext[profile.id] = codex.runtimeStatus(of: association, installation: installation)
                }
            }
        }
        codexStatuses = codexNext
        if !isTestStorage {
            let home = FileManager.default.homeDirectoryForCurrentUser
            shellFindings = ShellEnvironmentAudit.scan(home: home)
            inheritedVariables = ShellEnvironmentAudit.presentVariables(in: ProcessInfo.processInfo.environment)
            legacyManagers = managers.runningLegacyManagers()
        }
        usage.sync(manager: manager, sections: sections)
    }

    /// Both Open and Close Others & Open go through here. Neither is ever refused because of the
    /// Codex version; Close Others & Open keeps its confirmation and ownership checks.
    func startCodexOpening(_ profile: AccountProfile, mode: AccountOpeningMode) {
        guard mode == .closeOthersAndOpen else { openCodex(profile); return }
        manager?.startOpening(profile, mode: mode)
    }

    /// Fixture-only workspace for offscreen UI checks: no migration, no native effects.
    static func fixture(for manager: ProfileManager) -> AgentWorkspace {
        let root = ProfileManager.storageConfiguration().root.appendingPathComponent("AgentSwoop", isDirectory: true)
        return AgentWorkspace(manager: manager, layout: StorageLayout(root: root), startup: nil,
                              defaults: UserDefaults(suiteName: "agentswoop.fixture.\(getpid())") ?? .standard)
    }

    #if SETUP_UI_CHECKS
    /// Fixture-only preview of the provider sections: synthetic profiles, one running profile,
    /// the legacy-manager notice and a shell finding. No storage, no effects.
    func previewForChecks() {
        precondition(isTestStorage)
        func make(_ provider: ProviderID, _ name: String, _ isolation: ProfileIsolation, note: String? = nil) -> ProviderProfile {
            var profile = try! ProviderProfile(providerID: provider, name: name, isolation: isolation)
            profile.accountNote = note
            return profile
        }
        let desktop = [make(.claudeDesktop, "Main account", .system),
                       make(.claudeDesktop, "Work", .isolated, note: "work@example.com"),
                       make(.claudeDesktop, "Research lab with a very long profile name", .isolated, note: "lab@example.org")]
        let cli = [make(.claudeCode, "Main account", .system), make(.claudeCode, "Client project", .isolated, note: "client@example.net")]
        let antigravity = [make(.antigravity, "Main account", .system)]
        let cursor = [make(.cursor, "Main account", .system), make(.cursor, "Client work", .isolated, note: "client@example.org")]
        for index in sections.indices {
            switch sections[index].id {
            case .claudeDesktop: sections[index].profiles = desktop
            case .claudeCode: sections[index].profiles = cli
            case .antigravity: sections[index].profiles = antigravity
            case .cursor: sections[index].profiles = cursor
            case .codex: break
            }
            sections[index].installation = sections[index].id == .claudeDesktop
                ? .installed(path: "/Applications/Claude.app", version: "18.35363.0", identifier: ClaudeDesktopProvider.bundleIdentifier)
                : [.antigravity, .cursor].contains(sections[index].id)
                    ? .installed(path: "/Applications/Fixture.app", version: "1.0", identifier: "fixture")
                    : .missing("fixture")
        }
        statuses = [desktop[0].id: .running(pids: [1]), desktop[1].id: .notRunning, desktop[2].id: .notRunning,
                    cli[0].id: .notRunning, cli[1].id: .notRunning,
                    antigravity[0].id: .running(pids: [2]), cursor[0].id: .notRunning, cursor[1].id: .running(pids: [3])]
        opening = [desktop[1].id]
        legacyManagers = [ManagerInstances.Instance(process: RunningProcess(pid: 1, executablePath: "/Applications/CodexSwoop.app/Contents/MacOS/CodexSwoop",
                                                                            arguments: [], startTime: 1),
                                                    bundleURL: URL(fileURLWithPath: "/Applications/CodexSwoop.app"))]
        shellFindings = [.init(file: ".zprofile", variable: "ANTHROPIC_API_KEY", risk: .sharedCredential, affectsLauncher: true)]
        // Synthetic usage: fresh, stale, not set up, waiting, and a withheld (same-account) profile. No reads occur.
        let now = Date()
        func window(_ id: String, _ minutes: Int, used: Double, in seconds: TimeInterval?) -> QuotaWindow {
            QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: seconds.map { now.addingTimeInterval($0) }, measuredAt: now)!
        }
        func measured(_ provider: ProviderID, _ id: UUID, _ windows: [QuotaWindow], age: TimeInterval = 30) -> UsageSnapshot {
            var value = UsageSnapshot(subject: UsageSubject(provider: provider, profileID: id), source: provider == .codex ? .codexAppServer : .claudeStatusLine, availability: .available)
            let at = now.addingTimeInterval(-age)
            value.measurement = UsageMeasurement(limits: [QuotaLimit(id: "general", name: nil, windows: windows)], plan: "plus", measuredAt: at, staleAfter: 900)
            value.lastSuccess = at
            return value
        }
        func bare(_ provider: ProviderID, _ id: UUID, _ availability: UsageAvailability) -> UsageSnapshot {
            UsageSnapshot(subject: UsageSubject(provider: provider, profileID: id), source: provider == .codex ? .codexAppServer : .claudeStatusLine, availability: availability)
        }
        var previews = [
            measured(.claudeDesktop, desktop[0].id, [window("five_hour", 300, used: 7, in: 9_000), window("seven_day", 10_080, used: 41, in: 250_000)]),
            measured(.claudeDesktop, desktop[1].id, [window("five_hour", 300, used: 93, in: 1_500)], age: 4_000),
            bare(.claudeDesktop, desktop[2].id, .notConfigured),
            bare(.claudeCode, cli[0].id, .awaitingData),
            measured(.claudeCode, cli[1].id, [window("five_hour", 300, used: 22, in: 6_000)]),
        ]
        let codexProfiles = manager?.profiles ?? []
        if codexProfiles.indices.contains(0) {
            previews.append(measured(.codex, codexProfiles[0].id, [window("primary", 300, used: 28, in: 8_000), window("secondary", 10_080, used: 59, in: 300_000)]))
        }
        if codexProfiles.indices.contains(1) { previews.append(bare(.codex, codexProfiles[1].id, .unverified(.sameAccountAsAnotherProfile))) }
        usage.installPreview(previews)
    }
    #endif

    // MARK: Open

    /// Always performs a real attempt: activates the profile's own instance or launches one.
    /// Never blocked by a previous attempt, a stale status or another profile's operation.
    func open(_ profile: ProviderProfile) {
        guard let index = sections.firstIndex(where: { $0.id == profile.providerID }) else { return }
        let provider = sections[index].provider
        // Re-detect on every click so an update or reinstall since the last refresh is used.
        let installation = isTestStorage ? .missing("") : provider.detectInstallation()
        sections[index].installation = installation
        guard installation.isInstalled else {
            report(failure: L10n.text("agent.error.notInstalled", provider.descriptor.displayName)); return
        }
        if profile.providerID == .claudeDesktop, profile.isolation == .isolated, !guideShown(for: profile) {
            // Shown once per isolated profile, before its first (signed-out) window opens.
            guard presentSignInGuide(for: profile, confirming: true) else { return }
            markGuideShown(for: profile)
        }
        let target: LaunchTarget
        do {
            if case .isolated = profile.isolation { _ = try ensureDirectory(profile) }
            target = try provider.launchTarget(for: profile, layout: layout, installation: installation)
        } catch {
            report(failure: L10n.text("agent.error.open", profile.name, Self.describe(error))); return
        }
        perform(target, name: profile.name, desktopProfile: profile.providerID == .claudeDesktop ? profile : nil)
    }

    /// Codex "Open": the direct, always-available path. Close Others & Open keeps the strict coordinator.
    func openCodex(_ profile: AccountProfile) {
        guard let manager else { return }
        if isTestStorage { report(failure: L10n.text("agent.error.open", profile.name, "test storage")); return }
        Task { [weak self] in
            guard let self else { return }
            // Never wait on another operation: re-read metadata only if it is not loaded yet.
            if !manager.associationsReady || manager.association(for: profile) == nil { await manager.reloadIfIdle() }
            manager.refreshDetection()
            guard let association = manager.association(for: profile) else {
                self.report(failure: L10n.text("agent.codex.noEnvironment", profile.name)); return
            }
            guard let installation = manager.installation else {
                self.report(failure: L10n.text("agent.error.notInstalled", "Codex")); return
            }
            do {
                let target = try self.codex.launchTarget(profileID: profile.id, name: profile.name, association: association,
                                                          installation: installation, validator: manager.environmentValidator)
                self.perform(target, name: profile.name)
            } catch {
                self.report(failure: L10n.text("agent.error.open", profile.name, Self.describe(error)))
            }
        }
    }

    private func perform(_ target: LaunchTarget, name: String, desktopProfile: ProviderProfile? = nil) {
        opening.insert(target.profileID)
        problem = nil; notice = nil
        Task { [weak self, launcher] in
            do {
                let outcome = try await launcher.open(target)
                if outcome == .launchRequested, let desktopProfile, let self {
                    self.reportUndeliveredDesktopLaunch(desktopProfile, name: name)
                } else {
                    self?.report(outcome: outcome, name: name)
                }
            } catch {
                self?.report(failure: L10n.text("agent.error.open", name, Self.describe(error)))
            }
            // Another click may have started a newer attempt; only clear when none is running.
            if await launcher.isInFlight(target.profileID) == false { self?.opening.remove(target.profileID) }
            self?.refreshRuntime()
        }
    }

    private func report(outcome: LaunchOutcome, name: String) {
        let key: String
        switch outcome {
        case .activated: key = "agent.outcome.activated"
        case .activatedWithoutWindow: key = "agent.outcome.noWindow"
        case .notResponding: key = "agent.outcome.notResponding"
        case .launched: key = "agent.outcome.launched"
        case .launchRequested: key = "agent.outcome.requested"
        case .sessionOpened: key = "agent.outcome.session"
        case .alreadyInProgress: key = "agent.outcome.inProgress"
        }
        let text = L10n.text(key, name)
        switch outcome {
        case .activatedWithoutWindow, .notResponding: problem = text; notice = nil
        default: notice = text; problem = nil
        }
    }

    /// A Claude Desktop launch request was accepted but the profile's own instance did not appear.
    /// Explain the likely cause instead of a generic message; nothing is closed or retried.
    private func reportUndeliveredDesktopLaunch(_ profile: ProviderProfile, name: String) {
        guard let section = sections.first(where: { $0.id == .claudeDesktop }),
              let desktop = section.provider as? ClaudeDesktopProvider else { report(outcome: .launchRequested, name: name); return }
        let others = desktop.otherInstances(than: profile, layout: layout, installation: section.installation)
        report(failure: L10n.text(others.isEmpty ? "agent.outcome.desktopNotStarted" : "agent.outcome.desktopOtherWindow", name))
    }

    private func report(failure: String) { problem = failure; notice = nil }
    func clearMessages() { problem = nil; notice = nil }

    // MARK: Claude Desktop sign-in guide

    private func guideShown(for profile: ProviderProfile) -> Bool {
        (defaults.stringArray(forKey: Self.guideShownKey) ?? []).contains(profile.storageIdentifier)
    }

    private func markGuideShown(for profile: ProviderProfile) {
        var shown = defaults.stringArray(forKey: Self.guideShownKey) ?? []
        guard !shown.contains(profile.storageIdentifier) else { return }
        shown.append(profile.storageIdentifier)
        defaults.set(Array(shown.suffix(200)), forKey: Self.guideShownKey)
    }

    /// Read-only live snapshot of running Claude Desktop instances relevant to signing in to `profile`.
    func claudeDesktopSignInState(for profile: ProviderProfile?) -> ClaudeDesktopSignInState {
        guard let section = sections.first(where: { $0.id == .claudeDesktop }),
              let desktop = section.provider as? ClaudeDesktopProvider else {
            return ClaudeDesktopSignInState(profileName: profile?.name ?? "Claude Desktop",
                                            ownInstanceRunning: false, otherInstanceCount: 0)
        }
        let installation = isTestStorage ? section.installation : desktop.detectInstallation()
        return ClaudeDesktopSignInAdvisor.state(for: profile, provider: desktop, layout: layout, installation: installation)
    }

    /// Opens an isolated Claude Desktop profile directly from the Sign-in Guide without re-prompting.
    func openFromSignInGuide(_ profile: ProviderProfile) {
        markGuideShown(for: profile)
        open(profile)
    }

    /// Localized guidance for signing in to an isolated Claude Desktop profile. With `confirming`
    /// it is shown once before the first Open and returns whether to continue; otherwise it opens
    /// a live-status reference window that shows whether another Claude Desktop instance is running
    /// and never quits or modifies Claude Desktop.
    @discardableResult
    func presentSignInGuide(for profile: ProviderProfile?, confirming: Bool) -> Bool {
        let state = claudeDesktopSignInState(for: profile)
        if confirming {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = profile.map { L10n.text("agent.guide.titleProfile", $0.name) } ?? L10n.text("agent.guide.title")
            alert.informativeText = ClaudeDesktopSignInAdvisor.confirmationText(for: state)
            alert.addButton(withTitle: L10n.text("agent.guide.open"))
            alert.addButton(withTitle: L10n.text("common.cancel")).keyEquivalent = "\u{1b}"
            NSApplication.shared.activate(ignoringOtherApps: true)
            return NativeModalPresentation.run(alert) == .alertFirstButtonReturn
        }
        signInGuideWindow?.close()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = profile.map { L10n.text("agent.guide.titleProfile", $0.name) } ?? L10n.text("agent.guide.title")
        let view = ClaudeDesktopSignInGuideView(workspace: self, profile: profile) { [weak window] in
            window?.close()
        }
        let hosting = NSHostingView(rootView: view)
        let fitting = hosting.fittingSize
        window.setContentSize(NSSize(width: max(500, fitting.width), height: max(420, fitting.height)))
        window.contentView = hosting
        window.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self, weak window] _ in
            MainActor.assumeIsolated {
                if self?.signInGuideWindow === window { self?.signInGuideWindow = nil }
            }
        }
        signInGuideWindow = window
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        return true
    }

    // MARK: Legacy CodexSwoop manager

    /// Asks CodexSwoop (only CodexSwoop) to quit after explicit confirmation and an exact identity
    /// check. Uses the normal Quit request, never a forced termination; data and the app stay.
    func quitLegacyManager() {
        guard !isTestStorage, let candidate = managers.runningLegacyManagers().first else { legacyManagers = []; return }
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("agent.legacy.quitTitle")
        alert.informativeText = L10n.text("agent.legacy.quitDetail")
        alert.addButton(withTitle: L10n.text("agent.legacy.quitConfirm"))
        alert.addButton(withTitle: L10n.text("common.cancel")).keyEquivalent = "\u{1b}"
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard NativeModalPresentation.run(alert) == .alertFirstButtonReturn else { return }
        // Re-verify after the confirmation: the process may have changed while the alert was open.
        let application = NSRunningApplication(processIdentifier: candidate.process.pid)
        guard let application, !application.isTerminated,
              managers.verify(candidate, reportedBundleIdentifier: application.bundleIdentifier),
              application.executableURL?.resolvingSymlinksInPath().path == candidate.process.executablePath else {
            report(failure: L10n.text("agent.legacy.changed")); legacyManagers = managers.runningLegacyManagers(); return
        }
        guard application.terminate() else { report(failure: L10n.text("agent.legacy.notQuit")); return }
        Task { [weak self] in
            for _ in 0..<50 where !application.isTerminated { try? await Task.sleep(for: .milliseconds(100)) }
            guard let self else { return }
            if application.isTerminated { self.notice = L10n.text("agent.legacy.quit"); self.problem = nil }
            else { self.report(failure: L10n.text("agent.legacy.notQuit")) }
            self.legacyManagers = self.managers.runningLegacyManagers()
        }
    }

    // MARK: Claude Code sessions

    /// Brings forward the terminal application hosting a running session of this profile.
    /// Sessions are attributed by CLAUDE_CONFIG_DIR only, so another profile's session is never used.
    func showSession(_ profile: ProviderProfile) {
        guard let section = sections.first(where: { $0.id == .claudeCode }),
              let cli = section.provider as? ClaudeCodeCLIProvider else { return }
        let installation = cli.detectInstallation()
        guard let session = cli.sessions(for: profile, layout: layout, installation: installation).last else {
            report(failure: L10n.text("agent.cli.noSession", profile.name)); refreshRuntime(); return
        }
        let host = cli.ancestors(of: session.pid).lazy
            .compactMap { NSRunningApplication(processIdentifier: $0) }
            .first { $0.activationPolicy == .regular && !$0.isTerminated }
        guard let host else { report(failure: L10n.text("agent.cli.noHost", profile.name)); return }
        NSApplication.shared.yieldActivation(to: host)
        _ = host.activate(options: [.activateAllWindows])
        notice = L10n.text("agent.cli.shown", host.localizedName ?? "Terminal", profile.name); problem = nil
    }

    // MARK: Usage monitoring (Claude statusLine, optional)

    /// Whether AgentSwoop's statusLine setup record exists for this profile (read-only, independent of the usage switches).
    func usageIsSetUp(_ profile: ProviderProfile) -> Bool {
        guard let scope = ClaudeUsageScope.scope(for: profile, layout: layout) else { return false }
        return usage.setup.isSetUp(scope)
    }

    /// Shows exactly what would change, and only changes anything after an explicit confirmation.
    /// Never touches `~/.claude/settings.json` (or any settings file) without that confirmation.
    func setUpUsageMonitoring(_ profile: ProviderProfile) {
        guard let scope = ClaudeUsageScope.scope(for: profile, layout: layout) else {
            report(failure: L10n.text("usage.setup.noScope", profile.name)); return
        }
        let plan = usage.setup.plan(for: scope)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("usage.setup.title", profile.name)
        switch plan.action {
        case .alreadyConfigured:
            alert.informativeText = L10n.text("usage.setup.already")
            alert.addButton(withTitle: L10n.text("agent.guide.done"))
            NSApplication.shared.activate(ignoringOtherApps: true)
            _ = NativeModalPresentation.run(alert)
            return
        case let .manual(reason):
            alert.informativeText = Self.manualReasonText(reason) + "\n\n" + plan.manualInstructions
            let close = alert.addButton(withTitle: L10n.text("agent.guide.done")); close.keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: L10n.text("usage.setup.copyInstructions"))
            NSApplication.shared.activate(ignoringOtherApps: true)
            if NativeModalPresentation.run(alert) == .alertSecondButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(plan.manualInstructions, forType: .string)
                notice = L10n.text("usage.setup.copied"); problem = nil
            }
            return
        case .install, .chain:
            alert.informativeText = L10n.text("usage.setup.intro") + "\n\n" + plan.changes.map { "• " + $0 }.joined(separator: "\n")
            let cancel = alert.addButton(withTitle: L10n.text("common.cancel")); cancel.keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: L10n.text("usage.setup.apply")).keyEquivalent = ""
            alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard NativeModalPresentation.run(alert) == .alertSecondButtonReturn else { return }
        do {
            try usage.setup.apply(plan, consent: StatusLineConsent(confirming: plan))
            notice = L10n.text("usage.setup.done", profile.name); problem = nil
            usage.refresh(profile.providerID, profile.id)
        } catch { report(failure: L10n.text("usage.setup.failed", profile.name, Self.describe(error))) }
    }

    /// Opens the provider's official sign-in page in AgentSwoop's dedicated web session (Cursor, claude.ai).
    /// If the profile already belongs to a connection, reconnects that connection; otherwise opens a brand-new
    /// session (with quick reuse options for any already-connected accounts of the same service).
    func connectUsage(_ profile: ProviderProfile, forceNewAccount: Bool = false) {
        guard let service = UsageMonitor.service(for: profile.providerID) else { return }
        let profiles = sections.flatMap { section in section.profiles.map { ($0, section.provider.descriptor.displayName + " · " + $0.name) } }
        let existing = forceNewAccount ? nil : usage.connection(for: profile)
        usage.connect(service, existingConnection: existing, profiles: profiles, preselect: profile.id) { [weak self] in
            guard let self else { return }
            self.usage.sync(manager: self.manager, sections: self.sections)
        }
    }

    /// Explicitly links `profile` to an existing dashboard connection (sharing one account's session and polls).
    func linkUsage(_ profile: ProviderProfile, to connection: WebUsageConnection) {
        do {
            try usage.linkProfile(profile, to: connection) { [weak self] in
                guard let self else { return }
                self.usage.sync(manager: self.manager, sections: self.sections)
            }
            problem = nil
        } catch {
            report(failure: L10n.text("web.connect.saveFailed"))
        }
    }

    /// Unlinks only this profile from a shared connection, leaving the connection active for other linked profiles.
    func unlinkUsage(_ profile: ProviderProfile) {
        guard let connection = usage.connection(for: profile) else { return }
        do {
            try usage.unlinkProfile(profile, from: connection) { [weak self] in
                guard let self else { return }
                self.usage.sync(manager: self.manager, sections: self.sections)
            }
            notice = L10n.text("web.disconnect.unlinked", connection.service.sourceName); problem = nil
        } catch {
            report(failure: L10n.text("web.connect.saveFailed"))
        }
    }

    /// Forgets this profile's specific dashboard connection and clears ONLY its web session, after confirmation.
    func disconnectUsage(_ profile: ProviderProfile) {
        guard let connection = usage.connection(for: profile) else { return }
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("web.disconnect.accountTitle", connection.service.sourceName, connection.displayLabel)
        alert.informativeText = L10n.text("web.disconnect.accountDetail", connection.service.sourceName, connection.displayLabel)
        let cancel = alert.addButton(withTitle: L10n.text("common.cancel")); cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text("web.disconnect.confirm")).keyEquivalent = ""
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard NativeModalPresentation.run(alert) == .alertSecondButtonReturn else { return }
        let profiles = sections.flatMap(\.profiles)
        Task { [weak self] in
            guard let self else { return }
            await self.usage.disconnect(connection, profiles: profiles) { [weak self] in
                guard let self else { return }
                self.usage.sync(manager: self.manager, sections: self.sections)
            }
        }
        notice = L10n.text("web.disconnect.done", connection.service.sourceName); problem = nil
    }

    /// Undoes only AgentSwoop's own change, after confirmation. Unrelated edits made since stay untouched.
    func removeUsageMonitoring(_ profile: ProviderProfile) {
        guard let scope = ClaudeUsageScope.scope(for: profile, layout: layout) else { return }
        let plan = usage.setup.removalPlan(for: scope)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("usage.remove.title", profile.name)
        switch plan.action {
        case .notSetUp:
            alert.informativeText = L10n.text("usage.remove.notSetUp")
            alert.addButton(withTitle: L10n.text("agent.guide.done"))
            NSApplication.shared.activate(ignoringOtherApps: true)
            _ = NativeModalPresentation.run(alert); return
        case let .manual(reason):
            alert.informativeText = reason
            alert.addButton(withTitle: L10n.text("agent.guide.done"))
            NSApplication.shared.activate(ignoringOtherApps: true)
            _ = NativeModalPresentation.run(alert); return
        case .restoreOriginalCommand, .deleteStatusLine, .forgetSetupRecord:
            alert.informativeText = plan.changes.map { "• " + $0 }.joined(separator: "\n")
            let cancel = alert.addButton(withTitle: L10n.text("common.cancel")); cancel.keyEquivalent = "\u{1b}"
            alert.addButton(withTitle: L10n.text("usage.remove.confirm")).keyEquivalent = ""
            alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard NativeModalPresentation.run(alert) == .alertSecondButtonReturn else { return }
        do {
            try usage.setup.remove(plan, consent: StatusLineConsent(confirming: plan))
            notice = L10n.text("usage.remove.done", profile.name); problem = nil
            usage.refresh(profile.providerID, profile.id)
        } catch { report(failure: L10n.text("usage.remove.failed", profile.name, Self.describe(error))) }
    }

    static func manualReasonText(_ reason: StatusLineSetupPlan.ManualReason) -> String {
        switch reason {
        case .configFolderMissing: L10n.text("usage.manual.configFolderMissing")
        case .configFolderUnsafe: L10n.text("usage.manual.configFolderUnsafe")
        case .settingsUnsafe: L10n.text("usage.manual.settingsUnsafe")
        case .settingsNotStrictJSON: L10n.text("usage.manual.settingsNotStrictJSON")
        case .statusLineNotCommand: L10n.text("usage.manual.statusLineNotCommand")
        case .conflictingSetup: L10n.text("usage.manual.conflictingSetup")
        case .helperUnavailable: L10n.text("usage.manual.helperUnavailable")
        }
    }

    // MARK: Manage

    func add(provider: ProviderID, name: String, accountNote: String?) async -> String? {
        guard registry.canAddProfiles(provider) else { return L10n.text("agent.add.unsupported") }
        do {
            var profile = try await profiles.create(provider: provider, name: name, isolation: .isolated)
            if let note = try AccountNote.validated(accountNote) {
                profile = try await profiles.update(id: profile.id, name: profile.name, accountNote: note)
            }
            _ = try ensureDirectory(profile)
            refresh()
            return nil
        } catch { return Self.describe(error) }
    }

    func update(_ profile: ProviderProfile, name: String, accountNote: String?) async -> String? {
        do { _ = try await profiles.update(id: profile.id, name: name, accountNote: accountNote); refresh(); return nil }
        catch { return Self.describe(error) }
    }

    /// Registers the application's existing account again after the owner removed it.
    func restoreDefaultAccount(_ provider: ProviderID) {
        Task {
            do { _ = try await profiles.create(provider: provider, name: "Main account", isolation: .system); refresh() }
            catch { report(failure: L10n.text("agent.error.registry", Self.describe(error))) }
        }
    }

    /// Removes the record only. Profile data and any sign-in stay on disk.
    func remove(_ profile: ProviderProfile) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L10n.text("agent.remove.title", profile.name)
        alert.informativeText = L10n.text("agent.remove.detail")
        let cancel = alert.addButton(withTitle: L10n.text("common.cancel")); cancel.keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: L10n.text("agent.remove.confirm")).keyEquivalent = ""
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        NSApplication.shared.activate(ignoringOtherApps: true)
        guard NativeModalPresentation.run(alert) == .alertSecondButtonReturn else { return }
        Task {
            do { _ = try await profiles.remove(id: profile.id); refresh() }
            catch { report(failure: L10n.text("agent.error.registry", Self.describe(error))) }
        }
    }

    func showData(_ profile: ProviderProfile) {
        guard let provider = registry.registryProvider(profile.providerID) else { return }
        if profile.isolation == .isolated { _ = try? ensureDirectory(profile) }
        let locations = provider.dataLocations(for: profile, layout: layout)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !locations.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(locations)
    }

    func copyCommand(_ profile: ProviderProfile) {
        guard let state = sections.first(where: { $0.id == .claudeCode }),
              let cli = state.provider as? ClaudeCodeCLIProvider else { return }
        let command = cli.shellCommand(for: profile, layout: layout, installation: cli.detectInstallation())
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        notice = L10n.text("agent.outcome.copied"); problem = nil
    }

    private func ensureDirectory(_ profile: ProviderProfile) throws -> URL? {
        guard let directory = layout.profileDirectory(profile) else { return nil }
        guard layout.contains(directory) else { throw ProviderError.unsafePath }
        try PrivateDirectory.ensure(layout.providersURL)
        try PrivateDirectory.ensure(layout.providerDirectory(profile.providerID))
        try PrivateDirectory.ensure(directory)
        return directory
    }

    // MARK: Presentation

    func icon(for provider: ProviderID) -> NSImage? {
        let installation: ProviderInstallation
        switch provider {
        case .codex: installation = codexInstallation
        case .claudeCode:
            return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal")
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
        default: installation = sections.first(where: { $0.id == provider })?.installation ?? .missing("")
        }
        guard let path = installation.path else { return nil }
        return NSWorkspace.shared.icon(forFile: path)
    }

    func statusText(for profile: ProviderProfile) -> String {
        switch statuses[profile.id] {
        case let .running(pids)? where profile.providerID == .claudeCode: L10n.text("agent.profile.sessions", pids.count)
        case .running?: L10n.text("agent.profile.running")
        case .notRunning?: L10n.text("agent.profile.notRunning")
        case .unknown?, nil: L10n.text("agent.profile.unknown")
        }
    }

    /// An isolated profile whose separate sign-in the provider itself declares Experimental.
    func isExperimental(_ profile: ProviderProfile) -> Bool {
        guard profile.isolation == .isolated, let support = registry.provider(profile.providerID)?.capabilities[.isolatedAuthentication] else { return false }
        if case .experimental = support { return true }
        return false
    }

    func isolationText(for profile: ProviderProfile) -> String {
        if profile.isolation == .system { return L10n.text("agent.profile.default") }
        return L10n.text(isExperimental(profile) ? "agent.profile.experimental" : "agent.profile.isolated")
    }

    func installationText(_ installation: ProviderInstallation) -> String {
        installation.version.map { L10n.text("agent.status.installed", $0) } ?? L10n.text("agent.status.missing")
    }

    /// Literal keys keep the localization checker able to verify every reference.
    func capabilityTitle(_ capability: ProviderCapability) -> String {
        switch capability {
        case .multipleProfiles: L10n.text("agent.cap.multipleProfiles")
        case .isolatedStorage: L10n.text("agent.cap.isolatedStorage")
        case .isolatedAuthentication: L10n.text("agent.cap.isolatedAuthentication")
        case .simultaneousInstances: L10n.text("agent.cap.simultaneousInstances")
        case .launch: L10n.text("agent.cap.launch")
        case .activateExisting: L10n.text("agent.cap.activateExisting")
        case .processDetection: L10n.text("agent.cap.processDetection")
        case .closeOthers: L10n.text("agent.cap.closeOthers")
        case .cliIntegration: L10n.text("agent.cap.cliIntegration")
        case .embeddedCodeConfiguration: L10n.text("agent.cap.embeddedCodeConfiguration")
        case .usageMetadata: L10n.text("agent.cap.usageMetadata")
        }
    }

    func capabilityLabel(_ support: CapabilitySupport) -> String {
        switch support {
        case .supported: L10n.text("agent.cap.supported")
        case .experimental: L10n.text("agent.cap.experimental")
        case .unsupported: L10n.text("agent.cap.unsupported")
        }
    }

    /// Secret-free diagnostics: provider state and counts only, no names or paths.
    func diagnosticsText() -> String {
        var lines = ["AgentSwoop \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")"]
        if let migration = startup?.migration {
            lines.append("Migration: v\(migration.state.version), adopted CodexSwoop store: \(migration.state.adoptedLegacyStore), backup: \(migration.state.backupName != nil)")
        } else if startup?.failure != nil { lines.append("Migration: failed (Codex store fallback in use)") }
        lines.append("Codex: \(manager?.installation.map { "installed \($0.version) (\($0.build))" } ?? "not found"), profiles: \(manager?.profiles.count ?? 0)")
        lines.append("Legacy CodexSwoop manager running: \(legacyManagers.count)")
        lines.append("Shell variables affecting Claude Code: " + (shellFindings.isEmpty ? "none"
            : shellFindings.map { "\($0.variable) in ~/\($0.file)\($0.affectsLauncher ? " (read by New Session)" : "")" }.joined(separator: ", ")))
        if !inheritedVariables.isEmpty { lines.append("Inherited by AgentSwoop: " + inheritedVariables.joined(separator: ", ")) }
        for section in sections {
            let entries = section.profiles.map { (name: $0.name, isolation: $0.isolation, status: statuses[$0.id] ?? .unknown("not checked")) }
            lines.append(ProviderDiagnostics(provider: section.provider, installation: section.installation, profiles: entries).text)
        }
        lines.append(usage.diagnosticsText())
        return Redaction.redact(lines.joined(separator: "\n"))
    }

    static func describe(_ error: Error) -> String {
        let text = (error as? LocalizedError)?.errorDescription ?? String(describing: type(of: error))
        return Redaction.redact(text)
    }
}
