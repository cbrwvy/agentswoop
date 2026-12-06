import Foundation
import XCTest
@testable import AgentSwoopCore
import CodexSwoopCore

/// AS-009 / AS-011: dashboard usage (Cursor, claude.ai). Synthetic replies only; nothing here touches the network or WebKit.
@MainActor
final class FakeWebFetcher: WebUsageFetching {
    var results: [WebUsageService: WebUsageFetchResult] = [:]
    var sessionResults: [WebUsageStoreKey: WebUsageFetchResult] = [:]
    var calls: [WebUsageService] = []
    var sessionCalls: [WebUsageStoreKey] = []
    func fetch(_ service: WebUsageService, dataStoreID: UUID) async -> WebUsageFetchResult {
        let key = WebUsageStoreKey(service: service, dataStoreID: dataStoreID)
        calls.append(service)
        sessionCalls.append(key)
        return sessionResults[key] ?? results[service] ?? .failed("no fake result")
    }
}

final class WebUsageTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_796_000_000)

    func doc(_ json: String, _ status: Int = 200) -> WebDocument { WebDocument(status: status, body: Data(json.utf8)) }
    let me = #"{"email":"owner@example.com","sub":"user_01ABC","name":"Owner"}"#

    // MARK: Cursor parsing

    func testCursorPaidPlanReportsIncludedPoolsSpendAndReset() throws {
        let summary = #"""
        {"billingCycleStart":"2026-11-20T00:00:00.000Z","billingCycleEnd":"1797724800000","membershipType":"pro","limitType":"user","isUnlimited":false,
         "individualUsage":{"plan":{"enabled":true,"used":1500,"limit":2000,"remaining":500,"autoPercentUsed":12.5,"apiPercentUsed":61,"totalPercentUsed":75},
                            "onDemand":{"enabled":true,"used":1234,"limit":5000,"remaining":3766}},
         "teamUsage":{"pooled":{"enabled":true,"used":900000,"limit":1000000}}, "futureField":{"x":1}}
        """#
        guard case let .measurement(account, m) = CursorWebUsage.parse(["account": doc(me), "usage": doc(summary)], now: now) else { return XCTFail() }
        XCTAssertEqual(account.label, "o•••@example.com")
        XCTAssertEqual(account.digest.count, 64)
        XCTAssertEqual(m.plan, "pro")
        XCTAssertEqual(m.limits.map(\.id), ["included", "cursor_models", "other_models"])
        XCTAssertEqual(m.limits[0].windows[0].id, "monthly_cycle", "a ~30-day billing cycle gets an explicit Monthly label")
        XCTAssertEqual(UsagePresentation.windowTitle(id: m.limits[0].windows[0].id, minutes: m.limits[0].windows[0].durationMinutes), L10n.text("usage.window.month"))
        XCTAssertEqual(m.limits[0].windows[0].usedPercent, 75, "used/limit from the plan, not the team pool")
        XCTAssertEqual(m.limits[0].windows[0].remainingPercent, 25)
        XCTAssertEqual(m.limits[1].windows[0].usedPercent, 12.5)
        XCTAssertEqual(m.limits[2].windows[0].usedPercent, 61)
        XCTAssertEqual(m.limits[0].windows[0].resetsAt, Date(timeIntervalSince1970: 1_797_724_800))
        XCTAssertNil(m.limits[0].windows[0].durationMinutes, "no invented window length")
        XCTAssertEqual(m.balance?.label, L10n.text("usage.cursor.onDemand"))
        XCTAssertTrue(m.balance?.text?.contains("$12.34") == true && m.balance?.text?.contains("$50.00") == true)
        XCTAssertEqual(m.attribution, .webDashboard(.cursor))
    }

    // MARK: AS-010 Cursor unified weekly, mixed, duplicate suppression and unknown schemas

    func testCursorUnifiedWeeklyMixedResponseSuppressesLegacyMonthlyPoolsAndShowsExhaustedRemaining() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-06T11:00:00Z")!
        let legacySummary = #"""
        {"billingCycleStart":"2026-12-01T00:00:00.000Z","billingCycleEnd":"2027-01-01T00:00:00.000Z","membershipType":"premium","limitType":"user","isUnlimited":false,
         "individualUsage":{"plan":{"enabled":true,"used":0,"limit":4615,"remaining":4615,"autoPercentUsed":0,"apiPercentUsed":0,"totalPercentUsed":0},
                            "onDemand":{"enabled":false,"used":0,"limit":null,"remaining":null}}}
        """#
        let sand = #"""
        {"isUnified":true,"cursorPlanName":"Premium","hasAvailableUsage":true,"hasNonZeroIncludedLimit":true,
         "usagePercent":100,"currentPeriodStart":"2026-12-01T15:00:05.433Z","nextResetTimestampUtc":"2026-12-08T15:00:05.433Z",
         "prepaidAvailableCents":"0","additionalUsageLimit":{"spentCents":"0","resetsAt":"2027-01-01T00:00:00Z","state":"STATE_NONE"}}
        """#
        let v2usage = #"""
        {"availability":"available","weeklyIncludedStatus":{"status":"metered"},
         "weeklyIncludedUsage":{"usedCents":4616,"budgetCents":4615,"periodStart":"2026-12-01T15:00:05.433Z","resetsAt":"2026-12-08T15:00:05.433Z"},
         "monthlyUsage":{"usedCents":0,"limitCents":null,"creditsUsedCents":0,"periodStart":"2026-12-01T00:00:00.000Z","resetsAt":"2027-01-01T00:00:00.000Z"}}
        """#
        let reading = CursorWebUsage.parse(["account": doc(me), "usage": doc(legacySummary), "sand": doc(sand), "v2usage": doc(v2usage)], now: now)
        guard case let .measurement(_, m) = reading else { return XCTFail("expected measurement, got \(reading)") }
        XCTAssertEqual(m.plan, "Premium")
        XCTAssertEqual(m.limits.count, 1, "unified weekly subscriptions never display obsolete legacy monthly pools")
        XCTAssertEqual(m.limits.map(\.id), ["included"])
        let weekly = try XCTUnwrap(m.limits.first?.windows.first)
        XCTAssertEqual(weekly.id, "weekly_included")
        XCTAssertEqual(weekly.durationMinutes, 10_080)
        XCTAssertEqual(weekly.usedPercent, 100)
        XCTAssertEqual(weekly.remainingPercent, 0, "100% used must display as 0% remaining")
        let expectedReset = ISO8601DateFormatter().date(from: "2026-12-08T15:00:05Z")!
        XCTAssertEqual(weekly.resetsAt?.timeIntervalSince1970 ?? 0, expectedReset.timeIntervalSince1970, accuracy: 1, "weekly reset must be selected, not monthly billingCycleEnd")
        XCTAssertEqual(m.allBalances.count, 2, "additional monthly usage and credit balance stay separate")
        XCTAssertEqual(m.allBalances[0], UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.additionalMonthly")))
        XCTAssertEqual(m.allBalances[1], UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.creditBalance")))

        var snap = UsageSnapshot(subject: UsageSubject(provider: .cursor, profileID: UUID()), source: .cursorWeb, availability: .available)
        snap.measurement = m; snap.lastSuccess = now
        let presented = try XCTUnwrap(UsagePresentation.model(for: snap, now: now))
        XCTAssertEqual(presented.plan, "Premium")
        XCTAssertEqual(presented.groups.count, 1)
        XCTAssertEqual(presented.groups[0].windows[0].title, L10n.text("usage.window.week"))
        XCTAssertEqual(presented.groups[0].windows[0].remainingPercent, 0)
        XCTAssertEqual(presented.groups[0].windows[0].level, .critical)
        XCTAssertEqual(UsagePresentation.percentShort(presented.groups[0].windows[0]), "0%")
        XCTAssertEqual(presented.balanceLines.count, 2)
        XCTAssertTrue(presented.balanceLines[0].contains("$0.00"))
        XCTAssertTrue(presented.balanceLines[1].contains("$0.00"))
    }

    func testCursorUnifiedDetectionUsesResponseEvidenceNotPlanNameAloneAndHandlesPartialUsageAndCaps() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-06T11:00:00Z")!
        // Migrated enterprise account: plan name is still "enterprise", but sand.isUnified is true (CodexBar #4545).
        let legacySummary = #"""
        {"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z","membershipType":"enterprise","limitType":"user",
         "individualUsage":{"plan":{"enabled":true,"used":2000,"limit":2000,"autoPercentUsed":63,"apiPercentUsed":0,"totalPercentUsed":100}}}
        """#
        let sand = #"""
        {"isUnified":true,"hasNonZeroIncludedLimit":true,"usagePercent":72.5,
         "currentPeriodStart":"2026-12-01T10:00:00Z","nextResetTimestampUtc":"2026-12-08T10:00:00Z","prepaidAvailableCents":"1550"}
        """#
        let v2usage = #"""
        {"availability":"available","monthlyUsage":{"usedCents":447,"limitCents":1000,"periodStart":"2026-12-01T00:00:00Z","resetsAt":"2027-01-01T00:00:00Z"}}
        """#
        guard case let .measurement(_, m) = CursorWebUsage.parse(["account": doc(me), "usage": doc(legacySummary), "sand": doc(sand), "v2usage": doc(v2usage)], now: now) else {
            return XCTFail("expected unified weekly measurement")
        }
        XCTAssertEqual(m.limits.count, 1)
        XCTAssertEqual(m.limits[0].windows[0].usedPercent, 72.5, accuracy: 0.01)
        XCTAssertEqual(m.limits[0].windows[0].remainingPercent, 27.5, accuracy: 0.01, "percentage direction: remaining = 100 - used")
        XCTAssertEqual(m.allBalances[0].label, L10n.text("usage.cursor.additionalMonthly"))
        XCTAssertTrue(m.allBalances[0].text?.contains("$4.47") == true && m.allBalances[0].text?.contains("$10.00") == true)
        XCTAssertEqual(m.allBalances[1], UsageBalance(text: "$15.50", unlimited: false, label: L10n.text("usage.cursor.creditBalance")))
    }

    func testCursorUnifiedFallsBackToV2WeeklyUsageWhenSandMissingAndPreservesNonUnifiedGrokBotOnLegacyPlan() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-06T11:00:00Z")!
        let v2only = #"""
        {"availability":"available","weeklyIncludedStatus":{"status":"metered"},
         "weeklyIncludedUsage":{"usedCents":1000,"budgetCents":4000,"periodStart":"2026-12-01T15:00:00Z","resetsAt":"2026-12-08T15:00:00Z"},
         "monthlyUsage":{"usedCents":250,"limitCents":null,"periodStart":"2026-12-01T00:00:00Z","resetsAt":"2027-01-01T00:00:00Z"}}
        """#
        guard case let .measurement(_, unified) = CursorWebUsage.parse(["account": doc(me), "v2usage": doc(v2only)], now: now) else {
            return XCTFail("expected v2 weekly measurement")
        }
        XCTAssertEqual(unified.limits.count, 1)
        XCTAssertEqual(unified.limits[0].windows[0].usedPercent, 25, accuracy: 0.01)
        XCTAssertEqual(unified.limits[0].windows[0].remainingPercent, 75, accuracy: 0.01)
        XCTAssertEqual(unified.balance?.text, "$2.50")

        // Legacy plan with an independent non-unified Grok Bot weekly allowance: preserve legitimate independent windows.
        let legacy = #"""
        {"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z","membershipType":"pro",
         "individualUsage":{"plan":{"enabled":true,"used":500,"limit":2000,"autoPercentUsed":10,"apiPercentUsed":40,"totalPercentUsed":25}}}
        """#
        let independentSand = #"""
        {"isUnified":false,"hasNonZeroIncludedLimit":true,"usagePercent":30,"nextResetTimestampUtc":"2026-12-09T00:00:00Z"}
        """#
        guard case let .measurement(_, legacyWithGrok) = CursorWebUsage.parse(["account": doc(me), "usage": doc(legacy), "sand": doc(independentSand)], now: now) else {
            return XCTFail("expected legacy + independent weekly window")
        }
        XCTAssertEqual(legacyWithGrok.limits.map(\.id), ["included", "cursor_models", "other_models", "grok_bot"])
        XCTAssertEqual(legacyWithGrok.limits.last?.windows.first?.durationMinutes, 10_080)
        XCTAssertEqual(legacyWithGrok.limits.last?.windows.first?.remainingPercent, 70)
    }

    func testCursorDuplicateQuotaSuppressionOnSinglePoolLegacyResponse() {
        let singlePool = #"""
        {"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z","membershipType":"express",
         "individualUsage":{"plan":{"enabled":true,"totalPercentUsed":42,"autoPercentUsed":42}}}
        """#
        guard case let .measurement(_, m) = CursorWebUsage.parse(["account": doc(me), "usage": doc(singlePool)], now: now) else { return XCTFail() }
        XCTAssertEqual(m.limits.map(\.id), ["included"], "single aggregate quota is not duplicated as a second identical bar")
    }

    func testCursorUnknownOrMalformedUnifiedSchemasFailClosedInsteadOfShowingFalse100Percent() {
        let now = ISO8601DateFormatter().date(from: "2026-12-06T11:00:00Z")!
        let staleZeroSummary = #"""
        {"billingCycleStart":"2026-12-01T00:00:00Z","billingCycleEnd":"2027-01-01T00:00:00Z","membershipType":"premium",
         "individualUsage":{"plan":{"enabled":true,"used":0,"limit":4615,"autoPercentUsed":0,"apiPercentUsed":0,"totalPercentUsed":0}}}
        """#
        let profileID = UUID()
        let conn = WebUsageConnection(service: .cursor, account: WebUsageAccount(digest: WebJSON.digest("cursor|user_01ABC"), label: "o•••@example.com"),
                                      profiles: [profileID], linkedAt: now)
        func assertAuthenticatedButInvalidUsage(_ reading: WebUsageReading, _ message: String) {
            guard case let .authenticatedNoUsage(account, _, reason, _) = reading else {
                return XCTFail("\(message): expected authenticatedNoUsage, got \(reading)")
            }
            XCTAssertEqual(account.digest, conn.accountDigest)
            XCTAssertEqual(reason, .invalidResponse, message)
            guard case let .failure(failure) = WebUsageAttribution.outcome(reading, connection: conn, profileID: profileID, now: now) else {
                return XCTFail("\(message): monitoring must fail closed with no 100% measurement")
            }
            XCTAssertEqual(failure.availability, .unavailable(.invalidResponse), message)
        }
        // 1. sand says isUnified: true, but usagePercent is missing/malformed and v2usage absent -> no measurement, NEVER 100% remaining.
        let brokenSand = #"{"isUnified":true,"hasNonZeroIncludedLimit":true,"usagePercent":"bad"}"#
        assertAuthenticatedButInvalidUsage(
            CursorWebUsage.parse(["account": doc(me), "usage": doc(staleZeroSummary), "sand": doc(brokenSand)], now: now),
            "malformed unified weekly response must not fall back to 0%-used legacy fields")
        // 2. sand has malformed isUnified type -> fail closed on usage.
        let badFlag = #"{"isUnified":"yes","usagePercent":50}"#
        assertAuthenticatedButInvalidUsage(
            CursorWebUsage.parse(["account": doc(me), "usage": doc(staleZeroSummary), "sand": doc(badFlag)], now: now),
            "malformed subscription schema flag must fail closed")
        // 3. sand returns 200 HTML/non-JSON -> fail closed on usage, not silently treated as legacy.
        assertAuthenticatedButInvalidUsage(
            CursorWebUsage.parse(["account": doc(me), "usage": doc(staleZeroSummary), "sand": doc("<html>oops</html>")], now: now),
            "malformed 200 weekly response must fail closed")
        // 4. Unified prefix membershipType with no weekly endpoint data -> fail closed on usage.
        let unifiedPrefix = #"{"membershipType":"unified_ultra","individualUsage":{"plan":{"enabled":true,"used":0,"limit":2000,"totalPercentUsed":0}}}"#
        assertAuthenticatedButInvalidUsage(
            CursorWebUsage.parse(["account": doc(me), "usage": doc(unifiedPrefix)], now: now),
            "unified_ultra without weekly data must not fall back to legacy zero")
        // 5. Modern X Subscription tier ("premium") with zeroed legacy placeholder when weekly endpoints failed -> fail closed on usage.
        assertAuthenticatedButInvalidUsage(
            CursorWebUsage.parse(["account": doc(me), "usage": doc(staleZeroSummary)], now: now),
            "premium placeholder without weekly endpoints must not display fake 100% remaining")
    }

    func testCursorTrialExpiryIsNotTreatedAsRecurringReset() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-06T11:00:00Z")!
        let trialSand = #"""
        {"isUnified":true,"hasNonZeroIncludedLimit":false,"usagePercent":35,"sandTrialExpiresAt":"2026-12-15T00:00:00Z"}
        """#
        guard case let .measurement(_, m) = CursorWebUsage.parse(["account": doc(me), "sand": doc(trialSand)], now: now) else { return XCTFail() }
        XCTAssertEqual(m.limits.count, 1)
        XCTAssertEqual(m.limits[0].windows[0].remainingPercent, 65)
        XCTAssertNil(m.limits[0].windows[0].resetsAt, "trial expiry is not a recurring quota reset")
    }

    func testCursorFreePlanUsesOnlyTheReportedPercentage() {
        let summary = #"{"billingCycleEnd":"2026-12-20T00:00:00Z","membershipType":"free","individualUsage":{"plan":{"enabled":true,"totalPercentUsed":40}}}"#
        guard case let .measurement(_, m) = CursorWebUsage.parse(["account": doc(me), "usage": doc(summary)], now: now) else { return XCTFail() }
        XCTAssertEqual(m.plan, "free")
        XCTAssertEqual(m.limits.map(\.id), ["included"])
        XCTAssertEqual(m.limits[0].windows[0].usedPercent, 40)
        XCTAssertNil(m.balance, "no spending is invented")
    }

    func testCursorUnlimitedPlanShowsNoPercentage() {
        let summary = #"{"membershipType":"ultra","isUnlimited":true,"individualUsage":{"plan":{"enabled":true,"totalPercentUsed":10}}}"#
        guard case let .measurement(_, m) = CursorWebUsage.parse(["account": doc(me), "usage": doc(summary)], now: now) else { return XCTFail() }
        XCTAssertTrue(m.limits.isEmpty)
        XCTAssertEqual(m.balance?.unlimited, true)
    }

    func testCursorTeamOnlyOrEmptySummaryNeverSubstitutesTeamUsageAndPreservesAuthIdentity() {
        let team = #"{"membershipType":"enterprise","teamUsage":{"onDemand":{"enabled":true,"used":100,"limit":200}}}"#
        let expectedWho = WebUsageAccount(digest: WebJSON.digest("cursor|user_01ABC"), label: "o•••@example.com")
        XCTAssertEqual(CursorWebUsage.parse(["account": doc(me), "usage": doc(team)], now: now),
                       .authenticatedNoUsage(expectedWho, plan: "enterprise", reason: .invalidResponse, note: "the usage summary has no personal usage fields"))
        XCTAssertEqual(CursorWebUsage.parse(["account": doc(me), "usage": doc("<html>challenge</html>")], now: now),
                       .authenticatedNoUsage(expectedWho, plan: nil, reason: .invalidResponse, note: "the usage summary is missing or not JSON"))
        XCTAssertEqual(CursorWebUsage.parse(["account": doc(me)], now: now),
                       .authenticatedNoUsage(expectedWho, plan: nil, reason: .invalidResponse, note: "the usage summary is missing or not JSON"))
        XCTAssertEqual(CursorWebUsage.parse(["account": doc("<html>challenge</html>")], now: now),
                       .unusable("the account reply is not JSON"))
    }

    func testCursorRejectsImplausibleValues() {
        let summary = #"{"billingCycleEnd":"not a date","individualUsage":{"plan":{"enabled":true,"autoPercentUsed":150,"apiPercentUsed":-3,"totalPercentUsed":"12"}}}"#
        let expectedWho = WebUsageAccount(digest: WebJSON.digest("cursor|user_01ABC"), label: "o•••@example.com")
        XCTAssertEqual(CursorWebUsage.parse(["account": doc(me), "usage": doc(summary)], now: now),
                       .authenticatedNoUsage(expectedWho, plan: nil, reason: .invalidResponse, note: "the usage summary has no personal usage fields"))
    }

    func testCursorSessionExpiryIsSignedOut() {
        XCTAssertEqual(CursorWebUsage.parse(["account": doc("", 204), "usage": doc("", 401)], now: now), .signedOut)
        XCTAssertEqual(CursorWebUsage.parse(["account": doc("{}", 401)], now: now), .signedOut)
        XCTAssertEqual(CursorWebUsage.parse(["account": doc("{}"), "usage": doc("{}")], now: now), .signedOut, "no account identifier")
        XCTAssertEqual(CursorWebUsage.parse(["account": doc(me), "usage": doc("{}", 429)], now: now), .rateLimited(retryAfter: nil))
    }

    // MARK: Claude parsing

    func testClaudeDashboardWindowsAndModelLimits() {
        let account = #"{"uuid":"0f6c3e0a-1111-4222-8333-944455556666","email_address":"owner@example.com"}"#
        let orgs = #"[{"uuid":"22222222-2222-4222-8222-222222222222","capabilities":["chat","claude_pro"]}]"#
        let usage = #"""
        {"five_hour":{"utilization":67,"resets_at":"2026-12-06T11:20:00.371Z"},"seven_day":{"utilization":81.0,"resets_at":"2026-12-10T06:00:00Z"},
         "seven_day_opus":null,"seven_day_sonnet":{"utilization":5,"resets_at":null},"extra_usage":{"is_enabled":true,"utilization":12},"weird":{"utilization":400}}
        """#
        guard case let .measurement(who, m) = ClaudeWebUsage.parse(["account": doc(account), "organizations": doc(orgs), "usage": doc(usage)], now: now) else { return XCTFail() }
        XCTAssertEqual(who.label, "o•••@example.com")
        XCTAssertEqual(m.plan, "pro")
        XCTAssertEqual(m.limits.first?.windows.map(\.id), ["five_hour", "seven_day"])
        XCTAssertEqual(m.limits.first?.windows.map(\.usedPercent), [67, 81])
        XCTAssertEqual(m.limits.first?.windows.map(\.remainingPercent), [33, 19])
        XCTAssertEqual(m.limits.dropFirst().map(\.id), ["seven_day_sonnet"], "null, extra_usage and implausible windows are skipped")
        XCTAssertNotNil(m.limits.first?.windows.first?.resetsAt)
        XCTAssertEqual(m.attribution, .webDashboard(.claude))
    }

    func testClaudeDashboardLinkCanFeedBothDesktopAndCLIProfiles() {
        let desktopID = UUID(), cliID = UUID()
        let account = #"{"uuid":"0f6c3e0a-1111-4222-8333-944455556666","email_address":"owner@example.com"}"#
        let usage = #"{"five_hour":{"utilization":40,"resets_at":"2026-12-06T16:00:00Z"},"seven_day":{"utilization":55,"resets_at":"2026-12-10T06:00:00Z"}}"#
        let reading = ClaudeWebUsage.parse(["account": doc(account), "usage": doc(usage)], now: now)
        guard case let .measurement(who, _) = reading else { return XCTFail() }
        let link = WebUsageLink(service: .claude, account: who, profiles: [desktopID, cliID], linkedAt: now)
        guard case let .measurement(desktopM) = WebUsageAttribution.outcome(reading, link: link, profileID: desktopID),
              case let .measurement(cliM) = WebUsageAttribution.outcome(reading, link: link, profileID: cliID) else { return XCTFail() }
        XCTAssertEqual(desktopM.windows.map(\.remainingPercent), [60, 45])
        XCTAssertEqual(cliM.windows.map(\.remainingPercent), [60, 45])
        XCTAssertEqual(WebUsageService.claude.linkableProviders, [.claudeDesktop, .claudeCode])
    }

    func testClaudeSignedOutAndOrganizationChoice() {
        XCTAssertEqual(ClaudeWebUsage.parse(["account": doc("{}", 403)], now: now), .signedOut)
        XCTAssertEqual(ClaudeWebUsage.parse(["account": doc(#"{"uuid":"nope"}"#)], now: now), .signedOut)
        let orgs: [[String: Any]] = [["uuid": "11111111-1111-4111-8111-111111111111", "capabilities": ["api"]],
                                     ["uuid": "22222222-2222-4222-8222-222222222222", "capabilities": ["chat", "claude_pro"]],
                                     ["uuid": "bad"]]
        XCTAssertEqual(ClaudeWebUsage.organizationID(orgs), "22222222-2222-4222-8222-222222222222")
        XCTAssertNil(ClaudeWebUsage.organizationID([["uuid": "x"]]))
    }

    // MARK: Attribution and links

    func testOnlyExplicitlyLinkedProfilesOfTheLinkedAccountGetNumbers() throws {
        let profile = UUID(), other = UUID()
        let summary = #"{"individualUsage":{"plan":{"enabled":true,"totalPercentUsed":40}}}"#
        let reading = CursorWebUsage.parse(["account": doc(me), "usage": doc(summary)], now: now)
        guard case let .measurement(account, _) = reading else { return XCTFail() }
        let link = WebUsageLink(service: .cursor, account: account, profiles: [profile], linkedAt: now)
        guard case .measurement = WebUsageAttribution.outcome(reading, link: link, profileID: profile) else { return XCTFail() }
        XCTAssertEqual(WebUsageAttribution.outcome(reading, link: nil, profileID: profile), .failure(UsageReadFailure(.notConnected)))
        guard case let .failure(notLinked) = WebUsageAttribution.outcome(reading, link: link, profileID: other) else { return XCTFail() }
        XCTAssertEqual(notLinked.availability, .notConnected)
        // Another account signed in later: its numbers never appear as the linked account's.
        let otherMe = #"{"email":"someone@example.org","sub":"user_02XYZ"}"#
        let switched = CursorWebUsage.parse(["account": doc(otherMe), "usage": doc(summary)], now: now)
        guard case let .failure(mismatch) = WebUsageAttribution.outcome(switched, link: link, profileID: profile) else { return XCTFail() }
        XCTAssertEqual(mismatch.availability, .unverified(.accountNotAttributable))
        guard case let .failure(expired) = WebUsageAttribution.outcome(.signedOut, link: link, profileID: profile) else { return XCTFail() }
        XCTAssertEqual(expired.availability, .authenticationRequired)
        XCTAssertFalse(UsageAvailability.notConnected.retainsMeasurement)
        XCTAssertFalse(UsageAvailability.authenticationRequired.retainsMeasurement)
    }

    func testLinkStoreIsPrivateAndHoldsNoIdentifierOrAddress() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as009-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WebUsageLinkStore(layout: StorageLayout(root: root))
        let account = WebUsageAccount(digest: String(repeating: "a", count: 64), label: "o•••@example.com")
        try store.save(WebUsageLink(service: .claude, account: account, profiles: [UUID()], linkedAt: now))
        let url = store.url(.claude)
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertFalse(text.contains("owner@example.com"))
        XCTAssertNotNil(store.link(.claude))
        XCTAssertNil(store.link(.cursor))
        chmod(url.path, 0o644)
        XCTAssertNil(store.link(.claude), "a link readable by others is not trusted")
        store.remove(.claude)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    // MARK: Hub scheduling

    func testHubSharesOneReadPerIntervalBacksOffAndHonoursManualCooldown() async {
        let fake = await FakeWebFetcher()
        let summary = #"{"individualUsage":{"plan":{"enabled":true,"totalPercentUsed":40}}}"#
        let documents = WebUsageFetchResult.documents(["account": doc(me), "usage": doc(summary)])
        await MainActor.run { fake.results[.cursor] = documents }
        let hub = WebUsageHub(fetcher: fake)
        _ = await hub.reading(.cursor, now: now)
        _ = await hub.reading(.cursor, now: now.addingTimeInterval(60))
        _ = await hub.reading(.cursor, now: now.addingTimeInterval(599))
        var calls = await MainActor.run { fake.calls.count }
        XCTAssertEqual(calls, 1, "every linked profile shares one read per 10 minutes")
        _ = await hub.reading(.cursor, now: now.addingTimeInterval(601))
        calls = await MainActor.run { fake.calls.count }
        XCTAssertEqual(calls, 2)
        await hub.requestRefresh(.cursor)
        _ = await hub.reading(.cursor, now: now.addingTimeInterval(630))
        calls = await MainActor.run { fake.calls.count }
        XCTAssertEqual(calls, 2, "manual refresh still waits for the cooldown")
        _ = await hub.reading(.cursor, now: now.addingTimeInterval(662))
        calls = await MainActor.run { fake.calls.count }
        XCTAssertEqual(calls, 3)
        XCTAssertEqual(WebUsageHub.delay(.cursor, failures: 0, reading: .signedOut), 600)
        XCTAssertEqual(WebUsageHub.delay(.claude, failures: 4, reading: .failed("x")), 480)
        XCTAssertEqual(WebUsageHub.delay(.claude, failures: 9, reading: .failed("x")), 3_600)
        XCTAssertEqual(WebUsageHub.delay(.claude, failures: 1, reading: .rateLimited(retryAfter: nil)), 900)
    }

    func testUnlinkedWebTargetMakesNoRequest() async throws {
        let fake = await FakeWebFetcher()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as009-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let provider = WebUsageProvider(hub: WebUsageHub(fetcher: fake), links: WebUsageLinkStore(layout: StorageLayout(root: root)))
        let target = UsageTarget(subject: UsageSubject(provider: .cursor, profileID: UUID()), location: .web(.cursor))
        XCTAssertEqual(provider.preflight(target)?.availability, .notConnected)
        _ = await provider.read(target, now: now)
        let calls = await MainActor.run { fake.calls.count }
        XCTAssertEqual(calls, 0)
    }

    // MARK: Claude sources

    func testClaudeDesktopWithoutDashboardIsNotConnectedAndNewerSourceWins() {
        let layout = StorageLayout(root: URL(fileURLWithPath: "/tmp/as009"))
        let desktop = ClaudeUsageScope(scopeID: "default", sessionClass: .desktop, configDirectory: URL(fileURLWithPath: "/tmp/c"), cacheDirectory: layout.usageURL)
        let cli = ClaudeUsageScope(scopeID: "default", sessionClass: .cli, configDirectory: URL(fileURLWithPath: "/tmp/c"), cacheDirectory: layout.usageURL)
        let waiting = UsageReadOutcome.failure(UsageReadFailure(.awaitingData))
        guard case let .failure(f) = ClaudeUsageProvider.withoutDashboard(waiting, scope: desktop) else { return XCTFail() }
        XCTAssertEqual(f.availability, .notConnected, "Desktop never runs the statusLine")
        XCTAssertEqual(ClaudeUsageProvider.withoutDashboard(waiting, scope: cli), waiting)
        let window = QuotaWindow(id: "five_hour", durationMinutes: 300, usedPercent: 10, resetsAt: nil, measuredAt: now)!
        let old = UsageReadOutcome.measurement(UsageMeasurement(limits: [QuotaLimit(id: "claude", name: nil, windows: [window])], measuredAt: now, staleAfter: 900))
        let new = UsageReadOutcome.measurement(UsageMeasurement(limits: [QuotaLimit(id: "claude", name: nil, windows: [window])], measuredAt: now.addingTimeInterval(60),
                                                                 staleAfter: 900, attribution: .webDashboard(.claude)))
        XCTAssertEqual(ClaudeUsageProvider.combine(local: old, dashboard: new), new)
        XCTAssertEqual(ClaudeUsageProvider.combine(local: new, dashboard: old), new)
        XCTAssertEqual(ClaudeUsageProvider.combine(local: old, dashboard: .failure(UsageReadFailure(.authenticationRequired))), old)
        XCTAssertEqual(ClaudeUsageProvider.combine(local: waiting, dashboard: .failure(UsageReadFailure(.authenticationRequired))),
                       .failure(UsageReadFailure(.authenticationRequired)))
    }

    // MARK: Navigation and presentation

    func testNavigationIsLimitedToOfficialHTTPSHosts() {
        XCTAssertTrue(WebUsageService.cursor.allowsSignInNavigation(to: URL(string: "https://authenticator.cursor.sh/sign-in")))
        XCTAssertTrue(WebUsageService.claude.allowsSignInNavigation(to: URL(string: "https://claude.ai/login")))
        XCTAssertFalse(WebUsageService.cursor.allowsSignInNavigation(to: URL(string: "http://cursor.com/")))
        XCTAssertFalse(WebUsageService.cursor.allowsSignInNavigation(to: URL(string: "https://cursor.com.evil.example/")))
        XCTAssertFalse(WebUsageService.claude.allowsSignInNavigation(to: URL(string: "https://user@claude.ai/")))
        XCTAssertFalse(WebUsageService.claude.allowsSignInNavigation(to: URL(string: "file:///etc/passwd")))
        XCTAssertTrue(WebUsageService.cursor.allowsBackgroundNavigation(to: WebUsageService.cursor.anchorURL))
        XCTAssertFalse(WebUsageService.cursor.allowsBackgroundNavigation(to: URL(string: "https://www.cursor.com/")))
        XCTAssertFalse(WebUsageService.claude.allowsBackgroundNavigation(to: URL(string: "https://accounts.google.com/")))
        XCTAssertEqual(WebUsageService.cursor.dataStoreIdentifier, UUID(uuidString: "5A7E0C11-0A6E-4C55-9C0E-000000000C01"),
                       "existing authenticated Cursor WebKit data store identifier must be preserved across updates")
        XCTAssertEqual(WebUsageService.claude.dataStoreIdentifier, UUID(uuidString: "5A7E0C11-0A6E-4C55-9C0E-000000000C02"),
                       "Claude WebKit data store identifier must stay stable across updates")
        XCTAssertNotEqual(WebUsageService.cursor.dataStoreIdentifier, WebUsageService.claude.dataStoreIdentifier)
        XCTAssertGreaterThanOrEqual(WebUsageService.cursor.refreshInterval, 300)
        XCTAssertGreaterThanOrEqual(WebUsageService.claude.refreshInterval, 300)
    }

    func testGoogleEmbeddedAuthenticationIsBlockedWithActionableClaudeEmailGuidanceInAllLanguages() {
        let googleAuth = URL(string: "https://accounts.google.com/o/oauth2/v2/auth?client_id=abc")!
        let googleRejected = URL(string: "https://accounts.google.com/v3/signin/rejected?error=disallowed_useragent")!
        let claudeLogin = URL(string: "https://claude.ai/login")!
        XCTAssertEqual(WebUsageService.claude.signInNavigationDecision(for: googleAuth), .blockedEmbeddedGoogleOAuth)
        XCTAssertEqual(WebUsageService.cursor.signInNavigationDecision(for: googleAuth), .blockedEmbeddedGoogleOAuth)
        XCTAssertEqual(WebUsageService.claude.signInNavigationDecision(for: googleRejected), .blockedEmbeddedGoogleOAuth)
        XCTAssertFalse(WebUsageService.claude.allowsSignInNavigation(to: googleAuth))
        XCTAssertEqual(WebUsageService.claude.signInNavigationDecision(for: claudeLogin), .allow)
        XCTAssertEqual(WebUsageService.claude.signInNavigationDecision(for: URL(string: "https://evil.example/")), .disallowedHost)

        for language in [AppLanguage.english, .russian, .uzbek] {
            L10n.setSessionLanguage(language)
            let intro = WebSignInGuidance.introText(for: .claude)
            let blocked = WebSignInGuidance.googleBlockedMessage(for: .claude)
            let signedOut = WebSignInGuidance.signedOutMessage(for: .claude)
            let navFail = WebSignInGuidance.navigationFailedMessage(for: .claude, url: googleAuth, detail: "disallowed_useragent")
            for text in [intro, blocked, signedOut, navFail] {
                XCTAssertFalse(text.hasPrefix("web."), "missing translation in \(language): \(text)")
                XCTAssertFalse(text.contains("{0}"), "unreplaced placeholder in \(language): \(text)")
                XCTAssertGreaterThan(text.count, 30)
            }
            XCTAssertEqual(navFail, blocked)
            if language == .english {
                XCTAssertTrue(intro.contains("Continue with email"))
                XCTAssertTrue(intro.contains("verification code"))
                XCTAssertTrue(blocked.contains("Continue with Google") && blocked.contains("Continue with email"))
                XCTAssertTrue(blocked.contains("verification code"))
                XCTAssertTrue(signedOut.contains("Continue with email"))
            }
        }
        L10n.setSessionLanguage(.english)
    }

    func testPresentationOfConnectStatesSourceAndStaleness() {
        let subject = UsageSubject(provider: .cursor, profileID: UUID())
        var snapshot = UsageSnapshot(subject: subject, source: .cursorWeb, availability: .notConnected)
        let model = UsagePresentation.model(for: snapshot, now: now)
        XCTAssertEqual(model?.needsSetup, true)
        XCTAssertEqual(model?.setupIsConnection, true)
        XCTAssertEqual(model?.shortMessage, L10n.text("usage.short.notConnected"))
        let window = QuotaWindow(id: "billing_cycle", durationMinutes: nil, usedPercent: 25, resetsAt: now.addingTimeInterval(86_400 * 10), measuredAt: now)!
        snapshot.availability = .available
        snapshot.measurement = UsageMeasurement(limits: [QuotaLimit(id: "included", name: nil, windows: [window])], plan: "pro",
                                                measuredAt: now, staleAfter: 1_800, attribution: .webDashboard(.cursor))
        snapshot.lastSuccess = now
        let fresh = UsagePresentation.model(for: snapshot, now: now.addingTimeInterval(60))
        XCTAssertEqual(fresh?.sourceLabel, "cursor.com")
        XCTAssertEqual(fresh?.groups.first?.windows.first?.title, L10n.text("usage.window.cycle"))
        XCTAssertEqual(fresh?.groups.first?.windows.first?.remainingPercent, 75)
        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(1_900)), .stale)
        XCTAssertEqual(snapshot.freshness(at: now.addingTimeInterval(86_400 * 11)), .resetPassed, "a passed billing reset is never shown as a full allowance")
        snapshot.availability = .authenticationRequired
        XCTAssertEqual(UsagePresentation.model(for: snapshot, now: now)?.shortMessage, L10n.text("usage.short.webSignedOut"))
        XCTAssertEqual(UsagePresentation.diagnosticLines(snapshot, now: now).first?.contains("@"), false)
    }

    // MARK: AS-011 Multi-account web connections, migration, deduplication & isolation

    func testLegacyV1LinksMigrateToMultiAccountConnectionsPreservingExistingDataStores() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as011-mig-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WebUsageLinkStore(layout: StorageLayout(root: root))
        let cursorProfile = UUID(), claudeMain = UUID(), claudeSecond = UUID()
        let cursorAccount = WebUsageAccount(digest: String(repeating: "c", count: 64), label: "a•••@example.com")
        let claudeMainAccount = WebUsageAccount(digest: String(repeating: "a", count: 64), label: "b•••@example.com")
        let claudeSecondAccount = WebUsageAccount(digest: String(repeating: "b", count: 64), label: "c•••@example.com")
        try store.save(WebUsageLink(service: .cursor, account: cursorAccount, profiles: [cursorProfile], linkedAt: now))
        try store.save(WebUsageLink(service: .claude, account: claudeMainAccount, profiles: [claudeMain], linkedAt: now))

        // Read-only adoption preserves exact legacy dataStoreIdentifiers with zero re-login.
        let adoptedCursor = try XCTUnwrap(store.connection(forProfile: cursorProfile, service: .cursor))
        let adoptedClaude = try XCTUnwrap(store.connection(forProfile: claudeMain, service: .claude))
        XCTAssertEqual(adoptedCursor.dataStoreID, WebUsageService.cursor.dataStoreIdentifier)
        XCTAssertEqual(adoptedClaude.dataStoreID, WebUsageService.claude.dataStoreIdentifier)
        XCTAssertEqual(adoptedClaude.accountLabel, "b•••@example.com")

        // Adding a second independent Claude connection writes schema-2 connections.json (0600) while preserving BOTH migrated connections.
        let secondStoreID = UUID()
        let second = WebUsageConnection(id: secondStoreID, service: .claude, dataStoreID: secondStoreID,
                                        account: claudeSecondAccount, profiles: [claudeSecond], linkedAt: now)
        try store.saveConnection(second)
        let attrs = try FileManager.default.attributesOfItem(atPath: store.catalogURL.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600)
        XCTAssertEqual(store.connections(for: .cursor).count, 1)
        XCTAssertEqual(store.connections(for: .claude).count, 2)
        XCTAssertEqual(store.connection(forProfile: claudeMain, service: .claude)?.dataStoreID, WebUsageService.claude.dataStoreIdentifier)
        XCTAssertEqual(store.connection(forProfile: claudeSecond, service: .claude)?.dataStoreID, secondStoreID)
        XCTAssertEqual(store.connection(forProfile: cursorProfile, service: .cursor)?.dataStoreID, WebUsageService.cursor.dataStoreIdentifier)

        // Never silently overwrite another account's connection id or reuse another connection's data store.
        let hijack = WebUsageConnection(id: adoptedClaude.id, service: .claude, dataStoreID: adoptedClaude.dataStoreID,
                                        account: claudeSecondAccount, profiles: [claudeMain], linkedAt: now)
        XCTAssertThrowsError(try store.saveConnection(hijack)) { error in
            XCTAssertEqual(error as? WebUsageConnectionError, .accountMismatch)
        }
        let dupStore = WebUsageConnection(id: UUID(), service: .claude, dataStoreID: adoptedClaude.dataStoreID,
                                          account: claudeSecondAccount, profiles: [claudeSecond], linkedAt: now)
        XCTAssertThrowsError(try store.saveConnection(dupStore)) { error in
            XCTAssertEqual(error as? WebUsageConnectionError, .duplicateDataStore)
        }

        // Disconnecting the second connection leaves the migrated first Claude and Cursor connections untouched.
        let removedSecond = store.removeConnection(id: second.id)
        XCTAssertEqual(removedSecond?.dataStoreID, secondStoreID)
        XCTAssertNil(store.connection(forProfile: claudeSecond, service: .claude))
        XCTAssertEqual(store.connection(forProfile: claudeMain, service: .claude)?.accountDigest, claudeMainAccount.digest)
        XCTAssertEqual(store.connection(forProfile: cursorProfile, service: .cursor)?.accountDigest, cursorAccount.digest)
    }

    func testSharedAccountDeduplicatesPollsWhileDifferentAccountsStayIndependentAcrossExpiryAndDisconnect() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as011-multi-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = StorageLayout(root: root)
        let store = WebUsageLinkStore(layout: layout)
        let fake = FakeWebFetcher()
        let hub = WebUsageHub(fetcher: fake)
        let provider = ClaudeUsageProvider(web: hub, links: store)

        let desktopMain = UUID(), cliMain = UUID(), desktopSecond = UUID()
        let storeA = WebUsageService.claude.dataStoreIdentifier
        let storeB = UUID()
        let accAJSON = #"{"uuid":"11111111-1111-4111-8111-111111111111","email_address":"first@example.com"}"#
        let accBJSON = #"{"uuid":"22222222-2222-4222-8222-222222222222","email_address":"second@example.com"}"#
        let usageA = #"{"five_hour":{"utilization":20,"resets_at":"2026-12-06T16:00:00Z"}}"#
        let usageB = #"{"five_hour":{"utilization":85,"resets_at":"2026-12-06T18:00:00Z"}}"#

        guard case let .measurement(whoA, _) = ClaudeWebUsage.parse(["account": doc(accAJSON), "usage": doc(usageA)], now: now),
              case let .measurement(whoB, _) = ClaudeWebUsage.parse(["account": doc(accBJSON), "usage": doc(usageB)], now: now) else {
            return XCTFail("fixtures must parse")
        }
        let connA = WebUsageConnection(id: storeA, service: .claude, dataStoreID: storeA, account: whoA, profiles: [desktopMain, cliMain], linkedAt: now)
        let connB = WebUsageConnection(id: storeB, service: .claude, dataStoreID: storeB, account: whoB, profiles: [desktopSecond], linkedAt: now)
        try store.saveConnection(connA)
        try store.saveConnection(connB)

        let docsA = WebUsageFetchResult.documents(["account": doc(accAJSON), "usage": doc(usageA)])
        let docsB = WebUsageFetchResult.documents(["account": doc(accBJSON), "usage": doc(usageB)])
        await MainActor.run {
            fake.sessionResults[connA.storeKey] = docsA
            fake.sessionResults[connB.storeKey] = docsB
        }

        let scopeMainDesktop = ClaudeUsageScope(scopeID: "default", sessionClass: .desktop, configDirectory: root.appendingPathComponent("c1"), cacheDirectory: root.appendingPathComponent("cache1"))
        let scopeMainCLI = ClaudeUsageScope(scopeID: "default", sessionClass: .cli, configDirectory: root.appendingPathComponent("c1"), cacheDirectory: root.appendingPathComponent("cache1"))
        let scopeSecondDesktop = ClaudeUsageScope(scopeID: desktopSecond.uuidString.lowercased(), sessionClass: .desktop, configDirectory: root.appendingPathComponent("c2"), cacheDirectory: root.appendingPathComponent("cache2"))

        let targetMainDesktop = UsageTarget(subject: UsageSubject(provider: .claudeDesktop, profileID: desktopMain), location: .claude(scopeMainDesktop), webConnectionID: connA.id)
        let targetMainCLI = UsageTarget(subject: UsageSubject(provider: .claudeCode, profileID: cliMain), location: .claude(scopeMainCLI), webConnectionID: connA.id)
        let targetSecondDesktop = UsageTarget(subject: UsageSubject(provider: .claudeDesktop, profileID: desktopSecond), location: .claude(scopeSecondDesktop), webConnectionID: connB.id)

        // Reading both profiles on Connection A + one profile on Connection B triggers only 2 fetches total (1 per unique connection).
        guard case let .measurement(mMainDesktop) = await provider.read(targetMainDesktop, now: now),
              case let .measurement(mMainCLI) = await provider.read(targetMainCLI, now: now.addingTimeInterval(10)),
              case let .measurement(mSecondDesktop) = await provider.read(targetSecondDesktop, now: now.addingTimeInterval(10)) else {
            return XCTFail("all three linked profiles must read successfully")
        }
        XCTAssertEqual(mMainDesktop.windows.first?.remainingPercent, 80)
        XCTAssertEqual(mMainCLI.windows.first?.remainingPercent, 80)
        XCTAssertEqual(mSecondDesktop.windows.first?.remainingPercent, 15)
        XCTAssertEqual(mMainDesktop.accountLabel, "f•••@example.com")
        XCTAssertEqual(mSecondDesktop.accountLabel, "s•••@example.com")
        let calls = await MainActor.run { fake.sessionCalls }
        XCTAssertEqual(calls.filter { $0 == connA.storeKey }.count, 1, "shared connection A polled once")
        XCTAssertEqual(calls.filter { $0 == connB.storeKey }.count, 1, "independent connection B polled once")

        // Masked account label appears in the presentation tooltip, NEVER in diagnostics.
        var snapB = UsageSnapshot(subject: targetSecondDesktop.subject, source: .claudeStatusLine, availability: .available)
        snapB.measurement = mSecondDesktop; snapB.lastSuccess = now
        let presentedB = UsagePresentation.model(for: snapB, now: now)
        XCTAssertTrue(presentedB?.sourceHelp?.contains("s•••@example.com") == true)
        XCTAssertEqual(presentedB?.shortAge, L10n.text("usage.age.now"))
        XCTAssertEqual(presentedB?.sourceLabel, "claude.ai")
        XCTAssertFalse(UsagePresentation.diagnosticLines(snapB, now: now).joined(separator: "\n").contains("@"))

        // Session expiry on Connection A affects ONLY profiles on A; Connection B stays healthy.
        let expiredDocs = WebUsageFetchResult.documents(["account": doc("{}", 401)])
        await MainActor.run { fake.sessionResults[connA.storeKey] = expiredDocs }
        await hub.reset(connA.service, dataStoreID: connA.dataStoreID)
        guard case let .failure(expiredA) = await provider.read(targetMainDesktop, now: now.addingTimeInterval(20)),
              case let .measurement(stillB) = await provider.read(targetSecondDesktop, now: now.addingTimeInterval(20)) else {
            return XCTFail("expiry on A must not affect B")
        }
        XCTAssertEqual(expiredA.availability, .authenticationRequired)
        XCTAssertEqual(stillB.windows.first?.remainingPercent, 15)

        // Unlinking CLI from Connection A keeps Desktop on A; switching Desktop to B changes UsageTarget.signature.
        let afterUnlink = try store.unlinkProfile(cliMain, from: connA.id)
        XCTAssertEqual(afterUnlink.profiles, [desktopMain])
        let targetSwitched = UsageTarget(subject: targetMainDesktop.subject, location: .claude(scopeMainDesktop), webConnectionID: connB.id)
        XCTAssertNotEqual(targetMainDesktop.signature, targetSwitched.signature, "switching connections invalidates cached snapshot immediately")
    }

    func testClaudeDesktopSecondProfileIsolationOwnershipAndChildExclusion() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as011-claude-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = StorageLayout(root: root)
        let provider = ClaudeDesktopProvider(home: root.appendingPathComponent("home"))
        let main = try ProviderProfile(providerID: .claudeDesktop, name: "Main account", isolation: .system)
        let second = try ProviderProfile(providerID: .claudeDesktop, name: "Second account", isolation: .isolated)
        let installation = ProviderInstallation.installed(path: "/Applications/Claude.app", version: "18.35363.2", identifier: ClaudeDesktopProvider.bundleIdentifier)

        let secondUserData = try XCTUnwrap(provider.userDataFolder(for: second, layout: layout))
        let secondCodeDir = try XCTUnwrap(provider.claudeCodeFolder(for: second, layout: layout))
        XCTAssertTrue(layout.contains(secondUserData))
        XCTAssertTrue(layout.contains(secondCodeDir))
        XCTAssertNotEqual(secondUserData.path, provider.defaultDataFolder.path)
        XCTAssertNotEqual(secondCodeDir.path, root.appendingPathComponent("home/.claude").path)

        let targetMain = try provider.launchTarget(for: main, layout: layout, installation: installation)
        let targetSecond = try provider.launchTarget(for: second, layout: layout, installation: installation)
        guard case let .open(mainArgs) = targetMain.plan.action,
              case let .open(secondArgs) = targetSecond.plan.action else { return XCTFail() }
        XCTAssertEqual(mainArgs, ["-n", "-a", "/Applications/Claude.app"])
        XCTAssertEqual(secondArgs, ["-n", "-a", "/Applications/Claude.app", "--env", "CLAUDE_CONFIG_DIR=" + secondCodeDir.path, "--args", "--user-data-dir=" + secondUserData.path])
        XCTAssertTrue(targetSecond.plan.relaunchForwardsToRunningInstance)

        // Preflight creates owner-only isolated folders; scopes stay completely separated.
        try targetSecond.preflight()
        XCTAssertTrue(PrivateDirectory.isPrivate(secondUserData))
        XCTAssertTrue(PrivateDirectory.isPrivate(secondCodeDir))
        let mainScope = try XCTUnwrap(ClaudeUsageScope.scope(for: main, layout: layout, home: root.appendingPathComponent("home")))
        let secondScope = try XCTUnwrap(ClaudeUsageScope.scope(for: second, layout: layout, home: root.appendingPathComponent("home")))
        XCTAssertNotEqual(mainScope.scopeID, secondScope.scopeID)
        XCTAssertNotEqual(mainScope.cacheDirectory.path, secondScope.cacheDirectory.path)

        // Ownership distinguishes default vs isolated main processes and excludes Electron --type= helpers.
        let defaultMainProc = RunningProcess(pid: 101, executablePath: "/Applications/Claude.app/Contents/MacOS/Claude", arguments: ["Claude"], startTime: 1)
        let isolatedMainProc = RunningProcess(pid: 102, executablePath: "/Applications/Claude.app/Contents/MacOS/Claude", arguments: ["Claude", "--user-data-dir=" + secondUserData.path], startTime: 2)
        let isolatedRenderer = RunningProcess(pid: 103, executablePath: "/Applications/Claude.app/Contents/MacOS/Claude", arguments: ["Claude", "--type=renderer", "--user-data-dir=" + secondUserData.path], startTime: 3)
        let all = [defaultMainProc, isolatedMainProc, isolatedRenderer]
        XCTAssertEqual(ClaudeDesktopProvider.owners(userData: nil, defaultFolder: provider.defaultDataFolder, among: all).map(\.pid), [101])
        XCTAssertEqual(ClaudeDesktopProvider.owners(userData: secondUserData, defaultFolder: provider.defaultDataFolder, among: all).map(\.pid), [102])
    }

    // MARK: AS-012 Free account support and authentication vs usage separation

    func testClaudeFreeAccountAuthenticatesLinksAndPresentsWithoutFabricatedNumbers() throws {
        let accountJSON = #"{"uuid":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","email_address":"freeuser@example.com"}"#
        let orgsJSON = #"[{"uuid":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","analytics_subscription_plan":"claude_free","billing_type":"none","capabilities":["chat"]}]"#
        let usageJSON = #"{"five_hour":null,"seven_day":null,"seven_day_opus":null,"seven_day_sonnet":null,"limits":[],"member_dashboard_available":false}"#

        let reading = ClaudeWebUsage.parse(["account": doc(accountJSON), "organizations": doc(orgsJSON), "usage": doc(usageJSON)], now: now)
        guard case let .authenticatedNoUsage(who, plan, reason, _) = reading else {
            return XCTFail("authenticated Free account must not be rejected as unusable; got \(reading)")
        }
        XCTAssertEqual(who.label, "f•••@example.com")
        XCTAssertEqual(plan, "free")
        XCTAssertEqual(reason, .usageDetailsUnavailable)

        // Linking succeeds even though quota percentages are unavailable.
        let profileID = UUID()
        let connection = WebUsageConnection(service: .claude, account: who, profiles: [profileID], linkedAt: now)
        let outcome = WebUsageAttribution.outcome(reading, connection: connection, profileID: profileID, now: now)
        guard case let .measurement(m) = outcome else { return XCTFail("expected metadata-only measurement, got \(outcome)") }
        XCTAssertTrue(m.limits.isEmpty, "Free account without quotas must never fabricate 0% or 100% windows")
        XCTAssertEqual(m.plan, "free")
        XCTAssertEqual(m.accountFingerprint, who.digest)
        XCTAssertEqual(m.accountLabel, "f•••@example.com")
        XCTAssertEqual(m.attribution, .webDashboard(.claude))

        // Presentation shows "Free · Usage details unavailable" in EN and localized variants in RU/UZ-Latn without numbers.
        var snap = UsageSnapshot(subject: UsageSubject(provider: .claudeDesktop, profileID: profileID), source: .claudeStatusLine, availability: .available)
        snap.measurement = m; snap.lastSuccess = now
        XCTAssertFalse(snap.hasDisplayableMeasurement)
        XCTAssertTrue(snap.hasDisplayableMetadata)

        for language in [AppLanguage.english, .russian, .uzbek] {
            L10n.setSessionLanguage(language)
            let presented = try XCTUnwrap(UsagePresentation.model(for: snap, now: now))
            XCTAssertEqual(presented.plan, "Free")
            XCTAssertTrue(presented.groups.isEmpty)
            XCTAssertEqual(presented.tone, .normal)
            XCTAssertEqual(presented.sourceLabel, "claude.ai")
            XCTAssertFalse(presented.shortMessage?.contains("%") ?? false, "must never fabricate 0% or 100%")
            XCTAssertFalse(presented.shortMessage?.hasPrefix("usage.") ?? true, "missing localization in \(language)")
            if language == .english {
                XCTAssertEqual(presented.shortMessage, "Free · Usage details unavailable")
            }
        }
        L10n.setSessionLanguage(.english)

        // Diagnostics remain secret-free.
        XCTAssertFalse(UsagePresentation.diagnosticLines(snap, now: now).joined(separator: "\n").contains("@"))
    }

    func testClaudeFreeUpgradeToProAndDowngradeAreDetectedAutomaticallyWithoutRecreatingConnection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as012-upgrade-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = StorageLayout(root: root)
        let store = WebUsageLinkStore(layout: layout)
        let fake = FakeWebFetcher()
        let hub = WebUsageHub(fetcher: fake)
        let provider = ClaudeUsageProvider(web: hub, links: store)

        let profileID = UUID()
        let storeID = UUID()
        let accountJSON = #"{"uuid":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","email_address":"freeuser@example.com"}"#
        let freeOrgs = #"[{"uuid":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","analytics_subscription_plan":"claude_free","billing_type":"none","capabilities":["chat"]}]"#
        let freeUsage = #"{"five_hour":null,"seven_day":null,"limits":[],"member_dashboard_available":false}"#
        let proOrgs = #"[{"uuid":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","analytics_subscription_plan":"claude_pro","billing_type":"stripe_subscription","capabilities":["chat","claude_pro"]}]"#
        let proUsage = #"{"five_hour":{"utilization":20,"resets_at":"2026-12-06T16:00:00Z"},"seven_day":{"utilization":35,"resets_at":"2026-12-10T06:00:00Z"}}"#

        guard case let .authenticatedNoUsage(who, _, _, _) = ClaudeWebUsage.parse(["account": doc(accountJSON), "organizations": doc(freeOrgs), "usage": doc(freeUsage)], now: now) else {
            return XCTFail("expected Free auth")
        }
        let conn = WebUsageConnection(id: storeID, service: .claude, dataStoreID: storeID, account: who, profiles: [profileID], linkedAt: now)
        try store.saveConnection(conn)

        let scope = ClaudeUsageScope(scopeID: profileID.uuidString.lowercased(), sessionClass: .desktop,
                                     configDirectory: root.appendingPathComponent("c"), cacheDirectory: root.appendingPathComponent("cache"))
        let target = UsageTarget(subject: UsageSubject(provider: .claudeDesktop, profileID: profileID), location: .claude(scope), webConnectionID: conn.id)

        // Step 1: Free account returns metadata-only measurement with zero failure backoff.
        let freeDocs = WebUsageFetchResult.documents(["account": doc(accountJSON), "organizations": doc(freeOrgs), "usage": doc(freeUsage)])
        await MainActor.run { fake.sessionResults[conn.storeKey] = freeDocs }
        guard case let .measurement(mFree) = await provider.read(target, now: now) else { return XCTFail("expected Free measurement") }
        XCTAssertEqual(mFree.plan, "free")
        XCTAssertTrue(mFree.limits.isEmpty)

        // Step 2: Same connection, user upgrades to Pro; next regular poll (after 5m refreshInterval, no failure backoff) detects Pro automatically!
        let proDocs = WebUsageFetchResult.documents(["account": doc(accountJSON), "organizations": doc(proOrgs), "usage": doc(proUsage)])
        await MainActor.run { fake.sessionResults[conn.storeKey] = proDocs }
        guard case let .measurement(mPro) = await provider.read(target, now: now.addingTimeInterval(WebUsageService.claude.refreshInterval + 5)) else {
            return XCTFail("upgraded Pro limits must appear automatically without recreating the connection")
        }
        XCTAssertEqual(mPro.plan, "pro")
        XCTAssertEqual(mPro.windows.map(\.remainingPercent), [80, 65])

        // Step 3: Downgrade back to Free replaces Pro numbers cleanly instead of keeping stale Pro quotas.
        await MainActor.run { fake.sessionResults[conn.storeKey] = freeDocs }
        guard case let .measurement(mBackToFree) = await provider.read(target, now: now.addingTimeInterval(WebUsageService.claude.refreshInterval * 2 + 10)) else {
            return XCTFail("downgrade back to Free must return clean metadata-only measurement")
        }
        XCTAssertEqual(mBackToFree.plan, "free")
        XCTAssertTrue(mBackToFree.limits.isEmpty)
    }

    func testClaudeProAndFreeAccountsStayIsolatedAndLocalCLIWinsOverEmptyFreeDashboard() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("as012-iso-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let layout = StorageLayout(root: root)
        let store = WebUsageLinkStore(layout: layout)
        let fake = FakeWebFetcher()
        let hub = WebUsageHub(fetcher: fake)
        let provider = ClaudeUsageProvider(web: hub, links: store)

        let proProfile = UUID(), freeProfile = UUID()
        let proStore = WebUsageService.claude.dataStoreIdentifier
        let freeStore = UUID()
        let proAccount = #"{"uuid":"11111111-1111-4111-8111-111111111111","email_address":"pro@example.com"}"#
        let proOrgs = #"[{"uuid":"11111111-1111-4111-8111-111111111112","analytics_subscription_plan":"claude_pro","capabilities":["chat","claude_pro"]}]"#
        let proUsage = #"{"five_hour":{"utilization":0,"resets_at":null},"seven_day":{"utilization":85,"resets_at":"2026-12-10T06:00:00Z"}}"#

        let freeAccount = #"{"uuid":"22222222-2222-4222-8222-222222222222","email_address":"free@example.com"}"#
        let freeOrgs = #"[{"uuid":"22222222-2222-4222-8222-222222222223","analytics_subscription_plan":"claude_free","billing_type":"none","capabilities":["chat"]}]"#
        let freeUsage = #"{"five_hour":null,"seven_day":null,"limits":[]}"#

        guard case let .measurement(whoPro, _) = ClaudeWebUsage.parse(["account": doc(proAccount), "organizations": doc(proOrgs), "usage": doc(proUsage)], now: now),
              case let .authenticatedNoUsage(whoFree, _, _, _) = ClaudeWebUsage.parse(["account": doc(freeAccount), "organizations": doc(freeOrgs), "usage": doc(freeUsage)], now: now) else {
            return XCTFail()
        }
        let connPro = WebUsageConnection(id: proStore, service: .claude, dataStoreID: proStore, account: whoPro, profiles: [proProfile], linkedAt: now)
        let connFree = WebUsageConnection(id: freeStore, service: .claude, dataStoreID: freeStore, account: whoFree, profiles: [freeProfile], linkedAt: now)
        try store.saveConnection(connPro)
        try store.saveConnection(connFree)

        let proDocs = WebUsageFetchResult.documents(["account": doc(proAccount), "organizations": doc(proOrgs), "usage": doc(proUsage)])
        let freeDocs = WebUsageFetchResult.documents(["account": doc(freeAccount), "organizations": doc(freeOrgs), "usage": doc(freeUsage)])
        await MainActor.run {
            fake.sessionResults[connPro.storeKey] = proDocs
            fake.sessionResults[connFree.storeKey] = freeDocs
        }

        let scope1 = ClaudeUsageScope(scopeID: "default", sessionClass: .desktop, configDirectory: root.appendingPathComponent("c1"), cacheDirectory: root.appendingPathComponent("k1"))
        let scope2 = ClaudeUsageScope(scopeID: freeProfile.uuidString.lowercased(), sessionClass: .desktop, configDirectory: root.appendingPathComponent("c2"), cacheDirectory: root.appendingPathComponent("k2"))
        let targetPro = UsageTarget(subject: UsageSubject(provider: .claudeDesktop, profileID: proProfile), location: .claude(scope1), webConnectionID: connPro.id)
        let targetFree = UsageTarget(subject: UsageSubject(provider: .claudeDesktop, profileID: freeProfile), location: .claude(scope2), webConnectionID: connFree.id)

        guard case let .measurement(mPro) = await provider.read(targetPro, now: now),
              case let .measurement(mFree) = await provider.read(targetFree, now: now) else { return XCTFail() }
        XCTAssertEqual(mPro.plan, "pro")
        XCTAssertEqual(mPro.windows.map(\.remainingPercent), [100, 15])
        XCTAssertEqual(mFree.plan, "free")
        XCTAssertTrue(mFree.limits.isEmpty)

        // Cross-account guard: if the Free store returns the Pro account, attribution rejects it.
        let mismatchReading = ClaudeWebUsage.parse(["account": doc(proAccount), "organizations": doc(freeOrgs), "usage": doc(freeUsage)], now: now)
        guard case let .failure(mismatch) = WebUsageAttribution.outcome(mismatchReading, connection: connFree, profileID: freeProfile, now: now) else {
            return XCTFail("wrong account digest must be rejected even when usage is empty")
        }
        XCTAssertEqual(mismatch.availability, .unverified(.accountNotAttributable))

        // Local CLI statusLine measurement with windows must beat a newer empty-window Free dashboard reading.
        let win = QuotaWindow(id: "five_hour", durationMinutes: 300, usedPercent: 30, resetsAt: nil, measuredAt: now)!
        let localWithWindows = UsageReadOutcome.measurement(UsageMeasurement(limits: [QuotaLimit(id: "claude", name: nil, windows: [win])], measuredAt: now, staleAfter: 900))
        let newerEmptyDashboard = UsageReadOutcome.measurement(UsageMeasurement(limits: [], plan: "free", measuredAt: now.addingTimeInterval(60), staleAfter: 900, attribution: .webDashboard(.claude)))
        XCTAssertEqual(ClaudeUsageProvider.combine(local: localWithWindows, dashboard: newerEmptyDashboard), localWithWindows)
    }

    func testClaudePartialUsageAndStructuredLimitsArrayFallback() {
        let accountJSON = #"{"uuid":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa","email_address":"partial@example.com"}"#
        let orgsJSON = #"[{"uuid":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","analytics_subscription_plan":"claude_free","capabilities":["chat"]}]"#
        // Partial usage: only `five_hour` present -> display actual window without fabricating `seven_day`.
        let partialUsage = #"{"five_hour":{"utilization":42,"resets_at":"2026-12-06T16:00:00Z"},"seven_day":null}"#
        guard case let .measurement(_, mPartial) = ClaudeWebUsage.parse(["account": doc(accountJSON), "organizations": doc(orgsJSON), "usage": doc(partialUsage)], now: now) else {
            return XCTFail("partial usage must be displayed")
        }
        XCTAssertEqual(mPartial.plan, "free")
        XCTAssertEqual(mPartial.windows.map(\.id), ["five_hour"])
        XCTAssertEqual(mPartial.windows.map(\.remainingPercent), [58])

        // Structured `limits` array fallback when keyed fields are null.
        let arrayUsage = #"{"five_hour":null,"seven_day":null,"limits":[{"kind":"session","percent":25,"resets_at":"2026-12-06T16:00:00Z"}]}"#
        guard case let .measurement(_, mArray) = ClaudeWebUsage.parse(["account": doc(accountJSON), "organizations": doc(orgsJSON), "usage": doc(arrayUsage)], now: now) else {
            return XCTFail("structured limits fallback must parse valid percent")
        }
        XCTAssertEqual(mArray.windows.map(\.id), ["five_hour"])
        XCTAssertEqual(mArray.windows.map(\.remainingPercent), [75])

        // Free org where `/usage` returns 404 still authenticates as Free with usageDetailsUnavailable.
        guard case let .authenticatedNoUsage(who, plan, reason, _) = ClaudeWebUsage.parse(["account": doc(accountJSON), "organizations": doc(orgsJSON), "usage": doc("", 404)], now: now) else {
            return XCTFail("Free 404 usage must still authenticate")
        }
        XCTAssertEqual(who.label, "p•••@example.com")
        XCTAssertEqual(plan, "free")
        XCTAssertEqual(reason, .usageDetailsUnavailable)
    }

    func testCursorFreeAccountWithoutQuotasAuthenticatesLinksAndPresentsCleanly() throws {
        let freeSummary = #"{"membershipType":"free","individualUsage":{}}"#
        let freeSand = #"{"isUnified":true,"cursorPlanName":"Free","includedLimitZero":true,"hasNonZeroIncludedLimit":false}"#
        for docs in [["account": doc(me), "usage": doc(freeSummary)],
                     ["account": doc(me), "usage": doc(freeSummary), "sand": doc(freeSand)]] {
            guard case let .authenticatedNoUsage(who, plan, reason, _) = CursorWebUsage.parse(docs, now: now) else {
                return XCTFail("Cursor Free without quotas must authenticate cleanly")
            }
            XCTAssertEqual(who.label, "o•••@example.com")
            XCTAssertEqual(plan?.lowercased(), "free")
            XCTAssertEqual(reason, .usageDetailsUnavailable)
            let profileID = UUID()
            let conn = WebUsageConnection(service: .cursor, account: who, profiles: [profileID], linkedAt: now)
            guard case let .measurement(m) = WebUsageAttribution.outcome(.authenticatedNoUsage(who, plan: plan, reason: reason, note: "free"), connection: conn, profileID: profileID, now: now) else {
                return XCTFail()
            }
            var snap = UsageSnapshot(subject: UsageSubject(provider: .cursor, profileID: profileID), source: .cursorWeb, availability: .available)
            snap.measurement = m; snap.lastSuccess = now
            let presented = try XCTUnwrap(UsagePresentation.model(for: snap, now: now))
            XCTAssertEqual(presented.plan, "Free")
            XCTAssertEqual(presented.shortMessage, "Free · Usage details unavailable")
            XCTAssertEqual(presented.sourceLabel, "cursor.com")
            XCTAssertTrue(presented.groups.isEmpty)
            XCTAssertEqual(presented.tone, .normal)
        }
    }

    func testSignInNoticeClearsAfterLeavingLoginPage() {
        XCTAssertFalse(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://claude.ai/login")))
        XCTAssertFalse(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://claude.ai/")))
        XCTAssertFalse(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://accounts.google.com/o/oauth2/auth")))
        XCTAssertFalse(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://evil.example/upgrade")))
        XCTAssertTrue(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://claude.ai/upgrade")))
        XCTAssertTrue(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://claude.ai/settings/usage")))
        XCTAssertTrue(WebUsageService.claude.shouldClearSignInNotice(afterFinishing: URL(string: "https://claude.ai/new")))
        XCTAssertTrue(WebUsageService.cursor.shouldClearSignInNotice(afterFinishing: URL(string: "https://cursor.com/dashboard?tab=usage")))
        XCTAssertFalse(WebUsageService.cursor.shouldClearSignInNotice(afterFinishing: URL(string: "https://cursor.com/sign-in")))
    }
}
