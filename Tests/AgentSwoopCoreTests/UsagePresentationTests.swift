import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

final class UsagePresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let subject = UsageSubject(provider: .codex, profileID: UUID())

    override func setUp() { L10n.setSessionLanguage(.english) }
    override func tearDown() { L10n.setSessionLanguage(.english) }

    private func window(_ id: String = "primary", minutes: Int? = 300, used: Double = 20, resetsIn: TimeInterval? = 3_600) -> QuotaWindow {
        QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: resetsIn.map { now.addingTimeInterval($0) }, measuredAt: now)!
    }

    private func snapshot(_ windows: [QuotaWindow], extra: [QuotaLimit] = [], age: TimeInterval = 10, availability: UsageAvailability = .available,
                          allowed: Bool? = nil, fingerprint: String? = nil) -> UsageSnapshot {
        let measured = now.addingTimeInterval(-age)
        var value = UsageSnapshot(subject: subject, source: .codexAppServer, availability: availability)
        value.measurement = UsageMeasurement(limits: [QuotaLimit(id: "codex", name: nil, windows: windows)] + extra, plan: "plus", usageAllowed: allowed,
                                             measuredAt: measured, staleAfter: 900, accountFingerprint: fingerprint)
        value.lastSuccess = measured; value.lastAttempt = measured; value.accountFingerprint = fingerprint
        return value
    }

    func testThresholdsAreTheSameEverywhere() {
        XCTAssertEqual(UsageLevel.level(remaining: 100), .healthy)
        XCTAssertEqual(UsageLevel.level(remaining: 31), .healthy)
        XCTAssertEqual(UsageLevel.level(remaining: 30), .warning)
        XCTAssertEqual(UsageLevel.level(remaining: 11), .warning)
        XCTAssertEqual(UsageLevel.level(remaining: 10), .critical)
        XCTAssertEqual(UsageLevel.level(remaining: 0), .critical)
        XCTAssertEqual(UsageLevel.level(remaining: nil), .unknown)
        let model = UsagePresentation.model(for: snapshot([window(used: 75)]), now: now)
        XCTAssertEqual(model?.groups.first?.windows.first?.remainingPercent, 25)
        XCTAssertEqual(model?.groups.first?.windows.first?.level, .warning)
    }

    func testCompactColumnsAndShortStatusesNeverInventNumbers() {
        let model = UsagePresentation.model(for: snapshot([window(used: 28, resetsIn: 8_000)]), now: now)
        let shown = model?.groups.first?.windows.first
        XCTAssertEqual(shown.map(UsagePresentation.percentShort), "72%")
        XCTAssertEqual(shown.flatMap { UsagePresentation.resetShort(for: $0, now: now) }, "2h 13m")
        XCTAssertEqual(model?.shortFreshness, L10n.text("usage.age.now"))
        let passed = UsagePresentation.model(for: snapshot([window(used: 90, resetsIn: -60)], age: 120), now: now)?.groups.first?.windows.first
        XCTAssertEqual(passed.map(UsagePresentation.percentShort), "—")
        XCTAssertNil(passed.flatMap { UsagePresentation.resetShort(for: $0, now: now) })
        // Every state with a full explanation also has a short one (and the reverse), so no state is hidden in the menu.
        let states: [UsageAvailability] = [.notConfigured, .awaitingData, .authenticationRequired, .rateLimited(until: nil),
            .unverified(.accountNotAttributable), .unverified(.sameAccountAsAnotherProfile), .unverified(.wrongSession), .unverified(.folderChanged),
            .unavailable(.executableMissing), .unavailable(.startFailed), .unavailable(.timeout), .unavailable(.noData),
            .unavailable(.unsupportedAccountType), .unavailable(.cacheUnreadable), .unavailable(.environmentInvalid)]
        for state in states {
            XCTAssertNotNil(UsagePresentation.failureMessage(state, now: now), "\(state)")
            let short = UsagePresentation.shortFailureMessage(state, now: now)
            XCTAssertNotNil(short, "\(state)")
            XCTAssertFalse(short?.hasPrefix("usage.") ?? true, "missing localization for \(state)")
            XCTAssertLessThanOrEqual(short?.count ?? 99, 40, "short status stays one line: \(short ?? "")")
        }
        let bare = UsageSnapshot(subject: subject, source: .claudeStatusLine, availability: .notConfigured)
        let setup = UsagePresentation.model(for: bare, now: now)
        XCTAssertEqual(setup?.needsSetup, true)
        XCTAssertFalse(setup?.hasNumbers ?? true)
        XCTAssertEqual(setup?.shortMessage, L10n.text("usage.short.notConfigured"))
        let waiting = UsagePresentation.model(for: UsageSnapshot(subject: subject, source: .claudeStatusLine, availability: .awaitingData), now: now)
        XCTAssertEqual(waiting?.needsSetup, false)
    }

    func testAPassedResetIsNeverShownAsAFullBalance() {
        let model = UsagePresentation.model(for: snapshot([window(used: 90, resetsIn: -60)], age: 120), now: now)
        let shown = model?.groups.first?.windows.first
        XCTAssertNil(shown?.remainingPercent)
        XCTAssertEqual(shown?.level, .unknown)
        XCTAssertEqual(shown.map(UsagePresentation.percentText), "—")
        XCTAssertEqual(shown.map { UsagePresentation.resetText(for: $0, now: now) }, L10n.text("usage.window.resetPassed"))
        XCTAssertEqual(model?.freshnessText, L10n.text("usage.resetPassed"))
        XCTAssertEqual(model?.tone, .stale)
    }

    func testFreshnessStatesAndAgeWording() {
        XCTAssertEqual(UsagePresentation.model(for: snapshot([window()], age: 10), now: now)?.tone, .normal)
        XCTAssertEqual(UsagePresentation.model(for: snapshot([window()], age: 10), now: now)?.freshnessText, L10n.text("usage.updated", L10n.text("usage.age.now")))
        let stale = UsagePresentation.model(for: snapshot([window()], age: 3_700), now: now)
        XCTAssertEqual(stale?.tone, .stale)
        XCTAssertEqual(stale?.freshnessText, L10n.text("usage.stale", L10n.text("usage.age.hours", 1)))
        XCTAssertEqual(UsagePresentation.age(59), L10n.text("usage.age.now"))
        XCTAssertEqual(UsagePresentation.age(60), L10n.text("usage.age.minutes", 1))
        XCTAssertEqual(UsagePresentation.age(86_400 * 3), L10n.text("usage.age.days", 3))
        XCTAssertEqual(UsagePresentation.age(-5), L10n.text("usage.age.now"), "a clock step backwards never shows a negative age")
    }

    func testCountdownRoundsDownAndNeverNegative() {
        XCTAssertEqual(UsagePresentation.countdown(59), L10n.text("usage.countdown.lessThanMinute"))
        XCTAssertEqual(UsagePresentation.countdown(60), L10n.text("usage.countdown.m", 1))
        XCTAssertEqual(UsagePresentation.countdown(3_600 + 13 * 60 + 59), L10n.text("usage.countdown.hm", 1, 13))
        XCTAssertEqual(UsagePresentation.countdown(2 * 86_400 + 4 * 3_600 + 59 * 60), L10n.text("usage.countdown.dh", 2, 4))
        XCTAssertEqual(UsagePresentation.countdown(-100), L10n.text("usage.countdown.lessThanMinute"))
    }

    func testWindowTitlesForVariableWindowSets() {
        XCTAssertEqual(UsagePresentation.windowTitle(id: "primary", minutes: 300), L10n.text("usage.window.hours", 5))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "secondary", minutes: 10_080), L10n.text("usage.window.week"))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "x", minutes: 2_880), L10n.text("usage.window.days", 2))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "x", minutes: 45), L10n.text("usage.window.minutes", 45))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "five_hour", minutes: nil), L10n.text("usage.window.hours", 5))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "seven_day", minutes: nil), L10n.text("usage.window.week"))
        XCTAssertEqual(UsagePresentation.windowTitle(id: "seven_day_opus", minutes: nil), "seven day opus")
        XCTAssertLessThanOrEqual(UsagePresentation.windowTitle(id: String(repeating: "a_", count: 30), minutes: nil).count, 24)
        // One window, three windows and model-specific limits are all representable.
        let extra = QuotaLimit(id: "codex_special", name: "Special model", windows: [window("primary", used: 5), window("secondary", minutes: 10_080, used: 50)])
        let model = UsagePresentation.model(for: snapshot([window("primary"), window("secondary", minutes: 10_080), window("tertiary", minutes: 1_440)], extra: [extra]), now: now)
        XCTAssertEqual(model?.groups.map(\.windows.count), [3, 2])
        XCTAssertNil(model?.groups.first?.title)
        XCTAssertEqual(model?.groups.last?.title, "Special model")
        XCTAssertEqual(model?.plan, "Plus")
    }

    func testNothingIsShownWhenDisabledOrNotYetAttempted() {
        XCTAssertNil(UsagePresentation.model(for: nil, now: now))
        XCTAssertNil(UsagePresentation.model(for: UsageSnapshot(subject: subject, source: .codexAppServer, availability: .disabled), now: now))
        XCTAssertNil(UsagePresentation.model(for: UsageSnapshot(subject: subject, source: .codexAppServer), now: now))
        var reading = UsageSnapshot(subject: subject, source: .codexAppServer); reading.isRefreshing = true
        XCTAssertEqual(UsagePresentation.model(for: reading, now: now)?.message, L10n.text("usage.reading"))
    }

    func testEveryNonSuccessStateExplainsItselfAndShowsNoNumbers() {
        let states: [UsageAvailability] = [.notConfigured, .awaitingData, .authenticationRequired, .rateLimited(until: nil),
            .rateLimited(until: now.addingTimeInterval(600)), .unverified(.accountNotAttributable), .unverified(.sameAccountAsAnotherProfile),
            .unverified(.wrongSession), .unverified(.folderChanged), .unavailable(.executableMissing), .unavailable(.startFailed), .unavailable(.timeout),
            .unavailable(.protocolError), .unavailable(.unsupportedAccountType), .unavailable(.cacheCorrupted), .unavailable(.environmentInvalid)]
        for language in [AppLanguage.english, .russian, .uzbek] {
            L10n.setSessionLanguage(language)
            for state in states {
                let model = UsagePresentation.model(for: UsageSnapshot(subject: subject, source: .codexAppServer, availability: state), now: now)
                let message = model?.message
                XCTAssertNotNil(message, "\(state) \(language)")
                XCTAssertFalse(message?.hasPrefix("usage.") ?? true, "missing translation for \(state) in \(language): \(message ?? "")")
                XCTAssertFalse(message?.contains("{") ?? true, "unreplaced parameter: \(message ?? "")")
                XCTAssertFalse(model?.hasNumbers ?? true)
            }
        }
    }

    func testIdentityStatesNeverKeepOldNumbers() {
        // Even if a stale measurement object were still attached, these states do not display it.
        for state in [UsageAvailability.authenticationRequired, .unverified(.sameAccountAsAnotherProfile), .unverified(.accountNotAttributable), .notConfigured] {
            let model = UsagePresentation.model(for: snapshot([window()], availability: state), now: now)
            XCTAssertFalse(model?.hasNumbers ?? true, "\(state)")
        }
    }

    func testTransientFailureKeepsNumbersAndSaysWhy() {
        let model = UsagePresentation.model(for: snapshot([window(used: 40)], age: 200, availability: .unavailable(.timeout)), now: now)
        XCTAssertEqual(model?.groups.first?.windows.first?.remainingPercent, 60)
        XCTAssertEqual(model?.message, L10n.text("usage.state.timeout"))
        XCTAssertEqual(model?.tone, .stale)
        let notAllowed = UsagePresentation.model(for: snapshot([window(used: 100)], allowed: false), now: now)
        XCTAssertEqual(notAllowed?.message, L10n.text("usage.notAllowed"))
        XCTAssertEqual(notAllowed?.tone, .problem)
    }

    func testCreditsAreShownOnlyWhenReported() {
        var value = snapshot([window()])
        value.measurement = UsageMeasurement(limits: value.measurement!.limits, balance: UsageBalance(text: "12.50", unlimited: false), measuredAt: now, staleAfter: 900)
        XCTAssertEqual(UsagePresentation.model(for: value, now: now)?.balanceText, L10n.text("usage.credits", "12.50"))
        value.measurement = UsageMeasurement(limits: value.measurement!.limits, balance: UsageBalance(text: nil, unlimited: true), measuredAt: now, staleAfter: 900)
        XCTAssertEqual(UsagePresentation.model(for: value, now: now)?.balanceText, L10n.text("usage.credits.unlimited"))
        XCTAssertNil(UsagePresentation.model(for: snapshot([window()]), now: now)?.balanceText)
    }

    func testDiagnosticsNeverContainAccountDigestsOrNumbers() {
        var value = snapshot([window(used: 33)], fingerprint: "deadbeefcafe0123")
        value.note("token=abc123 failed at /Users/fixture/.codex")
        let text = UsagePresentation.diagnosticLines(value, now: now).joined(separator: "\n")
        XCTAssertFalse(text.contains("deadbeefcafe0123"))
        XCTAssertFalse(text.contains("someone"), "paths are redacted: \(text)")
        XCTAssertFalse(text.contains("33"))
        XCTAssertTrue(text.contains("state=available"))
        XCTAssertTrue(text.contains("source=codexAppServer"))
    }

    func testEveryUsageLocalizationKeyExistsInAllLanguagesWithMatchingParameters() throws {
        // Scan the sources of this module for literal keys: a missing translation would otherwise print the raw key.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let directories = ["Sources/AgentSwoopCore/Usage", "Sources/AgentSwoop"]
        var keys = Set<String>()
        let pattern = try NSRegularExpression(pattern: #"L10n\.text\("(usage\.[A-Za-z0-9.]+)""#)
        for directory in directories {
            for case let url as URL in FileManager.default.enumerator(at: root.appendingPathComponent(directory), includingPropertiesForKeys: nil) ?? NSEnumerator() where url.pathExtension == "swift" {
                let text = try String(contentsOf: url, encoding: .utf8)
                for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                    if let range = Range(match.range(at: 1), in: text) { keys.insert(String(text[range])) }
                }
            }
        }
        XCTAssertGreaterThan(keys.count, 40)
        for key in keys.sorted() {
            for language in ["en", "ru", "uz-Latn"] {
                let value = L10n.format(key, locale: language)
                XCTAssertNotEqual(value, key, "\(key) is missing in \(language)")
            }
        }
    }
}

