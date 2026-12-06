import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Controllable wall clock: the coordinator's scheduling is deterministic and no test sleeps for real.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ start: Date = Date(timeIntervalSince1970: 1_790_000_000)) { value = start }
    var now: Date { lock.lock(); defer { lock.unlock() }; return value }
    func advance(_ seconds: TimeInterval) { lock.lock(); value = value.addingTimeInterval(seconds); lock.unlock() }
}

/// Provider whose answers are scripted per call. It can be gated (blocks until released), made to ignore
/// cancellation, and it records concurrency, so scheduling rules are observable without any process or network.
final class ScriptedUsageProvider: UsageProvider, @unchecked Sendable {
    typealias Script = @Sendable (UsageTarget, Int) -> UsageReadOutcome
    let source: UsageSource
    let cost: UsageProviderCost
    private let lock = NSLock()
    private var script: Script
    private var counts: [UsageSubject: Int] = [:]
    private var order: [UsageSubject] = []
    private var running = 0, peak = 0
    private var gated = false, honorsCancellation = true
    private var preflightFailure: UsageReadFailure?

    init(source: UsageSource, script: @escaping Script) {
        self.source = source; self.script = script
        cost = source == .claudeStatusLine ? .localFile : .subprocess
    }

    func setScript(_ newScript: @escaping Script) { lock.lock(); script = newScript; lock.unlock() }
    func setGated(_ value: Bool, honorsCancellation honors: Bool = true) { lock.lock(); gated = value; honorsCancellation = honors; lock.unlock() }
    func setPreflight(_ failure: UsageReadFailure?) { lock.lock(); preflightFailure = failure; lock.unlock() }
    func calls(_ subject: UsageSubject) -> Int { lock.lock(); defer { lock.unlock() }; return counts[subject] ?? 0 }
    var totalCalls: Int { lock.lock(); defer { lock.unlock() }; return order.count }
    var callOrder: [UsageSubject] { lock.lock(); defer { lock.unlock() }; return order }
    var inFlight: Int { lock.lock(); defer { lock.unlock() }; return running }
    var maxInFlight: Int { lock.lock(); defer { lock.unlock() }; return peak }

    func preflight(_ target: UsageTarget) -> UsageReadFailure? { lock.lock(); defer { lock.unlock() }; return preflightFailure }

    func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome {
        let (number, run, honors) = begin(target.subject)
        defer { finish() }
        while isGated() {
            if honors && Task.isCancelled { return .failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "cancelled")) }
            if honors { try? await Task.sleep(nanoseconds: 1_000_000) } else { blockBriefly() }
        }
        return run(target, number)
    }

    private func begin(_ subject: UsageSubject) -> (Int, Script, Bool) {
        lock.lock(); defer { lock.unlock() }
        counts[subject, default: 0] += 1; order.append(subject)
        running += 1; peak = max(peak, running)
        return (counts[subject] ?? 1, script, honorsCancellation)
    }
    private func finish() { lock.lock(); running -= 1; lock.unlock() }
    private func blockBriefly() { Thread.sleep(forTimeInterval: 0.001) }
    private func isGated() -> Bool { lock.lock(); defer { lock.unlock() }; return gated }
}

@MainActor
final class UsageRefreshCoordinatorTests: XCTestCase {
    private let clock = TestClock()

    // MARK: Fixtures

    private func codexTarget(_ id: UUID = UUID(), home: String = "/tmp/as-test/codex") -> UsageTarget {
        UsageTarget(subject: UsageSubject(provider: .codex, profileID: id), location: .codex(home: URL(fileURLWithPath: home), validate: {}))
    }
    private func claudeTarget(_ id: UUID = UUID()) -> UsageTarget {
        let scope = ClaudeUsageScope(scopeID: id.uuidString.lowercased(), sessionClass: .cli,
                                     configDirectory: URL(fileURLWithPath: "/tmp/as-test/claude/\(id.uuidString)/config"),
                                     cacheDirectory: URL(fileURLWithPath: "/tmp/as-test/claude/\(id.uuidString)/cache"))
        return UsageTarget(subject: UsageSubject(provider: .claudeCode, profileID: id), location: .claude(scope))
    }

