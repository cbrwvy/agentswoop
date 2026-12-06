import Foundation
import CodexSwoopCore

// Pure presentation rules for usage: what is shown, with which wording and level. No UI types, so the
// rules (thresholds, "reset passed is not 100%", messages) are unit-tested and identical in every view.

public struct UsageRowModel: Equatable, Sendable {
    public struct Window: Equatable, Sendable {
        public let id: String
        public let title: String
        /// nil when the window's reset passed without fresh data: the old number no longer applies.
        public let remainingPercent: Double?
        public let level: UsageLevel
        public let resetsAt: Date?
        public let resetPassed: Bool
    }
    public struct Group: Equatable, Sendable {
        public let id: String
        /// nil for the general limit.
        public let title: String?
        public let windows: [Window]
        /// Tooltip of the group title, for example which models share the limit.
        public let detail: String?
    }
    public enum Tone: Equatable, Sendable { case normal, stale, problem }

    public var groups: [Group] = []
    public var plan: String?
    public var balanceText: String?
    /// All separate monetary lines (for example additional monthly usage and credit balance).
    public var balanceLines: [String] = []
    /// One line about freshness ("Updated 3 min ago", "Stale …") when numbers are shown.
    public var freshnessText: String?
    /// Compact freshness for the menu ("3 min ago", "Stale · 2 h ago"); `freshnessText` stays the tooltip.
    public var shortFreshness: String?
    /// Compact freshness without the trailing source label, so views can keep `sourceLabel` untruncated.
    public var shortAge: String?
    /// Explanation when there are no numbers or they need attention. Full text: tooltips and settings.
    public var message: String?
    /// Short form of `message` for the menu row ("Not set up", "Unavailable · timed out").
    public var shortMessage: String?
    /// True when monitoring is optional and not configured, so the row can offer a direct Set Up action.
    public var needsSetup = false
    /// The setup action connects a dashboard account (Cursor, claude.ai) instead of configuring Claude Code.
    public var setupIsConnection = false
    public var tone = Tone.normal
    /// Set when the numbers come from the Antigravity CLI and are not verified as the Desktop account's.
    public var sourceLabel: String?
    public var sourceHelp: String?
    public var isRefreshing = false
    public var lastUpdated: Date?

    public var hasNumbers: Bool { groups.contains { !$0.windows.isEmpty } }
    /// Rough number of text lines, used to size menu sections.
    public var lineCount: Int {
        groups.reduce(0) { $0 + $1.windows.count + ($1.title == nil ? 0 : 1) } + (freshnessText == nil ? 0 : 1)
            + (message == nil ? 0 : 1) + balanceLines.count
    }
}

