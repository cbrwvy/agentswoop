import Foundation

public extension UsageTarget {
    /// Changes whenever the location or linked web connection changes, so stale numbers from another account are never kept.
    var signature: String {
        let base: String
        switch location {
        case let .codex(home, _): base = "codex|" + home.path
        case let .antigravity(profileID): base = "antigravity|" + profileID.uuidString
        case let .claude(scope): base = "claude|\(scope.scopeID)|\(scope.sessionClass.rawValue)|\(scope.cacheDirectory.path)|\(scope.configDirectory.path)"
        case let .web(service): base = "web|" + service.rawValue
        }
        if let webConnectionID { return base + "|conn:" + webConnectionID.uuidString }
        return base
    }
}

public enum ManualRefreshResult: Equatable, Sendable {
    /// A refresh will run now or as soon as a slot is free.
    case accepted
    case alreadyRunning
    case tooSoon(until: Date)
    case rateLimited(until: Date)
    case disabled
    case unknownSubject
}

/// Schedules usage reads for every profile.
///
/// Guarantees (all unit-tested with a fake clock and fake providers):
///  - at most one refresh per subject at a time; bounded concurrency per provider cost class;
///  - the next attempt is scheduled from the *end* of the previous one, so a sleep never causes a
///    catch-up burst, and a wake gives each subject at most one delayed, staggered refresh;
///  - exponential backoff after failures; provider rate-limit answers are honoured, even for manual refresh;
///  - nothing is started for a disabled provider or when preflight says the provider is unavailable;
///  - the last successful measurement is kept (and marked stale by its age) across transient failures;
///  - a reset time that has passed is never turned into a "full" balance;
///  - none of this is on the launch path: it only ever reads and publishes.
@MainActor
public final class UsageRefreshCoordinator {
    public struct Policy: Sendable {
        public var codexInterval: TimeInterval = 300
        /// One small CLI call; the quota windows are hours long, so five minutes is plenty.
        public var antigravityInterval: TimeInterval = 300
        /// Every `agy` start writes a log file of its own. When the numbers have not changed for
        /// `quietAfterUnchanged` consecutive reads the next read waits this long instead (still inside the
        /// 15-minute freshness window), and any change or wake returns to `antigravityInterval`.
        public var antigravityQuietInterval: TimeInterval = 600
        public var quietAfterUnchanged = 2
        public var claudeInterval: TimeInterval = 45
        /// Dashboard sources: the shared hub also limits reads per service (10 min Cursor, 5 min claude.ai).
        public var webInterval: TimeInterval = 300
        public var manualCooldown: TimeInterval = 5
        public var backoffBase: TimeInterval = 60
        public var backoffMaximum: TimeInterval = 1_800
        public var rateLimitDefault: TimeInterval = 900
        public var rateLimitMaximum: TimeInterval = 3_600
        public var maxSubprocesses = 1
        public var maxFileReads = 4
        public var wakeDelay: TimeInterval = 8
        public var wakeStagger: TimeInterval = 4
        public var startupStagger: TimeInterval = 3
        /// Settles the UI if a provider ignores cancellation.
        public var watchdog: TimeInterval = 40
        public var unavailableRecheck: TimeInterval = 600
        public var tickInterval: Duration = .seconds(15)
        public init() {}
    }

    private struct Schedule {
        var nextDue: Date
        var retryNotBefore: Date?
        var lastStart: Date?
        var failures = 0
        /// Used percentages of the last measurement, and how many reads in a row repeated them.
        var lastSignature: [Double]?
        var unchanged = 0
        var token: UUID?
        var task: Task<Void, Never>?
        var target: UsageTarget
        let signature: String
    }

    public private(set) var store = UsageStore()
    public var onChange: (() -> Void)?
    public let policy: Policy
    private let providers: [UsageSource: any UsageProvider]
    private let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var schedules: [UsageSubject: Schedule] = [:]
    private var holdUntil: Date?
    private var masterEnabled = true
    private var codexEnabled = true
    private var claudeEnabled = true
    private var antigravityEnabled = true
    private var cursorEnabled = true
    private var loop: Task<Void, Never>?

    public init(providers: [any UsageProvider], policy: Policy = Policy(),
                now: @escaping @Sendable () -> Date = { Date() },
                sleep: @escaping @Sendable (Duration) async throws -> Void = { duration in
                    let (seconds, attoseconds) = duration.components
                    let nanos = UInt64(max(0, seconds)) &* 1_000_000_000 &+ UInt64(max(0, attoseconds) / 1_000_000_000)
                    try await Task.sleep(nanoseconds: nanos)
                }) {
        self.providers = Dictionary(uniqueKeysWithValues: providers.map { ($0.source, $0) })
        self.policy = policy; self.now = now; self.sleep = sleep
    }

