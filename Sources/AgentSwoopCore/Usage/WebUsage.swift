import Foundation
import Darwin
import CryptoKit
import CodexSwoopCore

// Usage read from a provider's own account dashboard (AS-009, Experimental).
//
// The owner signs in on the provider's official sign-in page inside a dedicated, AgentSwoop-only WebKit
// session (`WebUsageSessionController`). The session's cookies stay inside WebKit's own storage: AgentSwoop
// never reads, exports or copies them, never builds an authorization header, never imports a browser profile
// and never reads the desktop applications' state or secure-storage items. Data is requested by the dashboard origin
// itself (a same-origin `fetch` inside that session), exactly as the dashboard does, read-only, at a
// conservative cadence. The endpoints are undocumented internal dashboard interfaces: replies are parsed
// defensively, unknown fields are ignored and nothing is invented. Numbers are attached only to profiles the
// owner linked explicitly, and only while the signed-in account is the one that was linked.

public enum WebUsageService: String, CaseIterable, Codable, Sendable {
    case cursor, claude

    /// The official page the owner signs in on and sees in the connection window.
    public var startURL: URL {
        switch self {
        case .cursor: URL(string: "https://cursor.com/dashboard?tab=usage")!
        case .claude: URL(string: "https://claude.ai/settings/usage")!
        }
    }

    /// The only origin data is ever requested from.
    public var dataHost: String {
        switch self { case .cursor: "cursor.com"; case .claude: "claude.ai" }
    }

    /// A tiny same-origin document loaded before the dashboard's own data requests run.
    public var anchorURL: URL { URL(string: "https://\(dataHost)/robots.txt")! }

    /// Hosts the connection window may navigate to (official sign-in and identity providers only).
    /// Note: Google OAuth (`accounts.google.com`) is handled explicitly by `signInNavigationDecision(for:)`
    /// because Google blocks OAuth in embedded web views (`WKWebView`).
    public var signInHosts: Set<String> {
        switch self {
        case .cursor:
            ["cursor.com", "www.cursor.com", "authenticator.cursor.sh", "authenticate.cursor.sh", "api.workos.com",
             "github.com", "login.microsoftonline.com", "appleid.apple.com"]
        case .claude:
            ["claude.ai", "www.claude.ai", "appleid.apple.com"]
        }
    }

    /// Suffixes of the provider's own service domains (sign-in sub-domains).
    public var signInSuffixes: [String] {
        switch self { case .cursor: [".cursor.com", ".cursor.sh"]; case .claude: [".claude.ai"] }
    }

    /// True when the URL is a Google OAuth endpoint or Google's embedded-browser rejection URL.
    public static func isEmbeddedGoogleOAuth(_ url: URL?) -> Bool {
        guard let url else { return false }
        if let host = url.host?.lowercased(), host == "accounts.google.com" || host.hasSuffix(".accounts.google.com") {
            return true
        }
        return url.absoluteString.lowercased().contains("disallowed_useragent")
    }

    /// Classifies a top-level navigation in the connection window so Google embedded OAuth attempts can be
    /// stopped cleanly with actionable email sign-in guidance instead of stranding the owner on a Google error page.
    public func signInNavigationDecision(for url: URL?) -> WebSignInNavigationDecision {
        if url?.absoluteString == "about:blank" { return .allow }
        guard let url, url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), url.user == nil else {
            return .disallowedHost
        }
        if Self.isEmbeddedGoogleOAuth(url) { return .blockedEmbeddedGoogleOAuth }
        if signInHosts.contains(host) || signInSuffixes.contains(where: { host.hasSuffix($0) }) { return .allow }
        return .disallowedHost
    }

    /// Only HTTPS, only the listed hosts. Applied to every top-level navigation in the connection window.
    public func allowsSignInNavigation(to url: URL?) -> Bool {
        signInNavigationDecision(for: url) == .allow
    }

    /// The background session may only ever load the data origin.
    public func allowsBackgroundNavigation(to url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme?.lowercased() == "https" && url.host?.lowercased() == dataHost && url.user == nil
    }

    /// True when a finished top-level navigation shows the user has moved past the plain login page
    /// onto a verification or authenticated page on the provider's own origin, so an earlier Google OAuth
    /// warning is obsolete and should be cleared automatically.
    public func shouldClearSignInNotice(afterFinishing url: URL?) -> Bool {
        guard let url, url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), url.user == nil,
              !Self.isEmbeddedGoogleOAuth(url) else { return false }
        guard host == dataHost || host == "www.\(dataHost)" else { return false }
        let path = url.path.lowercased()
        if path.isEmpty || path == "/" || path == "/login" || path == "/signin" || path == "/sign-in" { return false }
        return true
    }

    /// Minimum time between two reads of this service, shared by every linked profile.
    public var refreshInterval: TimeInterval {
        switch self { case .cursor: 600; case .claude: 300 }
    }

    /// Measurements older than this are stale.
    public var staleAfter: TimeInterval {
        switch self { case .cursor: 1_800; case .claude: 900 }
    }

    /// Display name of the source ("cursor.com", "claude.ai").
    public var sourceName: String { dataHost }

    /// Fixed per-service identifier of the dedicated WebKit data store (not the default store, not shared with
    /// Safari or any other application).
    public var dataStoreIdentifier: UUID {
        switch self {
        case .cursor: UUID(uuidString: "5A7E0C11-0A6E-4C55-9C0E-000000000C01")!
        case .claude: UUID(uuidString: "5A7E0C11-0A6E-4C55-9C0E-000000000C02")!
        }
    }

    /// Profiles of these providers may be linked to this service.
    public var linkableProviders: Set<ProviderID> {
        switch self { case .cursor: [.cursor]; case .claude: [.claudeDesktop, .claudeCode] }
    }
}

/// Decision for a top-level navigation inside the Connect sign-in window.
public enum WebSignInNavigationDecision: Equatable, Sendable {
    case allow
    /// Google OAuth rejects embedded user agents (`WKWebView`, `disallowed_useragent`).
    case blockedEmbeddedGoogleOAuth
    case disallowedHost
}

/// Pure, localized guidance shown in the Connect sign-in window (unit-tested in EN, RU, UZ-Latn).
public enum WebSignInGuidance {
    public static func introText(for service: WebUsageService) -> String {
        switch service {
        case .claude: L10n.text("web.connect.intro.claude")
        case .cursor: L10n.text("web.connect.intro", service.sourceName)
        }
    }

    public static func googleBlockedMessage(for service: WebUsageService) -> String {
        switch service {
        case .claude: L10n.text("web.connect.googleBlocked.claude")
        case .cursor: L10n.text("web.connect.googleBlocked")
        }
    }

    public static func signedOutMessage(for service: WebUsageService) -> String {
        switch service {
        case .claude: L10n.text("web.connect.signedOut.claude")
        case .cursor: L10n.text("web.connect.signedOut")
        }
    }

    public static func externalBlockedMessage(for service: WebUsageService) -> String {
        L10n.text("web.connect.externalBlocked", service.sourceName)
    }

    public static func navigationFailedMessage(for service: WebUsageService, url: URL?, detail: String) -> String {
        if WebUsageService.isEmbeddedGoogleOAuth(url) || detail.lowercased().contains("disallowed_useragent") {
            return googleBlockedMessage(for: service)
        }
        return L10n.text("web.connect.navFailed", UsageSanitizer.diagnostic(detail))
    }
}

