import Foundation
import CodexSwoopCore

// Menu bar indicator and notification rules (AS-008).
//
// Everything here is pure: it reads snapshots that the refresh coordinator already cached and never
// asks a provider for anything. Missing, stale and reset-passed data is never turned into 0 % or 100 %,
// and nothing here can reach the launch path or switch an account.

/// One quota window of one profile. Identifiers only; never names or account details.
public struct UsageWindowKey: Hashable, Codable, Sendable, Comparable {
    public let provider: ProviderID
    public let profileID: UUID
    public let limitID: String
    public let windowID: String

    public init(provider: ProviderID, profileID: UUID, limitID: String, windowID: String) {
        self.provider = provider; self.profileID = profileID; self.limitID = limitID; self.windowID = windowID
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.provider, lhs.profileID.uuidString, lhs.limitID, lhs.windowID) < (rhs.provider, rhs.profileID.uuidString, rhs.limitID, rhs.windowID)
    }
}

public enum MenuBarIndicatorMode: String, Codable, CaseIterable, Sendable {
    /// The AgentSwoop icon only (default).
    case iconOnly
    /// The icon plus a small marker when any monitored window is low.
    case warningBadge
    /// The icon plus the remaining percentage of one chosen profile window.
    case selectedWindow
    /// The icon plus the lowest remaining percentage among explicitly chosen windows.
    case lowestOfSelected
}

public struct UsageNotificationCategories: Codable, Equatable, Sendable {
    public var warning = true
    public var critical = true
    public var exhausted = true
    public var recovered = true
    public init() {}
}

/// Owner-chosen indicator and notification preferences. Defaults: icon only, notifications off.
public struct UsageAlertSettings: Codable, Equatable, Sendable {
    public var menuBarMode: MenuBarIndicatorMode = .iconOnly
    /// Chosen windows. `selectedWindow` uses the first, `lowestOfSelected` all of them.
    public var selectedWindows: [UsageWindowKey] = []
    public var notificationsEnabled = false
    public var categories = UsageNotificationCategories()
    /// Percent remaining at or below which a window is "low". Same defaults as the menu colours.
    public var warningThreshold: Double = 30
    public var criticalThreshold: Double = 10

    public init() {}

    public static let warningRange: ClosedRange<Double> = 10...90
    public static let criticalRange: ClosedRange<Double> = 1...50

    /// Thresholds forced into a consistent shape: 1 <= critical < warning <= 90.
    public var normalized: UsageAlertSettings {
        var copy = self
        copy.warningThreshold = min(Self.warningRange.upperBound, max(Self.warningRange.lowerBound, warningThreshold.isFinite ? warningThreshold.rounded() : 30))
        let critical = min(Self.criticalRange.upperBound, max(Self.criticalRange.lowerBound, criticalThreshold.isFinite ? criticalThreshold.rounded() : 10))
        copy.criticalThreshold = min(critical, copy.warningThreshold - 1)
        var seen = Set<UsageWindowKey>()
        copy.selectedWindows = selectedWindows.filter { seen.insert($0).inserted }
        return copy
    }
}

/// Persists `UsageAlertSettings` as one JSON value. An unreadable value falls back to the defaults.
public struct UsageAlertSettingsStore: @unchecked Sendable {
    public static let key = "usageAlertSettings"
    private let defaults: UserDefaults
    public init(defaults: UserDefaults) { self.defaults = defaults }

    public func load() -> UsageAlertSettings {
        guard let data = defaults.data(forKey: Self.key), data.count <= 65_536,
              let value = try? JSONDecoder().decode(UsageAlertSettings.self, from: data) else { return UsageAlertSettings() }
        return value.normalized
    }

    public func save(_ settings: UsageAlertSettings) {
        if let data = try? JSONEncoder().encode(settings.normalized) { defaults.set(data, forKey: Self.key) }
    }
}

public enum UsageAlertLevel: Int, Comparable, Sendable {
    case healthy = 0, warning, critical, exhausted
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Level of a remaining percentage under the owner's thresholds. 0 % remaining is exhausted.
    public static func level(remaining: Double, settings: UsageAlertSettings) -> UsageAlertLevel {
        if remaining <= 0 { return .exhausted }
        if remaining <= settings.criticalThreshold { return .critical }
        if remaining <= settings.warningThreshold { return .warning }
        return .healthy
    }
}

// MARK: Observations

