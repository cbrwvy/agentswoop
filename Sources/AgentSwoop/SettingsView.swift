import AppKit
import SwiftUI
import ServiceManagement
import CodexSwoopCore
import AgentSwoopCore

private typealias SettingsState<Value> = SwiftUI.State<Value>

@MainActor final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let manager: ProfileManager
    private let workspace: AgentWorkspace
    init(manager: ProfileManager, workspace: AgentWorkspace) {
        self.manager = manager; self.workspace = workspace
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 440, height: 400)
        window.contentViewController = NSHostingController(rootView: SettingsView(manager: manager, workspace: workspace))
        window.setContentSize(NSSize(width: 540, height: 640))
        window.setFrameAutosaveName(manager.isTestStorage ? "QASettingsWindow" : "SettingsWindow")
        super.init(window: window); window.delegate = self; window.center()
    }
    #if SETUP_UI_CHECKS
    convenience init(manager: ProfileManager) { self.init(manager: manager, workspace: AgentWorkspace.fixture(for: manager)) }
    #endif
    required init?(coder: NSCoder) { nil }
    func present(diagnostics: Bool = false) {
        manager.showDiagnostics = diagnostics
        manager.refreshLoginStatus()
        manager.refreshPermissionStatus()
        workspace.refresh()
        window?.title = L10n.text("settings.title")
        showWindow(nil); window?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
    func windowWillClose(_ notification: Notification) { manager.showDiagnostics = false }
    func windowDidBecomeKey(_ notification: Notification) {
        manager.refreshLoginStatus(); manager.refreshPermissionStatus()
    }
}