    private func measurement(_ at: Date, fingerprint: String? = nil, resetsIn: TimeInterval = 3_600) -> UsageMeasurement {
        let window = QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 20, resetsAt: at.addingTimeInterval(resetsIn), measuredAt: at)!
        return UsageMeasurement(limits: [QuotaLimit(id: "codex", name: nil, windows: [window])], measuredAt: at, staleAfter: 900, accountFingerprint: fingerprint)
    }

    private func okScript(fingerprint: String? = nil) -> ScriptedUsageProvider.Script {
        let clock = self.clock
        return { _, _ in .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "codex", name: nil, windows: [QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 20,
                                                                              resetsAt: clock.now.addingTimeInterval(3_600), measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900, accountFingerprint: fingerprint)) }
    }

    private struct Harness {
        let coordinator: UsageRefreshCoordinator
        let codex: ScriptedUsageProvider
        let claude: ScriptedUsageProvider
    }

    private func harness(policy: UsageRefreshCoordinator.Policy = UsageRefreshCoordinator.Policy(),
                         sleep: @escaping @Sendable (Duration) async throws -> Void = { duration in
                             let (seconds, attoseconds) = duration.components
                             let nanos = UInt64(max(0, seconds)) &* 1_000_000_000 &+ UInt64(max(0, attoseconds) / 1_000_000_000)
                             try await Task.sleep(nanoseconds: nanos)
                         },
                         codexScript: ScriptedUsageProvider.Script? = nil,
                         claudeScript: ScriptedUsageProvider.Script? = nil) -> Harness {
        let codex = ScriptedUsageProvider(source: .codexAppServer, script: codexScript ?? okScript())
        let claude = ScriptedUsageProvider(source: .claudeStatusLine, script: claudeScript ?? okScript())
        let clock = self.clock
        let coordinator = UsageRefreshCoordinator(providers: [codex, claude], policy: policy, now: { clock.now }, sleep: sleep)
        return Harness(coordinator: coordinator, codex: codex, claude: claude)
    }

    private func noStagger() -> UsageRefreshCoordinator.Policy {
        var policy = UsageRefreshCoordinator.Policy(); policy.startupStagger = 0; return policy
    }

    private func eventually(_ message: String, timeout: TimeInterval = 5, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > end { return XCTFail(message) }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }

    // MARK: Startup, overlap, concurrency

    func testStartupIsStaggeredForSubprocessProvidersAndOnlyDueSubjectsRun() async {
        let h = harness()
        let targets = (0..<3).map { _ in codexTarget() } + [claudeTarget()]
        h.coordinator.setTargets(targets)
        h.coordinator.tick()
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.callOrder, [targets[0].subject], "only the first Codex profile starts immediately")
        XCTAssertEqual(h.claude.callOrder, [targets[3].subject], "a cheap file read is not delayed")
        clock.advance(3); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.callOrder, [targets[0].subject, targets[1].subject])
        clock.advance(3); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 3)
    }

    func testASubjectNeverHasTwoRefreshesAtOnce() async {
        let h = harness()
        let target = codexTarget()
        h.codex.setGated(true)
        h.coordinator.setTargets([target])
        h.coordinator.tick()
        await eventually("read started") { h.codex.inFlight == 1 }
        XCTAssertTrue(h.coordinator.isRunning(target.subject))
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .alreadyRunning)
        clock.advance(10_000); h.coordinator.tick(); h.coordinator.tick()
        XCTAssertEqual(h.codex.calls(target.subject), 1)
        h.codex.setGated(false)
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.maxInFlight, 1)
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .available)
    }

    func testSubprocessReadsAreSerializedAndFileReadsAreBounded() async {
        let h = harness(policy: noStagger())
        let codexTargets = (0..<3).map { _ in codexTarget() }
        let claudeTargets = (0..<6).map { _ in claudeTarget() }
        h.codex.setGated(true); h.claude.setGated(true)
        h.coordinator.setTargets(codexTargets + claudeTargets)
        h.coordinator.tick()
        await eventually("slots filled") { h.codex.inFlight == 1 && h.claude.inFlight == 4 }
        XCTAssertEqual(h.codex.inFlight, 1)
        XCTAssertEqual(h.claude.inFlight, 4)
        h.codex.setGated(false); h.claude.setGated(false)
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.maxInFlight, 1, "never more than one Codex process at a time")
        XCTAssertEqual(h.claude.maxInFlight, 4)
        XCTAssertEqual(h.codex.totalCalls, 3)
        XCTAssertEqual(h.claude.totalCalls, 6)
        for target in codexTargets + claudeTargets { XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .available) }
    }

    // MARK: Scheduling, sleep and wake

    func testNextAttemptIsScheduledFromTheEndOfTheRead() async {
        let clock = self.clock
        let h = harness(codexScript: { _, _ in clock.advance(10); return .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "codex", name: nil, windows: [QuotaWindow(id: "p", durationMinutes: 300, usedPercent: 1, resetsAt: nil, measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900)) })
        let target = codexTarget()
        h.coordinator.setTargets([target])
        let start = clock.now
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.nextDue(target.subject), start.addingTimeInterval(10 + 300))
        clock.advance(299); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 1, "not due yet")
    }

    func testLongSleepCausesOneRefreshNotACatchUpBurst() async {
        let h = harness()
        let target = codexTarget()
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        clock.advance(8 * 3_600)
        for _ in 0..<5 { h.coordinator.tick() }
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 2)
        for _ in 0..<5 { h.coordinator.tick() }
        XCTAssertEqual(h.codex.totalCalls, 2)
        XCTAssertEqual(h.coordinator.nextDue(target.subject), clock.now.addingTimeInterval(300))
    }

    func testWakeHoldsStaggersAndNeverBursts() async {
        let h = harness(policy: noStagger())
        let targets = (0..<3).map { _ in codexTarget() } + [claudeTarget()]
        h.coordinator.setTargets(targets)
        for _ in 0..<4 { h.coordinator.tick(); await h.coordinator.waitForIdle() }
        XCTAssertEqual(h.codex.totalCalls, 3)
        clock.advance(3_600)
        h.coordinator.handleWake()
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 3, "nothing runs right after wake: the network is not back yet")
        clock.advance(7); h.coordinator.tick()
        XCTAssertEqual(h.codex.totalCalls, 3)
        clock.advance(1); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 4, "first Codex profile after the wake delay")
        XCTAssertEqual(h.claude.totalCalls, 2, "cheap file reads catch up at once")
        clock.advance(4); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 5)
        clock.advance(4); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 6)
        for _ in 0..<5 { h.coordinator.tick() }
        XCTAssertEqual(h.codex.totalCalls, 6, "exactly one refresh per profile")
    }

    func testWakeCancelsAttemptsThatStraddledTheSleepAndDropsTheirLateAnswers() async {
        let h = harness()
        let target = codexTarget()
        h.codex.setGated(true)
        h.coordinator.setTargets([target])
        h.coordinator.tick()
        await eventually("started") { h.codex.inFlight == 1 }
        h.coordinator.handleWake()
        XCTAssertFalse(h.coordinator.isRunning(target.subject))
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.isRefreshing, false)
        h.codex.setGated(false)
        await eventually("provider unwound") { h.codex.inFlight == 0 }
        try? await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertNil(h.coordinator.snapshot(for: target.subject)?.measurement, "the straddling attempt's answer is ignored")
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .pending)
    }

    func testWakeDoesNotCancelARateLimitPause() async {
        let h = harness(codexScript: { _, _ in .failure(UsageReadFailure(.rateLimited(until: nil), retryAfter: 1_200)) })
        let target = codexTarget()
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        let retry = clock.now.addingTimeInterval(1_200)
        clock.advance(100); h.coordinator.handleWake()
        XCTAssertGreaterThanOrEqual(h.coordinator.nextDue(target.subject) ?? .distantPast, retry)
    }

    // MARK: Backoff and rate limits

    func testFailuresBackOffExponentiallyUpToTheCapAndSuccessResets() async {
        let h = harness(claudeScript: { _, n in n <= 9 ? .failure(UsageReadFailure(.unavailable(.cacheUnreadable))) : .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "claude", name: nil, windows: [QuotaWindow(id: "five_hour", durationMinutes: 300, usedPercent: 3, resetsAt: nil, measuredAt: Date())!])],
            measuredAt: Date(), staleAfter: 900)) })
        let target = claudeTarget()
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        for expected in [60.0, 120, 240, 480, 960, 1_800, 1_800, 1_800] {
            XCTAssertEqual(h.coordinator.nextDue(target.subject)?.timeIntervalSince(clock.now), expected)
            let before = h.claude.totalCalls
            clock.advance(expected - 1); h.coordinator.tick(); await h.coordinator.waitForIdle()
            XCTAssertEqual(h.claude.totalCalls, before, "not retried early")
            clock.advance(1); h.coordinator.tick(); await h.coordinator.waitForIdle()
            XCTAssertEqual(h.claude.totalCalls, before + 1)
        }
        XCTAssertEqual(h.coordinator.failureCount(target.subject), 9)
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.consecutiveFailures, 9)
        XCTAssertEqual(h.coordinator.nextDue(target.subject)?.timeIntervalSince(clock.now), 1_800)
        clock.advance(1_800); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.failureCount(target.subject), 0)
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .available)
        XCTAssertEqual(h.coordinator.nextDue(target.subject)?.timeIntervalSince(clock.now), 45)
    }

    func testRateLimitDelayIsHonouredAndBoundedAndAppliesToManualRefresh() async {
        for (requested, expected) in [(1_200.0 as TimeInterval?, 1_200.0), (nil, 900), (5, 60), (99_999, 3_600)] {
            let h = harness(codexScript: { _, _ in .failure(UsageReadFailure(.rateLimited(until: nil), diagnostic: "rate limited", retryAfter: requested)) })
            let target = codexTarget()
            h.coordinator.setTargets([target])
            let start = clock.now
            h.coordinator.tick(); await h.coordinator.waitForIdle()
            let until = start.addingTimeInterval(expected)
            XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .rateLimited(until: until), "requested \(String(describing: requested))")
            clock.advance(10)
            XCTAssertEqual(h.coordinator.refreshNow(target.subject), .rateLimited(until: until), "manual refresh respects the limit")
            clock.advance(expected - 11); h.coordinator.tick()
            XCTAssertEqual(h.codex.totalCalls, 1, "no attempt before the limit ends")
            clock.advance(1); h.coordinator.tick(); await h.coordinator.waitForIdle()
            XCTAssertEqual(h.codex.totalCalls, 2)
        }
    }

    // MARK: Manual refresh

    func testManualRefreshResultsAndCooldown() async {
        let h = harness()
        let target = codexTarget()
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .unknownSubject)
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        let started = clock.now
        clock.advance(1)
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .tooSoon(until: started.addingTimeInterval(5)))
        clock.advance(4)
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .accepted, "refreshing does not wait for the regular interval")
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .alreadyRunning)
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 2)
        h.coordinator.setEnabled(monitoring: true, codex: false, claude: true)
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .disabled)
    }

    func testRefreshAllStartsEveryFreeSlotAndQueuesTheRest() async {
        let h = harness(policy: noStagger())
        let targets = (0..<2).map { _ in codexTarget() } + [claudeTarget()]
        h.coordinator.setTargets(targets)
        clock.advance(100)
        let results = h.coordinator.refreshAllNow()
        XCTAssertEqual(Set(results.keys), Set(targets.map(\.subject)))
        XCTAssertTrue(results.values.allSatisfy { $0 == .accepted || $0 == .alreadyRunning })
        await h.coordinator.waitForIdle()
        for target in targets { XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .available) }
        XCTAssertEqual(h.codex.maxInFlight, 1)
    }

    // MARK: Switches and preflight

    func testDisablingStopsAllWorkAndReenablingRefreshesAtOnce() async {
        let h = harness(policy: noStagger())
        let codex = codexTarget(), claude = claudeTarget()
        h.coordinator.setTargets([codex, claude])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertNotNil(h.coordinator.snapshot(for: codex.subject)?.measurement)
        h.coordinator.setEnabled(monitoring: true, codex: false, claude: true)
        XCTAssertEqual(h.coordinator.snapshot(for: codex.subject)?.availability, .disabled)
        XCTAssertNil(h.coordinator.snapshot(for: codex.subject)?.measurement)
        XCTAssertEqual(h.coordinator.snapshot(for: claude.subject)?.availability, .available, "the other provider is unaffected")
        clock.advance(10_000); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 1, "a disabled provider makes no request")
        XCTAssertEqual(h.claude.totalCalls, 2)
        h.coordinator.setEnabled(monitoring: false, codex: true, claude: true)
        XCTAssertEqual(h.coordinator.snapshot(for: claude.subject)?.availability, .disabled)
        clock.advance(10_000); h.coordinator.tick()
        XCTAssertEqual(h.claude.totalCalls, 2, "the master switch stops everything")
        h.coordinator.setEnabled(monitoring: true, codex: true, claude: true)
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 2)
        XCTAssertEqual(h.claude.totalCalls, 3)
        XCTAssertEqual(h.coordinator.snapshot(for: codex.subject)?.availability, .available)
    }

    func testDisablingCancelsAnInFlightRead() async {
        let h = harness()
        let target = codexTarget()
        h.codex.setGated(true)
        h.coordinator.setTargets([target]); h.coordinator.tick()
        await eventually("started") { h.codex.inFlight == 1 }
        h.coordinator.setEnabled(monitoring: false, codex: true, claude: true)
        XCTAssertFalse(h.coordinator.isRunning(target.subject))
        await eventually("provider unwound") { h.codex.inFlight == 0 }
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .disabled)
    }

    func testPreflightFailureMakesNoRequestAndIsNotAFailureCount() async {
        let h = harness()
        let target = codexTarget()
        h.codex.setPreflight(UsageReadFailure(.unavailable(.executableMissing), diagnostic: "no codex executable"))
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.codex.totalCalls, 0)
        let snapshot = h.coordinator.snapshot(for: target.subject)
        XCTAssertEqual(snapshot?.availability, .unavailable(.executableMissing))
        XCTAssertEqual(snapshot?.consecutiveFailures, 0)
        XCTAssertEqual(h.coordinator.nextDue(target.subject)?.timeIntervalSince(clock.now), 600)
        h.codex.setPreflight(nil)
        clock.advance(600); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .available, "recovers by itself once the executable exists")
    }

    // MARK: Failure semantics

    func testTransientFailureKeepsStaleNumbersButIdentityFailuresDropThem() async throws {
        let clock = self.clock
        let h = harness(codexScript: { _, n in
            switch n {
            case 1: return .measurement(UsageMeasurement(
                limits: [QuotaLimit(id: "codex", name: nil, windows: [QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 40, resetsAt: clock.now.addingTimeInterval(7_200), measuredAt: clock.now)!])],
                measuredAt: clock.now, staleAfter: 900))
            case 2: return .failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "timed out"))
            default: return .failure(UsageReadFailure(.authenticationRequired, diagnostic: "signed out"))
            }
        })
        let target = codexTarget()
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        clock.advance(1_000)
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .accepted); await h.coordinator.waitForIdle()
        var snapshot = try XCTUnwrap(h.coordinator.snapshot(for: target.subject))
        XCTAssertEqual(snapshot.availability, .unavailable(.timeout))
        XCTAssertEqual(snapshot.measurement?.windows.first?.usedPercent, 40, "last known numbers stay visible")
        XCTAssertEqual(snapshot.freshness(at: clock.now), .stale, "…and are marked stale by their age")
        XCTAssertEqual(snapshot.consecutiveFailures, 1)
        clock.advance(10)
        XCTAssertEqual(h.coordinator.refreshNow(target.subject), .accepted); await h.coordinator.waitForIdle()
        snapshot = try XCTUnwrap(h.coordinator.snapshot(for: target.subject))
        XCTAssertEqual(snapshot.availability, .authenticationRequired)
        XCTAssertNil(snapshot.measurement, "numbers of a possibly different account are never kept")
    }

    func testNeutralOutcomesAreNotFailures() async {
        let h = harness(claudeScript: { _, _ in .failure(UsageReadFailure(.notConfigured)) })
        let target = claudeTarget()
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .notConfigured)
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.consecutiveFailures, 0)
        XCTAssertEqual(h.coordinator.nextDue(target.subject)?.timeIntervalSince(clock.now), 45, "keeps the normal cheap interval, no backoff")
    }

    func testAProviderThatIgnoresCancellationCannotHoldTheCoordinatorPastTheWatchdog() async {
        let h = harness(sleep: { _ in })   // the watchdog fires immediately
        let target = codexTarget()
        h.codex.setGated(true, honorsCancellation: false)
        h.coordinator.setTargets([target])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        let snapshot = h.coordinator.snapshot(for: target.subject)
        XCTAssertEqual(snapshot?.availability, .unavailable(.timeout))
        XCTAssertEqual(snapshot?.isRefreshing, false)
        XCTAssertFalse(h.coordinator.isRunning(target.subject), "the main actor was never blocked")
        h.codex.setGated(false)
        await eventually("stuck read finally returns") { h.codex.inFlight == 0 }
        try? await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertEqual(h.coordinator.snapshot(for: target.subject)?.availability, .unavailable(.timeout), "its late answer is dropped")
        XCTAssertNil(h.coordinator.snapshot(for: target.subject)?.measurement)
    }

    // MARK: Subject lifecycle

    func testChangedOrRemovedTargetsNeverKeepOrReceiveOldNumbers() async {
        let h = harness()
        let id = UUID()
        let first = codexTarget(id, home: "/tmp/as-test/home-a")
        h.coordinator.setTargets([first])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertNotNil(h.coordinator.snapshot(for: first.subject)?.measurement)
        // Same profile, different folder: the old numbers do not carry over.
        let moved = codexTarget(id, home: "/tmp/as-test/home-b")
        h.coordinator.setTargets([moved])
        XCTAssertNil(h.coordinator.snapshot(for: moved.subject)?.measurement)
        XCTAssertEqual(h.coordinator.snapshot(for: moved.subject)?.availability, .pending)
        // Removal while a read is running: the late answer is dropped.
        h.codex.setGated(true)
        clock.advance(1)
        h.coordinator.tick()
        await eventually("started") { h.codex.inFlight == 1 }
        h.coordinator.setTargets([])
        XCTAssertNil(h.coordinator.snapshot(for: moved.subject))
        h.codex.setGated(false)
        await eventually("unwound") { h.codex.inFlight == 0 }
        try? await Task.sleep(nanoseconds: 20_000_000)
        XCTAssertNil(h.coordinator.snapshot(for: moved.subject))
        XCTAssertNil(h.coordinator.nextDue(moved.subject))
    }

    func testTwoProfilesOnOneAccountAreWithheldUntilTheCollisionEnds() async {
        let clock = self.clock
        let bothSame: ScriptedUsageProvider.Script = { _, _ in
            .measurement(UsageMeasurement(limits: [QuotaLimit(id: "codex", name: nil, windows: [QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 10, resetsAt: nil, measuredAt: clock.now)!])],
                                          measuredAt: clock.now, staleAfter: 900, accountFingerprint: "same-account"))
        }
        let h = harness(policy: noStagger(), codexScript: bothSame)
        let a = codexTarget(), b = codexTarget()
        h.coordinator.setTargets([a, b])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        for target in [a, b] {
            let snapshot = h.coordinator.snapshot(for: target.subject)
            XCTAssertEqual(snapshot?.availability, .unverified(.sameAccountAsAnotherProfile))
            XCTAssertNil(snapshot?.measurement, "a number that may belong to the other profile is not shown")
        }
        // Profile B is signed into a different account now.
        h.codex.setScript { target, _ in
            .measurement(UsageMeasurement(limits: [QuotaLimit(id: "codex", name: nil, windows: [QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 10, resetsAt: nil, measuredAt: clock.now)!])],
                                          measuredAt: clock.now, staleAfter: 900, accountFingerprint: target.subject == b.subject ? "other-account" : "same-account"))
        }
        clock.advance(10)
        XCTAssertEqual(h.coordinator.refreshNow(b.subject), .accepted)
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.snapshot(for: b.subject)?.availability, .available)
        XCTAssertEqual(h.coordinator.snapshot(for: a.subject)?.availability, .available, "the released profile is refreshed without waiting for its interval")
        XCTAssertNotNil(h.coordinator.snapshot(for: a.subject)?.measurement)
    }

    func testTheLoopRunsTicksUntilStopped() async {
        let ticks = TickCounter()
        let h = harness(sleep: { duration in
            if duration == .seconds(15) { await ticks.hit(); try await Task.sleep(nanoseconds: 1_000_000) } else {
                let (seconds, attoseconds) = duration.components
                let nanos = UInt64(max(0, seconds)) &* 1_000_000_000 &+ UInt64(max(0, attoseconds) / 1_000_000_000)
                try await Task.sleep(nanoseconds: nanos)
            }
        })
        let target = claudeTarget()
        h.coordinator.setTargets([target])
        h.coordinator.start(); h.coordinator.start()   // a second start is a no-op
        await eventually("refreshed by the loop") { h.coordinator.snapshot(for: target.subject)?.availability == .available }
        h.coordinator.stop()
        let calls = h.claude.totalCalls
        clock.advance(10_000)
        try? await Task.sleep(nanoseconds: 30_000_000)
        XCTAssertEqual(h.claude.totalCalls, calls, "stopped means stopped")
        XCTAssertFalse(h.coordinator.isRunning(target.subject))
        let seen = await ticks.count
        XCTAssertGreaterThan(seen, 0)
    }
}

