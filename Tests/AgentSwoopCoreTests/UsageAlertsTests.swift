import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Synthetic data only: no provider, process, network or notification centre is involved.
private let base = Date(timeIntervalSince1970: 1_790_000_000)

private struct Fixture {
    let profile = UUID()
    let provider: ProviderID
    init(_ provider: ProviderID = .codex) { self.provider = provider }
    var subject: UsageSubject { UsageSubject(provider: provider, profileID: profile) }

    func key(_ window: String = "primary", limit: String = "general") -> UsageWindowKey {
        UsageWindowKey(provider: provider, profileID: profile, limitID: limit, windowID: window)
    }

    /// One snapshot with one window per entry (id, remaining percent, resets in seconds or nil).
    func snapshot(_ windows: [(String, Double, TimeInterval?)], at measured: Date, availability: UsageAvailability = .available,
                  staleAfter: TimeInterval = 900, attribution: UsageAttribution = .account) -> UsageSnapshot {
        var value = UsageSnapshot(subject: subject, source: provider == .antigravity ? .antigravityCLI : .codexAppServer, availability: availability)
        let quota = windows.map { QuotaWindow(id: $0.0, durationMinutes: 300, usedPercent: 100 - $0.1, resetsAt: $0.2.map { measured.addingTimeInterval($0) }, measuredAt: measured)! }
        value.measurement = UsageMeasurement(limits: [QuotaLimit(id: "general", name: nil, windows: quota)], measuredAt: measured, staleAfter: staleAfter, attribution: attribution)
        value.lastSuccess = measured; value.lastAttempt = measured
        return value
    }
}

private func observations(_ snapshots: [UsageSnapshot], now: Date) -> [UsageObservation] {
    UsageObservations.collect(Dictionary(uniqueKeysWithValues: snapshots.map { ($0.subject, $0) }), now: now)
}

private func settings(_ mutate: (inout UsageAlertSettings) -> Void = { _ in }) -> UsageAlertSettings {
    var value = UsageAlertSettings(); value.notificationsEnabled = true; mutate(&value); return value
}

private func describe(_ key: UsageWindowKey, _ limit: String?, _ minutes: Int?) -> String { key.provider.rawValue + "/" + key.windowID }

final class MenuBarIndicatorTests: XCTestCase {
    override func setUp() { L10n.setSessionLanguage(.english) }

    private func indicator(_ s: UsageAlertSettings, _ snapshots: [UsageSnapshot], now: Date = base) -> MenuBarIndicator {
        MenuBarIndicatorModel.indicator(settings: s, snapshots: Dictionary(uniqueKeysWithValues: snapshots.map { ($0.subject, $0) }), now: now, describe: describe)
    }

    func testDefaultIsIconOnlyAndNotificationsAreOff() {
        let value = UsageAlertSettings()
        XCTAssertEqual(value.menuBarMode, .iconOnly)
        XCTAssertFalse(value.notificationsEnabled)
        let fixture = Fixture()
        let result = indicator(value, [fixture.snapshot([("primary", 5, 3_600)], at: base)])
        XCTAssertEqual(result, MenuBarIndicator(), "icon-only never shows anything beside the icon")
    }

    func testSelectedWindowShowsTheRemainingPercentAndItsLevel() {
        let fixture = Fixture()
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        let result = indicator(chosen, [fixture.snapshot([("primary", 42.9, 3_600)], at: base)])
        XCTAssertEqual(result.style, .percent)
        XCTAssertEqual(result.text, "42%", "rounded down, never up")
        XCTAssertEqual(result.level, .healthy)
        XCTAssertFalse(result.isStale)
        let low = indicator(chosen, [fixture.snapshot([("primary", 8, 3_600)], at: base)])
        XCTAssertEqual(low.level, .critical)
        let warn = indicator(chosen, [fixture.snapshot([("primary", 25, 3_600)], at: base)])
        XCTAssertEqual(warn.level, .warning)
    }

    func testMissingUsageIsNeverZeroOrFull() {
        let fixture = Fixture()
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        for snapshots in [[], [UsageSnapshot(subject: fixture.subject, source: .codexAppServer, availability: .pending)],
                          [UsageSnapshot(subject: fixture.subject, source: .codexAppServer, availability: .unavailable(.executableMissing))]] {
            let result = indicator(chosen, snapshots)
            XCTAssertEqual(result.style, .unavailable)
            XCTAssertEqual(result.text, "—")
            XCTAssertFalse(result.text?.contains("0%") ?? false)
            XCTAssertFalse(result.text?.contains("100") ?? false)
        }
        var none = chosen; none.selectedWindows = []
        XCTAssertEqual(indicator(none, []).text, "—", "no chosen window is shown as a dash, not as a number")
    }

    func testStaleValuesAreMarkedAndAFailedRefreshKeepsThemStale() {
        let fixture = Fixture()
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        let old = fixture.snapshot([("primary", 60, 100_000)], at: base.addingTimeInterval(-3_600))
        let stale = indicator(chosen, [old])
        XCTAssertEqual(stale.text, "~60%")
        XCTAssertTrue(stale.isStale)
        XCTAssertEqual(stale.level, .unknown, "a last-known value is never coloured like a current one")
        let failed = fixture.snapshot([("primary", 60, 100_000)], at: base, availability: .unavailable(.timeout))
        XCTAssertEqual(indicator(chosen, [failed]).text, "~60%", "after a failed attempt the number is last-known")
    }

