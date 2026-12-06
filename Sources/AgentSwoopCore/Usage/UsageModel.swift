import Foundation

// Usage monitoring model (AS-004).
//
// One snapshot per provider *and* profile. Nothing here assumes a fixed number of windows, and a
// measurement is only ever attached to the subject it was attributed to. Names deliberately differ
// from the dormant Codex engine types (`UsageWindow`, `UsageStatus`, …) so both modules can be
// imported together.

/// One monitored profile of one provider. Profile identifiers are UUIDs, never names.
public struct UsageSubject: Hashable, Sendable {
    public let provider: ProviderID
    public let profileID: UUID
    public init(provider: ProviderID, profileID: UUID) { self.provider = provider; self.profileID = profileID }
}

public enum UsageSource: String, Sendable {
    /// `codex app-server` JSON-RPC `account/rateLimits/read`, run against the profile's own CODEX_HOME.
    case codexAppServer
    /// Claude Code's official statusLine `rate_limits` input, captured into a per-profile cache.
    case claudeStatusLine
    /// `agy usage --json`: the Antigravity command-line tool's own quota report (read-only, no model turn).
    case antigravityCLI
    /// Cursor's account dashboard, read inside AgentSwoop's dedicated web session (Experimental, AS-009).
    case cursorWeb
}

/// Where the numbers come from when that is narrower than "this profile's account".
public enum UsageAttribution: Equatable, Sendable {
    /// Verified to belong to the profile's account (Codex, Claude).
    case account
    /// Reported by the Antigravity command-line tool. Nothing non-secret ties the CLI's signed-in account to the
    /// Desktop application's account, so the numbers are labelled as CLI usage and never as Desktop-verified.
    case antigravityCLI
    /// Read from the provider's account dashboard in AgentSwoop's dedicated web session, for an account the
    /// owner linked to this profile explicitly (Experimental: undocumented dashboard interface).
    case webDashboard(WebUsageService)
}

public enum UsageLevel: Sendable, Equatable {
    case healthy, warning, critical, unknown

    /// Shared thresholds for every provider: 10% or less left is critical, 30% or less is a warning.
    public static func level(remaining: Double?) -> UsageLevel {
        guard let remaining, remaining.isFinite else { return .unknown }
        if remaining <= 10 { return .critical }
        if remaining <= 30 { return .warning }
        return .healthy
    }
}

/// A single quota window. Percentages are clamped to 0...100; an absent reset time stays absent.
public struct QuotaWindow: Equatable, Sendable {
    /// Stable provider key (`primary`, `secondary`, `five_hour`, …). Unknown keys are kept.
    public let id: String
    public let durationMinutes: Int?
    public let usedPercent: Double
    public let resetsAt: Date?
    public let measuredAt: Date

    public var remainingPercent: Double { min(100, max(0, 100 - usedPercent)) }

    public init?(id: String, durationMinutes: Int?, usedPercent: Double, resetsAt: Date?, measuredAt: Date) {
        guard UsageSanitizer.isIdentifier(id), usedPercent.isFinite, usedPercent >= 0, usedPercent <= 1000,
              durationMinutes.map({ $0 > 0 && $0 <= 525_600 }) ?? true,
              resetsAt.map({ UsageSanitizer.isPlausible(epoch: $0.timeIntervalSince1970) }) ?? true else { return nil }
        self.id = id; self.durationMinutes = durationMinutes
        self.usedPercent = usedPercent; self.resetsAt = resetsAt; self.measuredAt = measuredAt
    }

    /// True when the window's reset time has passed. The measurement then describes a window that no
    /// longer exists; it is never converted into a verified full balance.
    public func isResetPassed(at now: Date) -> Bool { resetsAt.map { $0 <= now } ?? false }

    /// Time until the reset, or nil when unknown or already passed.
    public func timeUntilReset(at now: Date) -> TimeInterval? {
        guard let resetsAt, resetsAt > now else { return nil }
        return resetsAt.timeIntervalSince(now)
    }
}

/// A named group of windows: the general limit, or a model-specific limit.
public struct QuotaLimit: Equatable, Sendable {
    public let id: String
    /// Provider-supplied display name (sanitized), e.g. a model name. Nil for the general limit.
    public let name: String?
    public let windows: [QuotaWindow]
    /// Optional sanitized explanation (for example which models share this limit). Tooltip only.
    public let detail: String?
    public init(id: String, name: String?, windows: [QuotaWindow], detail: String? = nil) {
        self.id = id; self.name = name; self.windows = windows; self.detail = detail
    }
}