private actor TickCounter {
    var count = 0
    func hit() { count += 1 }
}

// MARK: Antigravity scheduling (AS-007)

final class UsedBox: @unchecked Sendable {
    private let lock = NSLock(); private var stored: Double
    init(_ value: Double) { stored = value }
    var value: Double { get { lock.withLock { stored } } set { lock.withLock { stored = newValue } } }
}

@MainActor
final class AntigravityUsageSchedulingTests: XCTestCase {
    private let clock = TestClock()

    private func target(_ id: UUID = UUID()) -> UsageTarget {
        UsageTarget(subject: UsageSubject(provider: .antigravity, profileID: id), location: .antigravity(profileID: id))
    }
    private func codexTarget() -> UsageTarget {
        let id = UUID()
        return UsageTarget(subject: UsageSubject(provider: .codex, profileID: id), location: .codex(home: URL(fileURLWithPath: "/tmp/as-test/codex"), validate: {}))
    }
    private func ok() -> ScriptedUsageProvider.Script {
        let clock = self.clock
        return { _, _ in .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "g", name: "Group", windows: [QuotaWindow(id: "five", durationMinutes: 300, usedPercent: 20, resetsAt: clock.now.addingTimeInterval(3_600), measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900, attribution: .antigravityCLI)) }
    }
    private struct Harness { let coordinator: UsageRefreshCoordinator; let agy: ScriptedUsageProvider; let codex: ScriptedUsageProvider }
    private func harness(script: ScriptedUsageProvider.Script? = nil) -> Harness {
        let agy = ScriptedUsageProvider(source: .antigravityCLI, script: script ?? ok())
        let codex = ScriptedUsageProvider(source: .codexAppServer, script: ok())
        let clock = self.clock
        return Harness(coordinator: UsageRefreshCoordinator(providers: [agy, codex], now: { clock.now }), agy: agy, codex: codex)
    }