public enum UsagePresentation {
    /// nil means "show nothing": the provider switch is off, or nothing has been attempted yet.
    public static func model(for snapshot: UsageSnapshot?, now: Date) -> UsageRowModel? {
        guard let snapshot else { return nil }
        var model = UsageRowModel()
        model.isRefreshing = snapshot.isRefreshing
        model.lastUpdated = snapshot.lastSuccess
        if snapshot.availability == .disabled { return nil }

        if snapshot.hasDisplayableMeasurement, let measurement = snapshot.measurement {
            model.plan = measurement.plan.map { Self.planTitle($0) }
            model.balanceLines = measurement.allBalances.compactMap(balanceText)
            model.balanceText = model.balanceLines.first
            model.groups = measurement.limits.enumerated().map { index, limit in
                UsageRowModel.Group(id: limit.id, title: limit.name ?? (index == 0 ? nil : limit.id),
                                    windows: limit.windows.map { window(for: $0, at: now) }, detail: limit.detail)
            }
            let measuredAt = snapshot.lastSuccess ?? measurement.measuredAt
            switch snapshot.freshness(at: now) {
            case .fresh:
                model.freshnessText = updatedText(measuredAt, now: now)
                model.shortAge = age(now.timeIntervalSince(measuredAt))
                model.shortFreshness = model.shortAge
            case .stale:
                model.freshnessText = staleText(measuredAt, now: now); model.tone = .stale
                model.shortAge = L10n.text("usage.stale.short", age(now.timeIntervalSince(measuredAt)))
                model.shortFreshness = model.shortAge
            case .resetPassed:
                model.freshnessText = L10n.text("usage.resetPassed"); model.tone = .stale
                model.shortAge = L10n.text("usage.resetPassed.short")
                model.shortFreshness = model.shortAge
            case .none: break
            }
            if case let .webDashboard(service) = measurement.attribution {
                model.sourceLabel = service.sourceName
                if let label = measurement.accountLabel, !label.isEmpty {
                    model.sourceHelp = L10n.text("usage.source.webAccount.help", service.sourceName, label)
                } else {
                    model.sourceHelp = L10n.text("usage.source.web.help", service.sourceName)
                }
                model.shortFreshness = [model.shortAge, model.sourceLabel].compactMap { $0 }.joined(separator: " · ")
                model.freshnessText = [model.freshnessText, model.sourceHelp].compactMap { $0 }.joined(separator: " ")
            }
            if measurement.attribution == .antigravityCLI {
                model.sourceLabel = L10n.text("usage.source.antigravityCLI.short")
                model.sourceHelp = L10n.text("usage.source.antigravityCLI.help")
                model.shortFreshness = [model.shortAge, model.sourceLabel].compactMap { $0 }.joined(separator: " · ")
                model.freshnessText = [model.freshnessText, model.sourceHelp].compactMap { $0 }.joined(separator: " ")
            }
            if measurement.usageAllowed == false {
                model.message = L10n.text("usage.notAllowed"); model.shortMessage = L10n.text("usage.notAllowed.short"); model.tone = .problem
            }
            // A failed attempt after a good one: keep the numbers, say why they may be old.
            if let failure = failureMessage(snapshot.availability, now: now, source: snapshot.source) {
                model.message = failure; model.shortMessage = shortFailureMessage(snapshot.availability, now: now, source: snapshot.source)
                if model.tone == .normal { model.tone = .stale }
            }
            return model
        }
        if snapshot.hasDisplayableMetadata, let measurement = snapshot.measurement {
            model.plan = measurement.plan.map { Self.planTitle($0) }
            model.balanceLines = measurement.allBalances.compactMap(balanceText)
            model.balanceText = model.balanceLines.first
            let measuredAt = snapshot.lastSuccess ?? measurement.measuredAt
            let isStale = measurement.age(at: now) > measurement.staleAfter
            if isStale {
                model.freshnessText = staleText(measuredAt, now: now)
                model.shortAge = L10n.text("usage.stale.short", age(now.timeIntervalSince(measuredAt)))
                model.tone = .stale
            } else {
                model.freshnessText = updatedText(measuredAt, now: now)
                model.shortAge = age(now.timeIntervalSince(measuredAt))
            }
            model.shortFreshness = model.shortAge
            if case let .webDashboard(service) = measurement.attribution {
                model.sourceLabel = service.sourceName
                if let label = measurement.accountLabel, !label.isEmpty {
                    model.sourceHelp = L10n.text("usage.source.webAccount.help", service.sourceName, label)
                } else {
                    model.sourceHelp = L10n.text("usage.source.web.help", service.sourceName)
                }
                model.shortFreshness = [model.shortAge, model.sourceLabel].compactMap { $0 }.joined(separator: " · ")
                model.freshnessText = [model.freshnessText, model.sourceHelp].compactMap { $0 }.joined(separator: " ")
            }
            if model.balanceLines.isEmpty {
                if let plan = model.plan {
                    model.shortMessage = L10n.text("usage.short.planUsageUnavailable", plan)
                    model.message = L10n.text("usage.state.planUsageUnavailable", plan)
                } else {
                    model.shortMessage = L10n.text("usage.short.usageDetailsUnavailable")
                    model.message = L10n.text("usage.state.usageDetailsUnavailable")
                }
            }
            if let failure = failureMessage(snapshot.availability, now: now, source: snapshot.source) {
                model.message = failure; model.shortMessage = shortFailureMessage(snapshot.availability, now: now, source: snapshot.source)
                if model.tone == .normal { model.tone = .stale }
            }
            return model
        }
        model.message = failureMessage(snapshot.availability, now: now, source: snapshot.source)
        model.shortMessage = shortFailureMessage(snapshot.availability, now: now, source: snapshot.source)
        if model.message == nil, snapshot.isRefreshing {
            model.message = L10n.text("usage.reading"); model.shortMessage = L10n.text("usage.reading.short")
        }
        if case .notConfigured = snapshot.availability { model.needsSetup = true }
        if case .notConnected = snapshot.availability { model.needsSetup = true; model.setupIsConnection = true; model.tone = .normal }
        if model.needsSetup, case .notConnected = snapshot.availability { return model }
        model.tone = .problem
        if case .pending = snapshot.availability { model.tone = .normal }
        if case .notConfigured = snapshot.availability { model.tone = .normal }
        if case .awaitingData = snapshot.availability { model.tone = .normal }
        return model.message == nil ? nil : model
    }