/// How much a displayed number can be trusted right now.
public enum UsageObservationQuality: Sendable, Equatable {
    /// Last read succeeded, within the provider's freshness window, window not past its reset.
    case fresh
    /// A last-known value: older than the freshness window, or the latest attempt failed.
    case stale
}

/// One window with a usable number. A window whose reset time has passed without a newer
/// measurement has no observation at all: the old number no longer applies.
public struct UsageObservation: Equatable, Sendable {
    public let key: UsageWindowKey
    public let remaining: Double
    public let quality: UsageObservationQuality
    public let measuredAt: Date
    public let resetsAt: Date?
    public let attribution: UsageAttribution
    public let limitName: String?
    public let windowMinutes: Int?
}

public enum UsageObservations {
    public static func collect(_ snapshots: [UsageSubject: UsageSnapshot], now: Date) -> [UsageObservation] {
        var result: [UsageObservation] = []
        for (subject, snapshot) in snapshots {
            guard snapshot.hasDisplayableMeasurement, let measurement = snapshot.measurement else { continue }
            let fresh = snapshot.availability == .available && measurement.age(at: now) <= measurement.staleAfter
            for limit in measurement.limits {
                for window in limit.windows where !window.isResetPassed(at: now) {
                    result.append(UsageObservation(
                        key: UsageWindowKey(provider: subject.provider, profileID: subject.profileID, limitID: limit.id, windowID: window.id),
                        remaining: window.remainingPercent, quality: fresh ? .fresh : .stale,
                        measuredAt: window.measuredAt, resetsAt: window.resetsAt, attribution: measurement.attribution,
                        limitName: limit.name, windowMinutes: window.durationMinutes))
                }
            }
        }
        return result.sorted { $0.key < $1.key }
    }
}

/// A window a profile exposes, for the Settings pickers. Needs no measurement to be valid.
public struct UsageWindowChoice: Equatable, Sendable, Identifiable {
    public let key: UsageWindowKey
    public let limitName: String?
    public let windowMinutes: Int?
    public var id: UsageWindowKey { key }
}

public enum UsageWindowChoices {
    public static func collect(_ snapshots: [UsageSubject: UsageSnapshot]) -> [UsageWindowChoice] {
        var result: [UsageWindowChoice] = []
        for (subject, snapshot) in snapshots {
            guard snapshot.hasDisplayableMeasurement, let measurement = snapshot.measurement else { continue }
            for limit in measurement.limits {
                for window in limit.windows {
                    result.append(UsageWindowChoice(
                        key: UsageWindowKey(provider: subject.provider, profileID: subject.profileID, limitID: limit.id, windowID: window.id),
                        limitName: limit.name, windowMinutes: window.durationMinutes))
                }
            }
        }
        return result.sorted { $0.key < $1.key }
    }
}

// MARK: Menu bar indicator

public struct MenuBarIndicator: Equatable, Sendable {
    public enum Style: Sendable, Equatable {
        /// Nothing next to the icon.
        case none
        /// A coloured marker.
        case badge
        /// A percentage.
        case percent
        /// A selected window has no usable number: shown as a dash, never as 0 or 100.
        case unavailable
    }

    public var style: Style = .none
    /// Text beside the icon: "42%", "42%*", "—", "●" or "○".
    public var text: String?
    public var level: UsageLevel = .unknown
    /// Showing a last-known value (never a current one).
    public var isStale = false
    public var tooltip = ""
    public var accessibilityLabel = ""
}

public enum MenuBarIndicatorModel {
    /// Builds the indicator from cached snapshots. `describe` names a window for the tooltip.
    public static func indicator(settings rawSettings: UsageAlertSettings, snapshots: [UsageSubject: UsageSnapshot],
                                 now: Date, describe: (UsageWindowKey, String?, Int?) -> String) -> MenuBarIndicator {
        let settings = rawSettings.normalized
        switch settings.menuBarMode {
        case .iconOnly:
            return MenuBarIndicator()
        case .warningBadge:
            return badge(settings: settings, observations: UsageObservations.collect(snapshots, now: now), describe: describe)
        case .selectedWindow:
            guard let key = settings.selectedWindows.first else { return unavailable(L10n.text("menubar.tooltip.none")) }
            return percent(settings: settings, keys: [key], observations: UsageObservations.collect(snapshots, now: now), describe: describe)
        case .lowestOfSelected:
            guard !settings.selectedWindows.isEmpty else { return unavailable(L10n.text("menubar.tooltip.none")) }
            return percent(settings: settings, keys: settings.selectedWindows, observations: UsageObservations.collect(snapshots, now: now), describe: describe)
        }
    }