    func testAPassedResetIsNotTurnedIntoAFullWindow() {
        let fixture = Fixture()
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        let snapshot = fixture.snapshot([("primary", 2, 600)], at: base)
        let after = base.addingTimeInterval(1_200)
        let result = indicator(chosen, [snapshot], now: after)
        XCTAssertEqual(result.style, .unavailable)
        XCTAssertEqual(result.text, "—")
    }

    func testLowestOfSelectedUsesTheLowestFreshWindowAndAdmitsGaps() {
        let fixture = Fixture(), other = Fixture(.claudeCode)
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .lowestOfSelected
        chosen.selectedWindows = [fixture.key("primary"), fixture.key("secondary"), other.key("five_hour")]
        let a = fixture.snapshot([("primary", 70, 3_600), ("secondary", 35, 9_000)], at: base)
        let none = indicator(chosen, [a])
        XCTAssertEqual(none.text, "35%*", "the third chosen window has no reading, which is admitted with a star")
        XCTAssertTrue(none.tooltip.contains(L10n.text("menubar.tooltip.partial", 1)))
        let b = other.snapshot([("five_hour", 12, 3_600)], at: base)
        let all = indicator(chosen, [a, b])
        XCTAssertEqual(all.text, "12%")
        XCTAssertEqual(all.level, .warning)
        // Windows that are not chosen never count.
        let unchosen = fixture.snapshot([("primary", 70, 3_600), ("secondary", 35, 9_000), ("extra", 1, 100)], at: base)
        XCTAssertEqual(indicator(chosen, [unchosen, b]).text, "12%")
        // Only stale data: last-known, no colour.
        let stale = indicator(chosen, [fixture.snapshot([("primary", 70, 100_000), ("secondary", 35, 100_000)], at: base.addingTimeInterval(-7_200))])
        XCTAssertEqual(stale.text, "~35%")
        XCTAssertTrue(stale.isStale)
    }

    func testWarningBadgeFollowsFreshLowWindowsOnly() {
        let fixture = Fixture()
        var badge = UsageAlertSettings(); badge.menuBarMode = .warningBadge
        XCTAssertNil(indicator(badge, [fixture.snapshot([("primary", 80, 3_600)], at: base)]).text, "healthy usage shows only the icon")
        let warning = indicator(badge, [fixture.snapshot([("primary", 25, 3_600)], at: base)])
        XCTAssertEqual(warning.style, .badge); XCTAssertEqual(warning.level, .warning)
        let critical = indicator(badge, [fixture.snapshot([("primary", 25, 3_600), ("secondary", 0, 3_600)], at: base)])
        XCTAssertEqual(critical.level, .critical)
        // Only last-known low values: a hollow marker, never the current-warning colour.
        let stale = indicator(badge, [fixture.snapshot([("primary", 5, 100_000)], at: base.addingTimeInterval(-7_200))])
        XCTAssertEqual(stale.text, "○"); XCTAssertTrue(stale.isStale); XCTAssertEqual(stale.level, .unknown)
        // A window whose reset passed contributes nothing.
        XCTAssertNil(indicator(badge, [fixture.snapshot([("primary", 5, 60)], at: base)], now: base.addingTimeInterval(600)).text)
        // Missing data: nothing, rather than a warning or a healthy claim.
        XCTAssertNil(indicator(badge, []).text)
    }

    func testAntigravityCLIUsageIsNeverPresentedAsVerifiedDesktopUsage() {
        let fixture = Fixture(.antigravity)
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        let result = indicator(chosen, [fixture.snapshot([("primary", 50, 3_600)], at: base, attribution: .antigravityCLI)])
        XCTAssertTrue(result.tooltip.contains(L10n.text("usage.source.antigravityCLI.help")))
        let verified = indicator(chosen, [Fixture(.codex).snapshot([("primary", 50, 3_600)], at: base)])
        XCTAssertFalse(verified.tooltip.contains(L10n.text("usage.source.antigravityCLI.help")))
    }

    func testIndicatorBuildsOnlyFromTheSnapshotsItIsGiven() {
        // No provider or coordinator type is reachable from the model: a pure function of its inputs.
        let fixture = Fixture()
        var chosen = UsageAlertSettings(); chosen.menuBarMode = .selectedWindow; chosen.selectedWindows = [fixture.key()]
        let snapshot = fixture.snapshot([("primary", 42, 3_600)], at: base)
        XCTAssertEqual(indicator(chosen, [snapshot]), indicator(chosen, [snapshot]))
    }
}