/// Optional account balance (for example Codex credits). Display text only; never parsed further.
public struct UsageBalance: Equatable, Sendable {
    public let text: String?
    public let unlimited: Bool
    /// What the amount is ("On-demand spend"); nil means credits. Spending is never shown as a quota.
    public let label: String?
    public init(text: String?, unlimited: Bool, label: String? = nil) { self.text = text; self.unlimited = unlimited; self.label = label }
}

public struct UsageMeasurement: Equatable, Sendable {
    public let limits: [QuotaLimit]
    public let balance: UsageBalance?
    /// Additional separate monetary lines (for example credit balance alongside additional monthly spending).
    public let extraBalances: [UsageBalance]
    /// Sanitized plan label supplied by the provider, if any.
    public let plan: String?
    /// False when the provider reported that ordinary usage is currently not allowed.
    public let usageAllowed: Bool?
    public let measuredAt: Date
    /// Measurement considered stale after this many seconds (provider dependent).
    public let staleAfter: TimeInterval
    /// Equality-only digest of the account the provider attributed the numbers to. Never the raw id.
    public let accountFingerprint: String?
    /// Optional masked label (for example "a•••@example.com") identifying which web connection supplied this reading.
    /// Never included in diagnostics or notifications.
    public let accountLabel: String?
    /// How far the numbers are attributed. Defaults to the profile's own account.
    public let attribution: UsageAttribution

    public init(limits: [QuotaLimit], balance: UsageBalance? = nil, extraBalances: [UsageBalance] = [], plan: String? = nil, usageAllowed: Bool? = nil,
                measuredAt: Date, staleAfter: TimeInterval, accountFingerprint: String? = nil, accountLabel: String? = nil,
                attribution: UsageAttribution = .account) {
        self.limits = limits; self.balance = balance; self.extraBalances = extraBalances; self.plan = plan; self.usageAllowed = usageAllowed
        self.measuredAt = measuredAt; self.staleAfter = staleAfter; self.accountFingerprint = accountFingerprint; self.accountLabel = accountLabel
        self.attribution = attribution
    }

    public var allBalances: [UsageBalance] { (balance.map { [$0] } ?? []) + extraBalances }
    public var windows: [QuotaWindow] { limits.flatMap(\.windows) }
    /// The general limit is the first one (providers list it first); model limits follow.
    public var generalLimit: QuotaLimit? { limits.first }
    public var isEmpty: Bool { windows.isEmpty }

    public func age(at now: Date) -> TimeInterval { max(0, now.timeIntervalSince(measuredAt)) }
}

public enum UsageUnverifiedReason: String, Sendable {
    /// The account behind the numbers could not be tied to this profile (no home evidence, no identity).
    case accountNotAttributable
    /// Another profile of the same provider resolves to the same account fingerprint.
    case sameAccountAsAnotherProfile
    /// The data was written by a different kind of Claude session than this profile represents.
    case wrongSession
    /// The profile's folder no longer matches the validated storage identity.
    case folderChanged
}

public enum UsageUnavailableReason: String, Sendable {
    case applicationMissing, executableMissing, startFailed, timeout, protocolError, invalidResponse
    case noData, unsupportedAccountType, usageDetailsUnavailable, serverError, cacheCorrupted, cacheUnreadable, environmentInvalid
    /// The installed tool has no usage command (capability probed at run time), or it reported a model turn.
    case commandUnsupported
}

public enum UsageAvailability: Equatable, Sendable {
    /// The monitoring switch for this provider is off.
    case disabled
    /// Nothing has been attempted yet.
    case pending
    /// A measurement exists and the last attempt succeeded.
    case available
    /// Claude: statusLine monitoring is not set up for this profile. Optional, never automatic.
    case notConfigured
    /// A dashboard source (Cursor, claude.ai) is not connected or not linked to this profile. Optional.
    case notConnected
    /// Claude: set up, but Claude has not supplied usage data since.
    case awaitingData
    case authenticationRequired
    case unverified(UsageUnverifiedReason)
    case unavailable(UsageUnavailableReason)
    case rateLimited(until: Date?)

    /// Whether a previously successful measurement may stay on screen (marked stale) after this outcome.
    /// Identity-related outcomes never keep numbers: they could belong to another account.
    public var retainsMeasurement: Bool {
        switch self {
        case .available, .pending, .rateLimited, .awaitingData: true
        case let .unavailable(reason):
            switch reason {
            case .timeout, .protocolError, .invalidResponse, .noData, .serverError, .startFailed,
                 .executableMissing, .applicationMissing, .cacheUnreadable, .commandUnsupported: true
            case .unsupportedAccountType, .usageDetailsUnavailable, .environmentInvalid, .cacheCorrupted: false
            }
        case .disabled, .notConfigured, .notConnected, .authenticationRequired, .unverified: false
        }
    }
}

