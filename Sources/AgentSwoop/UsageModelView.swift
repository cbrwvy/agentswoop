import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Column widths of the usage block. Every window of every profile uses the same columns, so labels,
/// bars, percentages and countdowns line up down the whole menu.
enum UsageColumns {
    static let label: CGFloat = 50
    static let bar: CGFloat = 84
    static let percent: CGFloat = 34
    static let reset: CGFloat = 66
    static let spacing: CGFloat = 6
    static var total: CGFloat { label + bar + percent + reset + spacing * 3 }
}

/// Renders one profile's usage from a presentation model: window, bar, remaining %, reset countdown,
/// with compact freshness and a refresh button on the first line. Depends on nothing but the model,
/// so it is rendered offscreen by scripts/check-usage-ui.sh with synthetic data.
struct UsageModelView: View {
    let model: UsageRowModel
    let now: Date
    let refreshHelp: String
    let refresh: () -> Void
    /// Direct Set Up action for optional monitoring; nil when the provider has nothing to set up.
    var setUp: (() -> Void)? = nil
    @State private var additionalExpanded: Bool

    init(model: UsageRowModel, now: Date, refreshHelp: String, expandAdditional: Bool = false,
         setUp: (() -> Void)? = nil, refresh: @escaping () -> Void) {
        self.model = model; self.now = now; self.refreshHelp = refreshHelp; self.refresh = refresh; self.setUp = setUp
        _additionalExpanded = State(initialValue: expandAdditional)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let general = model.groups.first, !general.windows.isEmpty {
                ForEach(Array(inlineGroups.enumerated()), id: \.element.id) { groupIndex, group in
                    // Providers whose limits are all named groups (Antigravity) show the group name above its
                    // windows; the unnamed general limit (Codex, Claude) has no title line.
                    if let title = group.title {
                        // The first group's title line carries freshness, source and the refresh button.
                        HStack(spacing: 4) {
                            Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                                .help(group.detail ?? title)
                            Spacer(minLength: 4)
                            if groupIndex == 0 { trailingControls }
                        }.padding(.top, groupIndex == 0 ? 0 : 2)
                    }
                    ForEach(Array(group.windows.enumerated()), id: \.element.id) { index, window in
                        HStack(spacing: UsageColumns.spacing) {
                            windowColumns(window)
                            Spacer(minLength: 4)
                            if groupIndex == 0, index == 0, group.title == nil { trailingControls }
                        }
                    }
                }
            } else {
                statusLine
            }
            if !additionalGroups.isEmpty {
                let additional = additionalGroups
                DisclosureGroup(L10n.text("usage.more", additional.count), isExpanded: $additionalExpanded) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(additional, id: \.id) { group in
                            if let title = group.title {
                                Text(title).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(group.detail ?? title)
                                    .padding(.top, 2)
                            }
                            ForEach(group.windows, id: \.id) { windowColumns($0) }
                        }
                    }.padding(.top, 2)
                }.font(.caption2).foregroundStyle(.secondary)
            }
            if model.hasNumbers, let message = model.shortMessage {
                Text(message).font(.caption2).foregroundStyle(model.tone == .problem ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .lineLimit(1).help(model.message ?? message)
            }
            ForEach(Array(model.balanceLines.enumerated()), id: \.offset) { _, balance in
                Text(balance).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail).help(balance)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// True when the first limit carries a provider name (a group), as with Antigravity's shared-quota groups.
    private var namedGroups: Bool { model.groups.first?.title != nil }
    /// Named groups: the first two stay visible, further ones go under "Additional limits". Otherwise only the general limit.
    private var inlineGroups: [UsageRowModel.Group] {
        if namedGroups { return Array(model.groups.prefix(2)) }
        // A single-window general limit with a few one-window pools (Cursor: included, Cursor Models, Other
        // Models) fits on three aligned lines, so the pools stay visible instead of hiding under "Additional".
        if model.groups.count <= 3, model.groups.allSatisfy({ $0.windows.count == 1 }) { return model.groups }
        return Array(model.groups.prefix(1))
    }
    private var additionalGroups: [UsageRowModel.Group] { Array(model.groups.dropFirst(inlineGroups.count)) }

    /// No numbers: one short status, a direct Set Up action when monitoring is optional and off.
    private var statusLine: some View {
        HStack(spacing: UsageColumns.spacing) {
            if let message = model.shortMessage {
                Text(message).font(.caption2)
                    .foregroundStyle(model.tone == .problem ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .lineLimit(1).truncationMode(.tail).help(model.message ?? message)
            }
            if model.needsSetup, let setUp {
                Button(L10n.text(model.setupIsConnection ? "usage.action.connectShort" : "usage.action.setUpShort"), action: setUp)
                    .buttonStyle(.link).font(.caption2)
                    .help(L10n.text(model.setupIsConnection ? "usage.action.connectShortHelp" : "usage.action.setUpShortHelp"))
            }
            Spacer(minLength: 4)
            if model.isRefreshing { ProgressView().controlSize(.mini).accessibilityLabel(L10n.text("usage.reading")) }
            if !model.needsSetup, let source = model.sourceLabel {
                Text(source).font(.caption2).lineLimit(1).fixedSize(horizontal: true, vertical: false).layoutPriority(1)
                    .foregroundStyle(.secondary)
                    .help(model.freshnessText ?? model.sourceHelp ?? source)
            }
            if !model.needsSetup { refreshButton }
        }
    }

    private var trailingControls: some View {
        HStack(spacing: 4) {
            if model.isRefreshing { ProgressView().controlSize(.mini).accessibilityLabel(L10n.text("usage.reading")) }
            if let source = model.sourceLabel {
                if let age = model.shortAge {
                    Text(age).font(.caption2).lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(model.tone == .stale ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        .help(model.freshnessText ?? age)
                    Text("·").font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                Text(source).font(.caption2).lineLimit(1).fixedSize(horizontal: true, vertical: false).layoutPriority(1)
                    .foregroundStyle(.secondary)
                    .help(model.freshnessText ?? model.sourceHelp ?? source)
            } else if let freshness = model.shortFreshness {
                Text(freshness).font(.caption2).lineLimit(1).truncationMode(.tail)
                    .foregroundStyle(model.tone == .stale ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .help(model.freshnessText ?? freshness)
            }
            refreshButton
        }
    }

    private var refreshButton: some View {
        Button(action: refresh) { Image(systemName: "arrow.clockwise").font(.caption2) }
            .buttonStyle(.plain).foregroundStyle(.secondary).help(refreshHelp)
            .accessibilityLabel(L10n.text("usage.refresh")).accessibilityHint(refreshHelp)
    }

    private func tint(for window: UsageRowModel.Window) -> Color {
        if model.tone != .normal || window.resetPassed { return .secondary }
        switch window.level {
        case .healthy: return .green
        case .warning: return .orange
        case .critical: return .red
        case .unknown: return .secondary
        }
    }

    private func isExhausted(_ window: UsageRowModel.Window) -> Bool {
        guard model.tone == .normal, !window.resetPassed, let remaining = window.remainingPercent else { return false }
        return remaining <= 0
    }

    private func percentColor(for window: UsageRowModel.Window) -> Color {
        guard model.tone == .normal, !window.resetPassed else { return .secondary }
        if isExhausted(window) || window.level == .critical { return .red }
        return .primary
    }

    private func windowColumns(_ window: UsageRowModel.Window) -> some View {
        let reset = UsagePresentation.resetText(for: window, now: now)
        let percent = UsagePresentation.percentText(window)
        let exhausted = isExhausted(window)
        return HStack(spacing: UsageColumns.spacing) {
            Text(window.title).font(.caption2).frame(width: UsageColumns.label, alignment: .leading).lineLimit(1).help(window.title)
            // No number (reset passed without a new reading): a flat line, never an empty bar that reads as 0 %.
            Group {
                if let remaining = window.remainingPercent {
                    ProgressView(value: remaining, total: 100).tint(tint(for: window)).controlSize(.mini)
                        .overlay {
                            if exhausted {
                                Capsule().strokeBorder(Color.red.opacity(0.5), lineWidth: 1).frame(height: 5)
                            }
                        }
                } else {
                    Rectangle().fill(Color.secondary.opacity(0.3)).frame(height: 1)
                }
            }.frame(width: UsageColumns.bar).accessibilityHidden(true)
            // Never truncated: the number and the countdown are the point of the row.
            Text(UsagePresentation.percentShort(window)).font(.caption2.monospacedDigit())
                .fontWeight(exhausted ? .semibold : .regular)
                .foregroundStyle(percentColor(for: window))
                .lineLimit(1)
                .frame(width: UsageColumns.percent, alignment: .trailing)
            Text(UsagePresentation.resetShort(for: window, now: now) ?? "—").font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary).lineLimit(1).frame(width: UsageColumns.reset, alignment: .leading)
        }
        .help(reset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(window.title), \(percent). \(reset)")
    }
}