final class UsageAlertSettingsTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "agentswoop.alerts.\(UUID().uuidString)"
        let value = UserDefaults(suiteName: name)!
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        return value
    }

    func testSettingsPersistAndSurviveARestart() {
        let suite = defaults()
        let fixture = Fixture()
        var value = UsageAlertSettings()
        value.menuBarMode = .lowestOfSelected; value.selectedWindows = [fixture.key(), fixture.key("secondary")]
        value.notificationsEnabled = true; value.categories.recovered = false; value.warningThreshold = 40; value.criticalThreshold = 15
        UsageAlertSettingsStore(defaults: suite).save(value)
        XCTAssertEqual(UsageAlertSettingsStore(defaults: suite).load(), value)
    }

    func testNothingStoredOrCorruptStoredMeansIconOnlyAndNotificationsOff() {
        let suite = defaults()
        XCTAssertEqual(UsageAlertSettingsStore(defaults: suite).load(), UsageAlertSettings())
        suite.set(Data("not json".utf8), forKey: UsageAlertSettingsStore.key)
        XCTAssertEqual(UsageAlertSettingsStore(defaults: suite).load().menuBarMode, .iconOnly)
        XCTAssertFalse(UsageAlertSettingsStore(defaults: suite).load().notificationsEnabled)
    }

    func testThresholdsAreKeptConsistent() {
        var value = UsageAlertSettings(); value.warningThreshold = 12; value.criticalThreshold = 40
        XCTAssertEqual(value.normalized.warningThreshold, 12)
        XCTAssertEqual(value.normalized.criticalThreshold, 11, "critical is always below warning")
        value.warningThreshold = 500; value.criticalThreshold = -3
        XCTAssertEqual(value.normalized.warningThreshold, 90)
        XCTAssertEqual(value.normalized.criticalThreshold, 1)
        value.warningThreshold = .nan
        XCTAssertEqual(value.normalized.warningThreshold, 30)
        let fixture = Fixture()
        value.selectedWindows = [fixture.key(), fixture.key()]
        XCTAssertEqual(value.normalized.selectedWindows.count, 1)
    }

    func testAnExistingInstallHasNoIndicatorPreferenceSoItKeepsTheIcon() {
        // 2.4.0 stored no usage-alert key: loading must produce the default, not an error.
        XCTAssertEqual(UsageAlertSettingsStore(defaults: defaults()).load().menuBarMode, .iconOnly)
    }
}

final class UsageAlertEngineTests: XCTestCase {
    override func setUp() { L10n.setSessionLanguage(.english) }

    private let fixture = Fixture()

    private func step(_ engine: inout UsageAlertEngine, remaining: Double, at seconds: TimeInterval, resets: TimeInterval? = 100_000,
                      settings value: UsageAlertSettings = settings(), window: String = "primary") -> [UsageAlertDelivery] {
        let measured = base.addingTimeInterval(seconds)
        return engine.evaluate(observations([fixture.snapshot([(window, remaining, resets)], at: measured)], now: measured), settings: value, now: measured)
    }

    private func kinds(_ deliveries: [UsageAlertDelivery]) -> [UsageAlertKind] {
        deliveries.compactMap { if case let .event(event) = $0 { event.kind } else { nil } }
    }

    func testStartingNeverNotifiesForAnAlreadyLowWindow() {
        var engine = UsageAlertEngine()
        XCTAssertEqual(step(&engine, remaining: 5, at: 0), [])
        XCTAssertEqual(step(&engine, remaining: 5, at: 60), [], "still low, nothing new crossed")
    }