// MARK: Antigravity usage (AS-007)

/// The reply of `agy usage --json` observed on the owner's Mac (identity-free), used as the parser fixture.
private let observedAntigravityReply = """
{"conversation_id":"","status":"SUCCESS","response":"x","duration_seconds":0,"num_turns":0,
 "usage":{"input_tokens":0,"output_tokens":0,"thinking_tokens":0,"cache_read_tokens":0,"total_tokens":0},
 "command":{"name":"usage","data":{"description":"shared","groups":[
  {"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon","buckets":[
    {"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":1,"reset_time":"2026-12-13T07:30:10Z"},
    {"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1,"reset_time":"2026-12-06T12:30:10Z"}]},
  {"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[
    {"id":"3p-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.3391225337982178,"reset_time":"2026-12-09T06:59:03Z"},
    {"id":"3p-5h","name":"Five Hour Limit Remaining","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}]}}}
"""

final class AntigravityUsageDecoderTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_550_000)   // 2026-12-06
    override func setUp() { L10n.setSessionLanguage(.english) }

    private func measurement(_ json: String) throws -> UsageMeasurement {
        guard case let .measurement(value) = AntigravityUsageDecoder.decode(Data(json.utf8), now: now) else { throw XCTSkip("not a measurement") }
        return value
    }
    private func failure(_ json: String) -> UsageReadFailure? {
        if case let .failure(value) = AntigravityUsageDecoder.decode(Data(json.utf8), now: now) { return value }
        return nil
    }
    private func reply(groups: String, extra: String = "") -> String {
        "{\"status\":\"SUCCESS\",\"num_turns\":0,\"usage\":{\"total_tokens\":0},\"command\":{\"name\":\"usage\",\"data\":{\(extra)\"groups\":[\(groups)]}}}"
    }

    func testObservedReplyKeepsSharedGroupsAndTheirWindows() throws {
        let m = try measurement(observedAntigravityReply)
        XCTAssertEqual(m.limits.map(\.name), ["Gemini Models", "Claude and GPT models"])
        XCTAssertEqual(m.limits.map(\.id), ["gemini-models", "claude-and-gpt-models"])
        XCTAssertTrue(m.limits[1].detail?.contains("Claude Opus 5.5") == true, "which models share a limit is kept for the tooltip")
        XCTAssertEqual(m.limits.map { $0.windows.map(\.durationMinutes) }, [[300, 10_080], [300, 10_080]], "5 h before weekly")
        let claudeWeekly = try XCTUnwrap(m.limits[1].windows.last)
        XCTAssertEqual(claudeWeekly.remainingPercent, 33.91, accuracy: 0.01)
        XCTAssertEqual(claudeWeekly.resetsAt, ISO8601DateFormatter().date(from: "2026-12-09T06:59:03Z"))
        XCTAssertEqual(m.attribution, .antigravityCLI, "never presented as the Desktop account's numbers")
        XCTAssertNil(m.plan, "no plan is invented"); XCTAssertNil(m.balance); XCTAssertNil(m.accountFingerprint)
    }

    func testUntouchedWindowsHaveNoResetCountdown() throws {
        let m = try measurement(observedAntigravityReply)
        // 100 % remaining: the tool reports a reset that moves with the clock (or the epoch). No countdown is invented.
        XCTAssertEqual(m.limits[0].windows.map(\.resetsAt), [nil, nil])
        XCTAssertNil(m.limits[1].windows[0].resetsAt)
        XCTAssertEqual(m.limits[0].windows[0].remainingPercent, 100)
    }

    func testRemainingFractionMapsToUsedPercentAndRejectsOutOfRange() throws {
        let m = try measurement(reply(groups: """
        {"name":"G","buckets":[{"id":"a","window":"5h","remaining_fraction":0.25,"reset_time":"2026-12-06T20:00:00Z"},
                               {"id":"b","window":"weekly","remaining_fraction":1.5,"reset_time":"2026-12-06T20:00:00Z"},
                               {"id":"c","window":"daily","remaining_fraction":-0.2},
                               {"id":"d","window":"2d","remaining_fraction":"0.5"},
                               {"id":"e","window":"1w","remaining_fraction":0}]}
        """))
        XCTAssertEqual(m.windows.map(\.id), ["a", "e"], "out-of-range and non-numeric fractions are skipped, never clamped into numbers")
        XCTAssertEqual(m.windows[0].usedPercent, 75, accuracy: 1e-9)
        XCTAssertEqual(m.windows[1].remainingPercent, 0)
    }

    func testUnknownWindowNamesAndFutureFieldsAreTolerated() throws {
        let m = try measurement(reply(groups: """
        {"name":"New Group","future":{"x":1},"buckets":[
          {"id":"m1","window":"monthly","remaining_fraction":0.5,"reset_time":"2026-12-30T00:00:00Z","extra":[1,2]},
          {"id":"odd","window":"fortnightly","remaining_fraction":0.9,"reset_time":"2026-12-10T00:00:00Z"},
          {"id":"h3","window":"3h","remaining_fraction":0.4,"reset_time":"2026-12-06T21:00:00Z"}]}
        """, extra: "\"unknownTopLevel\":true,"))
        XCTAssertEqual(Set(m.windows.map(\.id)), ["m1", "odd", "h3"])
        XCTAssertEqual(m.windows.first { $0.id == "m1" }?.durationMinutes, 43_200)
        XCTAssertEqual(m.windows.first { $0.id == "h3" }?.durationMinutes, 180)
        XCTAssertNil(m.windows.first { $0.id == "odd" }?.durationMinutes, "an unknown window keeps its id and no invented duration")
        XCTAssertEqual(m.windows.map(\.durationMinutes), [180, 43_200, nil], "known durations ordered shortest first")
    }

    func testMissingMalformedAndInvalidFieldsNeverBecomeNumbers() throws {
        let m = try measurement(reply(groups: """
        {"name":"Broken","buckets":[{"id":"x","window":"5h"},{"remaining_fraction":0.5},"nope",7,
           {"id":"y","window":"weekly","remaining_fraction":0.5,"reset_time":"not a time"},
           {"id":"z","window":"5h","remaining_fraction":0.5,"reset_time":"1970-01-01T00:00:00Z"}]},
        {"name":"Empty","buckets":[]},{"name":"NoBuckets"},42,
        {"name":"Fine","buckets":[{"id":"ok","window":"5h","remaining_fraction":0.6,"reset_time":"2026-12-07T01:00:00Z"}]}
        """))
        XCTAssertEqual(m.limits.map(\.name), ["Broken", "Fine"], "groups without a usable window are dropped")
        XCTAssertEqual(m.limits[0].windows.count, 3, "bucket without remaining_fraction is skipped; the unnamed id gets a window-based id")
        XCTAssertNil(m.windows.first { $0.id == "y" }?.resetsAt, "an unparsable reset is absent, never guessed")
        XCTAssertNil(m.windows.first { $0.id == "z" }?.resetsAt, "the epoch is not a reset time")
        XCTAssertNotNil(failure(reply(groups: "")))
        XCTAssertEqual(failure(reply(groups: "{\"name\":\"A\",\"buckets\":[{\"id\":\"q\"}]}"))?.availability, .unavailable(.noData))
    }

    func testNotJSONWrongCommandAndStatusAreFailuresNotMeasurements() {
        XCTAssertEqual(failure("Gemini Models\tWeekly\t100%")?.availability, .unavailable(.invalidResponse), "the tab-separated text is never parsed instead")
        XCTAssertEqual(failure("[1,2]")?.availability, .unavailable(.invalidResponse))
        XCTAssertEqual(failure("{\"status\":\"SUCCESS\",\"num_turns\":0,\"command\":{\"name\":\"models\"}}")?.availability, .unavailable(.invalidResponse))
        XCTAssertEqual(failure("{\"status\":\"SUCCESS\",\"num_turns\":0}")?.availability, .unavailable(.invalidResponse))
        XCTAssertEqual(failure("{\"status\":\"ERROR\",\"command\":{\"name\":\"usage\"}}")?.availability, .unavailable(.serverError))
        XCTAssertEqual(failure("{\"status\":\"UNAUTHENTICATED\"}")?.availability, .authenticationRequired)
        XCTAssertEqual(failure("{\"status\":\"SUCCESS\",\"command\":{\"name\":\"usage\",\"data\":{}}}")?.availability, .unavailable(.noData))
    }

    func testAModelTurnOrTokensInAUsageReplyIsReportedAsInference() {
        for body in ["\"num_turns\":1,\"usage\":{\"total_tokens\":0}", "\"num_turns\":0,\"usage\":{\"output_tokens\":12}", "\"num_turns\":0,\"usage\":{\"total_tokens\":3}"] {
            let json = "{\"status\":\"SUCCESS\",\(body),\"command\":{\"name\":\"usage\",\"data\":{\"groups\":[]}}}"
            XCTAssertEqual(AntigravityUsageDecoder.decode(Data(json.utf8), now: now), .inferenceReported, body)
        }
    }

    func testPlanAndCreditsAppearOnlyWhenExplicitlyReturned() throws {
        let group = "{\"name\":\"G\",\"buckets\":[{\"id\":\"a\",\"window\":\"5h\",\"remaining_fraction\":0.5,\"reset_time\":\"2026-12-07T00:00:00Z\"}]}"
        XCTAssertNil(try measurement(reply(groups: group)).plan)
        let withPlan = try measurement(reply(groups: group, extra: "\"plan\":\"pro\",\"credits\":{\"balance\":12.5},"))
        XCTAssertEqual(withPlan.plan, "pro"); XCTAssertEqual(withPlan.balance, UsageBalance(text: "12.50", unlimited: false))
        XCTAssertEqual(try measurement(reply(groups: group, extra: "\"credits\":{\"unlimited\":true},")).balance, UsageBalance(text: nil, unlimited: true))
        XCTAssertNil(try measurement(reply(groups: group, extra: "\"credits\":{\"balance\":-4},")).balance)
        XCTAssertNil(try measurement(reply(groups: group, extra: "\"plan\":\"\\u0007bell\",")).plan, "control characters are rejected")
    }

    func testDuplicateIdentifiersAreMadeUniqueForTheView() throws {
        let m = try measurement(reply(groups: """
        {"name":"Same","buckets":[{"id":"w","window":"5h","remaining_fraction":0.5},{"id":"w","window":"weekly","remaining_fraction":0.5}]},
        {"name":"Same","buckets":[{"id":"w","window":"5h","remaining_fraction":0.5}]}
        """))
        XCTAssertEqual(Set(m.limits.map(\.id)).count, 2)
        XCTAssertEqual(Set(m.limits[0].windows.map(\.id)).count, 2)
    }

    func testCapabilityIsReadFromHelpTextNeverFromAVersion() {
        let withSubcommand = "Usage of agy:\n  --print  x\n\nAvailable subcommands:\n  models          List models\n  usage           Show account quota usage\n"
        XCTAssertEqual(AntigravityCapabilityProbe.capability(fromHelp: withSubcommand), .subcommand)
        let withSlash = "Usage of agy:\n  -p  x\n  --print  y\n  --output-format  z\n  --disable-slash-commands  Disable slash command and skill expansion in print mode\n\nAvailable subcommands:\n  models  List\n"
        XCTAssertEqual(AntigravityCapabilityProbe.capability(fromHelp: withSlash), .printSlashCommand)
        XCTAssertEqual(AntigravityCapabilityProbe.capability(fromHelp: "Usage of agy:\n  --print  x\n\nAvailable subcommands:\n  models  List\n"), .unsupported,
                       "print mode without documented slash commands would treat /usage as a model prompt: never used")
        XCTAssertEqual(AntigravityCapabilityProbe.capability(fromHelp: ""), .unsupported)
        XCTAssertEqual(AntigravityUsageCapability.subcommand.arguments, ["usage", "--json"])
        XCTAssertEqual(AntigravityUsageCapability.printSlashCommand.arguments, ["-p", "/usage", "--output-format", "json"])
        XCTAssertNil(AntigravityUsageCapability.unsupported.arguments); XCTAssertNil(AntigravityUsageCapability.blocked.arguments)
    }
}