struct SettingsView: View {
    @ObservedObject var manager: ProfileManager
    @ObservedObject var workspace: AgentWorkspace
    #if SETUP_UI_CHECKS
    init(manager: ProfileManager) { self.manager = manager; self.workspace = AgentWorkspace.fixture(for: manager) }
    #endif
    init(manager: ProfileManager, workspace: AgentWorkspace) { self.manager = manager; self.workspace = workspace }
    @SettingsState<Bool> private var profileRecovery = false
    @SettingsState<Bool> private var environmentRecovery = false
    @FocusState private var languageFocused: Bool
    var body: some View {
        ScrollViewReader { proxy in
            Form {
                if manager.showDiagnostics { diagnosticsSection }
                Section(L10n.text("settings.general")) {
                    Picker(L10n.text("settings.language"), selection: Binding(get: { manager.language }, set: { manager.setLanguage($0) })) {
                        ForEach(AppLanguage.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.pickerStyle(.menu).focused($languageFocused)
                    Toggle(L10n.text("settings.login"), isOn: Binding(get: { manager.loginEnabled }, set: { manager.setLoginEnabled($0) }))
                        .disabled(manager.isTestStorage)
                    Text(L10n.text(manager.loginStatusKey)).font(.caption).foregroundStyle(.secondary)
                        .accessibilityIdentifier("login-status")
                    Text(L10n.text("onboarding.login.optional")).font(.caption).foregroundStyle(.secondary)
                    if let error = manager.loginError {
                        Text(error).font(.caption)
                        Button(L10n.text("menu.details")) { manager.showDiagnostics = true }
                    }
                    if manager.loginNeedsApproval { Text(L10n.text("settings.loginApproval")).font(.caption).foregroundStyle(.secondary) }
                    Button(L10n.text("onboarding.checkStatus")) { manager.refreshLoginStatus() }
                    if manager.loginNeedsApproval { Button(L10n.text("onboarding.login.openSettings")) { SMAppService.openSystemSettingsLoginItems() } }
                }
                applicationsSection
                UsageSettingsSection(usage: workspace.usage, workspace: workspace, manager: manager)
                AlertSettingsSection(usage: workspace.usage)
                Section(L10n.text("settings.codex")) {
                    CodexAvailabilityView(manager: manager)
                    if manager.installation != nil {
                        Text(L10n.text("agent.codex.versionPolicy")).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Button(L10n.text("settings.refresh")) { manager.refreshDetection() }
                    if manager.installation != nil { Button(L10n.text("settings.choose")) { manager.chooseCodex() } }
                }
                Section(L10n.text("settings.accessibility")) {
                    LabeledContent(L10n.text("onboarding.permissionStatus")) {
                        Text(L10n.text(manager.accessibilityStatus.messageKey)).foregroundStyle(.secondary)
                            .accessibilityIdentifier("accessibility-status")
                    }
                    Text(L10n.text("settings.axExplanation")).font(.caption).foregroundStyle(.secondary)
                    Button(L10n.text("onboarding.checkStatus")) { manager.refreshPermissionStatus() }
                    DisclosureGroup(L10n.text("onboarding.windowFeatures")) {
                        Text(L10n.text("onboarding.axWindowExplanation")).font(.caption).foregroundStyle(.secondary)
                        Button(L10n.text("settings.openAX")) {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
                        }
                    }
                }
                Section(L10n.text("settings.storage")) {
                    Text(L10n.text("settings.saved")).font(.subheadline).fontWeight(.medium)
                    if manager.retainedEnvironments.filter({ $0.association.kind == .managed }).isEmpty {
                        Text(L10n.text("settings.savedEmpty")).foregroundStyle(.secondary)
                    } else {
                        ForEach(manager.retainedEnvironments.filter { $0.association.kind == .managed }) { item in
                            HStack(alignment: .center) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.profile.name).lineLimit(1).truncationMode(.middle).help(item.profile.name)
                                    Text(L10n.text("settings.retained"))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 12)
                                Button(L10n.text("settings.restore")) { Task { await manager.restoreSavedManaged(item.id) } }
                                    .disabled(!manager.storageReady || manager.isBusy)
                                    .accessibilityLabel(L10n.text("onboarding.restore", item.profile.name))
                            }.accessibilityElement(children: .contain)
                        }
                    }
                    Text(L10n.text("settings.preserve")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(L10n.text("settings.reset"), role: .destructive) { Task { await manager.resetAccountSetup() } }
                        .disabled(!manager.storageReady || manager.isBusy || !manager.retainedEnvironments.contains(where: { $0.association.kind == .managed }))
                }
                migrationSection
                if !manager.showDiagnostics { diagnosticsSection }

                Section {
                    LabeledContent("AgentSwoop") { Text("\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"))").foregroundStyle(.secondary) }
                    Text(L10n.text("settings.about")).font(.caption).foregroundStyle(.secondary)
                    if manager.isTestStorage { Text(L10n.text("menu.qa")).font(.caption2).foregroundStyle(.orange) }
                }
            }.formStyle(.grouped).id(manager.language)
            .onAppear { languageFocused = !manager.showDiagnostics }
            .onChange(of: manager.showDiagnostics) { _, show in if show { languageFocused = false; proxy.scrollTo("diagnostics", anchor: .top) } }
            .onAppear { if manager.showDiagnostics { proxy.scrollTo("diagnostics", anchor: .top) } }
        }
        .onExitCommand { NSApplication.shared.keyWindow?.performClose(nil) }
        .frame(minWidth: 400, idealWidth: 540, minHeight: 340, idealHeight: 640)
        .alert(L10n.text("backup.profileTitle"), isPresented: $profileRecovery) {
            Button(L10n.text("common.cancel"), role: .cancel) {}
            Button(L10n.text("common.recover")) { Task { _ = await manager.recover() } }
        } message: { Text(L10n.text("backup.profileDetail")) }
        .alert(L10n.text("backup.environmentTitle"), isPresented: $environmentRecovery) {
            Button(L10n.text("common.cancel"), role: .cancel) {}
            Button(L10n.text("common.recover")) { Task { await manager.recoverEnvironmentMetadata() } }
        } message: { Text(L10n.text("backup.environmentDetail")) }
    }

    private var diagnosticsSection: some View {
        Section(L10n.text("settings.diagnostics")) {
            Button(L10n.text("settings.checkAll")) { for profile in manager.profiles { manager.checkConnection(profile) } }
                .disabled(manager.isBusy || !manager.associationsReady)
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("settings.lastError")).font(.subheadline).fontWeight(.medium)
                Text(manager.diagnosticErrorMessage ?? L10n.text("settings.noError"))
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                if manager.needsOpeningReview {
                    Button(L10n.text("menu.review")) { Task { await manager.reviewOpeningResult() } }.disabled(manager.isBusy)
                }
                if manager.pendingSetup != nil {
                    Button(L10n.text("setup.review")) { Task { await manager.reviewPendingSetup() } }.disabled(manager.isBusy)
                } else {
                    if !manager.storageReady {
                        HStack {
                            Button(L10n.text("common.retry")) { Task { await manager.reload() } }
                            Button(L10n.text("backup.profileTitle")) { profileRecovery = true }
                        }
                    }
                    if !manager.associationsReady { Button(L10n.text("backup.environmentTitle")) { environmentRecovery = true } }
                }
            Button(L10n.text("agent.settings.copyDiagnostics")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(workspace.diagnosticsText(), forType: .string)
            }
            }.id("diagnostics")
        }
    }

    /// One row per integrated application with its install state and declared capabilities.
    private var applicationsSection: some View {
        Section(L10n.text("agent.settings.applications")) {
            ForEach(workspace.registry.providers, id: \.descriptor.id) { provider in
                DisclosureGroup {
                    ForEach(ProviderCapability.allCases, id: \.self) { capability in
                        if let support = provider.capabilities[capability] {
                            LabeledContent(workspace.capabilityTitle(capability)) {
                                Text(workspace.capabilityLabel(support)).foregroundStyle(support.isAvailable ? .primary : .secondary)
                            }.help(support.note)
                        }
                    }
                    if provider.descriptor.id == .claudeDesktop {
                        Button(L10n.text("agent.action.signInGuide")) { workspace.presentSignInGuide(for: nil, confirming: false) }
                    }
                    if provider.descriptor.id == .claudeCode { shellFindingsView }
                } label: {
                    HStack(spacing: 8) {
                        ProviderIcon(image: workspace.icon(for: provider.descriptor.id), symbol: provider.descriptor.symbolName)
                        Text(provider.descriptor.displayName)
                        Spacer()
                        Text(workspace.installationText(installation(of: provider.descriptor.id)))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    /// Names of variables and files only; values are never read into the interface.
    @ViewBuilder private var shellFindingsView: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text("agent.cli.shellTitle")).font(.subheadline).fontWeight(.medium)
            if workspace.shellFindings.isEmpty && workspace.inheritedVariables.isEmpty {
                Text(L10n.text("agent.cli.shellClean")).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(workspace.shellFindings.enumerated()), id: \.offset) { _, finding in
                Text(L10n.text(finding.risk == .sharedCredential ? "agent.cli.findingCredential"
                               : (finding.risk == .sharedEndpoint ? "agent.cli.findingEndpoint" : "agent.cli.findingConfig"),
                               finding.variable, "~/" + finding.file))
                    .font(.caption).foregroundStyle(finding.risk == .configurationOverride ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !workspace.inheritedVariables.isEmpty {
                Text(L10n.text("agent.cli.findingInherited", workspace.inheritedVariables.joined(separator: ", ")))
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Text(L10n.text("agent.cli.shellExplanation")).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func installation(of id: ProviderID) -> ProviderInstallation {
        id == .codex ? workspace.codexInstallation : (workspace.sections.first { $0.id == id }?.installation ?? .missing(""))
    }

    private var migrationSection: some View {
        Section(L10n.text("agent.settings.migration")) {
            if let migration = workspace.startup?.migration {
                let root = migration.state.codexStoreRoot.replacingOccurrences(
                    of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~")
                Text(migration.state.adoptedLegacyStore
                     ? L10n.text("agent.settings.migrationDone", root, migration.state.backupName ?? L10n.text("common.none"))
                     : L10n.text("agent.settings.migrationFresh", root))
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L10n.text("agent.settings.migrationPending")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