/// What one same-origin request returned. Bodies are bounded before they reach Swift.
public struct WebDocument: Equatable, Sendable {
    public let status: Int
    public let body: Data
    public init(status: Int, body: Data) { self.status = status; self.body = body }
}

public enum WebUsageFetchResult: Equatable, Sendable {
    /// Documents by logical name (`account`, `usage`, …).
    case documents([String: WebDocument])
    /// The page could not be loaded or the script failed (network, challenge page, timeout).
    case failed(String)
}

/// Identifies one persistent dedicated WebKit session (`service` + `WKWebsiteDataStore` identifier).
public struct WebUsageStoreKey: Hashable, Codable, Sendable {
    public let service: WebUsageService
    public let dataStoreID: UUID
    public init(service: WebUsageService, dataStoreID: UUID) {
        self.service = service; self.dataStoreID = dataStoreID
    }
}

/// Performs the same-origin reads inside a specific dedicated session. Implemented with WebKit by the app.
public protocol WebUsageFetching: Sendable {
    @MainActor func fetch(_ service: WebUsageService, dataStoreID: UUID) async -> WebUsageFetchResult
}

/// The account a dashboard reports, reduced to what attribution needs.
public struct WebUsageAccount: Equatable, Sendable {
    /// SHA-256 of the provider's stable account identifier. The raw identifier is never stored.
    public let digest: String
    /// Masked e-mail address ("a•••@example.com") so the owner can recognise the account. Nil if none reported.
    public let label: String?
}

public enum WebUsageReading: Equatable, Sendable {
    /// Authenticated, verified account identity, and usable usage measurement (windows and/or balances).
    case measurement(WebUsageAccount, UsageMeasurement)
    /// Authenticated and account identity verified, with optional detected subscription plan,
    /// but no numerical quota data is available from the dashboard (for example a Free plan or
    /// an account whose usage endpoint returned no personal quota fields).
    case authenticatedNoUsage(WebUsageAccount, plan: String?, reason: UsageUnavailableReason, note: String)
    case signedOut
    case rateLimited(retryAfter: TimeInterval?)
    /// Could not verify authentication/account identity (for example non-JSON / challenge page on account endpoint).
    case unusable(String)
    case failed(String)
}

// MARK: Parsing helpers

enum WebJSON {
    static let maximumBytes = 262_144

    static func object(_ document: WebDocument?) -> [String: Any]? {
        guard let document, (200...299).contains(document.status), !document.body.isEmpty, document.body.count <= maximumBytes else { return nil }
        return (try? JSONSerialization.jsonObject(with: document.body)) as? [String: Any]
    }

    static func array(_ document: WebDocument?) -> [[String: Any]]? {
        guard let document, (200...299).contains(document.status), document.body.count <= maximumBytes else { return nil }
        return (try? JSONSerialization.jsonObject(with: document.body)) as? [[String: Any]]
    }

    static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// "alex@example.com" → "a•••@example.com". Anything that is not a plain address yields nil.
    static func maskedEmail(_ raw: Any?) -> String? {
        guard let email = UsageSanitizer.displayText(raw, limit: 120), email.filter({ $0 == "@" }).count == 1,
              let at = email.firstIndex(of: "@"), at != email.startIndex else { return nil }
        let domain = email[email.index(after: at)...]
        guard domain.contains("."), !domain.contains(where: \.isWhitespace) else { return nil }
        return String(email[email.startIndex]) + "•••@" + domain
    }

    /// ISO 8601 (with or without fractional seconds), epoch seconds or epoch milliseconds (number or string).
    static func date(_ raw: Any?) -> Date? {
        if let number = UsageSanitizer.number(raw) { return epoch(number) }
        guard let text = raw as? String, !text.isEmpty, text.count <= 40 else { return nil }
        if let number = Double(text) { return epoch(number) }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return plausible(date) }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text).flatMap(plausible)
    }

    private static func epoch(_ number: Double) -> Date? {
        let seconds = number > 100_000_000_000 ? number / 1000 : number
        return UsageSanitizer.isPlausible(epoch: seconds) ? Date(timeIntervalSince1970: seconds) : nil
    }

    private static func plausible(_ date: Date) -> Date? { UsageSanitizer.isPlausible(epoch: date.timeIntervalSince1970) ? date : nil }

    /// A percentage the provider reported directly (0...100). Anything else is rejected, never rescaled.
    static func percent(_ raw: Any?) -> Double? {
        guard let value = UsageSanitizer.number(raw), value >= 0, value <= 100 else { return nil }
        return value
    }

    static func cents(_ raw: Any?) -> Double? {
        guard let value = UsageSanitizer.number(raw), value >= 0, value < 1e11 else { return nil }
        return value
    }

    /// Accepts numeric cents or a non-negative integer/decimal string (protobuf JSON serializes int64 cents as strings).
    static func centsOrNumericString(_ raw: Any?) -> Double? {
        if let value = cents(raw) { return value }
        guard let text = raw as? String, !text.isEmpty, text.count <= 20,
              let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              value.isFinite, value >= 0, value < 1e11 else { return nil }
        return value
    }

    static func dollars(_ cents: Double) -> String { String(format: "$%.2f", cents / 100) }
}

// MARK: Cursor (`/api/auth/me`, `/api/usage-summary`, `/api/dashboard/get-sand-usage-status`, `/api/dashboard/v2/usage-status`)

