import AppKit
import Combine
import AgentSwoopCore
import CodexSwoopCore

/// App-side owner of usage monitoring. It builds one target per profile from the profile stores,
/// runs the coordinator, and publishes changes. It is never on the Open / New Session path: those
/// buttons do not read anything from here and nothing here can fail them.
@MainActor
final class UsageMonitor: ObservableObject {
    private enum Key {
        static let monitoring = "usageMonitoringEnabled"
        static let codex = "usageMonitoringCodexEnabled"
        static let claude = "usageMonitoringClaudeEnabled"
        static let antigravity = "usageMonitoringAntigravityEnabled"
        static let cursor = "usageMonitoringCursorEnabled"
    }

    /// Bumped on every change so views re-render (snapshots live in the coordinator).
    @Published private(set) var revision = 0
    @Published var monitoringEnabled: Bool { didSet { settingChanged(Key.monitoring, monitoringEnabled) } }
    @Published var codexEnabled: Bool { didSet { settingChanged(Key.codex, codexEnabled) } }
    @Published var claudeEnabled: Bool { didSet { settingChanged(Key.claude, claudeEnabled) } }
    @Published var antigravityEnabled: Bool { didSet { settingChanged(Key.antigravity, antigravityEnabled) } }
    /// Dashboard sources (Cursor; claude.ai follows the Claude switch). Only linked profiles are ever read.
    @Published var cursorEnabled: Bool { didSet { settingChanged(Key.cursor, cursorEnabled) } }

    let layout: StorageLayout
    let isTestStorage: Bool
    let setup: StatusLineSetupService
    /// Menu bar indicator and notification preferences, driven only by readings already in the store.
    let alerts: UsageAlertController
    /// Dedicated web sessions for dashboard usage (Experimental). Opened only on the owner's request.
    let webSession = WebUsageSessionController()
    let webLinks: WebUsageLinkStore
    private let webHub: WebUsageHub
    private let defaults: UserDefaults
    private let coordinator: UsageRefreshCoordinator
    private let applicationURL = LockedURL()
    private var wakeObserver: NSObjectProtocol?
    private var started = false
    private var revisionPending = false
    /// Display names for notifications and tooltips, refreshed whenever profiles are re-read.
    private var profileNames: [UUID: String] = [:]
    private var providerNames: [ProviderID: String] = [.codex: "Codex"]
    #if SETUP_UI_CHECKS
    private var previewSnapshots: [UsageSubject: UsageSnapshot] = [:]
    #endif

    init(layout: StorageLayout, defaults: UserDefaults, isTestStorage: Bool) {
        self.layout = layout; self.defaults = defaults; self.isTestStorage = isTestStorage
        setup = StatusLineSetupService(layout: layout)
        // Disposable test storage never starts processes or reads real profile folders.
        monitoringEnabled = !isTestStorage && (defaults.object(forKey: Key.monitoring) as? Bool ?? true)
        codexEnabled = defaults.object(forKey: Key.codex) as? Bool ?? true
        claudeEnabled = defaults.object(forKey: Key.claude) as? Bool ?? true
        antigravityEnabled = defaults.object(forKey: Key.antigravity) as? Bool ?? true
        cursorEnabled = defaults.object(forKey: Key.cursor) as? Bool ?? true
        webLinks = WebUsageLinkStore(layout: layout)
        webHub = WebUsageHub(fetcher: webSession)
        let applicationURL = self.applicationURL
        let codexProvider = CodexUsageProvider(resolver: { CodexExecutableResolver(applicationURL: applicationURL.value) })
        coordinator = UsageRefreshCoordinator(providers: [codexProvider, ClaudeUsageProvider(web: webHub, links: webLinks),
                                                          AntigravityUsageProvider(), WebUsageProvider(hub: webHub, links: webLinks)])
        let coordinator = self.coordinator
        alerts = UsageAlertController(
            store: isTestStorage ? nil : UsageAlertSettingsStore(defaults: defaults),
            delivering: isTestStorage ? nil : UsageNotifier(),
            snapshots: { coordinator.store.snapshots })
        alerts.providerName = { [weak self] id in self?.providerNames[id] ?? id.rawValue }
        alerts.profileName = { [weak self] key in self?.profileNames[key.profileID] ?? "" }
        alerts.onChange = { [weak self] in self?.revision &+= 1 }
        coordinator.onChange = { [weak self] in
            guard let self else { return }
            self.alerts.snapshotsChanged()
            self.scheduleRevision()
        }
        coordinator.setEnabled(monitoring: monitoringEnabled, codex: codexEnabled, claude: claudeEnabled, antigravity: antigravityEnabled, cursor: cursorEnabled)
    }

