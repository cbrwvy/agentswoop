import Foundation

/// What a provider wants done for one profile. Providers build plans; the LaunchService
/// executes them so that the click-handling policy is identical for every application.
public struct LaunchPlan: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// Run `/usr/bin/open` with these arguments (Launch Services). No shell is involved.
        case open(arguments: [String])
        /// Write an owner-only `.command` script and open it in the user's terminal application.
        case terminalScript(url: URL, contents: String)
    }

    public let action: Action
    /// Whether a running instance owned by the profile can be brought forward instead of launching.
    public let activatesExisting: Bool
    /// True only when the application is known to forward a duplicate launch on the same data
    /// directory to the running instance (Electron single-instance lock + `second-instance`
    /// window handling). Used to restore a window when an owned instance has none.
    /// Must be false when a duplicate launch could start a second process on the same data.
    public let relaunchForwardsToRunningInstance: Bool
    /// How long to wait for the launched instance to appear before reporting `.launchRequested`.
    public let readinessTimeout: Duration

    public init(action: Action, activatesExisting: Bool, relaunchForwardsToRunningInstance: Bool = false,
                readinessTimeout: Duration = .seconds(20)) {
        self.action = action; self.activatesExisting = activatesExisting
        self.relaunchForwardsToRunningInstance = relaunchForwardsToRunningInstance
        self.readinessTimeout = readinessTimeout
    }
}

/// Everything the LaunchService needs from a provider for one profile.
public struct LaunchTarget: Sendable {
    public let profileID: UUID
    public let displayName: String
    public let plan: LaunchPlan
    /// Returns the profile's own main processes (exact ownership match), oldest first.
    public let owners: @Sendable () -> [RunningProcess]
    /// Optional pre-launch safety check (for example directory identity). Throwing aborts this attempt only.
    public let preflight: @Sendable () throws -> Void

    public init(profileID: UUID, displayName: String, plan: LaunchPlan,
                owners: @escaping @Sendable () -> [RunningProcess],
                preflight: @escaping @Sendable () throws -> Void = {}) {
        self.profileID = profileID; self.displayName = displayName; self.plan = plan
        self.owners = owners; self.preflight = preflight
    }
}

/// Side effects, injectable for deterministic tests.
public protocol SystemActions: Sendable {
    func runOpen(arguments: [String]) async throws
    func writeScript(_ contents: String, to url: URL) throws
    /// Brings a process to the front. Returns false if it could not be activated.
    func activate(pid: Int32) async -> Bool
    /// True if the process currently owns at least one on-screen window.
    func hasVisibleWindow(pid: Int32) async -> Bool
    func sleep(_ duration: Duration) async
}

/// Executes plans with a fixed policy:
///  - every request results in a real attempt (activate or launch);
///  - stale or failed previous attempts never block a new one;
///  - concurrent clicks for the same profile are coalesced, never dropped silently;
///  - nothing is ever terminated.
public actor LaunchService {
    private struct Attempt { let id: UUID; let startedAt: ContinuousClock.Instant }
    private var inFlight: [UUID: Attempt] = [:]
    private let actions: SystemActions
    private let clock = ContinuousClock()
    /// After this long an in-flight attempt is treated as abandoned and a new click starts afresh.
    public let staleAttemptAge: Duration

    public init(actions: SystemActions, staleAttemptAge: Duration = .seconds(30)) {
        self.actions = actions
        self.staleAttemptAge = staleAttemptAge
    }

    public func isInFlight(_ profileID: UUID) -> Bool {
        guard let attempt = inFlight[profileID] else { return false }
        return clock.now - attempt.startedAt < staleAttemptAge
    }

    public func open(_ target: LaunchTarget) async throws -> LaunchOutcome {
        if let attempt = inFlight[target.profileID], clock.now - attempt.startedAt < staleAttemptAge {
            // Rapid repeated click: do not start a duplicate launch, but still act on the click.
            if target.plan.activatesExisting, let owner = target.owners().last, await actions.activate(pid: owner.pid) {
                return .activated(pid: owner.pid)
            }
            return .alreadyInProgress
        }
        let attempt = Attempt(id: UUID(), startedAt: clock.now)
        inFlight[target.profileID] = attempt
        defer { if inFlight[target.profileID]?.id == attempt.id { inFlight[target.profileID] = nil } }

        try target.preflight()

        if target.plan.activatesExisting, let owner = target.owners().last {
            let activated = await actions.activate(pid: owner.pid)
            if activated, await actions.hasVisibleWindow(pid: owner.pid) { return .activated(pid: owner.pid) }
            guard target.plan.relaunchForwardsToRunningInstance else {
                // Never start a second process on the same data directory. Report what happened.
                return activated ? .activatedWithoutWindow(pid: owner.pid) : .notResponding(pid: owner.pid)
            }
            // The owner is running without a window (or did not respond): a launch on the same data
            // directory is forwarded by the application to that instance, which reopens its window.
        }
        let before = Set(target.owners().map(\.pid))
        switch target.plan.action {
        case let .open(arguments):
            try await actions.runOpen(arguments: arguments)
        case let .terminalScript(url, contents):
            try actions.writeScript(contents, to: url)
            try await actions.runOpen(arguments: [url.path])
            return .sessionOpened
        }
        guard target.plan.activatesExisting else { return .launchRequested }
        // Poll count rather than wall clock, so injected sleeps keep tests deterministic.
        let polls = max(1, Int((target.plan.readinessTimeout / .milliseconds(250)).rounded(.up)))
        for _ in 0..<polls {
            let current = target.owners()
            // A launch forwarded to an instance that was already running starts a short-lived duplicate
            // process that hands over and exits: the answer is the running instance, never the duplicate.
            let preferred = before.isEmpty ? current.last(where: { !before.contains($0.pid) })
                                           : current.first(where: { before.contains($0.pid) })
            if let fresh = preferred ?? current.last {
                _ = await actions.activate(pid: fresh.pid)
                return before.contains(fresh.pid) ? .activated(pid: fresh.pid) : .launched(pid: fresh.pid)
            }
            await actions.sleep(.milliseconds(250))
        }
        return .launchRequested
    }
}