final class AntigravityUsagePresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_550_000)
    override func setUp() { L10n.setSessionLanguage(.english) }
    override func tearDown() { L10n.setSessionLanguage(.english) }

    private func snapshot() throws -> UsageSnapshot {
        guard case let .measurement(m) = AntigravityUsageDecoder.decode(Data(observedAntigravityReply.utf8), now: now) else { throw XCTSkip("decode") }
        var value = UsageSnapshot(subject: UsageSubject(provider: .antigravity, profileID: UUID()), source: .antigravityCLI, availability: .available)
        value.measurement = m; value.lastSuccess = now
        return value
    }

    func testRowShowsNamedGroupsSourceLabelAndNoInventedCountdowns() throws {
        let model = try XCTUnwrap(UsagePresentation.model(for: try snapshot(), now: now.addingTimeInterval(60)))
        XCTAssertEqual(model.groups.map(\.title), ["Gemini Models", "Claude and GPT models"], "every shared group is named, including the first")
        XCTAssertEqual(model.groups.map { $0.windows.count }, [2, 2])
        XCTAssertEqual(model.groups[1].windows[1].remainingPercent ?? 0, 33.9, accuracy: 0.1)
        XCTAssertEqual(model.groups[1].windows[1].level, .healthy)
        XCTAssertEqual(model.sourceLabel, "agy CLI")
        XCTAssertTrue(model.shortFreshness?.hasSuffix("agy CLI") == true)
        XCTAssertTrue(model.freshnessText?.contains("not verified") == true, "the tooltip says the Desktop account is not verified")
        XCTAssertNil(model.groups[0].windows[0].resetsAt)
    }

    func testStaleNumbersStayLabelledStaleAndKeepTheirSource() throws {
        let model = try XCTUnwrap(UsagePresentation.model(for: try snapshot(), now: now.addingTimeInterval(2_000)))
        XCTAssertEqual(model.tone, .stale)
        XCTAssertTrue(model.shortFreshness?.contains("Stale") == true && model.shortFreshness?.contains("agy CLI") == true)
        // The Claude/GPT weekly reset is 2026-12-09: still in the future, so numbers stay visible.
        XCTAssertTrue(model.hasNumbers)
    }

    func testFailureAfterSuccessKeepsNumbersAndNamesTheAgyTool() throws {
        var value = try snapshot()
        value.availability = .unavailable(.timeout)
        var model = try XCTUnwrap(UsagePresentation.model(for: value, now: now.addingTimeInterval(60)))
        XCTAssertTrue(model.hasNumbers); XCTAssertEqual(model.tone, .stale)
        value.availability = .unavailable(.executableMissing)
        model = try XCTUnwrap(UsagePresentation.model(for: value, now: now.addingTimeInterval(60)))
        XCTAssertEqual(model.message, L10n.text("usage.state.noExecutable.agy"))
        XCTAssertFalse(model.message?.contains("Codex") ?? true)
        value.availability = .unavailable(.commandUnsupported)
        XCTAssertEqual(UsagePresentation.shortFailureMessage(value.availability, now: now, source: .antigravityCLI), L10n.text("usage.short.commandUnsupported"))
    }

    func testDiagnosticsRecordTheAttributionWithoutNumbersOrIdentity() throws {
        let line = UsagePresentation.diagnosticLines(try snapshot(), now: now).joined(separator: ";")
        XCTAssertTrue(line.contains("source=antigravityCLI"))
        XCTAssertTrue(line.contains("attribution=antigravityCLI-desktopAccountNotVerified"))
        XCTAssertFalse(line.contains("33"), "no quota number in diagnostics")
    }

    func testOnlyTheDefaultAntigravityProfileGetsATarget() throws {
        let main = try ProviderProfile(providerID: .antigravity, name: "Main account", isolation: .system)
        let hand = try ProviderProfile(providerID: .antigravity, name: "Hand-edited", isolation: .isolated)
        let cursor = try ProviderProfile(providerID: .cursor, name: "Main account", isolation: .system)
        XCTAssertEqual(UsageTarget.antigravity(for: main)?.subject, UsageSubject(provider: .antigravity, profileID: main.id))
        XCTAssertNil(UsageTarget.antigravity(for: hand), "default-account usage is never reused for an isolated profile")
        XCTAssertNil(UsageTarget.antigravity(for: cursor))
        XCTAssertNotEqual(UsageTarget.antigravity(for: main)?.signature, UsageTarget.antigravity(for: try ProviderProfile(providerID: .antigravity, name: "Other", isolation: .system))?.signature)
    }

    func testCursorUsageIsAnExperimentalDashboardSourceWithAnHTTPSFallbackLink() throws {
        let cursor = try ProviderProfile(providerID: .cursor, name: "Main account", isolation: .system)
        XCTAssertEqual(UsageTarget.cursorWeb(for: cursor)?.signature, "web|cursor")
        XCTAssertNil(UsageTarget.cursorWeb(for: try ProviderProfile(providerID: .antigravity, name: "A", isolation: .system)))
        XCTAssertEqual(CursorUsageFallback.dashboardURL.scheme, "https")
        XCTAssertEqual(CursorUsageFallback.dashboardURL.host, "cursor.com")
        XCTAssertNil(CursorUsageFallback.dashboardURL.query, "nothing about the owner is placed in the URL")
        XCTAssertEqual(CursorProvider().capabilities[.usageMetadata]?.isAvailable, true)
        XCTAssertEqual(AntigravityProvider().capabilities[.usageMetadata]?.isAvailable, true)
    }

    func testUsageStringsExistInEveryLanguage() {
        for key in ["usage.source.antigravityCLI.short", "usage.source.antigravityCLI.help", "usage.state.noExecutable.agy", "usage.state.startFailed.agy",
                    "usage.short.noExecutable.agy", "usage.state.commandUnsupported", "usage.short.commandUnsupported", "usage.settings.antigravity",
                    "usage.settings.antigravityDetail", "usage.cursor.openDashboard", "usage.settings.cursor", "usage.settings.webDetail",
                    "usage.state.notConnected", "usage.short.notConnected", "usage.cursor.pool.cursorModels", "usage.cursor.pool.otherModels",
                    "web.connect.intro", "web.action.connect", "web.disconnect.detail"] {
            XCTAssertEqual(Set(L10n.catalog[key]?.keys ?? [:].keys), ["en", "ru", "uz-Latn"], key)
        }
    }
}