    deinit { loop?.cancel() }

    // MARK: Configuration

    public func snapshot(for subject: UsageSubject) -> UsageSnapshot? { store.snapshot(for: subject) }

    public func setTargets(_ targets: [UsageTarget]) {
        let current = now()
        var wanted: [UsageSubject: UsageTarget] = [:]
        for target in targets where wanted[target.subject] == nil { wanted[target.subject] = target }
        // Drop removed subjects and subjects whose location changed, so a moved or removed profile
        // can never keep (or later receive) numbers that were read for something else.
        for (subject, schedule) in schedules where wanted[subject]?.signature != schedule.signature {
            schedule.task?.cancel()
            schedules.removeValue(forKey: subject)
            store.remove(subject)
        }
        store.reconcile(Array(wanted.keys)) { subject in wanted[subject].map { Self.source(of: $0) } ?? .claudeStatusLine }
        var offset: TimeInterval = 0
        for target in targets where schedules[target.subject] == nil && wanted[target.subject] != nil {
            let source = Self.source(of: target)
            let isProcess = providers[source]?.cost == .subprocess
            let delay = isProcess ? offset : 0
            if isProcess { offset += policy.startupStagger }
            schedules[target.subject] = Schedule(nextDue: current.addingTimeInterval(delay), target: target, signature: target.signature)
        }
        applyEnablement()
        onChange?()
    }

    static func source(of target: UsageTarget) -> UsageSource {
        switch target.location { case .codex: .codexAppServer; case .claude: .claudeStatusLine; case .antigravity: .antigravityCLI; case .web: .cursorWeb }
    }

    private func isEnabled(_ source: UsageSource) -> Bool {
        guard masterEnabled else { return false }
        switch source {
        case .codexAppServer: return codexEnabled
        case .claudeStatusLine: return claudeEnabled
        case .antigravityCLI: return antigravityEnabled
        case .cursorWeb: return cursorEnabled
        }
    }

    private func interval(for source: UsageSource) -> TimeInterval {
        switch source {
        case .codexAppServer: policy.codexInterval
        case .claudeStatusLine: policy.claudeInterval
        case .antigravityCLI: policy.antigravityInterval
        case .cursorWeb: policy.webInterval
        }
    }

    public func setEnabled(monitoring: Bool, codex: Bool, claude: Bool, antigravity: Bool = true, cursor: Bool = true) {
        masterEnabled = monitoring; codexEnabled = codex; claudeEnabled = claude; antigravityEnabled = antigravity; cursorEnabled = cursor
        applyEnablement()
        onChange?()
    }

    private func applyEnablement() {
        let current = now()
        for (subject, schedule) in schedules {
            let source = Self.source(of: schedule.target)
            if isEnabled(source) {
                if store.snapshot(for: subject)?.availability == .disabled {
                    store.update(subject) { $0.availability = .pending }
                    schedules[subject]?.nextDue = current
                }
            } else {
                schedule.task?.cancel()
                schedules[subject]?.task = nil; schedules[subject]?.token = nil
                store.update(subject) { $0.availability = .disabled; $0.measurement = nil; $0.isRefreshing = false }
            }
        }
    }

    // MARK: Loop

    public func start() {
        guard loop == nil else { return }
        loop = Task { [weak self, sleep] in
            while !Task.isCancelled {
                self?.tick()
                do { try await sleep(self?.policy.tickInterval ?? .seconds(15)) } catch { return }
            }
        }
    }

    public func stop() {
        loop?.cancel(); loop = nil
        for (subject, schedule) in schedules { schedule.task?.cancel(); schedules[subject]?.task = nil; schedules[subject]?.token = nil }
        for subject in schedules.keys { store.setRefreshing(subject, false) }
    }

    /// Starts everything that is due and has a free slot. Cheap when nothing is due.
    public func tick() {
        let current = now()
        if let hold = holdUntil { if current < hold { return }; holdUntil = nil }
        let due = schedules.filter { subject, schedule in
            schedule.task == nil && isEnabled(Self.source(of: schedule.target)) && schedule.nextDue <= current
                && (schedule.retryNotBefore ?? .distantPast) <= current
        }.sorted { $0.value.nextDue < $1.value.nextDue }
        for (subject, _) in due { startIfPossible(subject, at: current) }
    }