    func testCrossingEachThresholdNotifiesOnceAndOnlyOnce() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 80, at: 0)
        XCTAssertEqual(kinds(step(&engine, remaining: 29, at: 60)), [.warning])
        XCTAssertEqual(step(&engine, remaining: 28, at: 120), [], "stays below the warning threshold")
        XCTAssertEqual(step(&engine, remaining: 20, at: 180), [])
        XCTAssertEqual(kinds(step(&engine, remaining: 9, at: 240)), [.critical])
        XCTAssertEqual(step(&engine, remaining: 8, at: 300), [])
        XCTAssertEqual(kinds(step(&engine, remaining: 0, at: 360)), [.exhausted])
        XCTAssertEqual(step(&engine, remaining: 0, at: 420), [], "no repeated exhausted notification")
    }

    func testThresholdsAreOwnerConfigurable() {
        var engine = UsageAlertEngine()
        let custom = settings { $0.warningThreshold = 50; $0.criticalThreshold = 20 }
        _ = step(&engine, remaining: 90, at: 0, settings: custom)
        XCTAssertEqual(kinds(step(&engine, remaining: 49, at: 60, settings: custom)), [.warning])
        XCTAssertEqual(kinds(step(&engine, remaining: 19, at: 120, settings: custom)), [.critical])
    }

    func testASkippedLevelIsNotAnnouncedSeparately() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 90, at: 0)
        XCTAssertEqual(kinds(step(&engine, remaining: 4, at: 60)), [.critical], "healthy to critical is one notification")
    }

    func testDisabledCategoriesAreSilent() {
        var engine = UsageAlertEngine()
        let quiet = settings { $0.categories.warning = false }
        _ = step(&engine, remaining: 90, at: 0, settings: quiet)
        XCTAssertEqual(step(&engine, remaining: 29, at: 60, settings: quiet), [])
        XCTAssertEqual(kinds(step(&engine, remaining: 9, at: 120, settings: quiet)), [.critical])
        var skipping = UsageAlertEngine()
        let noCritical = settings { $0.categories.critical = false }
        _ = step(&skipping, remaining: 90, at: 0, settings: noCritical)
        XCTAssertEqual(kinds(step(&skipping, remaining: 5, at: 60, settings: noCritical)), [.warning], "falls back to the warning that was also crossed")
        var off = UsageAlertEngine()
        let none = settings { $0.categories = UsageNotificationCategories(); $0.categories.warning = false; $0.categories.critical = false; $0.categories.exhausted = false; $0.categories.recovered = false }
        _ = step(&off, remaining: 90, at: 0, settings: none)
        XCTAssertEqual(step(&off, remaining: 0, at: 60, settings: none), [])
    }

    func testTheMasterSwitchSilencesEverythingButTracksLevels() {
        var engine = UsageAlertEngine()
        let off = settings { $0.notificationsEnabled = false }
        _ = step(&engine, remaining: 90, at: 0, settings: off)
        XCTAssertEqual(step(&engine, remaining: 3, at: 60, settings: off), [])
        // Switching notifications on later does not announce what already happened.
        XCTAssertEqual(step(&engine, remaining: 3, at: 120), [])
        XCTAssertEqual(kinds(step(&engine, remaining: 0, at: 180)), [.exhausted])
    }

    func testOnlyANewMeasurementCanChangeAnything() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 90, at: 100)
        XCTAssertEqual(step(&engine, remaining: 5, at: 100), [], "same measurement time: not a new reading")
        XCTAssertEqual(step(&engine, remaining: 5, at: 50), [], "an older reading is ignored")
        XCTAssertEqual(kinds(step(&engine, remaining: 5, at: 101)), [.critical])
    }

    func testStaleReadingsNeverNotify() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 90, at: 0)
        let measured = base.addingTimeInterval(60)
        let old = fixture.snapshot([("primary", 2, 100_000)], at: measured, staleAfter: 900)
        let later = measured.addingTimeInterval(5_000)
        XCTAssertEqual(engine.evaluate(observations([old], now: later), settings: settings(), now: later), [], "a last-known value is not a current crossing")
        let failed = fixture.snapshot([("primary", 2, 100_000)], at: measured, availability: .unavailable(.timeout))
        XCTAssertEqual(engine.evaluate(observations([failed], now: measured), settings: settings(), now: measured), [])
    }

    func testRecoveryNeedsAFreshMeasurementNotTheClock() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 50, at: 0, resets: 600)
        XCTAssertEqual(kinds(step(&engine, remaining: 0, at: 60, resets: 600)), [.exhausted])
        // The reset time passes with no new reading: the window disappears from the observations. Nothing is announced.
        let passed = base.addingTimeInterval(700)
        let snapshot = fixture.snapshot([("primary", 0, 600)], at: base.addingTimeInterval(60))
        XCTAssertEqual(observations([snapshot], now: passed), [])
        XCTAssertEqual(engine.evaluate([], settings: settings(), now: passed), [])
        // A fresh reading that shows the window is available again confirms the recovery.
        XCTAssertEqual(kinds(step(&engine, remaining: 100, at: 710, resets: 18_000 + 710)), [.recovered])
        XCTAssertEqual(step(&engine, remaining: 100, at: 770, resets: 18_000 + 710), [], "announced once")
    }

    func testRecoveryNeedsAHealthyFreshReadingAfterACriticalOne() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 50, at: 0)
        _ = step(&engine, remaining: 5, at: 60)
        XCTAssertEqual(step(&engine, remaining: 22, at: 120), [], "better, but still a warning: not recovered")
        XCTAssertEqual(kinds(step(&engine, remaining: 90, at: 180)), [.recovered])
        var warningOnly = UsageAlertEngine()
        _ = step(&warningOnly, remaining: 50, at: 0)
        _ = step(&warningOnly, remaining: 25, at: 60)
        XCTAssertEqual(step(&warningOnly, remaining: 90, at: 120), [], "a mere warning is not announced as a recovery")
        var disabled = UsageAlertEngine()
        let noRecovery = settings { $0.categories.recovered = false }
        _ = step(&disabled, remaining: 50, at: 0, settings: noRecovery)
        _ = step(&disabled, remaining: 0, at: 60, settings: noRecovery)
        XCTAssertEqual(step(&disabled, remaining: 90, at: 120, settings: noRecovery), [])
    }

    func testANumberWobblingAroundAThresholdDoesNotRepeat() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 50, at: 0)
        XCTAssertEqual(kinds(step(&engine, remaining: 29, at: 60)), [.warning])
        XCTAssertEqual(step(&engine, remaining: 31, at: 120), [], "within the margin: still the warning level")
        XCTAssertEqual(step(&engine, remaining: 29, at: 180), [], "no second warning")
        XCTAssertEqual(step(&engine, remaining: 40, at: 240), [], "back to healthy")
        XCTAssertEqual(kinds(step(&engine, remaining: 29, at: 300)), [.warning], "a genuinely new crossing notifies again")
    }

    func testWindowsOfTheSameProfileAreTrackedSeparately() {
        var engine = UsageAlertEngine()
        let start = base
        let first = fixture.snapshot([("primary", 80, 3_600), ("secondary", 80, 9_000)], at: start)
        _ = engine.evaluate(observations([first], now: start), settings: settings(), now: start)
        let next = start.addingTimeInterval(60)
        let second = fixture.snapshot([("primary", 20, 3_600), ("secondary", 75, 9_000)], at: next)
        let events = engine.evaluate(observations([second], now: next), settings: settings(), now: next)
        XCTAssertEqual(events.count, 1)
        if case let .event(event) = events.first { XCTAssertEqual(event.key.windowID, "primary") } else { XCTFail("expected an event") }
    }

    func testAWakeHoldsAndCombinesEvents() {
        var engine = UsageAlertEngine()
        let others = (0..<4).map { _ in Fixture() }
        let start = base
        let first = others.map { $0.snapshot([("primary", 80, 100_000)], at: start) }
        _ = engine.evaluate(observations(first, now: start), settings: settings(), now: start)
        let wake = start.addingTimeInterval(1_000)
        engine.noteWake(at: wake)
        let measured = wake.addingTimeInterval(10)
        let low = others.map { $0.snapshot([("primary", 5, 100_000)], at: measured) }
        XCTAssertEqual(engine.evaluate(observations(low, now: measured), settings: settings(), now: measured), [], "held right after the wake")
        XCTAssertNotNil(engine.pendingDue)
        let later = wake.addingTimeInterval(UsageAlertEngine.wakeHold + 1)
        let released = engine.evaluate(observations(low, now: later), settings: settings(), now: later)
        XCTAssertEqual(released.count, UsageAlertEngine.maximumIndividual + 1, "four events become two plus one summary")
        XCTAssertEqual(released.last, .summary(count: 2))
        XCTAssertNil(engine.pendingDue)
    }

    func testAHeldEventIsDroppedWhenALaterReadingRecoversBeforeItIsSent() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 80, at: 0)
        engine.noteWake(at: base.addingTimeInterval(100))
        XCTAssertEqual(step(&engine, remaining: 22, at: 110), [])
        XCTAssertNotNil(engine.pendingDue)
        XCTAssertEqual(step(&engine, remaining: 90, at: 120), [])
        XCTAssertEqual(step(&engine, remaining: 90, at: 400), [], "the warning is no longer true and is not sent")
    }

    func testWakeDropsMissingExpiredAndStaleWindowsButKeepsFreshOnes() {
        let profiles = (0..<4).map { _ in Fixture() }
        var engine = UsageAlertEngine()
        let first = profiles.map { $0.snapshot([("primary", 90, 300)], at: base) }
        _ = engine.evaluate(observations(first, now: base), settings: settings(), now: base)
        engine.noteWake(at: base)
        let measured = base.addingTimeInterval(5), due = base.addingTimeInterval(50)
        let low = profiles.enumerated().map { index, profile in
            profile.snapshot([("primary", 7, index == 1 ? 10 : 300)], at: measured, staleAfter: index == 2 ? 20 : 900)
        }
        XCTAssertEqual(engine.evaluate(observations(low, now: measured), settings: settings(), now: measured), [])
        let current = observations(Array(low.dropFirst()), now: due)
        let result = engine.evaluate(current, settings: settings(), now: due)
        XCTAssertEqual(result.count, 1, "one profile was removed, one reset, one became stale")
        guard case let .event(event)? = result.first else { return XCTFail("missing fresh event") }
        XCTAssertEqual(event.key, profiles[3].key())
        XCTAssertNil(engine.pendingDue)
    }

    func testWakeUsesLatestPercentageWithoutRepeatingTheCrossing() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 80, at: 0)
        engine.noteWake(at: base)
        _ = step(&engine, remaining: 25, at: 5)
        _ = step(&engine, remaining: 16, at: 20)
        let result = step(&engine, remaining: 14, at: 50)
        guard case let .event(event)? = result.first else { return XCTFail("missing queued warning") }
        XCTAssertEqual(event.remainingPercent, 14)
        XCTAssertEqual(event.resetsAt, base.addingTimeInterval(100_050))
        XCTAssertEqual(step(&engine, remaining: 13, at: 55), [])
    }

    func testWakeRespectsChangedCategoriesAndThresholds() {
        for changed in [settings { $0.categories.warning = false }, settings { $0.warningThreshold = 15 }] {
            var engine = UsageAlertEngine()
            _ = step(&engine, remaining: 80, at: 0)
            engine.noteWake(at: base)
            _ = step(&engine, remaining: 25, at: 5)
            XCTAssertEqual(step(&engine, remaining: 25, at: 50, settings: changed), [])
        }
    }

    func testWakeDoesNotAnnounceRecoveryIfUsageFellAgainWithWarningsMuted() {
        var engine = UsageAlertEngine()
        _ = step(&engine, remaining: 3, at: 0)
        engine.noteWake(at: base)
        _ = step(&engine, remaining: 90, at: 5)
        XCTAssertEqual(step(&engine, remaining: 25, at: 50, settings: settings { $0.categories.warning = false }), [])
    }

    func testBurstsAreCoalesced() {
        let events = (0..<5).map { index in
            UsageAlertEvent(key: Fixture().key("w\(index)"), kind: .warning, remainingPercent: 20, limitName: nil, windowMinutes: 300, resetsAt: nil, viaAntigravityCLI: false)
        }
        let result = UsageAlertEngine.coalesce(events)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result.last, .summary(count: 3))
        XCTAssertEqual(UsageAlertEngine.coalesce(Array(events.prefix(3))).count, 3, "three or fewer are sent individually")
    }

    func testMostSevereEventsComeFirst() {
        let severe = UsageAlertEvent(key: Fixture().key("a"), kind: .exhausted, remainingPercent: 0, limitName: nil, windowMinutes: 300, resetsAt: nil, viaAntigravityCLI: false)
        let mild = (0..<4).map { UsageAlertEvent(key: Fixture().key("m\($0)"), kind: .warning, remainingPercent: 20, limitName: nil, windowMinutes: 300, resetsAt: nil, viaAntigravityCLI: false) }
        guard case let .event(first)? = UsageAlertEngine.coalesce(mild + [severe]).first else { return XCTFail("expected an event") }
        XCTAssertEqual(first.kind, .exhausted)
    }
}