/// Parses Cursor's dashboard usage across both current unified weekly subscriptions (The X Subscription) and
/// legacy monthly plans. Schema choice is determined from actual response evidence (`sand.isUnified`,
/// `v2usage.weeklyIncludedUsage`), never merely from a plan name. Team pools are never substituted for personal
/// usage, obsolete monthly pools are suppressed once an account uses a unified weekly pool, and ambiguous or
/// malformed responses return `.unusable` instead of invented 100% balances.
public enum CursorWebUsage {
    public static func parse(_ documents: [String: WebDocument], now: Date) -> WebUsageReading {
        let me = documents["account"], summaryDocument = documents["usage"]
        let sandDocument = documents["sand"], v2Document = documents["v2usage"]
        // Cursor answers an expired session with 204 (empty) or 401/403 on /api/auth/me.
        if let status = me?.status, status == 401 || status == 403 || status == 204 || (status == 200 && me?.body.isEmpty == true) {
            return .signedOut
        }
        if me?.status == 429 { return .rateLimited(retryAfter: nil) }
        for document in [summaryDocument, sandDocument, v2Document] {
            if document?.status == 401 || document?.status == 403 { return .signedOut }
            if document?.status == 429 { return .rateLimited(retryAfter: nil) }
        }
        guard let account = WebJSON.object(me) else { return .unusable("the account reply is not JSON") }
        guard let identifier = (account["sub"] as? String) ?? (UsageSanitizer.number(account["id"]).map { String(Int($0)) }) ?? (account["id"] as? String),
              !identifier.isEmpty, identifier.count <= 200 else { return .signedOut }
        let who = WebUsageAccount(digest: WebJSON.digest("cursor|" + identifier), label: WebJSON.maskedEmail(account["email"]))

        let summary = WebJSON.object(summaryDocument)
        let sand = WebJSON.object(sandDocument)
        let v2usage = WebJSON.object(v2Document)
        let detectedPlan = UsageSanitizer.displayText(sand?["cursorPlanName"], limit: 30)
            ?? UsageSanitizer.displayText(summary?["membershipType"], limit: 30)
        let isFreeTier = detectedPlan.map { ["free", "hobby"].contains($0.lowercased()) } ?? false
        guard summary != nil || sand != nil || v2usage != nil else {
            return .authenticatedNoUsage(who, plan: nil, reason: .invalidResponse, note: "the usage summary is missing or not JSON")
        }

        // Reject malformed 2xx payloads on the weekly endpoints instead of silently falling back to stale monthly zeros.
        let sandMalformed = isMalformed2xx(sandDocument, parsed: sand)
        let v2Malformed = isMalformed2xx(v2Document, parsed: v2usage)
        if let rawUnified = sand?["isUnified"], !(rawUnified is Bool) {
            return .authenticatedNoUsage(who, plan: detectedPlan, reason: .invalidResponse, note: "the subscription schema flag is malformed")
        }

        let sandIsUnified = (sand?["isUnified"] as? Bool) == true
        let sandExplicitlyLegacy = (sand?["isUnified"] as? Bool) == false
        let v2Available = (v2usage?["availability"] as? String)?.lowercased() == "available"
        let v2Weekly = v2Available ? (v2usage?["weeklyIncludedUsage"] as? [String: Any]) : nil
        let v2WeeklyStatus = v2Available ? ((v2usage?["weeklyIncludedStatus"] as? [String: Any])?["status"] as? String)?.lowercased() : nil
        let hasV2WeeklyEvidence = v2Weekly != nil || v2WeeklyStatus != nil
        let membershipLower = (summary?["membershipType"] as? String)?.lowercased()
        let summaryUnifiedPrefix = membershipLower?.hasPrefix("unified_") == true

        if sandIsUnified || hasV2WeeklyEvidence || summaryUnifiedPrefix {
            guard let measurement = unifiedMeasurement(summary: summary, sand: sand, v2usage: v2usage, now: now) else {
                let sandZeroLimit = (sand?["includedLimitZero"] as? Bool) == true || (sand?["hasNonZeroIncludedLimit"] as? Bool) == false
                let reason: UsageUnavailableReason = (isFreeTier && sandZeroLimit && !sandMalformed && !v2Malformed)
                    ? .usageDetailsUnavailable : .invalidResponse
                return .authenticatedNoUsage(who, plan: detectedPlan, reason: reason, note: "unified weekly usage data is missing or invalid")
            }
            return .measurement(who, measurement)
        }

        if sandMalformed || v2Malformed {
            return .authenticatedNoUsage(who, plan: detectedPlan, reason: .invalidResponse, note: "the weekly usage response is malformed")
        }

        guard let summary else {
            return .authenticatedNoUsage(who, plan: detectedPlan, reason: .invalidResponse, note: "the usage summary is missing or not JSON")
        }

        // If weekly endpoints were absent/failed and `/api/usage-summary` reports a modern X Subscription tier
        // with all-zero legacy monthly fields, withhold instead of displaying bogus 100% remaining monthly bars.
        if !sandExplicitlyLegacy, sand == nil, v2usage == nil,
           let membershipLower, ["plus", "premium", "super"].contains(membershipLower),
           looksLikeUnusedLegacyPlaceholder(summary) {
            return .authenticatedNoUsage(who, plan: detectedPlan, reason: .invalidResponse, note: "weekly subscription status is unavailable")
        }

        guard let measurement = legacyMeasurement(summary: summary, sand: sand, now: now) else {
            let reason: UsageUnavailableReason = isFreeTier ? .usageDetailsUnavailable : .invalidResponse
            return .authenticatedNoUsage(who, plan: detectedPlan, reason: reason, note: "the usage summary has no personal usage fields")
        }
        return .measurement(who, measurement)
    }

    private static func isMalformed2xx(_ document: WebDocument?, parsed: [String: Any]?) -> Bool {
        guard let document, (200...299).contains(document.status), !document.body.isEmpty else { return false }
        return parsed == nil
    }

    private static func looksLikeUnusedLegacyPlaceholder(_ summary: [String: Any]) -> Bool {
        guard let individual = summary["individualUsage"] as? [String: Any],
              let plan = individual["plan"] as? [String: Any] else { return false }
        let used = WebJSON.cents(plan["used"]) ?? 0
        let total = WebJSON.percent(plan["totalPercentUsed"]) ?? 0
        let auto = WebJSON.percent(plan["autoPercentUsed"]) ?? 0
        let api = WebJSON.percent(plan["apiPercentUsed"]) ?? 0
        return used == 0 && total == 0 && auto == 0 && api == 0
    }

    static func unifiedMeasurement(summary: [String: Any]?, sand: [String: Any]?, v2usage: [String: Any]?, now: Date) -> UsageMeasurement? {
        let v2Available = (v2usage?["availability"] as? String)?.lowercased() == "available"
        let v2Weekly = v2Available ? (v2usage?["weeklyIncludedUsage"] as? [String: Any]) : nil
        let v2WeeklyStatus = v2Available ? ((v2usage?["weeklyIncludedStatus"] as? [String: Any])?["status"] as? String)?.lowercased() : nil

        let includedLimitZero = sand?["includedLimitZero"] as? Bool
        let hasNonZeroLimit = sand?["hasNonZeroIncludedLimit"] as? Bool
        let hasSandLimit: Bool? = includedLimitZero.map { !$0 } ?? hasNonZeroLimit
        let trialExpiry = WebJSON.date(sand?["sandTrialExpiresAt"])
        let hasActiveTrial = hasSandLimit != true && (trialExpiry.map { $0 > now } == true)
        let hasV2Budget = v2Weekly.flatMap { WebJSON.cents($0["budgetCents"]) }.map { $0 > 0 } == true
        let hasWeeklyAllowance = hasSandLimit == true || hasActiveTrial || hasV2Budget

        let weeklyUnlimited = v2WeeklyStatus == "unlimited"
            || ((summary?["isUnlimited"] as? Bool) == true && hasSandLimit != true && v2Weekly == nil)

        var limits: [QuotaLimit] = []
        if !weeklyUnlimited, hasWeeklyAllowance {
            let sandPercent = WebJSON.percent(sand?["usagePercent"])
            let v2Percent: Double? = {
                guard let v2Weekly, let budget = WebJSON.cents(v2Weekly["budgetCents"]), budget > 0,
                      let used = WebJSON.cents(v2Weekly["usedCents"]) else { return nil }
                return min(1000, used / budget * 100)
            }()
            guard let usedPercent = sandPercent ?? v2Percent else { return nil }
            let resetsAt = hasActiveTrial ? nil : (WebJSON.date(sand?["nextResetTimestampUtc"]) ?? WebJSON.date(v2Weekly?["resetsAt"]))
            let durationMinutes: Int? = hasActiveTrial ? nil : 10_080
            guard let window = QuotaWindow(id: "weekly_included", durationMinutes: durationMinutes,
                                           usedPercent: usedPercent, resetsAt: resetsAt, measuredAt: now) else { return nil }
            limits.append(QuotaLimit(id: "included", name: nil, windows: [window], detail: L10n.text("usage.cursor.weekly.help")))
        }

        var balances: [UsageBalance] = []
        if weeklyUnlimited && limits.isEmpty {
            balances.append(UsageBalance(text: nil, unlimited: true, label: L10n.text("usage.cursor.included")))
        }
        if let additional = unifiedAdditionalMonthlyBalance(summary: summary, sand: sand, v2usage: v2usage, now: now) {
            balances.append(additional)
        }
        if let prepaid = prepaidCreditBalance(sand: sand) {
            balances.append(prepaid)
        }

        guard !limits.isEmpty || weeklyUnlimited else { return nil }

        let planName = UsageSanitizer.displayText(sand?["cursorPlanName"], limit: 30)
            ?? UsageSanitizer.displayText(summary?["membershipType"], limit: 30)
        return UsageMeasurement(limits: limits, balance: balances.first, extraBalances: Array(balances.dropFirst()),
                                plan: planName, measuredAt: now, staleAfter: WebUsageService.cursor.staleAfter,
                                attribution: .webDashboard(.cursor))
    }