    private func runningCount(_ cost: UsageProviderCost) -> Int {
        schedules.values.filter { $0.task != nil && providers[Self.source(of: $0.target)]?.cost == cost }.count
    }

    private func startIfPossible(_ subject: UsageSubject, at current: Date) {
        guard var schedule = schedules[subject], schedule.task == nil else { return }
        let source = Self.source(of: schedule.target)
        guard let provider = providers[source] else { return }
        let limit = provider.cost == .localFile ? policy.maxFileReads : policy.maxSubprocesses
        guard runningCount(provider.cost) < limit else { return }
        if let failure = provider.preflight(schedule.target) {
            // Unavailable provider: record it, make no request, look again much later.
            store.recordFailure(subject, failure, at: current, countsAsFailure: false)
            schedules[subject]?.nextDue = current.addingTimeInterval(policy.unavailableRecheck)
            onChange?()
            return
        }
        let token = UUID()
        schedule.token = token; schedule.lastStart = current
        let target = schedule.target
        let watchdog = policy.watchdog
        let sleep = self.sleep
        schedule.task = Task { [weak self] in
            let outcome = await OutcomeRace.run(provider: provider, target: target, at: current, watchdog: watchdog, sleep: sleep)
            self?.finish(subject, token: token, outcome: outcome)
        }
        schedules[subject] = schedule
        store.setRefreshing(subject, true)
        onChange?()
    }

    private func finish(_ subject: UsageSubject, token: UUID, outcome: UsageReadOutcome) {
        // A late answer from a cancelled, removed or superseded attempt is dropped.
        guard var schedule = schedules[subject], schedule.token == token else { return }
        let current = now()
        let source = Self.source(of: schedule.target)
        var interval = interval(for: source)
        schedule.task = nil; schedule.token = nil
        switch outcome {
        case let .measurement(measurement):
            store.recordSuccess(subject, measurement, at: current)
            let signature = measurement.windows.map(\.usedPercent)
            schedule.unchanged = schedule.lastSignature == signature ? schedule.unchanged + 1 : 0
            schedule.lastSignature = signature
            if source == .antigravityCLI, schedule.unchanged >= policy.quietAfterUnchanged { interval = max(interval, policy.antigravityQuietInterval) }
            schedule.failures = 0; schedule.retryNotBefore = nil
            schedule.nextDue = current.addingTimeInterval(interval)
            schedules[subject] = schedule
            if source == .codexAppServer { reevaluateAttribution(at: current) }
        case let .failure(failure):
            let neutral: Bool
            switch failure.availability { case .notConfigured, .notConnected, .awaitingData: neutral = true; default: neutral = false }
            store.recordFailure(subject, failure, at: current, countsAsFailure: !neutral)
            if neutral {
                schedule.failures = 0; schedule.nextDue = current.addingTimeInterval(interval)
            } else if case .rateLimited = failure.availability {
                let requested = failure.retryAfter.map { max(0, $0) } ?? policy.rateLimitDefault
                let delay = min(policy.rateLimitMaximum, max(requested, policy.backoffBase))
                schedule.retryNotBefore = current.addingTimeInterval(delay)
                schedule.nextDue = current.addingTimeInterval(delay)
                store.update(subject) { $0.availability = .rateLimited(until: schedule.retryNotBefore) }
            } else {
                schedule.failures += 1
                let delay = min(policy.backoffMaximum, policy.backoffBase * pow(2, Double(schedule.failures - 1)))
                schedule.nextDue = current.addingTimeInterval(max(delay, interval))
            }
            schedules[subject] = schedule
        }
        onChange?()
        tick()
    }

    /// Withholds numbers when two Codex profiles resolve to the same account, and refreshes profiles
    /// whose collision has just disappeared.
    private func reevaluateAttribution(at current: Date) {
        let affected = Set(store.withholdCollidingAccounts(provider: .codex))
        var counts: [String: Int] = [:]
        for (subject, snapshot) in store.snapshots where subject.provider == .codex {
            if let fingerprint = snapshot.accountFingerprint { counts[fingerprint, default: 0] += 1 }
        }
        for (subject, snapshot) in store.snapshots where subject.provider == .codex && !affected.contains(subject) {
            if snapshot.availability == .unverified(.sameAccountAsAnotherProfile), counts[snapshot.accountFingerprint ?? ""] ?? 0 <= 1 {
                schedules[subject]?.nextDue = current
            }
        }
    }

    // MARK: Manual refresh, wake