final class UsageNotificationTextTests: XCTestCase {
    override func setUp() { L10n.setSessionLanguage(.english) }
    override func tearDown() { L10n.setSessionLanguage(.english) }

    private let codex = Fixture(.codex), agy = Fixture(.antigravity)

    private func event(_ kind: UsageAlertKind, provider: ProviderID = .codex, cli: Bool = false, remaining: Int = 12, resets: TimeInterval? = 3_700) -> UsageAlertEvent {
        UsageAlertEvent(key: (provider == .codex ? codex : agy).key("five_hour", limit: "g"), kind: kind, remainingPercent: remaining, limitName: nil, windowMinutes: 300,
                        resetsAt: resets.map { base.addingTimeInterval($0) }, viaAntigravityCLI: cli)
    }

    private func text(_ event: UsageAlertEvent, language: AppLanguage = .english) -> UsageNotificationContent {
        L10n.setSessionLanguage(language)
        return UsageNotificationText.content(for: .event(event), providerName: { $0 == .codex ? "Codex" : "Antigravity" }, profileName: { _ in "Work" }, now: base)
    }

    func testTextNamesProviderProfileAndWindow() {
        let content = text(event(.critical))
        XCTAssertEqual(content.title, "Codex · Work")
        XCTAssertTrue(content.body.contains("5h"), content.body)
        XCTAssertTrue(content.body.contains("12%"), content.body)
        XCTAssertTrue(content.body.contains("1h 1m"), "the reset countdown comes from the reading: \(content.body)")
        XCTAssertEqual(content.identifier, event(.critical).identifier)
        XCTAssertEqual(event(.warning).identifier, event(.exhausted).identifier, "one slot per window: a newer notification replaces the older one")
    }