    func testRefreshesAboutEveryFiveMinutesFromTheEndOfTheLastRead() async {
        let h = harness(); let t = target()
        XCTAssertEqual(h.coordinator.policy.antigravityInterval, 300)
        h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 1)
        clock.advance(299); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 1, "not due yet")
        clock.advance(2); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 2)
        XCTAssertEqual(h.coordinator.snapshot(for: t.subject)?.measurement?.attribution, .antigravityCLI)
    }

    /// Each `agy` start writes a log file of its own, so identical readings slow the cadence down (AS-008).
    func testUnchangedReadingsSlowTheCadenceAndAChangeRestoresIt() async {
        let used = UsedBox(20)
        let clock = self.clock
        let h = harness(script: { _, _ in .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "g", name: "Group", windows: [QuotaWindow(id: "five", durationMinutes: 300, usedPercent: used.value, resetsAt: nil, measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900, attribution: .antigravityCLI)) })
        let t = target()
        h.coordinator.setTargets([t])
        func step(_ seconds: TimeInterval) async { clock.advance(seconds); h.coordinator.tick(); await h.coordinator.waitForIdle() }
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        await step(301); XCTAssertEqual(h.agy.totalCalls, 2)
        await step(301); XCTAssertEqual(h.agy.totalCalls, 3, "third read is the second identical one")
        await step(301); XCTAssertEqual(h.agy.totalCalls, 3, "quiet: the next read waits ten minutes")
        await step(300); XCTAssertEqual(h.agy.totalCalls, 4)
        XCTAssertLessThanOrEqual(h.coordinator.policy.antigravityQuietInterval, AntigravityUsageDecoder.staleAfter)
        used.value = 35
        await step(601); XCTAssertEqual(h.agy.totalCalls, 5)
        await step(301); XCTAssertEqual(h.agy.totalCalls, 6, "a change brings the five-minute cadence back")
    }

    func testAWakeRestoresTheNormalCadence() async {
        let h = harness(); let t = target()
        h.coordinator.setTargets([t])
        func step(_ seconds: TimeInterval) async { clock.advance(seconds); h.coordinator.tick(); await h.coordinator.waitForIdle() }
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        await step(301); await step(301)
        XCTAssertEqual(h.agy.totalCalls, 3)
        h.coordinator.handleWake()
        await step(9); XCTAssertEqual(h.agy.totalCalls, 4, "one staggered read after the wake")
        await step(301); XCTAssertEqual(h.agy.totalCalls, 5, "after a wake the count starts over")
    }

    func testOtherProvidersKeepTheirOwnCadenceWhenUnchanged() async {
        let h = harness(); let c = codexTarget()
        h.coordinator.setTargets([c])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        for _ in 0..<3 { clock.advance(301); h.coordinator.tick(); await h.coordinator.waitForIdle() }
        XCTAssertEqual(h.codex.totalCalls, 4, "Codex is read every five minutes whether or not the numbers moved")
    }

    func testSharesTheSingleSubprocessSlotWithCodex() async {
        let h = harness(); let a = target(), c = codexTarget()
        h.agy.setGated(true); h.codex.setGated(true)
        var policy = h.coordinator.policy; policy.startupStagger = 0
        let coordinator = UsageRefreshCoordinator(providers: [h.agy, h.codex], policy: policy, now: { [clock] in clock.now })
        coordinator.setTargets([a, c])
        coordinator.tick()
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(h.agy.inFlight + h.codex.inFlight, 1, "one subprocess at a time across providers")
        h.agy.setGated(false); h.codex.setGated(false)
        await coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 1); XCTAssertEqual(h.codex.totalCalls, 1)
    }

    func testFailuresBackOffAndSuccessResets() async {
        let clock = self.clock
        let h = harness(script: { _, n in n <= 2 ? .failure(UsageReadFailure(.unavailable(.timeout))) : .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "g", name: "G", windows: [QuotaWindow(id: "w", durationMinutes: 300, usedPercent: 1, resetsAt: nil, measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900, attribution: .antigravityCLI)) })
        let t = target(); h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.failureCount(t.subject), 1)
        clock.advance(299); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 1, "the base interval still applies when it is longer than the backoff")
        clock.advance(2); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.failureCount(t.subject), 2)
        clock.advance(601); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.coordinator.failureCount(t.subject), 0)
        XCTAssertEqual(h.coordinator.snapshot(for: t.subject)?.availability, .available)
    }

    func testLastMeasurementSurvivesAFailureAndTurnsStaleByAge() async {
        let clock = self.clock
        let h = harness(script: { _, n in n == 1 ? .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "g", name: "G", windows: [QuotaWindow(id: "w", durationMinutes: 300, usedPercent: 5, resetsAt: nil, measuredAt: clock.now)!])],
            measuredAt: clock.now, staleAfter: 900, attribution: .antigravityCLI)) : .failure(UsageReadFailure(.unavailable(.timeout))) })
        let t = target(); h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        clock.advance(400); h.coordinator.tick(); await h.coordinator.waitForIdle()
        let snapshot = h.coordinator.snapshot(for: t.subject)
        XCTAssertEqual(snapshot?.availability, .unavailable(.timeout))
        XCTAssertTrue(snapshot?.hasDisplayableMeasurement == true)
        XCTAssertEqual(snapshot?.freshness(at: clock.now.addingTimeInterval(600)), .stale)
    }

    func testRateLimitAndManualRefreshCooldownAreHonoured() async {
        let h = harness(script: { _, _ in .failure(UsageReadFailure(.rateLimited(until: nil), retryAfter: 1_200)) })
        let t = target(); h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        if case .rateLimited = h.coordinator.refreshNow(t.subject) {} else { XCTFail("a rate-limit pause is never bypassed manually") }
        clock.advance(1_201)
        XCTAssertEqual(h.coordinator.refreshNow(t.subject), .accepted)
        await h.coordinator.waitForIdle()
        clock.advance(1)
        if case .rateLimited = h.coordinator.refreshNow(t.subject) {} else { XCTFail("paused again") }
    }

    func testManualRefreshCooldown() async {
        let h = harness(); let t = target(); h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        clock.advance(2)
        if case .tooSoon = h.coordinator.refreshNow(t.subject) {} else { XCTFail("5 s cooldown") }
        clock.advance(4)
        XCTAssertEqual(h.coordinator.refreshNow(t.subject), .accepted)
        await h.coordinator.waitForIdle()
    }

    func testDisableSwitchesStopAllRequestsAndLeaveCodexAlone() async {
        let h = harness(); let a = target(), c = codexTarget()
        h.coordinator.setTargets([a, c])
        h.coordinator.setEnabled(monitoring: true, codex: true, claude: true, antigravity: false)
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        clock.advance(3); h.coordinator.tick(); await h.coordinator.waitForIdle()   // the startup stagger of the second subprocess profile
        XCTAssertEqual(h.agy.totalCalls, 0)
        XCTAssertEqual(h.coordinator.snapshot(for: a.subject)?.availability, .disabled)
        XCTAssertEqual(h.coordinator.refreshNow(a.subject), .disabled)
        XCTAssertEqual(h.codex.totalCalls, 1, "Codex keeps running")
        h.coordinator.setEnabled(monitoring: false, codex: true, claude: true, antigravity: true)
        XCTAssertEqual(h.coordinator.refreshNow(a.subject), .disabled, "the master switch wins")
        h.coordinator.setEnabled(monitoring: true, codex: true, claude: true, antigravity: true)
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 1)
    }

    func testWakeCausesOneDelayedRefreshNotABurst() async {
        let h = harness(); let a = target(), b = target()
        h.coordinator.setTargets([a, b])
        for _ in 0..<2 { clock.advance(3); h.coordinator.tick(); await h.coordinator.waitForIdle() }
        let before = h.agy.totalCalls
        clock.advance(8 * 3_600)
        h.coordinator.handleWake()
        h.coordinator.tick()
        XCTAssertEqual(h.agy.totalCalls, before, "nothing during the wake hold")
        clock.advance(9); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, before + 1, "first profile after the hold")
        clock.advance(4); h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, before + 2, "the next one is staggered")
        for _ in 0..<5 { h.coordinator.tick() }
        await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, before + 2)
    }

    func testUnavailableToolMakesNoRequestAndRechecksSlowly() async {
        let h = harness()
        h.agy.setPreflight(UsageReadFailure(.unavailable(.executableMissing)))
        let t = target(); h.coordinator.setTargets([t])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertEqual(h.agy.totalCalls, 0)
        XCTAssertEqual(h.coordinator.snapshot(for: t.subject)?.availability, .unavailable(.executableMissing))
        clock.advance(300); h.coordinator.tick()
        XCTAssertEqual(h.agy.totalCalls, 0)
        XCTAssertEqual(h.coordinator.nextDue(t.subject), clock.now.addingTimeInterval(300), "re-checked every 10 minutes")
    }

    func testNumbersNeverCrossProfiles() async {
        let h = harness(script: { target, _ in .measurement(UsageMeasurement(
            limits: [QuotaLimit(id: "g", name: "G", windows: [QuotaWindow(id: "w", durationMinutes: 300, usedPercent: target.subject.profileID.uuidString.hashValue % 2 == 0 ? 10 : 10, resetsAt: nil, measuredAt: Date(timeIntervalSince1970: 1_790_000_000))!])],
            measuredAt: Date(timeIntervalSince1970: 1_790_000_000), staleAfter: 900, attribution: .antigravityCLI)) })
        let a = target(), b = target()
        h.coordinator.setTargets([a])
        h.coordinator.tick(); await h.coordinator.waitForIdle()
        XCTAssertNotNil(h.coordinator.snapshot(for: a.subject)?.measurement)
        h.coordinator.setTargets([b])
        XCTAssertNil(h.coordinator.snapshot(for: a.subject), "a removed profile keeps nothing")
        XCTAssertNil(h.coordinator.snapshot(for: b.subject)?.measurement, "a new profile does not inherit another profile's numbers")
    }
}