    private static func unifiedAdditionalMonthlyBalance(summary: [String: Any]?, sand: [String: Any]?,
                                                        v2usage: [String: Any]?, now: Date) -> UsageBalance? {
        let label = L10n.text("usage.cursor.additionalMonthly")
        if let v2usage, (v2usage["availability"] as? String)?.lowercased() == "available",
           let monthly = v2usage["monthlyUsage"] as? [String: Any],
           let used = WebJSON.cents(monthly["usedCents"]) {
            let startOK = WebJSON.date(monthly["periodStart"]).map { $0 <= now.addingTimeInterval(300) } ?? true
            let resetOK = WebJSON.date(monthly["resetsAt"]).map { now < $0 } ?? true
            if startOK && resetOK {
                let text = WebJSON.cents(monthly["limitCents"]).flatMap { $0 > 0 ? $0 : nil }
                    .map { L10n.text("usage.cursor.spend.ofLimit", WebJSON.dollars(used), WebJSON.dollars($0)) }
                    ?? WebJSON.dollars(used)
                return UsageBalance(text: text, unlimited: false, label: label)
            }
        }
        if let additional = sand?["additionalUsageLimit"] as? [String: Any],
           let used = WebJSON.centsOrNumericString(additional["spentCents"]) {
            let text = WebJSON.centsOrNumericString(additional["limitCents"]).flatMap { $0 > 0 ? $0 : nil }
                .map { L10n.text("usage.cursor.spend.ofLimit", WebJSON.dollars(used), WebJSON.dollars($0)) }
                ?? WebJSON.dollars(used)
            return UsageBalance(text: text, unlimited: false, label: label)
        }
        if let individual = summary?["individualUsage"] as? [String: Any],
           let onDemand = individual["onDemand"] as? [String: Any],
           (onDemand["enabled"] as? Bool) == true, let used = WebJSON.cents(onDemand["used"]) {
            let text = WebJSON.cents(onDemand["limit"]).flatMap { $0 > 0 ? $0 : nil }
                .map { L10n.text("usage.cursor.spend.ofLimit", WebJSON.dollars(used), WebJSON.dollars($0)) }
                ?? WebJSON.dollars(used)
            return UsageBalance(text: text, unlimited: false, label: label)
        }
        return nil
    }

    private static func prepaidCreditBalance(sand: [String: Any]?) -> UsageBalance? {
        guard let prepaid = WebJSON.centsOrNumericString(sand?["prepaidAvailableCents"]) else { return nil }
        return UsageBalance(text: WebJSON.dollars(prepaid), unlimited: false, label: L10n.text("usage.cursor.creditBalance"))
    }

    static func legacyMeasurement(summary: [String: Any], sand: [String: Any]?, now: Date) -> UsageMeasurement? {
        let start = WebJSON.date(summary["billingCycleStart"])
        let reset = WebJSON.date(summary["billingCycleEnd"])
        let isMonthlyCycle: Bool = {
            guard let start, let reset else { return false }
            let span = reset.timeIntervalSince(start)
            return span >= 27 * 86_400 && span <= 32 * 86_400
        }()
        let cycleWindowID = isMonthlyCycle ? "monthly_cycle" : "billing_cycle"
        let individual = summary["individualUsage"] as? [String: Any]
        let plan = individual?["plan"] as? [String: Any]
        let overall = individual?["overall"] as? [String: Any]
        let unlimited = (summary["isUnlimited"] as? Bool) == true

        func window(_ used: Double?) -> QuotaWindow? {
            used.flatMap { QuotaWindow(id: cycleWindowID, durationMinutes: nil, usedPercent: $0, resetsAt: reset, measuredAt: now) }
        }
        /// Included allowance: used/limit when both are reported, otherwise the server's own percentage.
        func includedPercent(_ pool: [String: Any]?) -> Double? {
            guard let pool, (pool["enabled"] as? Bool) != false else { return nil }
            if let limit = WebJSON.cents(pool["limit"]), limit > 0 {
                if let used = WebJSON.cents(pool["used"]) { return min(1000, used / limit * 100) }
                if let remaining = WebJSON.cents(pool["remaining"]) { return max(0, (limit - remaining) / limit * 100) }
            }
            return WebJSON.percent(pool["totalPercentUsed"])
        }

        var limits: [QuotaLimit] = []
        let includedUsed = includedPercent(plan) ?? includedPercent(overall)
        if !unlimited, let included = window(includedUsed) {
            limits.append(QuotaLimit(id: "included", name: nil, windows: [included], detail: includedDetail(plan ?? overall)))
        }
        if !unlimited, let plan {
            let autoUsed = WebJSON.percent(plan["autoPercentUsed"])
            let apiUsed = WebJSON.percent(plan["apiPercentUsed"])
            let hasBothLegacyPools = autoUsed != nil && apiUsed != nil
            // Keep both independent legacy pools; when only one sub-pool is reported with the exact same
            // value as the aggregate, suppress the duplicate so one aggregate quota is never shown twice.
            if let autoUsed, hasBothLegacyPools || includedUsed == nil || abs(autoUsed - includedUsed!) > 0.001,
               let cursor = window(autoUsed) {
                limits.append(QuotaLimit(id: "cursor_models", name: L10n.text("usage.cursor.pool.cursorModels"), windows: [cursor],
                                         detail: L10n.text("usage.cursor.pool.cursorModels.help")))
            }
            if let apiUsed, hasBothLegacyPools || includedUsed == nil || abs(apiUsed - includedUsed!) > 0.001,
               let other = window(apiUsed) {
                limits.append(QuotaLimit(id: "other_models", name: L10n.text("usage.cursor.pool.otherModels"), windows: [other],
                                         detail: L10n.text("usage.cursor.pool.otherModels.help")))
            }
        }
        // Preserve a legitimate independent non-unified Grok Bot weekly allowance when reported on a legacy plan.
        if let sand, (sand["isUnified"] as? Bool) != true,
           let grok = independentSandLimit(sand, now: now) {
            limits.append(grok)
        }

        var balances: [UsageBalance] = []
        if let onDemand = individual?["onDemand"] as? [String: Any], (onDemand["enabled"] as? Bool) == true, let used = WebJSON.cents(onDemand["used"]) {
            let text = WebJSON.cents(onDemand["limit"]).map { L10n.text("usage.cursor.spend.ofLimit", WebJSON.dollars(used), WebJSON.dollars($0)) }
                ?? WebJSON.dollars(used)
            balances.append(UsageBalance(text: text, unlimited: false, label: L10n.text("usage.cursor.onDemand")))
        }
        if let prepaid = prepaidCreditBalance(sand: sand) {
            balances.append(prepaid)
        }
        let planName = UsageSanitizer.displayText(summary["membershipType"], limit: 30)
        if limits.isEmpty && balances.isEmpty && !unlimited { return nil }
        if unlimited && limits.isEmpty && balances.isEmpty {
            balances.append(UsageBalance(text: nil, unlimited: true, label: L10n.text("usage.cursor.included")))
        }
        return UsageMeasurement(limits: limits, balance: balances.first, extraBalances: Array(balances.dropFirst()),
                                plan: planName, measuredAt: now, staleAfter: WebUsageService.cursor.staleAfter,
                                attribution: .webDashboard(.cursor))
    }