    public static func window(for window: QuotaWindow, at now: Date) -> UsageRowModel.Window {
        let passed = window.isResetPassed(at: now)
        let remaining: Double? = passed ? nil : window.remainingPercent
        return UsageRowModel.Window(id: window.id, title: windowTitle(id: window.id, minutes: window.durationMinutes),
                                    remainingPercent: remaining, level: UsageLevel.level(remaining: remaining),
                                    resetsAt: window.resetsAt, resetPassed: passed)
    }

    // MARK: Wording

    public static func windowTitle(id: String, minutes: Int?) -> String {
        if let minutes {
            if minutes == 10_080 { return L10n.text("usage.window.week") }
            if minutes % 1_440 == 0 { return L10n.text("usage.window.days", minutes / 1_440) }
            if minutes % 60 == 0 { return L10n.text("usage.window.hours", minutes / 60) }
            return L10n.text("usage.window.minutes", minutes)
        }
        switch id {
        case "five_hour": return L10n.text("usage.window.hours", 5)
        case "seven_day", "weekly_included": return L10n.text("usage.window.week")
        case "monthly_cycle", "monthly": return L10n.text("usage.window.month")
        case "billing_cycle": return L10n.text("usage.window.cycle")
        default:
            let words = id.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            return String(words.prefix(24))
        }
    }

    /// "2d 4h", "2h 13m", "45m", "<1m". Rounds down so the countdown never promises more time than there is.
    public static func countdown(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        let days = total / 86_400, hours = (total % 86_400) / 3_600, minutes = (total % 3_600) / 60
        if days > 0 { return L10n.text("usage.countdown.dh", days, hours) }
        if hours > 0 { return L10n.text("usage.countdown.hm", hours, minutes) }
        if minutes > 0 { return L10n.text("usage.countdown.m", minutes) }
        return L10n.text("usage.countdown.lessThanMinute")
    }

    public static func resetText(for window: UsageRowModel.Window, now: Date) -> String {
        if window.resetPassed { return L10n.text("usage.window.resetPassed") }
        guard let resetsAt = window.resetsAt, resetsAt > now else { return L10n.text("usage.noReset") }
        return L10n.text("usage.resetsIn", countdown(resetsAt.timeIntervalSince(now)))
    }

    /// "72%" for the aligned menu column; the full wording stays in `percentText` (accessibility, tooltips).
    public static func percentShort(_ window: UsageRowModel.Window) -> String {
        guard let remaining = window.remainingPercent else { return "—" }
        return L10n.text("usage.percent.short", Int(remaining.rounded(.down)))
    }

    /// "2h 13m" for the aligned menu column; nil when there is no usable future reset time.
    public static func resetShort(for window: UsageRowModel.Window, now: Date) -> String? {
        guard !window.resetPassed, let resetsAt = window.resetsAt, resetsAt > now else { return nil }
        return countdown(resetsAt.timeIntervalSince(now))
    }

    public static func percentText(_ window: UsageRowModel.Window) -> String {
        guard let remaining = window.remainingPercent else { return "—" }
        return L10n.text("usage.percentLeft", Int(remaining.rounded(.down)))
    }