    private static func unavailable(_ tooltip: String) -> MenuBarIndicator {
        var value = MenuBarIndicator()
        value.style = .unavailable; value.text = "—"; value.tooltip = tooltip; value.accessibilityLabel = tooltip
        return value
    }

    private static func level(_ remaining: Double, _ settings: UsageAlertSettings) -> UsageLevel {
        switch UsageAlertLevel.level(remaining: remaining, settings: settings) {
        case .healthy: .healthy
        case .warning: .warning
        case .critical, .exhausted: .critical
        }
    }

    private static func badge(settings: UsageAlertSettings, observations: [UsageObservation],
                              describe: (UsageWindowKey, String?, Int?) -> String) -> MenuBarIndicator {
        let low = observations.filter { UsageAlertLevel.level(remaining: $0.remaining, settings: settings) != .healthy }
        let freshLow = low.filter { $0.quality == .fresh }
        var value = MenuBarIndicator()
        if let worst = freshLow.min(by: { $0.remaining < $1.remaining }) {
            value.style = .badge; value.text = "●"; value.level = level(worst.remaining, settings)
            let line = describe(worst.key, worst.limitName, worst.windowMinutes) + ": " + L10n.text("usage.percentLeft", Int(worst.remaining.rounded(.down)))
            value.tooltip = L10n.text("menubar.tooltip.low", freshLow.count) + "\n" + line
            value.accessibilityLabel = value.tooltip
        } else if let worst = low.min(by: { $0.remaining < $1.remaining }) {
            // Only last-known values are low: say so, and do not colour it like a current warning.
            value.style = .badge; value.text = "○"; value.isStale = true
            let line = describe(worst.key, worst.limitName, worst.windowMinutes) + ": " + L10n.text("usage.percentLeft", Int(worst.remaining.rounded(.down)))
            value.tooltip = L10n.text("menubar.tooltip.lowStale") + "\n" + line
            value.accessibilityLabel = value.tooltip
        }
        return value
    }

    private static func percent(settings: UsageAlertSettings, keys: [UsageWindowKey], observations: [UsageObservation],
                                describe: (UsageWindowKey, String?, Int?) -> String) -> MenuBarIndicator {
        let chosen = observations.filter { keys.contains($0.key) }
        let fresh = chosen.filter { $0.quality == .fresh }
        let usable = fresh.isEmpty ? chosen : fresh
        guard let lowest = usable.min(by: { $0.remaining < $1.remaining }) else {
            return unavailable(L10n.text("menubar.tooltip.noData"))
        }
        let isStale = fresh.isEmpty
        // Selected windows that do not contribute a fresh number (stale, reset passed or no data).
        let partial = !isStale && fresh.count < keys.count
        var value = MenuBarIndicator()
        value.style = .percent
        value.isStale = isStale
        value.level = isStale ? .unknown : level(lowest.remaining, settings)
        let number = L10n.text("usage.percent.short", Int(lowest.remaining.rounded(.down)))
        value.text = (isStale ? "~" : "") + number + (partial ? "*" : "")
        var lines = [describe(lowest.key, lowest.limitName, lowest.windowMinutes) + ": " + L10n.text("usage.percentLeft", Int(lowest.remaining.rounded(.down)))]
        if isStale { lines.append(L10n.text("menubar.tooltip.stale")) }
        if partial { lines.append(L10n.text("menubar.tooltip.partial", keys.count - fresh.count)) }
        if lowest.attribution == .antigravityCLI { lines.append(L10n.text("usage.source.antigravityCLI.help")) }
        value.tooltip = lines.joined(separator: "\n")
        value.accessibilityLabel = value.tooltip
        return value
    }
}

// MARK: Notification engine

