import AppKit
import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Application icon from the installed bundle, or a neutral symbol when it is not installed.
struct ProviderIcon: View {
    let image: NSImage?
    let symbol: String
    var body: some View {
        Group {
            if let image { Image(nsImage: image).resizable().interpolation(.high) }
            else { Image(systemName: symbol).resizable().scaledToFit().foregroundStyle(.secondary).padding(2) }
        }.frame(width: 18, height: 18).accessibilityHidden(true)
    }
}

/// Provider header: icon, name, optional profile count and a trailing Add button. Versions are
/// informational and live in the tooltip and in Settings, never in the header text.
struct ProviderSectionHeader<Trailing: View>: View {
    let title: String
    let icon: NSImage?
    let symbol: String
    let count: Int?
    /// Tooltip: installed version (informational) or the not-installed explanation.
    let detail: String
    let installed: Bool
    let notInstalledLabel: String
    /// nil: the section cannot be collapsed. Otherwise whether it is collapsed now, and the toggle.
    var collapsed: Bool? = nil
    var toggleCollapsed: (() -> Void)? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                if let collapsed, let toggleCollapsed {
                    Button(action: toggleCollapsed) {
                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                            .rotationEffect(.degrees(collapsed ? 0 : 90)).frame(width: 10, height: 18)
                    }.buttonStyle(.plain).help(L10n.text(collapsed ? "section.expand" : "section.collapse"))
                        .accessibilityLabel(L10n.text(collapsed ? "section.expand" : "section.collapse") + " " + title)
                }
                ProviderIcon(image: icon, symbol: symbol)
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                if let count, count > 0 {
                    Text("\(count)").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
                if !installed {
                    Text(notInstalledLabel).font(.caption2).foregroundStyle(.orange).lineLimit(1)
                }
            }.help(detail).contentShape(Rectangle()).onTapGesture { toggleCollapsed?() }
            Spacer(minLength: 0)
            trailing
        }.frame(minHeight: 22)
    }
}

struct RunningDot: View {
    var body: some View {
        Circle().fill(Color.green).frame(width: 7, height: 7)
            .help(L10n.text("agent.profile.running")).accessibilityLabel(L10n.text("agent.profile.running"))
    }
}

/// Always enabled: every click is a real attempt. A spinner shows an attempt in flight
/// without disabling the button, so a stuck attempt can never block the next click.
struct OpenButton: View {
    let title: String
    let help: String
    let busy: Bool
    let action: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            if busy { ProgressView().controlSize(.mini).frame(width: MenuMetrics.spinnerSlot) }
            else { Color.clear.frame(width: MenuMetrics.spinnerSlot, height: 1) }
            Button(action: action) { Text(title).lineLimit(1).frame(maxWidth: .infinity) }
                .controlSize(.small).help(help).accessibilityLabel(help)
                .frame(width: MenuMetrics.openColumn - MenuMetrics.spinnerSlot - 4)
        }.frame(width: MenuMetrics.openColumn)
    }
}

/// One profile row for every provider: icon, name column, plan, running indicator, Open, menu, and
/// the usage block underneath. Fixed column widths keep rows aligned in every section.
struct ProfileRowChrome<Name: View, Open: View, Menu: View, Usage: View>: View {
    let symbol: String
    let plan: String?
    let running: Bool
    @ViewBuilder var name: Name
    @ViewBuilder var open: Open
    @ViewBuilder var menu: Menu
    @ViewBuilder var usage: Usage
    @State private var hovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(.secondary)
                    .frame(width: MenuMetrics.iconColumn).accessibilityHidden(true)
                name.frame(maxWidth: .infinity, alignment: .leading)
                Text(plan ?? "").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    .frame(width: MenuMetrics.planColumn, alignment: .trailing)
                Group { if running { RunningDot() } else { Color.clear } }.frame(width: MenuMetrics.statusSlot)
                open
                menu.frame(width: MenuMetrics.menuColumn)
            }
            usage.padding(.leading, MenuMetrics.usageIndent)
        }
        .padding(.vertical, 3).padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovered ? 0.06 : 0)))
        .contentShape(RoundedRectangle(cornerRadius: 6))
        .onHover { hovered = $0 }
        .onReceive(NotificationCenter.default.publisher(for: NSPopover.didShowNotification)) { _ in hovered = false }
        .onReceive(NotificationCenter.default.publisher(for: NSPopover.didCloseNotification)) { _ in hovered = false }
        .onDisappear { hovered = false }
        .accessibilityElement(children: .contain)
    }
}

