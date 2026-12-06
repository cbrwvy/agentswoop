import Foundation

/// What a provider needs to read one subject's usage. Built from the profile model, never from names.
public struct UsageTarget: Sendable {
    public enum Location: Sendable {
        /// A Codex profile: its validated CODEX_HOME. `validate` re-checks directory identity right before use.
        case codex(home: URL, validate: @Sendable () throws -> Void)
        /// A Claude profile: its statusLine cache scope.
        case claude(ClaudeUsageScope)
        /// The adopted default Antigravity profile (the CLI reads the signed-in default; isolated profiles do not exist).
        case antigravity(profileID: UUID)
        /// A profile fed by a provider's account dashboard (dedicated web session, explicit link).
        case web(WebUsageService)
    }
    public let subject: UsageSubject
    public let location: Location
    /// Optional linked dashboard connection identifier; changing it invalidates cached readings immediately.
    public let webConnectionID: UUID?
    public init(subject: UsageSubject, location: Location, webConnectionID: UUID? = nil) {
        self.subject = subject; self.location = location; self.webConnectionID = webConnectionID
    }
}

public enum UsageProviderCost: Sendable {
    /// Starts a subprocess and may use the network: infrequent, strictly serialized.
    case subprocess
    /// Reads a small local file: cheap.
    case localFile
    /// One same-origin read in the dedicated WebKit session: infrequent, strictly serialized.
    case webSession
}

public struct UsageReadFailure: Sendable, Equatable {
    public let availability: UsageAvailability
    public let diagnostic: String?
    /// Server-requested delay (rate limit). Bounds are applied by the coordinator.
    public let retryAfter: TimeInterval?
    public init(_ availability: UsageAvailability, diagnostic: String? = nil, retryAfter: TimeInterval? = nil) {
        self.availability = availability; self.diagnostic = diagnostic; self.retryAfter = retryAfter
    }
}

public enum UsageReadOutcome: Sendable, Equatable {
    case measurement(UsageMeasurement)
    case failure(UsageReadFailure)
}

public protocol UsageProvider: Sendable {
    var source: UsageSource { get }
    var cost: UsageProviderCost { get }
    /// Cheap check that does not start a subprocess or touch the network. A failure here means no
    /// request is made at all ("unavailable provider, no network activity").
    func preflight(_ target: UsageTarget) -> UsageReadFailure?
    /// Never throws and never blocks the main actor. Must honour task cancellation.
    func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome
}

/// Value-type store of the latest snapshot for every subject. Pure and deterministic.
public struct UsageStore: Sendable {
    public private(set) var snapshots: [UsageSubject: UsageSnapshot] = [:]
    public init() {}

    public func snapshot(for subject: UsageSubject) -> UsageSnapshot? { snapshots[subject] }

    /// Adds missing subjects and removes subjects that no longer exist, so a removed profile can
    /// never keep (or later receive) numbers.
    public mutating func reconcile(_ subjects: [UsageSubject], source: (UsageSubject) -> UsageSource) {
        let wanted = Set(subjects)
        for key in snapshots.keys where !wanted.contains(key) { snapshots.removeValue(forKey: key) }
        for subject in subjects where snapshots[subject] == nil {
            snapshots[subject] = UsageSnapshot(subject: subject, source: source(subject))
        }
    }

    public mutating func remove(_ subject: UsageSubject) { snapshots.removeValue(forKey: subject) }

    public mutating func update(_ subject: UsageSubject, _ change: (inout UsageSnapshot) -> Void) {
        guard var value = snapshots[subject] else { return }
        change(&value)
        snapshots[subject] = value
    }

    public mutating func recordSuccess(_ subject: UsageSubject, _ measurement: UsageMeasurement, at now: Date) {
        update(subject) {
            if let fingerprint = measurement.accountFingerprint, let previous = $0.accountFingerprint, fingerprint != previous {
                $0.note("account changed since the previous measurement; earlier numbers discarded")
            }
            $0.measurement = measurement
            $0.accountFingerprint = measurement.accountFingerprint
            $0.availability = .available
            $0.lastAttempt = now; $0.lastSuccess = now
            $0.consecutiveFailures = 0; $0.isRefreshing = false
        }
    }

    public mutating func recordFailure(_ subject: UsageSubject, _ failure: UsageReadFailure, at now: Date, countsAsFailure: Bool = true) {
        update(subject) {
            $0.availability = failure.availability
            if !failure.availability.retainsMeasurement { $0.measurement = nil }
            $0.lastAttempt = now; $0.isRefreshing = false
            if countsAsFailure { $0.consecutiveFailures += 1 }
            if let text = failure.diagnostic { $0.note(text) }
        }
    }

    public mutating func setRefreshing(_ subject: UsageSubject, _ value: Bool) {
        update(subject) { $0.isRefreshing = value }
    }

    /// Withholds numbers for subjects whose account fingerprints collide. Returns the affected subjects.
    @discardableResult
    public mutating func withholdCollidingAccounts(provider: ProviderID) -> [UsageSubject] {
        var groups: [String: [UsageSubject]] = [:]
        for (subject, snapshot) in snapshots where subject.provider == provider {
            if let fingerprint = snapshot.accountFingerprint { groups[fingerprint, default: []].append(subject) }
        }
        var affected: [UsageSubject] = []
        for (_, members) in groups where members.count > 1 {
            for subject in members {
                update(subject) {
                    $0.measurement = nil
                    $0.availability = .unverified(.sameAccountAsAnotherProfile)
                    $0.note("same account as another profile; numbers withheld")
                }
                affected.append(subject)
            }
        }
        return affected
    }

    public mutating func markAll(_ availability: UsageAvailability, where predicate: (UsageSubject) -> Bool) {
        for subject in snapshots.keys where predicate(subject) {
            update(subject) {
                $0.availability = availability
                if !availability.retainsMeasurement { $0.measurement = nil }
                $0.isRefreshing = false
            }
        }
    }
}