public enum UsageAlertKind: Int, Sendable, Equatable, Comparable {
    case recovered = 0, warning, critical, exhausted
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct UsageAlertEvent: Equatable, Sendable {
    public let key: UsageWindowKey
    public let kind: UsageAlertKind
    public let remainingPercent: Int
    public let limitName: String?
    public let windowMinutes: Int?
    public let resetsAt: Date?
    public let viaAntigravityCLI: Bool

    /// Stable per window: a later notification for the same window replaces the earlier one in Notification Center.
    public var identifier: String { "usage-\(key.provider.rawValue)-\(key.profileID.uuidString)-\(key.limitID)-\(key.windowID)" }
}

public enum UsageAlertDelivery: Equatable, Sendable {
    case event(UsageAlertEvent)
    /// Several changes at once (startup, wake): one line instead of a burst.
    case summary(count: Int)
}

/// Decides which notifications to send. A value type driven only by cached measurements.
///
///  - The first observation of a window only sets a baseline: starting the app never notifies.
///  - A notification needs a *new* measurement (newer `measuredAt`) that is fresh (not stale, window not past its reset).
///  - It fires when the level gets worse (crossing a threshold). A value that stays below a threshold is silent.
///  - "Recovered" needs a new fresh measurement that is healthy after a critical or exhausted one. The passing of a
///    reset time alone never produces it.
///  - A level is left only with a small margin (hysteresis), so numbers that wobble around a threshold do not repeat.
///  - Events detected right after a wake are held and sent together; more than `maximumIndividual` become a summary.
public struct UsageAlertEngine: Sendable {
    public static let hysteresis: Double = 2
    public static let maximumIndividual = 2
    public static let wakeHold: TimeInterval = 45

    /// `peak` is the worst level since the window was last healthy: a recovery is announced only after a critical or exhausted one.
    private struct State: Sendable { var level: UsageAlertLevel; var measuredAt: Date; var peak: UsageAlertLevel }
    private var states: [UsageWindowKey: State] = [:]
    private var pending: [UsageWindowKey: UsageAlertEvent] = [:]
    private var holdUntil: Date?

    public init() {}

    public var trackedWindows: Int { states.count }

    /// Call when the Mac wakes: events found in the next `wakeHold` seconds are sent together afterwards.
    public mutating func noteWake(at now: Date) { holdUntil = now.addingTimeInterval(Self.wakeHold) }

    /// Time at which held events become due, if any are held.
    public var pendingDue: Date? { pending.isEmpty ? nil : holdUntil }

    /// Pass all current observations, not just changes. A missing or stale window cannot
    /// authorize a held notification, but its history is still needed to confirm recovery.
    public mutating func evaluate(_ observations: [UsageObservation], settings rawSettings: UsageAlertSettings, now: Date) -> [UsageAlertDelivery] {
        let settings = rawSettings.normalized
        var found: [UsageWindowKey: UsageAlertEvent] = [:]
        for observation in observations where observation.quality == .fresh {
            let remaining = observation.remaining
            guard let known = states[observation.key] else {
                let raw = UsageAlertLevel.level(remaining: remaining, settings: settings)
                states[observation.key] = State(level: raw, measuredAt: observation.measuredAt, peak: raw)
                continue
            }
            guard observation.measuredAt >= known.measuredAt else { continue }
            // Rebuild the queue from live readings. Keep the crossing, not an obsolete
            // percentage or reset time. A new crossing below replaces the old one by key.
            if let held = pending[observation.key], stillApplies(held.kind, remaining: remaining, settings: settings) {
                found[observation.key] = event(held.kind, for: observation)
            }
            guard observation.measuredAt > known.measuredAt else { continue }
            let raw = UsageAlertLevel.level(remaining: remaining, settings: settings)
            var level = raw
            if raw < known.level {
                // Leaving a level needs a margin above its threshold.
                var padded = settings
                padded.warningThreshold += Self.hysteresis; padded.criticalThreshold += Self.hysteresis
                let relaxed = observation.remaining > Self.hysteresis ? UsageAlertLevel.level(remaining: observation.remaining, settings: padded) : .exhausted
                level = max(raw, min(known.level, relaxed))
            }
            let peak = max(known.peak, level)
            states[observation.key] = State(level: level, measuredAt: observation.measuredAt, peak: level == .healthy ? .healthy : peak)
            if let kind = crossing(from: known.level, to: level, peak: peak, categories: settings.categories) {
                found[observation.key] = event(kind, for: observation)
            }
        }
        guard settings.notificationsEnabled else { pending = [:]; return [] }
        if let hold = holdUntil, now < hold {
            pending = found
            return []
        }
        holdUntil = nil
        pending = [:]
        return Self.coalesce(Array(found.values))
    }

