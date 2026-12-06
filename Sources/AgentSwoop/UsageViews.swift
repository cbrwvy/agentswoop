import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Usage for one profile, inside its existing row. Countdowns and "updated … ago" are recomputed from
/// the clock every 30 seconds, so they stay correct without any network or process activity.
struct ProfileUsageView: View {
    let provider: ProviderID
    let profileID: UUID
    @ObservedObject var usage: UsageMonitor
    /// Direct Set Up action for Claude profiles (consent-based; opens the plan dialog). nil for Codex.
    var setUp: (() -> Void)? = nil

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            if let model = usage.model(provider, profileID, now: context.date) {
                let help = usage.refreshOnlyRereadsCache(provider, profileID) ? L10n.text("usage.refreshHelpCache") : L10n.text("usage.refreshHelp")
                UsageModelView(model: model, now: context.date, refreshHelp: help, setUp: setUp) { usage.refresh(provider, profileID) }
            }
        }
    }
}

/// Settings section: switches, manual refresh, and secret-free diagnostics. Nothing here touches Open.
struct UsageSettingsSection: View {
    @ObservedObject var usage: UsageMonitor
    @ObservedObject var workspace: AgentWorkspace
    @ObservedObject var manager: ProfileManager

    var body: some View {
        Section(L10n.text("usage.settings.title")) {
            Toggle(L10n.text("usage.settings.master"), isOn: $usage.monitoringEnabled).disabled(usage.isTestStorage)
            Text(L10n.text("usage.settings.masterDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle(L10n.text("usage.settings.codex"), isOn: $usage.codexEnabled).disabled(!usage.monitoringEnabled)
            Text(L10n.text("usage.settings.codexDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle(L10n.text("usage.settings.claude"), isOn: $usage.claudeEnabled).disabled(!usage.monitoringEnabled)
            Text(L10n.text("usage.settings.claudeDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle(L10n.text("usage.settings.antigravity"), isOn: $usage.antigravityEnabled).disabled(!usage.monitoringEnabled)
            Text(L10n.text("usage.settings.antigravityDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle(L10n.text("usage.settings.cursor"), isOn: $usage.cursorEnabled).disabled(!usage.monitoringEnabled)
            Text(L10n.text("usage.settings.webDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(L10n.text("usage.settings.refreshAll")) { usage.refreshAll() }.disabled(!usage.monitoringEnabled)
            DisclosureGroup(L10n.text("usage.settings.profiles")) {
                ForEach(rows(), id: \.id) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name).font(.caption).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(summary(row, now: context.date)).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Text(L10n.text("usage.settings.webPrivacy")).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(L10n.text("usage.settings.privacy")).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Button(L10n.text("usage.settings.copyDiagnostics")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(usage.diagnosticsText(), forType: .string)
            }
        }
    }

    private struct Row { let id: UUID; let provider: ProviderID; let name: String }

    private func rows() -> [Row] {
        manager.profiles.map { Row(id: $0.id, provider: .codex, name: "Codex · " + $0.name) }
            + workspace.sections.filter { $0.provider.capabilities[.usageMetadata]?.isAvailable == true }.flatMap { section in
                section.profiles.map { Row(id: $0.id, provider: $0.providerID, name: section.provider.descriptor.displayName + " · " + $0.name) }
            }
    }

    private func summary(_ row: Row, now: Date) -> String {
        guard usage.monitoringEnabled, let model = usage.model(row.provider, row.id, now: now) else { return L10n.text("usage.settings.noData") }
        return [model.message, model.freshnessText].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Settings section: menu bar indicator and usage notifications. Both are opt-in and read only what
/// AgentSwoop already has; neither can start a request, switch an account or affect Open.
struct AlertSettingsSection: View {
    @ObservedObject var usage: UsageMonitor

    private var alerts: UsageAlertController { usage.alerts }
    private var settings: UsageAlertSettings { alerts.settings }

    var body: some View {
        Section(L10n.text("alerts.title")) {
            Picker(L10n.text("alerts.menubar.mode"), selection: Binding(get: { settings.menuBarMode }, set: { mode in alerts.update { $0.menuBarMode = mode } })) {
                ForEach(MenuBarIndicatorMode.allCases, id: \.self) { Text(modeTitle($0)).tag($0) }
            }
            .disabled(usage.isTestStorage)
            switch settings.menuBarMode {
            case .iconOnly, .warningBadge: EmptyView()
            case .selectedWindow: selectedWindowPicker
            case .lowestOfSelected: chosenWindowList
            }
            Text(L10n.text("alerts.menubar.detail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            notificationControls
        }
    }

    private func modeTitle(_ mode: MenuBarIndicatorMode) -> String {
        switch mode {
        case .iconOnly: L10n.text("alerts.mode.iconOnly")
        case .warningBadge: L10n.text("alerts.mode.warningBadge")
        case .selectedWindow: L10n.text("alerts.mode.selectedWindow")
        case .lowestOfSelected: L10n.text("alerts.mode.lowestOfSelected")
        }
    }

    /// Windows with a reading, plus any chosen window that has none right now (so a choice never disappears silently).
    private var options: [(key: UsageWindowKey, title: String)] {
        var result = alerts.choices().map { ($0.choice.key, $0.title) }
        for key in settings.selectedWindows where !result.contains(where: { $0.0 == key }) {
            result.append((key, alerts.providerName(key.provider) + " · " + alerts.profileName(key) + " · " + key.windowID))
        }
        return result
    }

    @ViewBuilder private var selectedWindowPicker: some View {
        let choices = options
        if choices.isEmpty {
            Text(L10n.text("alerts.menubar.noChoices")).font(.caption).foregroundStyle(.secondary)
        } else {
            Picker(L10n.text("alerts.menubar.window"), selection: Binding<UsageWindowKey?>(
                get: { settings.selectedWindows.first },
                set: { key in alerts.update { $0.selectedWindows = key.map { [$0] } ?? [] } })) {
                Text("—").tag(UsageWindowKey?.none)
                ForEach(choices, id: \.key) { Text($0.title).tag(Optional($0.key)) }
            }
        }
    }

    @ViewBuilder private var chosenWindowList: some View {
        let choices = options
        if choices.isEmpty {
            Text(L10n.text("alerts.menubar.noChoices")).font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.text("alerts.menubar.chosen")).font(.subheadline).fontWeight(.medium)
                ForEach(choices, id: \.key) { option in
                    Toggle(option.title, isOn: Binding(
                        get: { settings.selectedWindows.contains(option.key) },
                        set: { on in alerts.update {
                            $0.selectedWindows.removeAll { $0 == option.key }
                            if on { $0.selectedWindows.append(option.key) }
                        } })).font(.caption)
                }
            }
        }
    }

    @ViewBuilder private var notificationControls: some View {
        Toggle(L10n.text("alerts.notify.enable"), isOn: Binding(
            get: { settings.notificationsEnabled },
            set: { on in Task { await alerts.setNotificationsEnabled(on) } }))
            .disabled(usage.isTestStorage)
        Text(L10n.text("alerts.notify.detail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if alerts.permissionDenied || alerts.permission == .denied {
            Text(L10n.text("alerts.notify.denied")).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            Button(L10n.text("alerts.notify.openSettings")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
            }
        }
        if settings.notificationsEnabled {
            Text(statusText).font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.text("alerts.notify.warning"), isOn: category(\.warning))
            Toggle(L10n.text("alerts.notify.critical"), isOn: category(\.critical))
            Toggle(L10n.text("alerts.notify.exhausted"), isOn: category(\.exhausted))
            Toggle(L10n.text("alerts.notify.recovered"), isOn: category(\.recovered))
            Stepper(L10n.text("alerts.notify.warningAt", Int(settings.warningThreshold)),
                    value: Binding(get: { settings.warningThreshold }, set: { value in alerts.update { $0.warningThreshold = value } }),
                    in: UsageAlertSettings.warningRange, step: 5)
            Stepper(L10n.text("alerts.notify.criticalAt", Int(settings.criticalThreshold)),
                    value: Binding(get: { settings.criticalThreshold }, set: { value in alerts.update { $0.criticalThreshold = value } }),
                    in: UsageAlertSettings.criticalRange, step: 1)
            Text(L10n.text("alerts.notify.thresholdsDetail")).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button(L10n.text("alerts.notify.test")) {
                Task { await alerts.sendTestNotification(title: L10n.text("notify.test.title"), body: L10n.text("notify.test.body")) }
            }.disabled(alerts.permission != .granted)
        }
    }

    private var statusText: String {
        switch alerts.permission {
        case .granted: L10n.text("alerts.notify.status.granted")
        case .denied: L10n.text("alerts.notify.status.denied")
        case .notRequested: L10n.text("alerts.notify.status.notRequested")
        }
    }

    private func category(_ path: WritableKeyPath<UsageNotificationCategories, Bool>) -> Binding<Bool> {
        Binding(get: { settings.categories[keyPath: path] }, set: { value in alerts.update { $0.categories[keyPath: path] = value } })
    }
}