    func testAntigravityCLINotificationsAreClearlyLabelled() {
        let content = text(event(.warning, provider: .antigravity, cli: true))
        XCTAssertTrue(content.title.contains(L10n.text("usage.source.antigravityCLI.short")), content.title)
        XCTAssertTrue(content.body.contains(L10n.text("notify.cliNote")), content.body)
        XCTAssertFalse(text(event(.warning)).body.contains(L10n.text("notify.cliNote")))
    }

    func testRecoveryTextClaimsOnlyWhatAReadingConfirmed() {
        let content = text(event(.recovered, remaining: 100, resets: 18_000))
        XCTAssertTrue(content.body.contains("100%"), content.body)
        XCTAssertFalse(content.body.contains("Resets in"), "no reset countdown on a recovery message")
    }

    func testEveryKindAndLanguageHasTextWithoutPlaceholders() {
        for language in AppLanguage.allCases where language != .system {
            for kind in [UsageAlertKind.warning, .critical, .exhausted, .recovered] {
                let content = text(event(kind), language: language)
                XCTAssertFalse(content.body.contains("{"), "\(language) \(kind): \(content.body)")
                XCTAssertFalse(content.body.hasPrefix("notify."), "\(language) \(kind): missing key")
            }
            for count in [1, 2, 3, 5, 21] {
                L10n.setSessionLanguage(language)
                let summary = UsageNotificationText.content(for: .summary(count: count), providerName: { _ in "" }, profileName: { _ in "" }, now: base)
                XCTAssertTrue(summary.body.contains("\(count)"), "\(language) \(count): \(summary.body)")
            }
        }
    }

    func testNotificationTextHasNoAccountDetails() {
        let content = text(event(.exhausted, remaining: 0))
        let combined = content.title + content.body + content.identifier
        for forbidden in ["@", "token", "auth", "/Users", "Bearer"] {
            XCTAssertFalse(combined.contains(forbidden), "notification text must not contain \(forbidden)")
        }
    }
}

private final class FakeCenter: UsageNotificationDelivering, @unchecked Sendable {
    private let lock = NSLock()
    private var state: UsageNotificationPermission
    private let answer: UsageNotificationPermission
    private(set) var requests = 0
    private(set) var delivered: [UsageNotificationContent] = []
    init(state: UsageNotificationPermission = .notRequested, answer: UsageNotificationPermission = .granted) { self.state = state; self.answer = answer }
    func revoke() { lock.withLock { state = .denied } }
    func currentPermission() async -> UsageNotificationPermission { lock.withLock { state } }
    func requestPermission() async -> UsageNotificationPermission { lock.withLock { requests += 1; state = answer; return state } }
    func deliver(_ content: UsageNotificationContent) async { lock.withLock { delivered.append(content) } }
}