    private static func independentSandLimit(_ sand: [String: Any], now: Date) -> QuotaLimit? {
        let includedLimitZero = sand["includedLimitZero"] as? Bool
        let hasLimit = includedLimitZero.map { !$0 } ?? (sand["hasNonZeroIncludedLimit"] as? Bool)
        let trialExpiry = WebJSON.date(sand["sandTrialExpiresAt"])
        let hasTrial = hasLimit != true && (trialExpiry.map { $0 > now } == true)
        guard hasLimit == true || hasTrial, let used = WebJSON.percent(sand["usagePercent"]) else { return nil }
        let resetsAt = hasTrial ? nil : WebJSON.date(sand["nextResetTimestampUtc"])
        guard let window = QuotaWindow(id: "weekly_included", durationMinutes: hasTrial ? nil : 10_080,
                                       usedPercent: used, resetsAt: resetsAt, measuredAt: now) else { return nil }
        return QuotaLimit(id: "grok_bot", name: L10n.text("usage.cursor.grokBot"), windows: [window])
    }

    private static func includedDetail(_ pool: [String: Any]?) -> String? {
        guard let pool, let limit = WebJSON.cents(pool["limit"]), limit > 0, let used = WebJSON.cents(pool["used"]) else { return nil }
        return L10n.text("usage.cursor.included.detail", WebJSON.dollars(used), WebJSON.dollars(limit))
    }
}

// MARK: Claude (`/api/account`, `/api/organizations`, `/api/organizations/{id}/usage`)

/// Parses the usage shown on claude.ai › Settings › Usage: `five_hour`, `seven_day` and model-specific weekly
/// windows, each with `utilization` (percent used) and `resets_at`. Null windows are skipped.
public enum ClaudeWebUsage {
    /// Chooses the organization whose usage is shown: one with a consumer subscription capability, then chat.
    public static func organizationID(_ organizations: [[String: Any]]) -> String? {
        func uuid(_ org: [String: Any]) -> String? {
            guard let id = org["uuid"] as? String, UUID(uuidString: id) != nil else { return nil }
            return id.lowercased()
        }
        func capabilities(_ org: [String: Any]) -> [String] { (org["capabilities"] as? [String]) ?? [] }
        let ranked = organizations.filter { uuid($0) != nil }
        return (ranked.first { capabilities($0).contains { $0 == "claude_max" || $0 == "claude_pro" } }
            ?? ranked.first { capabilities($0).contains("chat") } ?? ranked.first).flatMap(uuid)
    }

    /// Detects the subscription plan from `/api/organizations` (or `/api/account`'s `memberships` fallback),
    /// independently of whether quota windows are present.
    public static func detectPlan(organizations: [[String: Any]]?, account: [String: Any]? = nil) -> String? {
        let orgs: [[String: Any]] = {
            if let organizations, !organizations.isEmpty { return organizations }
            if let memberships = account?["memberships"] as? [[String: Any]] {
                return memberships.compactMap { $0["organization"] as? [String: Any] }
            }
            return []
        }()
        guard let chosen = organizationID(orgs),
              let org = orgs.first(where: { ($0["uuid"] as? String)?.lowercased() == chosen }) else { return nil }
        let caps = (org["capabilities"] as? [String]) ?? []
        if caps.contains("claude_ultra") { return "ultra" }
        if caps.contains("claude_max") { return "max" }
        if caps.contains("claude_pro") { return "pro" }
        if caps.contains("raven") || caps.contains("claude_team") { return "team" }
        if caps.contains("claude_enterprise") { return "enterprise" }
        if let raw = UsageSanitizer.displayText(org["analytics_subscription_plan"], limit: 40) {
            let lower = raw.lowercased()
            if lower.hasPrefix("claude_") { return String(lower.dropFirst("claude_".count)) }
            return lower
        }
        if let display = UsageSanitizer.displayText(org["plan_display_name"] ?? org["plan_display_label"], limit: 30) {
            return display
        }
        if (org["billing_type"] as? String)?.lowercased() == "none" { return "free" }
        if caps.contains("chat") { return "free" }
        return nil
    }