struct ProviderSectionView: View {
    @ObservedObject var workspace: AgentWorkspace
    let section: AgentWorkspace.ProviderState
    let add: () -> Void
    let rename: (ProviderProfile) -> Void

    var body: some View {
        let descriptor = section.provider.descriptor
        let collapsed = workspace.collapsedSections.contains(descriptor.id)
        VStack(alignment: .leading, spacing: 2) {
            ProviderSectionHeader(title: descriptor.displayName, icon: workspace.icon(for: descriptor.id),
                                  symbol: descriptor.symbolName, count: section.profiles.count,
                                  detail: section.installation.isInstalled ? workspace.installationText(section.installation)
                                                                           : L10n.text("agent.status.notInstalledHint", descriptor.displayName),
                                  installed: section.installation.isInstalled, notInstalledLabel: L10n.text("agent.status.missing"),
                                  collapsed: collapsed, toggleCollapsed: { workspace.toggleCollapsed(descriptor.id) }) {
                if collapsed, section.profiles.contains(where: { workspace.statuses[$0.id]?.isRunning == true }) { RunningDot() }
                if workspace.registry.canAddProfiles(descriptor.id) {
                    Button(action: add) { Image(systemName: "plus") }.buttonStyle(.borderless)
                        .help(L10n.text("agent.action.addHelp", descriptor.displayName))
                        .accessibilityLabel(L10n.text("agent.action.addHelp", descriptor.displayName))
                }
            }
            if !collapsed {
            if section.installation.isInstalled, !workspace.registry.canAddProfiles(descriptor.id), descriptor.id != .codex {
                Text(L10n.text("agent.section.singleAccount")).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    .padding(.leading, MenuMetrics.iconColumn + 6)
                    .help(L10n.text("agent.section.singleAccountHelp", descriptor.displayName))
            }
            if section.installation.isInstalled, section.provider.supportsSystemProfile,
               !section.profiles.contains(where: { $0.isolation == .system }) {
                Button(L10n.text("agent.action.restoreDefault")) { workspace.restoreDefaultAccount(descriptor.id) }
                    .buttonStyle(.link).font(.caption2).help(L10n.text("agent.action.restoreDefaultHelp", descriptor.displayName))
            }
            if descriptor.id == .claudeCode, workspace.shellFindings.contains(where: { $0.risk != .configurationOverride }) {
                Label(L10n.text("agent.cli.shellWarning"), systemImage: "exclamationmark.triangle")
                    .font(.caption2).foregroundStyle(.orange).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    .help(L10n.text("agent.cli.shellWarningHelp"))
            }
            ForEach(section.profiles) { profile in
                ProviderProfileRow(workspace: workspace, usage: workspace.usage, profile: profile, rename: rename)
            }
            }
        }
    }
}

private struct ProviderProfileRow: View {
    @ObservedObject var workspace: AgentWorkspace
    @ObservedObject var usage: UsageMonitor
    let profile: ProviderProfile
    let rename: (ProviderProfile) -> Void

    private var isCLI: Bool { profile.providerID == .claudeCode }
    private var isExperimental: Bool { workspace.isExperimental(profile) }
    private var isClaude: Bool { profile.providerID == .claudeDesktop || profile.providerID == .claudeCode }
    private var running: Bool { workspace.statuses[profile.id]?.isRunning == true }