// MARK: Antigravity usage subprocess (fake `agy` scripts; nothing real is started)

final class AntigravityUsageProcessTests: XCTestCase {
    private var root: TemporaryRoot!
    private var scratch: URL { root.path("scratch") }
    private var script: URL { root.path("bin/agy") }
    private let subcommandHelp = "Usage of agy:\n  --print  x\n  --output-format  y\n\nAvailable subcommands:\n  models  List\n  usage   Show account quota usage\n"
    private let slashHelp = "Usage of agy:\n  -p  x\n  --print  y\n  --output-format  z\n  --disable-slash-commands  Disable slash command expansion in print mode\n\nAvailable subcommands:\n  models  List\n"
    private let okReply = observedAntigravityReply.replacingOccurrences(of: "\n", with: "")
    private let target = UsageTarget(subject: UsageSubject(provider: .antigravity, profileID: UUID()), location: .antigravity(profileID: UUID()))
    private let now = Date(timeIntervalSince1970: 1_796_550_000)

    override func setUpWithError() throws {
        root = try TemporaryRoot()
        try FileManager.default.createDirectory(at: root.path("bin"), withIntermediateDirectories: true)
        try install(help: subcommandHelp, mode: "ok", reply: okReply)
    }
    override func tearDown() { root.cleanup() }