    /// Several coordinator changes in a burst (startup, refresh all, wake) publish one view update.
    private func scheduleRevision() {
        guard !revisionPending else { return }
        revisionPending = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard let self else { return }
            self.revisionPending = false
            self.revision &+= 1
        }
    }

    // MARK: Lifecycle

    func start() {
        guard !started, !isTestStorage else { return }
        started = true
        coordinator.start()
        Task { await alerts.refreshPermission() }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.alerts.noteWake(); self?.coordinator.handleWake() }
        }
    }

    func stop() {
        coordinator.stop()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil; started = false
    }

    private func settingChanged(_ key: String, _ value: Bool) {
        if !isTestStorage { defaults.set(value, forKey: key) }
        coordinator.setEnabled(monitoring: monitoringEnabled && !isTestStorage, codex: codexEnabled, claude: claudeEnabled,
                               antigravity: antigravityEnabled, cursor: cursorEnabled)
    }

    // MARK: Targets

    /// Rebuilds the target list from the current profiles. Cheap; called whenever profiles are re-read.
    func sync(manager: ProfileManager?, sections: [AgentWorkspace.ProviderState]) {
        guard !isTestStorage else { return }
        profileNames = Dictionary((manager?.profiles ?? []).map { ($0.id, $0.name) } + sections.flatMap { $0.profiles.map { ($0.id, $0.name) } },
                                  uniquingKeysWith: { first, _ in first })
        for section in sections { providerNames[section.id] = section.provider.descriptor.displayName }
        var targets: [UsageTarget] = []
        if let manager {
            applicationURL.value = manager.installation?.url
            if manager.associationsReady {
                let validator = manager.environmentValidator
                for profile in manager.profiles {
                    guard let association = manager.association(for: profile), association.kind != .temporaryResearch else { continue }
                    targets.append(UsageTarget(
                        subject: UsageSubject(provider: .codex, profileID: profile.id),
                        location: .codex(home: URL(fileURLWithPath: association.codexHome), validate: { try validator.revalidate(association) })))
                }
            }
        }
        for section in sections {
            for profile in section.profiles {
                // Antigravity: only the adopted default profile. The CLI reads the signed-in default account, so
                // its numbers are never attached to any other (hand-edited, isolated) profile.
                if profile.providerID == .antigravity {
                    if let target = UsageTarget.antigravity(for: profile) { targets.append(target) }
                    continue
                }
                // Cursor: its dashboard, read only for profiles the owner linked to a signed-in connection.
                if profile.providerID == .cursor {
                    let connID = webLinks.connection(forProfile: profile.id, service: .cursor)?.id
                    if let target = UsageTarget.cursorWeb(for: profile, connectionID: connID) { targets.append(target) }
                    continue
                }
                guard let scope = ClaudeUsageScope.scope(for: profile, layout: layout) else { continue }
                let claudeConnID = webLinks.connection(forProfile: profile.id, service: .claude)?.id
                targets.append(UsageTarget(subject: UsageSubject(provider: profile.providerID, profileID: profile.id),
                                           location: .claude(scope), webConnectionID: claudeConnID))
            }
        }
        // An unreadable profile store (empty list) must not erase known targets: keep what we have.
        if targets.isEmpty, manager?.associationsReady != true, sections.allSatisfy({ $0.profiles.isEmpty }) { return }
        coordinator.setTargets(targets)
    }

    // MARK: Reading

    func snapshot(_ provider: ProviderID, _ id: UUID) -> UsageSnapshot? {
        #if SETUP_UI_CHECKS
        if let preview = previewSnapshots[UsageSubject(provider: provider, profileID: id)] { return preview }
        #endif
        return coordinator.snapshot(for: UsageSubject(provider: provider, profileID: id))
    }

    func model(_ provider: ProviderID, _ id: UUID, now: Date) -> UsageRowModel? {
        UsagePresentation.model(for: snapshot(provider, id), now: now)
    }

    /// Subscription plan for the row's plan column; nil when the provider reported none.
    func plan(_ provider: ProviderID, _ id: UUID) -> String? { model(provider, id, now: Date())?.plan }

    // MARK: Refresh

    @discardableResult
    func refresh(_ provider: ProviderID, _ id: UUID) -> ManualRefreshResult {
        // A manual refresh may re-read this profile's linked dashboard after a short cooldown instead of the full interval.
        if let service = Self.service(for: provider), let connection = webLinks.connection(forProfile: id, service: service) {
            Task { await webHub.requestRefresh(service, dataStoreID: connection.dataStoreID) }
        }
        return coordinator.refreshNow(UsageSubject(provider: provider, profileID: id))
    }

    func refreshAll() {
        for connection in webLinks.allConnections() where !connection.profiles.isEmpty {
            Task { await webHub.requestRefresh(connection.service, dataStoreID: connection.dataStoreID) }
        }
        _ = coordinator.refreshAllNow()
    }

    // MARK: Dashboard connections (explicit, independent per account)

    func connections(for service: WebUsageService) -> [WebUsageConnection] { webLinks.connections(for: service) }

    func connection(for profile: ProviderProfile) -> WebUsageConnection? {
        guard let service = Self.service(for: profile.providerID) else { return nil }
        return webLinks.connection(forProfile: profile.id, service: service)
    }

    func link(_ service: WebUsageService) -> WebUsageLink? { webLinks.link(service) }

    func isLinked(_ profile: ProviderProfile) -> Bool { connection(for: profile) != nil }

    static func service(for provider: ProviderID) -> WebUsageService? {
        WebUsageService.allCases.first { $0.linkableProviders.contains(provider) }
    }

    /// Opens a sign-in window for a new independent account or for reconnecting an existing connection.
    /// Numbers appear only for the profiles the owner ticks and confirms.
    func connect(_ service: WebUsageService, existingConnection: WebUsageConnection?,
                 profiles: [(profile: ProviderProfile, title: String)], preselect: UUID?,
                 onSync: @escaping () -> Void) {
        guard !isTestStorage else { return }
        let candidates = profiles.filter { service.linkableProviders.contains($0.profile.providerID) }
        let existing = webLinks.connections(for: service)
        let others = existing.filter { $0.id != existingConnection?.id }
        let preselected: Set<UUID> = existingConnection.map { Set($0.profiles) } ?? Set(preselect.map { [$0] } ?? [])
        webSession.connect(service, existingConnection: existingConnection, otherConnections: others,
                           candidates: candidates.map { ($0.profile.id, $0.title) },
                           preselected: preselected, store: webLinks) { [weak self] key in
            guard let self else { return }
            Task { @MainActor in
                await self.webHub.reset(key.service, dataStoreID: key.dataStoreID)
                onSync()
                self.revision &+= 1
                for candidate in candidates {
                    _ = self.coordinator.refreshNow(UsageSubject(provider: candidate.profile.providerID, profileID: candidate.profile.id))
                }
            }
        }
    }

    /// Explicitly links one profile to an already-authenticated connection (sharing its session and poll).
    func linkProfile(_ profile: ProviderProfile, to connection: WebUsageConnection, onSync: @escaping () -> Void) throws {
        try webLinks.linkProfile(profile.id, to: connection.id)
        onSync()
        revision &+= 1
        _ = coordinator.refreshNow(UsageSubject(provider: profile.providerID, profileID: profile.id))
    }

    /// Unlinks only this profile from its connection, keeping the connection active for any remaining profiles.
    func unlinkProfile(_ profile: ProviderProfile, from connection: WebUsageConnection, onSync: @escaping () -> Void) throws {
        _ = try webLinks.unlinkProfile(profile.id, from: connection.id)
        onSync()
        revision &+= 1
        _ = coordinator.refreshNow(UsageSubject(provider: profile.providerID, profileID: profile.id))
    }

    /// Forgets one connection and clears ONLY that connection's dedicated web session.
    func disconnect(_ connection: WebUsageConnection, profiles: [ProviderProfile], onSync: @escaping () -> Void) async {
        await webSession.disconnect(connection, store: webLinks)
        await webHub.reset(connection.service, dataStoreID: connection.dataStoreID)
        onSync()
        revision &+= 1
        for profile in profiles where connection.service.linkableProviders.contains(profile.providerID) {
            _ = coordinator.refreshNow(UsageSubject(provider: profile.providerID, profileID: profile.id))
        }
    }

    /// True when a manual refresh only re-reads Claude's cache instead of asking a service.
    func refreshOnlyRereadsCache(_ provider: ProviderID, _ id: UUID) -> Bool {
        (provider == .claudeDesktop || provider == .claudeCode) && webLinks.connection(forProfile: id, service: .claude) == nil
    }

    // MARK: Diagnostics

    func diagnosticsText(names: [UUID: String] = [:]) -> String {
        let now = Date()
        let cursorConns = webLinks.connections(for: .cursor)
        let claudeConns = webLinks.connections(for: .claude)
        let cursorProfiles = Set(cursorConns.flatMap(\.profiles)).count
        let claudeProfiles = Set(claudeConns.flatMap(\.profiles)).count
        var lines = ["Usage monitoring: " + (monitoringEnabled ? "on" : "off") + " (Codex " + (codexEnabled ? "on" : "off")
                     + ", Claude " + (claudeEnabled ? "on" : "off") + ", Antigravity " + (antigravityEnabled ? "on" : "off") + ", Cursor " + (cursorEnabled ? "on" : "off") + ")",
                     "Dashboard connections: cursor=\(cursorConns.count) connection(s), \(cursorProfiles) profile(s); claude.ai=\(claudeConns.count) connection(s), \(claudeProfiles) profile(s)"]
        let subjects = coordinator.store.snapshots.keys.sorted { ($0.provider.rawValue, $0.profileID.uuidString) < ($1.provider.rawValue, $1.profileID.uuidString) }
        for (index, subject) in subjects.enumerated() {
            guard let snapshot = coordinator.snapshot(for: subject) else { continue }
            lines.append("[\(subject.provider.rawValue) #\(index + 1)] " + UsagePresentation.diagnosticLines(snapshot, now: now).joined(separator: "; "))
        }
        return Redaction.redact(lines.joined(separator: "\n"))
    }

    #if SETUP_UI_CHECKS
    func installPreview(_ snapshots: [UsageSnapshot]) {
        precondition(isTestStorage)
        previewSnapshots = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.subject, $0) })
        revision &+= 1
    }
    #endif
}

/// Installation URL read from background provider calls.
private final class LockedURL: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URL?
    var value: URL? {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