    /// Account note, else the linked dashboard connection's masked label, else the isolation kind.
    /// Avoids repeating isolation labels once an account is identified; running state stays in the dot.
    private var subtitle: String {
        let base: String
        if let note = profile.accountNote {
            base = note
        } else if let connection = usage.connection(for: profile), let label = connection.accountLabel {
            base = label
        } else {
            base = workspace.isolationText(for: profile)
        }
        return isCLI && running ? base + " · " + workspace.statusText(for: profile) : base
    }

    private var subtitleHelp: String {
        if let note = profile.accountNote { return L10n.text("agent.profile.accountHelp", note) }
        if let connection = usage.connection(for: profile), let label = connection.accountLabel {
            return L10n.text("usage.source.webAccount.help", connection.service.sourceName, label)
        }
        return ""
    }

    var body: some View {
        ProfileRowChrome(symbol: profile.isolation == .system ? "person.crop.circle" : "person.crop.circle.badge.plus",
                         plan: usage.plan(profile.providerID, profile.id), running: running) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(profile.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        .help(profile.name)
                    if isExperimental {
                        Image(systemName: "flask").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
                            .help(L10n.text("agent.profile.experimentalHelp"))
                            .accessibilityLabel(L10n.text("agent.cap.experimental"))
                    }
                }
                Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    .help(subtitleHelp)
            }
        } open: {
            OpenButton(title: L10n.text(isCLI ? "agent.action.newSession" : "agent.action.open"),
                       help: L10n.text(isCLI ? "agent.action.newSessionHelp" : "agent.action.openHelp", profile.name),
                       busy: workspace.opening.contains(profile.id)) { workspace.open(profile) }
        } menu: {
            NativeAccountMenu(title: L10n.text("agent.action.manage", profile.name), label: L10n.text("agent.action.manage", profile.name),
                              symbol: "ellipsis.circle", activation: 0, items: menuItems)
        } usage: {
            if isClaude || profile.providerID == .antigravity || profile.providerID == .cursor {
                // Claude Code: statusLine setup. Claude Desktop (no statusLine in its embedded runtime) and Cursor:
                // connect the provider's dashboard in AgentSwoop's own web session. Never read by Open.
                ProfileUsageView(provider: profile.providerID, profileID: profile.id, usage: usage,
                                 setUp: profile.providerID == .claudeCode ? { workspace.setUpUsageMonitoring(profile) }
                                     : (profile.providerID == .claudeDesktop || profile.providerID == .cursor) ? { workspace.connectUsage(profile) } : nil)
            }
        }
    }

    private var menuItems: [AccountMenuItem] {
        var items = [AccountMenuItem(title: L10n.text("agent.action.edit")) { rename(profile) },
                     AccountMenuItem(title: L10n.text("agent.action.showData")) { workspace.showData(profile) }]
        if isCLI {
            if workspace.statuses[profile.id]?.isRunning == true {
                items.append(AccountMenuItem(title: L10n.text("agent.action.showSession")) { workspace.showSession(profile) })
            }
            items.append(AccountMenuItem(title: L10n.text("agent.action.copyCommand")) { workspace.copyCommand(profile) })
        }
        if profile.providerID == .claudeDesktop, profile.isolation == .isolated {
            items.append(AccountMenuItem(title: L10n.text("agent.action.signInGuide")) { workspace.presentSignInGuide(for: profile, confirming: false) })
        }
        if let service = UsageMonitor.service(for: profile.providerID) {
            let currentConnection = usage.connection(for: profile)
            let existing = usage.connections(for: service)
            if let currentConnection {
                items.append(AccountMenuItem(title: L10n.text("web.action.reconnectAccount", service.sourceName, currentConnection.displayLabel)) {
                    workspace.connectUsage(profile, forceNewAccount: false)
                })
                items.append(AccountMenuItem(title: L10n.text("web.action.connectNew", service.sourceName)) {
                    workspace.connectUsage(profile, forceNewAccount: true)
                })
                if currentConnection.profiles.count > 1 {
                    items.append(AccountMenuItem(title: L10n.text("web.action.unlinkAccount", service.sourceName, currentConnection.displayLabel)) {
                        workspace.unlinkUsage(profile)
                    })
                }
                items.append(AccountMenuItem(title: L10n.text("web.action.disconnectAccount", service.sourceName, currentConnection.displayLabel)) {
                    workspace.disconnectUsage(profile)
                })
            } else {
                items.append(AccountMenuItem(title: L10n.text(existing.isEmpty ? "web.action.connect" : "web.action.connectNew", service.sourceName)) {
                    workspace.connectUsage(profile, forceNewAccount: true)
                })
                for connection in existing {
                    items.append(AccountMenuItem(title: L10n.text("web.action.useExisting", service.sourceName, connection.displayLabel)) {
                        workspace.linkUsage(profile, to: connection)
                    })
                }
            }
            if profile.providerID == .cursor {
                items.append(AccountMenuItem(title: L10n.text("usage.cursor.openDashboard")) { NSWorkspace.shared.open(CursorUsageFallback.dashboardURL) })
            }
        }
        if isClaude {
            if workspace.usageIsSetUp(profile) {
                items.append(AccountMenuItem(title: L10n.text("usage.action.remove")) { workspace.removeUsageMonitoring(profile) })
            } else {
                items.append(AccountMenuItem(title: L10n.text("usage.action.setUp")) { workspace.setUpUsageMonitoring(profile) })
            }
        }
        items.append(AccountMenuItem(title: "", action: nil))
        items.append(AccountMenuItem(title: L10n.text("agent.action.remove")) { workspace.remove(profile) })
        return items
    }
}