    public static func parse(_ documents: [String: WebDocument], now: Date) -> WebUsageReading {
        let accountDocument = documents["account"], usageDocument = documents["usage"]
        if let status = accountDocument?.status, status == 401 || status == 403 || status == 204 || (status == 200 && accountDocument?.body.isEmpty == true) {
            return .signedOut
        }
        for document in [accountDocument, usageDocument, documents["organizations"]] {
            if document?.status == 401 || document?.status == 403 { return .signedOut }
            if document?.status == 429 { return .rateLimited(retryAfter: nil) }
        }
        guard let account = WebJSON.object(accountDocument) else { return .unusable("the account reply is not JSON") }
        guard let identifier = account["uuid"] as? String, UUID(uuidString: identifier) != nil else { return .signedOut }
        let who = WebUsageAccount(digest: WebJSON.digest("claude|" + identifier.lowercased()),
                                  label: WebJSON.maskedEmail(account["email_address"] ?? account["email"]))
        let planName = detectPlan(organizations: WebJSON.array(documents["organizations"]), account: account)
        guard let usage = WebJSON.object(usageDocument) else {
            let isFreeMissing = planName?.lowercased() == "free"
                && (usageDocument == nil || usageDocument?.status == 204 || (400...404).contains(usageDocument?.status ?? 0))
            return .authenticatedNoUsage(who, plan: planName,
                                         reason: isFreeMissing ? .usageDetailsUnavailable : .invalidResponse,
                                         note: "the usage reply is missing or not JSON")
        }
        var general: [QuotaWindow] = [], extra: [QuotaLimit] = []
        for (key, value) in usage.sorted(by: { $0.key < $1.key }) {
            // `extra_usage` is billing/overage metadata, not a model-specific quota pool.
            guard key != "extra_usage", UsageSanitizer.isIdentifier(key), let entry = value as? [String: Any],
                  let used = WebJSON.percent(entry["utilization"]) else { continue }
            let minutes: Int? = key == "five_hour" ? 300 : key.hasPrefix("seven_day") ? 10_080 : nil
            guard let window = QuotaWindow(id: key, durationMinutes: minutes, usedPercent: used, resetsAt: WebJSON.date(entry["resets_at"]), measuredAt: now) else { continue }
            switch key {
            case "five_hour", "seven_day": general.append(window)
            case "seven_day_opus": extra.append(QuotaLimit(id: key, name: "Opus", windows: [window]))
            case "seven_day_sonnet": extra.append(QuotaLimit(id: key, name: "Sonnet", windows: [window]))
            default: extra.append(QuotaLimit(id: key, name: key.replacingOccurrences(of: "_", with: " "), windows: [window]))
            }
        }
        // Fallback for structured `limits` arrays if keyed window fields are absent in a future schema.
        if general.isEmpty, extra.isEmpty, let rawLimits = usage["limits"] as? [[String: Any]] {
            for entry in rawLimits {
                guard let kind = (entry["kind"] as? String)?.lowercased(),
                      let used = WebJSON.percent(entry["percent"]) else { continue }
                let id: String
                let minutes: Int?
                switch kind {
                case "session": id = "five_hour"; minutes = 300
                case "weekly_all": id = "seven_day"; minutes = 10_080
                default: continue
                }
                guard let window = QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: WebJSON.date(entry["resets_at"]), measuredAt: now) else { continue }
                general.append(window)
            }
        }
        general.sort { ($0.durationMinutes ?? Int.max) < ($1.durationMinutes ?? Int.max) }
        var limits: [QuotaLimit] = []
        if !general.isEmpty { limits.append(QuotaLimit(id: "claude", name: nil, windows: general)) }
        limits += extra
        guard !limits.isEmpty else {
            return .authenticatedNoUsage(who, plan: planName, reason: .usageDetailsUnavailable,
                                         note: "the dashboard reported no quota windows for this plan")
        }
        return .measurement(who, UsageMeasurement(limits: limits, plan: planName, measuredAt: now, staleAfter: WebUsageService.claude.staleAfter,
                                                  accountFingerprint: who.digest, attribution: .webDashboard(.claude)))
    }
}

// MARK: Links & multi-account connections (explicit account association)

/// Legacy v1 association (one per service; retained for backward-compatible migration of existing sessions).
/// Stored privately (0600 in 0700) in AgentSwoop's storage. Holds no cookie, token, identifier or full e-mail address.
public struct WebUsageLink: Codable, Equatable, Sendable {
    public var schema = 1
    public var service: WebUsageService
    public var accountDigest: String
    public var accountLabel: String?
    public var profiles: [UUID]
    public var linkedAt: Date

    public init(service: WebUsageService, account: WebUsageAccount, profiles: [UUID], linkedAt: Date) {
        self.service = service; accountDigest = account.digest; accountLabel = account.label
        self.profiles = profiles; self.linkedAt = linkedAt
    }
}

/// One independently authenticated dashboard connection (AS-011).
/// Each connection owns its own persistent `WKWebsiteDataStore(forIdentifier: dataStoreID)`. Multiple profiles
/// belonging to the same account may share one connection; different accounts use separate connections.
public struct WebUsageConnection: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var service: WebUsageService
    /// Persistent `WKWebsiteDataStore(forIdentifier:)` UUID. For migrated v1 links this equals
    /// `service.dataStoreIdentifier` so existing authenticated sessions stay signed in across updates.
    public var dataStoreID: UUID
    /// SHA-256 of the provider's stable account identifier. Never the raw id.
    public var accountDigest: String
    /// Masked e-mail address ("a•••@example.com") so the owner can tell connections apart.
    public var accountLabel: String?
    /// Profiles explicitly linked to this connection.
    public var profiles: [UUID]
    public var linkedAt: Date

    public init(id: UUID = UUID(), service: WebUsageService, dataStoreID: UUID = UUID(),
                account: WebUsageAccount, profiles: [UUID], linkedAt: Date) {
        self.id = id; self.service = service; self.dataStoreID = dataStoreID
        accountDigest = account.digest; accountLabel = account.label
        self.profiles = Self.unique(profiles); self.linkedAt = linkedAt
    }

    public init(id: UUID, service: WebUsageService, dataStoreID: UUID,
                accountDigest: String, accountLabel: String?, profiles: [UUID], linkedAt: Date) {
        self.id = id; self.service = service; self.dataStoreID = dataStoreID
        self.accountDigest = accountDigest; self.accountLabel = accountLabel
        self.profiles = Self.unique(profiles); self.linkedAt = linkedAt
    }

    public var storeKey: WebUsageStoreKey { WebUsageStoreKey(service: service, dataStoreID: dataStoreID) }

    public var displayLabel: String { accountLabel ?? service.sourceName }

    private static func unique(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids.filter { seen.insert($0).inserted }
    }
}

public struct WebUsageConnectionCatalog: Codable, Equatable, Sendable {
    public var schema = 2
    public var connections: [WebUsageConnection] = []
    public init(connections: [WebUsageConnection] = []) { self.connections = connections }
}

public enum WebUsageConnectionError: Error, Equatable, Sendable {
    case invalidDigest
    case accountMismatch
    case duplicateDataStore
    case connectionNotFound
}

public struct WebUsageLinkStore: Sendable {
    public let layout: StorageLayout
    public init(layout: StorageLayout) { self.layout = layout }

    var directory: URL { layout.usageURL.appendingPathComponent("web", isDirectory: true) }
    func url(_ service: WebUsageService) -> URL { directory.appendingPathComponent(service.rawValue + ".json") }
    public var catalogURL: URL { directory.appendingPathComponent("connections.json") }

    // MARK: Multi-account connection API (schema 2, with automatic read-only migration from schema 1)

    /// All valid connections across services. When `connections.json` does not exist yet, legacy v1 files
    /// (`cursor.json`, `claude.json`) are adopted seamlessly with `dataStoreID == service.dataStoreIdentifier`
    /// so existing authenticated WebKit sessions require zero re-login.
    public func allConnections() -> [WebUsageConnection] {
        if let catalog = readCatalog() { return catalog.connections }
        return WebUsageService.allCases.compactMap { service -> WebUsageConnection? in
            guard let legacy = legacyLink(service) else { return nil }
            return WebUsageConnection(id: service.dataStoreIdentifier, service: service,
                                      dataStoreID: service.dataStoreIdentifier,
                                      accountDigest: legacy.accountDigest, accountLabel: legacy.accountLabel,
                                      profiles: legacy.profiles, linkedAt: legacy.linkedAt)
        }
    }

    public func connections(for service: WebUsageService) -> [WebUsageConnection] {
        allConnections().filter { $0.service == service }
    }

    public func connection(id: UUID) -> WebUsageConnection? {
        allConnections().first { $0.id == id }
    }

    public func connection(forProfile profileID: UUID, service: WebUsageService) -> WebUsageConnection? {
        connections(for: service).first { $0.profiles.contains(profileID) }
    }