    public static func age(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval))
        if seconds < 60 { return L10n.text("usage.age.now") }
        if seconds < 3_600 { return L10n.text("usage.age.minutes", seconds / 60) }
        if seconds < 86_400 { return L10n.text("usage.age.hours", seconds / 3_600) }
        return L10n.text("usage.age.days", seconds / 86_400)
    }

    static func updatedText(_ date: Date, now: Date) -> String { L10n.text("usage.updated", age(now.timeIntervalSince(date))) }
    static func staleText(_ date: Date, now: Date) -> String { L10n.text("usage.stale", age(now.timeIntervalSince(date))) }

    public static func planTitle(_ plan: String) -> String {
        let lower = plan.lowercased()
        let stripped = lower.hasPrefix("unified_") ? String(lower.dropFirst("unified_".count)) : lower
        switch stripped {
        case "pro_plus": return "Pro+"
        case "pro_student": return "Pro"
        case "free_trial": return "Trial"
        default:
            let cleaned = stripped.replacingOccurrences(of: "_", with: " ")
            guard let first = cleaned.first else { return plan }
            return String(first).uppercased() + cleaned.dropFirst()
        }
    }

    static func balanceText(_ balance: UsageBalance) -> String? {
        if let label = balance.label {
            if balance.unlimited { return L10n.text("usage.balance.unlimited", label) }
            return balance.text.map { L10n.text("usage.balance.labelled", label, $0) }
        }
        if balance.unlimited { return L10n.text("usage.credits.unlimited") }
        return balance.text.map { L10n.text("usage.credits", $0) }
    }

    /// Wording for every state that is not a plain success.
    public static func failureMessage(_ availability: UsageAvailability, now: Date, source: UsageSource? = nil) -> String? {
        switch availability {
        case .disabled, .available, .pending: return nil
        case .notConfigured: return L10n.text("usage.state.notConfigured")
        case .notConnected: return L10n.text("usage.state.notConnected")
        case .awaitingData: return L10n.text("usage.state.awaitingData")
        case .authenticationRequired:
            let isWeb = source == .cursorWeb || source == .claudeStatusLine
            return L10n.text(isWeb ? "usage.state.webSignedOut" : "usage.state.authRequired")
        case let .rateLimited(until):
            guard let until, until > now else { return L10n.text("usage.state.rateLimited") }
            return L10n.text("usage.state.rateLimitedUntil", countdown(until.timeIntervalSince(now)))
        case let .unverified(reason):
            switch reason {
            case .accountNotAttributable: return L10n.text("usage.state.unverified")
            case .sameAccountAsAnotherProfile: return L10n.text("usage.state.sameAccount")
            case .wrongSession: return L10n.text("usage.state.wrongSession")
            case .folderChanged: return L10n.text("usage.state.folderChanged")
            }
        case let .unavailable(reason):
            switch reason {
            case .applicationMissing, .executableMissing: return L10n.text(source == .antigravityCLI ? "usage.state.noExecutable.agy" : "usage.state.noExecutable")
            case .commandUnsupported: return L10n.text("usage.state.commandUnsupported")
            case .startFailed: return L10n.text(source == .antigravityCLI ? "usage.state.startFailed.agy" : "usage.state.startFailed")
            case .timeout: return L10n.text("usage.state.timeout")
            case .protocolError, .invalidResponse, .noData, .serverError: return L10n.text("usage.state.noData")
            case .unsupportedAccountType: return L10n.text("usage.state.unsupportedAccount")
            case .usageDetailsUnavailable: return L10n.text("usage.state.usageDetailsUnavailable")
            case .cacheCorrupted, .cacheUnreadable: return L10n.text("usage.state.cacheProblem")
            case .environmentInvalid: return L10n.text("usage.state.environment")
            }
        }
    }

    /// Compact wording for the menu. Same states as `failureMessage`; the full sentence is the tooltip.
    public static func shortFailureMessage(_ availability: UsageAvailability, now: Date, source: UsageSource? = nil) -> String? {
        switch availability {
        case .disabled, .available, .pending: return nil
        case .notConfigured: return L10n.text("usage.short.notConfigured")
        case .notConnected: return L10n.text("usage.short.notConnected")
        case .awaitingData: return L10n.text("usage.short.awaitingData")
        case .authenticationRequired:
            let isWeb = source == .cursorWeb || source == .claudeStatusLine
            return L10n.text(isWeb ? "usage.short.webSignedOut" : "usage.short.authRequired")
        case let .rateLimited(until):
            guard let until, until > now else { return L10n.text("usage.short.rateLimited") }
            return L10n.text("usage.short.rateLimitedUntil", countdown(until.timeIntervalSince(now)))
        case let .unverified(reason):
            switch reason {
            case .accountNotAttributable: return L10n.text("usage.short.unverified")
            case .sameAccountAsAnotherProfile: return L10n.text("usage.short.sameAccount")
            case .wrongSession: return L10n.text("usage.short.wrongSession")
            case .folderChanged: return L10n.text("usage.short.folderChanged")
            }
        case let .unavailable(reason):
            switch reason {
            case .applicationMissing, .executableMissing: return L10n.text(source == .antigravityCLI ? "usage.short.noExecutable.agy" : "usage.short.noExecutable")
            case .commandUnsupported: return L10n.text("usage.short.commandUnsupported")
            case .startFailed: return L10n.text("usage.short.startFailed")
            case .timeout: return L10n.text("usage.short.timeout")
            case .protocolError, .invalidResponse, .noData, .serverError: return L10n.text("usage.short.noData")
            case .unsupportedAccountType: return L10n.text("usage.short.unsupportedAccount")
            case .usageDetailsUnavailable: return L10n.text("usage.short.usageDetailsUnavailable")
            case .cacheCorrupted, .cacheUnreadable: return L10n.text("usage.short.cacheProblem")
            case .environmentInvalid: return L10n.text("usage.short.environment")
            }
        }
    }

    /// Secret-free diagnostic lines for one subject (state names and counts only; no paths, ids or numbers).
    public static func diagnosticLines(_ snapshot: UsageSnapshot, now: Date) -> [String] {
        var lines = ["source=\(snapshot.source.rawValue) attribution=\(attributionName(snapshot.measurement?.attribution)) state=\(stateName(snapshot.availability)) freshness=\(freshnessName(snapshot.freshness(at: now)))"]
        lines.append("failures=\(snapshot.consecutiveFailures) windows=\(snapshot.measurement?.windows.count ?? 0) refreshing=\(snapshot.isRefreshing)")
        if let attempt = snapshot.lastAttempt { lines.append("lastAttempt=\(Int(now.timeIntervalSince(attempt)))s ago") }
        if let success = snapshot.lastSuccess { lines.append("lastSuccess=\(Int(now.timeIntervalSince(success)))s ago") }
        lines.append(contentsOf: snapshot.diagnostics.map { "note: \($0)" })
        return lines
    }

    static func stateName(_ availability: UsageAvailability) -> String {
        switch availability {
        case .disabled: "disabled"
        case .pending: "pending"
        case .available: "available"
        case .notConfigured: "notConfigured"
        case .notConnected: "notConnected"
        case .awaitingData: "awaitingData"
        case .authenticationRequired: "authenticationRequired"
        case let .unverified(reason): "unverified.\(reason.rawValue)"
        case let .unavailable(reason): "unavailable.\(reason.rawValue)"
        case .rateLimited: "rateLimited"
        }
    }

    static func attributionName(_ attribution: UsageAttribution?) -> String {
        switch attribution {
        case .account: "account"
        case .antigravityCLI: "antigravityCLI-desktopAccountNotVerified"
        case let .webDashboard(service): "webDashboard-\(service.rawValue)-linkedByOwner"
        case nil: "none"
        }
    }

    static func freshnessName(_ freshness: UsageFreshness) -> String {
        switch freshness { case .fresh: "fresh"; case .stale: "stale"; case .resetPassed: "resetPassed"; case .none: "none" }
    }
}