/// Result of the last Open or management action. Errors are shown in full, never just "failed".
struct AgentMessageView: View {
    @ObservedObject var workspace: AgentWorkspace
    var body: some View {
        if let text = workspace.problem ?? workspace.registryError {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).accessibilityHidden(true)
                Text(text).font(.caption).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { workspace.clearMessages() } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                    .accessibilityLabel(L10n.text("common.cancel"))
            }.accessibilityElement(children: .combine)
        } else if let text = workspace.notice {
            Label(text, systemImage: "checkmark.circle").font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ProviderEditor: Identifiable {
    let id = UUID()
    let provider: ProviderDescriptor
    let profile: ProviderProfile?
}

struct ProviderProfileEditor: View {
    @ObservedObject var workspace: AgentWorkspace
    let editor: ProviderEditor
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var accountNote: String
    @State private var error: String?
    @State private var saving = false
    @FocusState private var focused: Bool

    init(workspace: AgentWorkspace, editor: ProviderEditor) {
        self.workspace = workspace; self.editor = editor
        _name = State(initialValue: editor.profile?.name ?? "")
        _accountNote = State(initialValue: editor.profile?.accountNote ?? "")
    }

    private var valid: Bool { (try? ProfileName.validated(name)) != nil && (try? AccountNote.validated(accountNote)) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editor.profile == nil ? L10n.text("agent.add.title", editor.provider.displayName) : L10n.text("agent.edit.title"))
                .font(.headline)
            if editor.profile == nil {
                Text(L10n.text(editor.provider.id == .claudeDesktop ? "agent.add.desktopNote"
                               : editor.provider.id == .cursor ? "agent.add.cursorNote" : "agent.add.cliNote"))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("agent.add.name")).font(.system(size: 12, weight: .medium))
                TextField(L10n.text("account.namePlaceholder"), text: $name).textFieldStyle(.roundedBorder)
                    .focused($focused).onSubmit(save).accessibilityLabel(L10n.text("agent.add.name"))
                Text(L10n.text("account.nameHint")).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.text("agent.add.account")).font(.system(size: 12, weight: .medium))
                TextField(L10n.text("agent.add.accountPlaceholder"), text: $accountNote).textFieldStyle(.roundedBorder)
                    .onSubmit(save).accessibilityLabel(L10n.text("agent.add.account"))
                Text(L10n.text("agent.add.accountHint")).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(L10n.text("common.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if saving { ProgressView().controlSize(.small) }
                Button(L10n.text(editor.profile == nil ? "agent.add.create" : "agent.rename.save"), action: save)
                    .keyboardShortcut(.defaultAction).disabled(!valid || saving)
            }
        }.padding(20).frame(width: 380).onAppear { focused = true }
    }

    private func save() {
        guard valid, !saving else { return }
        saving = true; error = nil
        let submitted = name, note = accountNote
        Task {
            let failure: String?
            if let profile = editor.profile { failure = await workspace.update(profile, name: submitted, accountNote: note) }
            else { failure = await workspace.add(provider: editor.provider.id, name: submitted, accountNote: note) }
            saving = false
            if let failure { error = failure } else { dismiss() }
        }
    }
}