    /// Saves a new connection or updates an existing one in `connections.json` (0600 in 0700).
    /// Existing legacy v1 connections for all services are preserved automatically on first write.
    /// Never silently overwrites a connection belonging to a different account digest.
    public func saveConnection(_ connection: WebUsageConnection, allowAccountChange: Bool = false) throws {
        guard connection.accountDigest.count == 64 else { throw WebUsageConnectionError.invalidDigest }
        var list = allConnections()
        if let existing = list.first(where: { $0.id == connection.id }),
           existing.accountDigest != connection.accountDigest, !allowAccountChange {
            throw WebUsageConnectionError.accountMismatch
        }
        if list.contains(where: { $0.id != connection.id && $0.dataStoreID == connection.dataStoreID }) {
            throw WebUsageConnectionError.duplicateDataStore
        }
        let assignedProfiles = Set(connection.profiles)
        // Each profile uses at most one connection per service; keep every other connection intact.
        for index in list.indices where list[index].service == connection.service && list[index].id != connection.id {
            list[index].profiles.removeAll { assignedProfiles.contains($0) }
        }
        if let index = list.firstIndex(where: { $0.id == connection.id }) {
            list[index] = connection
        } else {
            list.append(connection)
        }
        try writeCatalog(WebUsageConnectionCatalog(connections: list))
    }

    /// Explicitly associates `profileID` with an existing connection (sharing that account's session).
    public func linkProfile(_ profileID: UUID, to connectionID: UUID) throws {
        var list = allConnections()
        guard let index = list.firstIndex(where: { $0.id == connectionID }) else {
            throw WebUsageConnectionError.connectionNotFound
        }
        let service = list[index].service
        for i in list.indices where list[i].service == service && list[i].id != connectionID {
            list[i].profiles.removeAll { $0 == profileID }
        }
        if !list[index].profiles.contains(profileID) {
            list[index].profiles.append(profileID)
        }
        try writeCatalog(WebUsageConnectionCatalog(connections: list))
    }

    /// Unlinks only `profileID` from `connectionID`, leaving the connection and any other linked profiles intact.
    /// Returns the updated connection (which may now have zero profiles).
    @discardableResult
    public func unlinkProfile(_ profileID: UUID, from connectionID: UUID) throws -> WebUsageConnection {
        var list = allConnections()
        guard let index = list.firstIndex(where: { $0.id == connectionID }) else {
            throw WebUsageConnectionError.connectionNotFound
        }
        list[index].profiles.removeAll { $0 == profileID }
        let updated = list[index]
        try writeCatalog(WebUsageConnectionCatalog(connections: list))
        return updated
    }

    /// Removes one connection by id. Never affects any other connection of the same or another service.
    /// Returns the removed connection so the caller can clear only its dedicated WebKit data store.
    @discardableResult
    public func removeConnection(id: UUID) -> WebUsageConnection? {
        var list = allConnections()
        guard let index = list.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = list.remove(at: index)
        try? writeCatalog(WebUsageConnectionCatalog(connections: list))
        if removed.dataStoreID == removed.service.dataStoreIdentifier {
            try? FileManager.default.removeItem(at: url(removed.service))
        }
        return removed
    }