@MainActor
final class UsageAlertControllerTests: XCTestCase {
    override func setUp() { L10n.setSessionLanguage(.english) }

    private final class Clock: @unchecked Sendable { var now = base }

    private struct Rig {
        let controller: UsageAlertController
        let center: FakeCenter
        let clock: Clock
        let suite: UserDefaults
        let fixture: Fixture
        var snapshots: Box
    }
    private final class Box { var value: [UsageSubject: UsageSnapshot] = [:] }

    private func makeRig(center: FakeCenter = FakeCenter(), provider: ProviderID = .codex,
                         sleep: @escaping @Sendable (Duration) async throws -> Void = { _ in try await Task.sleep(for: .seconds(3_600)) }) -> Rig {
        let box = Box(), clock = Clock(), fixture = Fixture(provider)
        let name = "agentswoop.alertcontroller.\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        let controller = UsageAlertController(store: UsageAlertSettingsStore(defaults: suite), delivering: center,
                                              snapshots: { box.value }, now: { clock.now }, sleep: sleep)
        controller.providerName = { $0 == .antigravity ? "Antigravity" : "Codex" }
        controller.profileName = { _ in "Work" }
        return Rig(controller: controller, center: center, clock: clock, suite: suite, fixture: fixture, snapshots: box)
    }

    private func feed(_ rig: Rig, remaining: Double, at seconds: TimeInterval, cli: Bool = false) {
        let measured = base.addingTimeInterval(seconds)
        rig.clock.now = measured
        rig.snapshots.value = [rig.fixture.subject: rig.fixture.snapshot([("five_hour", remaining, 100_000)], at: measured, attribution: cli ? .antigravityCLI : .account)]
        rig.controller.snapshotsChanged()
    }

    func testNothingIsRequestedUntilTheOwnerTurnsNotificationsOn() async {
        let rig = makeRig()
        feed(rig, remaining: 80, at: 0)
        await rig.controller.refreshPermission()
        XCTAssertEqual(rig.center.requests, 0, "no permission prompt without an explicit action")
        XCTAssertFalse(rig.controller.settings.notificationsEnabled)
        feed(rig, remaining: 2, at: 60)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
        let enabled = await rig.controller.setNotificationsEnabled(true)
        XCTAssertTrue(enabled)
        XCTAssertEqual(rig.center.requests, 1)
    }

    func testAGrantedOwnerGetsOneNotificationPerCrossing() async {
        let rig = makeRig()
        feed(rig, remaining: 80, at: 0)
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 25, at: 60)
        feed(rig, remaining: 24, at: 120)
        feed(rig, remaining: 6, at: 180)
        await rig.controller.waitForDeliveries()
        XCTAssertEqual(rig.center.delivered.count, 2)
        XCTAssertEqual(rig.center.delivered.first?.title, "Codex · Work")
        XCTAssertTrue(rig.center.delivered.first?.body.contains("5h") ?? false)
    }

    func testAlreadyLowWindowsAtSwitchOnDoNotBurst() async {
        let rig = makeRig()
        feed(rig, remaining: 4, at: 0)
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 3, at: 60)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
    }

    func testDeniedPermissionLeavesNotificationsOffAndSaysSo() async {
        let rig = makeRig(center: FakeCenter(state: .notRequested, answer: .denied))
        let enabled = await rig.controller.setNotificationsEnabled(true)
        XCTAssertFalse(enabled)
        XCTAssertFalse(rig.controller.settings.notificationsEnabled)
        XCTAssertTrue(rig.controller.permissionDenied)
        XCTAssertEqual(rig.controller.permission, .denied)
        feed(rig, remaining: 80, at: 0); feed(rig, remaining: 1, at: 60)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
        // Already denied earlier: no second prompt is attempted.
        let denied = makeRig(center: FakeCenter(state: .denied))
        _ = await denied.controller.setNotificationsEnabled(true)
        XCTAssertEqual(denied.center.requests, 0)
        XCTAssertTrue(denied.controller.permissionDenied)
    }

    func testPermissionRevokedInSystemSettingsStopsDelivery() async {
        let rig = makeRig()
        feed(rig, remaining: 80, at: 0)
        _ = await rig.controller.setNotificationsEnabled(true)
        rig.center.revoke()
        await rig.controller.refreshPermission()
        XCTAssertEqual(rig.controller.permission, .denied)
        feed(rig, remaining: 2, at: 60)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
    }

    func testSavedSettingsAreNotTrustedUntilThePermissionIsConfirmed() async {
        let rig = makeRig()
        _ = await rig.controller.setNotificationsEnabled(true)
        let restarted = UsageAlertController(store: UsageAlertSettingsStore(defaults: rig.suite), delivering: FakeCenter(state: .denied),
                                             snapshots: { rig.snapshots.value }, now: { rig.clock.now }, sleep: { _ in try await Task.sleep(for: .seconds(3_600)) })
        XCTAssertTrue(restarted.settings.notificationsEnabled, "the owner's choice is remembered")
        XCTAssertEqual(restarted.permission, .notRequested, "but nothing is delivered before the system answers")
    }

    func testDisablingNeedsNoPermissionAndStopsEverything() async {
        let rig = makeRig()
        feed(rig, remaining: 80, at: 0)
        _ = await rig.controller.setNotificationsEnabled(true)
        let off = await rig.controller.setNotificationsEnabled(false)
        XCTAssertFalse(off)
        XCTAssertFalse(rig.controller.settings.notificationsEnabled)
        feed(rig, remaining: 1, at: 60)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
        XCTAssertFalse(UsageAlertSettingsStore(defaults: rig.suite).load().notificationsEnabled, "persisted")
    }

    func testAntigravityNotificationsNameTheCLI() async {
        let rig = makeRig(provider: .antigravity)
        feed(rig, remaining: 80, at: 0, cli: true)
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 5, at: 60, cli: true)
        await rig.controller.waitForDeliveries()
        let message = rig.center.delivered.first
        XCTAssertTrue(message?.title.contains(L10n.text("usage.source.antigravityCLI.short")) ?? false, message?.title ?? "")
        XCTAssertTrue(message?.body.contains(L10n.text("notify.cliNote")) ?? false)
    }

    func testAfterAWakeTheEventsAreSentTogetherLater() async {
        let rig = makeRig()
        feed(rig, remaining: 80, at: 0)
        _ = await rig.controller.setNotificationsEnabled(true)
        rig.clock.now = base.addingTimeInterval(1_000)
        rig.controller.noteWake()
        feed(rig, remaining: 5, at: 1_010)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty, "held during the wake window")
        feed(rig, remaining: 5, at: 1_000 + UsageAlertEngine.wakeHold + 5)
        await rig.controller.waitForDeliveries()
        XCTAssertEqual(rig.center.delivered.count, 1)
    }

    func testTurningNotificationsOffAndBackOnDoesNotResurrectAHeldAlert() async {
        let rig = makeRig()
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 80, at: 0)
        rig.controller.noteWake()
        feed(rig, remaining: 5, at: 5)
        _ = await rig.controller.setNotificationsEnabled(false)
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 5, at: 50)
        await rig.controller.waitForDeliveries()
        XCTAssertTrue(rig.center.delivered.isEmpty)
    }

    func testWakeKeepsOneFlushTimerForTheSameDeadline() async {
        final class Probe: @unchecked Sendable {
            private let lock = NSLock()
            private var starts = 0, cancellations = 0
            var counts: (Int, Int) { lock.withLock { (starts, cancellations) } }
            func wait() async throws {
                try await withTaskCancellationHandler {
                    lock.withLock { starts += 1 }
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                } onCancel: { self.lock.withLock { self.cancellations += 1 } }
            }
        }
        let probe = Probe()
        let rig = makeRig(sleep: { _ in try await probe.wait() })
        _ = await rig.controller.setNotificationsEnabled(true)
        feed(rig, remaining: 80, at: 0)
        rig.controller.noteWake()
        feed(rig, remaining: 5, at: 5)
        let deadline = ContinuousClock.now + .seconds(2)
        while probe.counts.0 == 0, ContinuousClock.now < deadline { await Task.yield() }
        XCTAssertEqual(probe.counts.0, 1)
        for _ in 0..<25 { rig.controller.snapshotsChanged() }
        XCTAssertEqual(probe.counts.1, 0, "identical deadlines must not cancel and replace the timer")
        _ = await rig.controller.setNotificationsEnabled(false)
        XCTAssertEqual(probe.counts.1, 1, "silencing the pending events cancels the timer")
    }

    func testTestNotificationNeedsPermissionAndAnExplicitCall() async {
        let denied = makeRig(center: FakeCenter(state: .denied))
        await denied.controller.sendTestNotification(title: "t", body: "b")
        XCTAssertTrue(denied.center.delivered.isEmpty)
        let granted = makeRig()
        _ = await granted.controller.setNotificationsEnabled(true)
        await granted.controller.sendTestNotification(title: "t", body: "b")
        XCTAssertEqual(granted.center.delivered.map(\.title), ["t"])
    }

    func testIndicatorUsesCachedSnapshotsAndNames() {
        let rig = makeRig()
        feed(rig, remaining: 42, at: 0)
        rig.controller.update { $0.menuBarMode = .selectedWindow; $0.selectedWindows = [rig.fixture.key("five_hour", limit: "general")] }
        let indicator = rig.controller.indicator()
        XCTAssertEqual(indicator.text, "42%")
        XCTAssertTrue(indicator.tooltip.contains("Codex · Work"), indicator.tooltip)
        XCTAssertEqual(rig.controller.choices().count, 1)
    }

    func testNoNotificationCentreMeansNoNotifications() async {
        let controller = UsageAlertController(store: nil, delivering: nil, snapshots: { [:] })
        let enabled = await controller.setNotificationsEnabled(true)
        XCTAssertFalse(enabled)
        XCTAssertFalse(controller.settings.notificationsEnabled)
    }
}