/// Compact, non-blocking notice while the legacy CodexSwoop manager is also running. One line;
/// the explanation is the tooltip. Quitting it asks for explicit confirmation (workspace.quitLegacyManager).
struct LegacyManagerNotice: View {
    @ObservedObject var workspace: AgentWorkspace
    var body: some View {
        if !workspace.legacyManagers.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "info.circle").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                Text(L10n.text("agent.legacy.noticeShort")).font(.caption2).lineLimit(1)
                    .help(L10n.text("agent.legacy.noticeHelp"))
                Spacer(minLength: 4)
                Button(L10n.text("agent.legacy.quitButton")) { workspace.quitLegacyManager() }
                    .buttonStyle(.link).font(.caption2).lineLimit(1).help(L10n.text("agent.legacy.quitHelp"))
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
            .accessibilityElement(children: .contain)
        }
    }
}

/// Live-status reference guide for authenticating an isolated Claude Desktop profile (AS-013).
/// Read-only on process state: shows whether another Claude Desktop instance is currently running
/// (and would intercept `claude://` callbacks), explains both official in-window email code and
/// sequential sign-in workflows, and never quits or modifies Claude Desktop.
struct ClaudeDesktopSignInGuideView: View {
    @ObservedObject var workspace: AgentWorkspace
    let profile: ProviderProfile?
    let close: () -> Void
    @State private var state: ClaudeDesktopSignInState

    init(workspace: AgentWorkspace, profile: ProviderProfile?, close: @escaping () -> Void) {
        self.workspace = workspace
        self.profile = profile
        self.close = close
        _state = State(initialValue: workspace.claudeDesktopSignInState(for: profile))
    }

    private func refreshState() {
        state = workspace.claudeDesktopSignInState(for: profile)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(profile.map { L10n.text("agent.guide.titleProfile", $0.name) } ?? L10n.text("agent.guide.title"))
                    .font(.headline)
                Spacer(minLength: 4)
                Label(L10n.text("agent.cap.experimental"), systemImage: "flask")
                    .font(.caption2).foregroundStyle(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.orange.opacity(0.14)))
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: state.browserCallbacksSafeForThisProfile ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(state.browserCallbacksSafeForThisProfile ? .green : .orange)
                Text(ClaudeDesktopSignInAdvisor.statusBanner(for: state))
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8)
                .fill((state.browserCallbacksSafeForThisProfile ? Color.green : Color.orange).opacity(0.12)))

            guideSection(titleKey: "agent.guide.whyTitle", bodyKey: "agent.guide.whyBody")
            guideSection(titleKey: "agent.guide.emailTitle", bodyKey: "agent.guide.emailBody")
            guideSection(titleKey: "agent.guide.sequentialTitle", bodyKey: "agent.guide.sequentialBody")
            guideSection(titleKey: "agent.guide.verifyTitle", bodyKey: "agent.guide.verifyBody")

            Divider()
            HStack(spacing: 8) {
                Button(L10n.text("agent.guide.refreshStatus")) { refreshState() }
                Spacer()
                if let profile {
                    Button(L10n.text("agent.guide.openNamed", profile.name)) {
                        workspace.openFromSignInGuide(profile)
                        refreshState()
                    }
                }
                Button(L10n.text("agent.guide.done")) { close() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 520)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refreshState() }
    }

    private func guideSection(titleKey: String, bodyKey: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(L10n.text(titleKey)).font(.subheadline).fontWeight(.semibold)
            Text(L10n.text(bodyKey)).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