    private func readCatalog() -> WebUsageConnectionCatalog? {
        var info = stat()
        let path = catalogURL.path
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_mode & 0o077 == 0,
              info.st_size <= 131_072, let data = try? Data(contentsOf: catalogURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var catalog = try? decoder.decode(WebUsageConnectionCatalog.self, from: data), catalog.schema == 2 else { return nil }
        catalog.connections = catalog.connections.filter { $0.accountDigest.count == 64 }
        return catalog
    }

    private func writeCatalog(_ catalog: WebUsageConnectionCatalog) throws {
        try PrivateDirectory.ensure(layout.root)
        try PrivateDirectory.ensure(layout.usageURL)
        try PrivateDirectory.ensure(directory)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        try StatusLineSetupService.atomicWrite(try encoder.encode(catalog), to: catalogURL, mode: 0o600, expectedDigest: nil)
    }

    // MARK: Legacy v1 helpers (preserved for backward compatibility and migration tests)

    func legacyLink(_ service: WebUsageService) -> WebUsageLink? {
        var info = stat()
        let path = url(service).path
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_mode & 0o077 == 0,
              info.st_size <= 65_536, let data = try? Data(contentsOf: url(service)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let link = try? decoder.decode(WebUsageLink.self, from: data), link.schema == 1, link.service == service,
              link.accountDigest.count == 64 else { return nil }
        return link
    }

    public func link(_ service: WebUsageService) -> WebUsageLink? {
        if let catalog = readCatalog() {
            guard let first = catalog.connections.first(where: { $0.service == service }) else { return nil }
            return WebUsageLink(service: service, account: WebUsageAccount(digest: first.accountDigest, label: first.accountLabel),
                                profiles: first.profiles, linkedAt: first.linkedAt)
        }
        return legacyLink(service)
    }

    public func save(_ link: WebUsageLink) throws {
        try PrivateDirectory.ensure(layout.root)
        try PrivateDirectory.ensure(layout.usageURL)
        try PrivateDirectory.ensure(directory)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        try StatusLineSetupService.atomicWrite(try encoder.encode(link), to: url(link.service), mode: 0o600, expectedDigest: nil)
        if readCatalog() != nil {
            let connection = WebUsageConnection(id: link.service.dataStoreIdentifier, service: link.service,
                                                dataStoreID: link.service.dataStoreIdentifier,
                                                accountDigest: link.accountDigest, accountLabel: link.accountLabel,
                                                profiles: link.profiles, linkedAt: link.linkedAt)
            try saveConnection(connection, allowAccountChange: true)
        }
    }

    /// Forgets the legacy single-service association. The dedicated web session is cleared separately by the app.
    public func remove(_ service: WebUsageService) {
        try? FileManager.default.removeItem(at: url(service))
        if var catalog = readCatalog() {
            catalog.connections.removeAll { $0.service == service }
            try? writeCatalog(catalog)
        }
    }
}

// MARK: Hub (one read per unique connection, shared by every profile linked to that connection)

/// Serializes and caches dashboard reads per unique session (`service` + `dataStoreID`): at most one read per
/// connection per `refreshInterval`, exponential backoff after failures, and a manual refresh that still respects
/// a short cooldown. Multiple profiles sharing one account reuse one cached read; different accounts stay independent.
public actor WebUsageHub {
    private struct Entry { var reading: WebUsageReading; var at: Date; var failures: Int }
    private let fetcher: any WebUsageFetching
    private var entries: [WebUsageStoreKey: Entry] = [:]
    private var inFlight: [WebUsageStoreKey: Task<WebUsageReading, Never>] = [:]
    private var forced: Set<WebUsageStoreKey> = []
    public static let manualCooldown: TimeInterval = 60

    public init(fetcher: any WebUsageFetching) { self.fetcher = fetcher }

    /// The cached reading for a specific connection when recent enough, otherwise a new read (shared with concurrent callers).
    public func reading(_ service: WebUsageService, dataStoreID: UUID? = nil, now: Date) async -> WebUsageReading {
        let storeID = dataStoreID ?? service.dataStoreIdentifier
        let key = WebUsageStoreKey(service: service, dataStoreID: storeID)
        if let entry = entries[key] {
            let age = now.timeIntervalSince(entry.at)
            let wait = Self.delay(service, failures: entry.failures, reading: entry.reading)
            let cooldown = forced.contains(key) ? Self.manualCooldown : wait
            if age >= 0, age < cooldown { return entry.reading }
        }
        forced.remove(key)
        if let task = inFlight[key] { return await task.value }
        let fetcher = self.fetcher
        let task = Task { () -> WebUsageReading in
            let result = await fetcher.fetch(service, dataStoreID: storeID)
            switch result {
            case let .failed(note): return .failed(note)
            case let .documents(documents):
                switch service {
                case .cursor: return CursorWebUsage.parse(documents, now: now)
                case .claude: return ClaudeWebUsage.parse(documents, now: now)
                }
            }
        }
        inFlight[key] = task
        let reading = await task.value
        inFlight[key] = nil
        let failed: Bool
        switch reading {
        case .measurement, .authenticatedNoUsage(_, _, .usageDetailsUnavailable, _): failed = false
        default: failed = true
        }
        entries[key] = Entry(reading: reading, at: now, failures: failed ? (entries[key]?.failures ?? 0) + 1 : 0)
        return reading
    }

    /// The next read for this connection may happen after the manual cooldown instead of the full interval.
    public func requestRefresh(_ service: WebUsageService, dataStoreID: UUID? = nil) {
        forced.insert(WebUsageStoreKey(service: service, dataStoreID: dataStoreID ?? service.dataStoreIdentifier))
    }

    /// Drops everything known about one connection (after Connect, Reconnect or Disconnect). Other connections stay cached.
    public func reset(_ service: WebUsageService, dataStoreID: UUID? = nil) {
        let key = WebUsageStoreKey(service: service, dataStoreID: dataStoreID ?? service.dataStoreIdentifier)
        entries[key] = nil
        forced.remove(key)
    }

    static func delay(_ service: WebUsageService, failures: Int, reading: WebUsageReading) -> TimeInterval {
        if case let .rateLimited(retry) = reading { return min(3_600, max(900, retry ?? 900)) }
        guard failures > 0 else { return service.refreshInterval }
        return min(3_600, max(service.refreshInterval, 60 * pow(2, Double(failures - 1))))
    }
}

// MARK: Provider

public extension UsageTarget {
    /// Cursor profiles read Cursor's dashboard; only a profile the owner linked ever shows numbers.
    static func cursorWeb(for profile: ProviderProfile, connectionID: UUID? = nil) -> UsageTarget? {
        guard profile.providerID == .cursor else { return nil }
        return UsageTarget(subject: UsageSubject(provider: .cursor, profileID: profile.id),
                           location: .web(.cursor), webConnectionID: connectionID)
    }
}

/// Converts a hub reading into an outcome for one profile, enforcing the explicit connection and linked account.
public enum WebUsageAttribution {
    public static func outcome(_ reading: WebUsageReading, connection: WebUsageConnection?, profileID: UUID, now: Date = Date()) -> UsageReadOutcome {
        guard let connection else { return .failure(UsageReadFailure(.notConnected)) }
        guard connection.profiles.contains(profileID) else {
            return .failure(UsageReadFailure(.notConnected, diagnostic: "the dashboard account is not linked to this profile"))
        }
        switch reading {
        case let .measurement(account, measurement):
            guard account.digest == connection.accountDigest else {
                // Another account is signed in now: its numbers must never appear as the linked account's.
                return .failure(UsageReadFailure(.unverified(.accountNotAttributable), diagnostic: "the signed-in dashboard account is not the linked one"))
            }
            return .measurement(UsageMeasurement(limits: measurement.limits, balance: measurement.balance,
                                                 extraBalances: measurement.extraBalances, plan: measurement.plan,
                                                 usageAllowed: measurement.usageAllowed, measuredAt: measurement.measuredAt,
                                                 staleAfter: measurement.staleAfter, accountFingerprint: connection.accountDigest,
                                                 accountLabel: connection.accountLabel ?? account.label,
                                                 attribution: measurement.attribution))
        case let .authenticatedNoUsage(account, plan, reason, note):
            guard account.digest == connection.accountDigest else {
                return .failure(UsageReadFailure(.unverified(.accountNotAttributable), diagnostic: "the signed-in dashboard account is not the linked one"))
            }
            if reason == .usageDetailsUnavailable {
                return .measurement(UsageMeasurement(limits: [], plan: plan, measuredAt: now,
                                                     staleAfter: connection.service.staleAfter,
                                                     accountFingerprint: connection.accountDigest,
                                                     accountLabel: connection.accountLabel ?? account.label,
                                                     attribution: .webDashboard(connection.service)))
            }
            return .failure(UsageReadFailure(.unavailable(reason), diagnostic: note))
        case .signedOut: return .failure(UsageReadFailure(.authenticationRequired, diagnostic: "the dashboard session is signed out"))
        case let .rateLimited(retry): return .failure(UsageReadFailure(.rateLimited(until: nil), diagnostic: "the dashboard asked to slow down", retryAfter: retry))
        case let .unusable(note): return .failure(UsageReadFailure(.unavailable(.invalidResponse), diagnostic: note))
        case let .failed(note): return .failure(UsageReadFailure(.unavailable(.serverError), diagnostic: note))
        }
    }

    public static func outcome(_ reading: WebUsageReading, link: WebUsageLink?, profileID: UUID, now: Date = Date()) -> UsageReadOutcome {
        let connection = link.map {
            WebUsageConnection(id: $0.service.dataStoreIdentifier, service: $0.service,
                               dataStoreID: $0.service.dataStoreIdentifier,
                               accountDigest: $0.accountDigest, accountLabel: $0.accountLabel,
                               profiles: $0.profiles, linkedAt: $0.linkedAt)
        }
        return outcome(reading, connection: connection, profileID: profileID, now: now)
    }
}

public struct WebUsageProvider: UsageProvider {
    public let source = UsageSource.cursorWeb
    public let cost = UsageProviderCost.webSession
    private let hub: WebUsageHub
    private let links: WebUsageLinkStore

    public init(hub: WebUsageHub, links: WebUsageLinkStore) { self.hub = hub; self.links = links }

    /// No linked connection: nothing is requested at all.
    public func preflight(_ target: UsageTarget) -> UsageReadFailure? {
        guard case let .web(service) = target.location else { return UsageReadFailure(.unavailable(.environmentInvalid)) }
        guard links.connection(forProfile: target.subject.profileID, service: service) != nil else { return UsageReadFailure(.notConnected) }
        return nil
    }

    public func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome {
        guard case let .web(service) = target.location else { return .failure(UsageReadFailure(.unavailable(.environmentInvalid))) }
        guard let connection = links.connection(forProfile: target.subject.profileID, service: service) else {
            return WebUsageAttribution.outcome(.failed("not linked"), connection: nil, profileID: target.subject.profileID)
        }
        let reading = await hub.reading(service, dataStoreID: connection.dataStoreID, now: now)
        let current = links.connection(forProfile: target.subject.profileID, service: service)
        guard current?.id == connection.id else {
            return WebUsageAttribution.outcome(.failed("connection changed"), connection: nil, profileID: target.subject.profileID)
        }
        return WebUsageAttribution.outcome(reading, connection: current, profileID: target.subject.profileID, now: now)
    }
}