    @discardableResult
    public func refreshNow(_ subject: UsageSubject) -> ManualRefreshResult {
        guard let schedule = schedules[subject] else { return .unknownSubject }
        let current = now()
        guard isEnabled(Self.source(of: schedule.target)) else { return .disabled }
        if schedule.task != nil { return .alreadyRunning }
        if let retry = schedule.retryNotBefore, retry > current { return .rateLimited(until: retry) }
        if let last = schedule.lastStart, current.timeIntervalSince(last) < policy.manualCooldown {
            return .tooSoon(until: last.addingTimeInterval(policy.manualCooldown))
        }
        schedules[subject]?.nextDue = current
        startIfPossible(subject, at: current)
        return .accepted
    }

    /// Manual refresh of every subject; a free slot starts each, the rest follow as slots free up.
    public func refreshAllNow() -> [UsageSubject: ManualRefreshResult] {
        var results: [UsageSubject: ManualRefreshResult] = [:]
        for subject in schedules.keys.sorted(by: { $0.profileID.uuidString < $1.profileID.uuidString }) {
            results[subject] = refreshNow(subject)
        }
        return results
    }

    /// Call when the Mac wakes. Cancels attempts that straddled the sleep (their network is gone),
    /// forgets accumulated failures (not rate limits) and schedules one staggered refresh per subject.
    public func handleWake() {
        let current = now()
        let start = current.addingTimeInterval(policy.wakeDelay)
        holdUntil = start
        var staggered: TimeInterval = 0
        for subject in schedules.keys.sorted(by: { $0.profileID.uuidString < $1.profileID.uuidString }) {
            guard var schedule = schedules[subject] else { continue }
            schedule.task?.cancel(); schedule.task = nil; schedule.token = nil
            schedule.failures = 0; schedule.unchanged = 0
            let isProcess = providers[Self.source(of: schedule.target)]?.cost == .subprocess
            var due = start.addingTimeInterval(isProcess ? staggered : 0)
            if isProcess { staggered += policy.wakeStagger }
            if let retry = schedule.retryNotBefore, retry > due { due = retry }
            schedule.nextDue = due
            schedules[subject] = schedule
            store.setRefreshing(subject, false)
        }
        onChange?()
    }

    /// Test helper: waits until every in-flight attempt has settled.
    public func waitForIdle() async {
        while true {
            let tasks = schedules.values.compactMap(\.task)
            if tasks.isEmpty { return }
            for task in tasks { await task.value }
        }
    }

    public func isRunning(_ subject: UsageSubject) -> Bool { schedules[subject]?.task != nil }
    public func nextDue(_ subject: UsageSubject) -> Date? { schedules[subject]?.nextDue }
    public func failureCount(_ subject: UsageSubject) -> Int { schedules[subject]?.failures ?? 0 }
}


/// Runs one provider read against a watchdog without structured-concurrency waiting: a provider that
/// ignores cancellation cannot keep the coordinator (or the UI) waiting past the deadline. A late
/// answer is simply dropped.
final class OutcomeRace: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<UsageReadOutcome, Never>?
    private var result: UsageReadOutcome?
    private var tasks: [Task<Void, Never>] = []
    private var done = false

    static func run(provider: any UsageProvider, target: UsageTarget, at date: Date, watchdog: TimeInterval,
                    sleep: @escaping @Sendable (Duration) async throws -> Void) async -> UsageReadOutcome {
        let race = OutcomeRace()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<UsageReadOutcome, Never>) in
                race.install(continuation)
                let read = Task { race.finish(await provider.read(target, now: date)) }
                let timer = Task {
                    try? await sleep(.seconds(watchdog))
                    race.finish(.failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "the read did not finish in time")))
                }
                race.track([read, timer])
            }
        } onCancel: {
            race.finish(.failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "cancelled")))
        }
    }

    private func install(_ continuation: CheckedContinuation<UsageReadOutcome, Never>) {
        lock.lock()
        if let result { lock.unlock(); continuation.resume(returning: result) } else { self.continuation = continuation; lock.unlock() }
    }

    private func track(_ newTasks: [Task<Void, Never>]) {
        lock.lock(); tasks = newTasks; let finished = done; lock.unlock()
        if finished { newTasks.forEach { $0.cancel() } }
    }

    fileprivate func finish(_ outcome: UsageReadOutcome) {
        lock.lock()
        if done { lock.unlock(); return }
        done = true; result = outcome
        let waiting = continuation; continuation = nil
        let running = tasks
        lock.unlock()
        running.forEach { $0.cancel() }
        waiting?.resume(returning: outcome)
    }
}