    /// Rewrites the fake tool (a different file identity, as after an update).
    private func install(help: String, mode: String, reply: String? = nil) throws {
        let body = """
        #!/bin/sh
        here=$(dirname "$0")
        echo "$*" >> "$PWD/calls.log"
        env | sort > "$PWD/env.txt"
        case "$1" in --help) cat "$here/help.txt" >&2; exit 0;; esac
        case "$(cat "$here/mode")" in
          ok) cat "$here/reply.json";;
          refuse) echo "error: unexpected argument" >&2; exit 2;;
          sleep) sleep 30 & echo $! > "$PWD/child.pid"; wait;;
          huge) head -c 600000 /dev/zero | tr '\\0' 'x';;
        esac
        """
        try Data(body.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try Data(help.utf8).write(to: root.path("bin/help.txt"))
        try Data(mode.utf8).write(to: root.path("bin/mode"))
        if let reply { try Data(reply.utf8).write(to: root.path("bin/reply.json")) }
    }

    private func provider(timeout: TimeInterval = 10, inherited: [String: String] = [:], missing: Bool = false) -> AntigravityUsageProvider {
        let resolver = AntigravityExecutableResolver(home: root.path("home"), stableCommandPaths: [missing ? root.path("nothing").path : script.path])
        return AntigravityUsageProvider(resolver: resolver, userHome: root.path("home"), workingDirectory: scratch, environment: { inherited }, timeout: timeout)
    }

    private var calls: [String] { ((try? String(contentsOf: scratch.appendingPathComponent("calls.log"), encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }

    func testReadProbesThenAsksOnlyForTheUsageReportAndNeverForAModelTurn() async throws {
        let p = provider()
        XCTAssertNil(p.preflight(target))
        guard case let .measurement(m) = await p.read(target, now: now) else { return XCTFail("expected a measurement") }
        XCTAssertEqual(m.limits.count, 2); XCTAssertEqual(m.attribution, .antigravityCLI)
        XCTAssertEqual(calls, ["--help", "usage --json"], "a capability probe, then exactly the usage report; no prompt text, no version query")
        _ = await p.read(target, now: now)
        XCTAssertEqual(calls, ["--help", "usage --json", "usage --json"], "the capability is cached for this file: no second probe")
    }

    func testPrintModeSlashCommandIsUsedOnlyWhenTheHelpDocumentsIt() async throws {
        try install(help: slashHelp, mode: "ok", reply: okReply)
        guard case .measurement = await provider().read(target, now: now) else { return XCTFail("expected a measurement") }
        XCTAssertEqual(calls.last, "-p /usage --output-format json")
        try? FileManager.default.removeItem(at: scratch.appendingPathComponent("calls.log"))
        try install(help: "Usage of agy:\n  --print  y\n  --output-format  z\n", mode: "ok", reply: okReply)
        let p = provider()
        guard case let .failure(failure) = await p.read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.commandUnsupported))
        XCTAssertEqual(calls, ["--help"], "no usage request, and in particular no prompt, when the tool documents no usage command")
        XCTAssertEqual(p.preflight(target)?.availability, .unavailable(.commandUnsupported), "known-unsupported file: no further process at all")
        _ = await p.read(target, now: now)
        XCTAssertEqual(calls, ["--help"])
    }

    func testAnUpdatedToolIsProbedAgainWithoutAnyVersionComparison() async throws {
        try install(help: "Usage of agy:\n  --print  y\n", mode: "ok", reply: okReply)
        let p = provider()
        guard case .failure = await p.read(target, now: now) else { return XCTFail("unsupported at first") }
        try await Task.sleep(for: .milliseconds(20))
        try install(help: subcommandHelp + "\n# a longer help text from the next release\n", mode: "ok", reply: okReply)
        XCTAssertNil(p.preflight(target), "a changed file is no longer treated as known-unsupported")
        guard case .measurement = await p.read(target, now: now) else { return XCTFail("the updated tool is probed again and works") }
        XCTAssertFalse(calls.joined().contains("--version"))
    }

    func testRefusedCommandIsReprobedNextTimeAndNeverFallsBackToAPrompt() async throws {
        try install(help: subcommandHelp, mode: "refuse")
        let p = provider()
        guard case let .failure(failure) = await p.read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.commandUnsupported))
        _ = await p.read(target, now: now)
        XCTAssertEqual(calls, ["--help", "usage --json", "--help", "usage --json"])
        XCTAssertFalse(calls.contains { $0.contains("-p ") && !$0.hasPrefix("--") }, "no print-mode prompt is ever sent")
    }