    private func stillApplies(_ kind: UsageAlertKind, remaining: Double, settings: UsageAlertSettings) -> Bool {
        let level = UsageAlertLevel.level(remaining: remaining, settings: settings)
        switch kind {
        case .recovered: return settings.categories.recovered && level == .healthy
        case .warning: return settings.categories.warning && level >= .warning
        case .critical: return settings.categories.critical && level >= .critical
        case .exhausted: return settings.categories.exhausted && level == .exhausted
        }
    }

    private func event(_ kind: UsageAlertKind, for observation: UsageObservation) -> UsageAlertEvent {
        UsageAlertEvent(key: observation.key, kind: kind, remainingPercent: Int(observation.remaining.rounded(.down)),
                        limitName: observation.limitName, windowMinutes: observation.windowMinutes,
                        resetsAt: observation.resetsAt, viaAntigravityCLI: observation.attribution == .antigravityCLI)
    }

    private func crossing(from old: UsageAlertLevel, to new: UsageAlertLevel,
                          peak: UsageAlertLevel, categories: UsageNotificationCategories) -> UsageAlertKind? {
        if new > old {
            // The highest crossed level whose category is on; a skipped level is not announced separately.
            var level = new
            while level > old {
                switch level {
                case .exhausted where categories.exhausted: return .exhausted
                case .critical where categories.critical: return .critical
                case .warning where categories.warning: return .warning
                default: break
                }
                level = UsageAlertLevel(rawValue: level.rawValue - 1) ?? .healthy
            }
            return nil
        }
        if new == .healthy, peak >= .critical, categories.recovered { return .recovered }
        return nil
    }

    static func coalesce(_ events: [UsageAlertEvent]) -> [UsageAlertDelivery] {
        let ordered = events.sorted { ($0.kind, $1.key) > ($1.kind, $0.key) }
        guard ordered.count > maximumIndividual + 1 else { return ordered.map { .event($0) } }
        return ordered.prefix(maximumIndividual).map { .event($0) } + [.summary(count: ordered.count - maximumIndividual)]
    }
}

// MARK: Notification text

public struct UsageNotificationContent: Equatable, Sendable {
    public let identifier: String
    public let title: String
    public let body: String
}

public enum UsageNotificationText {
    /// Provider, profile and window; never an account email, path, token or diagnostic detail.
    public static func content(for delivery: UsageAlertDelivery, providerName: (ProviderID) -> String,
                               profileName: (UsageWindowKey) -> String, now: Date) -> UsageNotificationContent {
        switch delivery {
        case let .summary(count):
            return UsageNotificationContent(identifier: "usage-summary", title: L10n.text("notify.summary.title"), body: L10n.plural("notify.summary.body", count: count))
        case let .event(event):
            let provider = providerName(event.key.provider)
            let source = event.viaAntigravityCLI ? provider + " (" + L10n.text("usage.source.antigravityCLI.short") + ")" : provider
            let window = windowName(event)
            let key: String
            switch event.kind {
            case .warning: key = "notify.warning.body"
            case .critical: key = "notify.critical.body"
            case .exhausted: key = "notify.exhausted.body"
            case .recovered: key = "notify.recovered.body"
            }
            var body = L10n.text(key, window, event.remainingPercent)
            if event.kind != .recovered, let reset = event.resetsAt, reset > now {
                body += " " + L10n.text("usage.resetsIn", UsagePresentation.countdown(reset.timeIntervalSince(now)))
            }
            if event.viaAntigravityCLI { body += " " + L10n.text("notify.cliNote") }
            return UsageNotificationContent(identifier: event.identifier, title: source + " · " + profileName(event.key), body: body)
        }
    }

    public static func windowName(_ event: UsageAlertEvent) -> String {
        let title = UsagePresentation.windowTitle(id: event.key.windowID, minutes: event.windowMinutes)
        guard let name = event.limitName, !name.isEmpty else { return title }
        return name + " " + title
    }
}

// MARK: Delivery boundary

public enum UsageNotificationPermission: Equatable, Sendable {
    case notRequested, granted, denied
}

/// The app implements this with the system notification center. Tests use a fake, so no test ever
/// shows a notification or asks for permission.
public protocol UsageNotificationDelivering: Sendable {
    func currentPermission() async -> UsageNotificationPermission
    /// Shows the system permission prompt. Called only after the owner chose to enable notifications.
    func requestPermission() async -> UsageNotificationPermission
    func deliver(_ content: UsageNotificationContent) async
}