public enum UsageFreshness: Equatable, Sendable {
    /// Measured recently and no window has reset since.
    case fresh
    /// Older than the provider's freshness window; numbers are last-known values.
    case stale
    /// At least one window's reset time passed without a newer measurement: fresh data is required.
    case resetPassed
    case none
}

/// Latest knowledge about one subject. A failed attempt never erases the last successful measurement
/// unless the failure could mean the numbers belong to a different account.
public struct UsageSnapshot: Equatable, Sendable {
    public let subject: UsageSubject
    public let source: UsageSource
    public var availability: UsageAvailability
    public var measurement: UsageMeasurement?
    public var lastAttempt: Date?
    public var lastSuccess: Date?
    public var consecutiveFailures: Int
    public var isRefreshing: Bool
    /// Last fingerprint attributed to this subject, even when numbers are withheld.
    public var accountFingerprint: String?
    /// Short, secret-free technical notes for the diagnostics view (newest last, bounded).
    public var diagnostics: [String]

    public init(subject: UsageSubject, source: UsageSource, availability: UsageAvailability = .pending) {
        self.subject = subject; self.source = source; self.availability = availability
        measurement = nil; lastAttempt = nil; lastSuccess = nil; consecutiveFailures = 0
        isRefreshing = false; accountFingerprint = nil; diagnostics = []
    }

    public func freshness(at now: Date) -> UsageFreshness {
        guard let measurement, !measurement.isEmpty else { return .none }
        if measurement.windows.contains(where: { $0.isResetPassed(at: now) }) { return .resetPassed }
        return measurement.age(at: now) > measurement.staleAfter ? .stale : .fresh
    }

    /// Numbers may be displayed only when they are attributed and not known to be outdated beyond use.
    public var hasDisplayableMeasurement: Bool {
        guard let measurement, !measurement.isEmpty else { return false }
        return availability.retainsMeasurement
    }

    /// True when an attributed measurement carries valid plan, balance, or connected-source metadata even when
    /// numerical quota windows are unavailable (for example an authenticated Free plan or Unlimited account).
    public var hasDisplayableMetadata: Bool {
        guard let measurement, availability.retainsMeasurement else { return false }
        return !measurement.allBalances.isEmpty || measurement.plan != nil || measurement.attribution != .account
    }

    public mutating func note(_ text: String) {
        diagnostics.append(UsageSanitizer.diagnostic(text))
        if diagnostics.count > 8 { diagnostics.removeFirst(diagnostics.count - 8) }
    }
}

/// Input sanitizing shared by every provider decoder.
public enum UsageSanitizer {
    /// Provider keys: short ASCII identifiers.
    public static func isIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 64
            && value.utf8.allSatisfy { ($0 >= 0x30 && $0 <= 0x39) || ($0 >= 0x41 && $0 <= 0x5A) || ($0 >= 0x61 && $0 <= 0x7A) || $0 == 0x5F || $0 == 0x2D || $0 == 0x2E }
    }

    /// Epoch seconds between 2001 and 2100. Zero, negative, NaN and absurd values are rejected.
    public static func isPlausible(epoch: Double) -> Bool {
        epoch.isFinite && epoch > 978_307_200 && epoch < 4_102_444_800
    }

    /// Display text from a provider: trimmed, no control characters, bounded.
    public static func displayText(_ value: Any?, limit: Int = 60) -> String? {
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= limit,
              !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return trimmed
    }

    /// Beyond `Redaction`: any account's home folder (not only this user's) and bare token/auth assignments.
    private static let extraPatterns: [(NSRegularExpression, String)] = [
        (#"(?i)\b(token|auth|authorization)\s*[=:]\s*("[^"]*"|'[^']*'|[^\s,;]+)"#, "$1=[REDACTED]"),
        ("/" + "Users" + #"/[^/\s]+"#, "~"),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    /// Diagnostics never include response bodies; this is a last line of defence for stray text.
    public static func diagnostic(_ text: String) -> String {
        var redacted = Redaction.redact(text)
        for (expression, template) in extraPatterns {
            redacted = expression.stringByReplacingMatches(in: redacted, range: NSRange(redacted.startIndex..., in: redacted), withTemplate: template)
        }
        let flat = redacted.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : String($0) }.joined()
        return String(flat.prefix(160))
    }

    public static func number(_ raw: Any?) -> Double? {
        guard let number = raw as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(), number.doubleValue.isFinite else { return nil }
        return number.doubleValue
    }
}