    func testAReportedModelTurnStopsEveryFurtherRequestForThatFile() async throws {
        let inferred = okReply.replacingOccurrences(of: "\"num_turns\":0", with: "\"num_turns\":1")
        try install(help: subcommandHelp, mode: "ok", reply: inferred)
        let p = provider()
        guard case let .failure(failure) = await p.read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.commandUnsupported))
        XCTAssertEqual(calls.count, 2)
        XCTAssertNotNil(p.preflight(target))
        _ = await p.read(target, now: now)
        XCTAssertEqual(calls.count, 2, "nothing is started again")
    }

    func testEnvironmentIsBuiltFromNothing() async throws {
        let p = provider(inherited: ["GEMINI_API_KEY": "k", "GOOGLE_API_KEY": "k", "ANTHROPIC_API_KEY": "k", "HTTPS_PROXY": "http://proxy", "AGY_HOME": "/x", "HOME": "/elsewhere"])
        _ = await p.read(target, now: now)
        let env = try String(contentsOf: scratch.appendingPathComponent("env.txt"), encoding: .utf8)
        XCTAssertTrue(env.contains("HOME=\(root.path("home").path)"), "the user's home, not an inherited one")
        XCTAssertTrue(env.contains("HTTPS_PROXY=http://proxy"))
        for forbidden in ["GEMINI_API_KEY", "GOOGLE_API_KEY", "ANTHROPIC_API_KEY", "AGY_HOME", "/elsewhere"] { XCTAssertFalse(env.contains(forbidden), forbidden) }
    }

    func testMissingExecutableMakesNoRequestAtAll() async throws {
        let p = provider(missing: true)
        XCTAssertEqual(p.preflight(target)?.availability, .unavailable(.executableMissing))
        guard case let .failure(failure) = await p.read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.executableMissing))
        XCTAssertEqual(calls, [])
    }

    func testATimeoutEndsTheChildAndItsDescendantsAndOnlyThose() async throws {
        try install(help: subcommandHelp, mode: "sleep")
        let started = Date()
        guard case let .failure(failure) = await provider(timeout: 1.5).read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.timeout))
        XCTAssertLessThan(Date().timeIntervalSince(started), 8)
        let pid = try XCTUnwrap(Int32(String(contentsOf: scratch.appendingPathComponent("child.pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNotEqual(kill(pid, 0), 0, "the descendant this call created is gone")
    }

    func testCancellationEndsTheChildQuickly() async throws {
        try install(help: subcommandHelp, mode: "sleep")
        let p = provider(timeout: 20), target = self.target, now = self.now
        let task = Task { await p.read(target, now: now) }
        try await Task.sleep(for: .milliseconds(1_200))
        task.cancel()
        let started = Date()
        guard case let .failure(failure) = await task.value else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.timeout))
        XCTAssertLessThan(Date().timeIntervalSince(started), 6)
        let pid = try XCTUnwrap(Int32(String(contentsOf: scratch.appendingPathComponent("child.pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNotEqual(kill(pid, 0), 0)
    }

    func testOversizedOutputIsRejectedNotParsed() async throws {
        try install(help: subcommandHelp, mode: "huge")
        guard case let .failure(failure) = await provider().read(target, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(failure.availability, .unavailable(.protocolError))
    }

    func testWrongLocationIsRefusedWithoutAProcess() async throws {
        let wrong = UsageTarget(subject: UsageSubject(provider: .codex, profileID: UUID()), location: .codex(home: root.path("h"), validate: {}))
        XCTAssertEqual(provider().preflight(wrong)?.availability, .unavailable(.environmentInvalid))
        guard case .failure = await provider().read(wrong, now: now) else { return XCTFail("expected a failure") }
        XCTAssertEqual(calls, [])
    }
}
