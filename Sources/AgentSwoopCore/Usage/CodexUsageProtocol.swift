import Foundation
import CryptoKit

// Codex usage over `codex app-server` (stdio JSON-RPC). Pure protocol logic: no process, no I/O.
//
// The exchange is deliberately read-only and minimal:
//   initialize -> initialized -> account/read {refreshToken:false} -> account/rateLimits/read
// It never issues a login, logout, token-refresh, thread, turn or any inference request. Server
// requests (for example a token-refresh callback) are answered with "method not found".
// Credentials are never read here; the account evidence kept is an equality-only digest.

/// What the account/read and rate-limit replies established, before attribution checks.
struct CodexRawUsage: Equatable {
    /// CODEX_HOME as reported by the app-server's own initialize reply (attribution evidence).
    var reportedHome: String?
    var userID: String?
    var accountID: String?
    var limitsResult: [String: Any]

    static func == (lhs: CodexRawUsage, rhs: CodexRawUsage) -> Bool {
        lhs.reportedHome == rhs.reportedHome && lhs.userID == rhs.userID && lhs.accountID == rhs.accountID
            && NSDictionary(dictionary: lhs.limitsResult).isEqual(to: rhs.limitsResult)
    }
}

enum CodexExchangeEnd {
    case usage(CodexRawUsage)
    case failure(UsageReadFailure)
}

enum CodexExchangeAction {
    /// JSON lines to write to the server's stdin (without trailing newline).
    case send([String])
    case finish(CodexExchangeEnd)
    case none
}

/// Deterministic JSON-RPC state machine. The runner feeds it one stdout line at a time.
struct CodexAppServerExchange {
    private enum Phase { case initializing, readingAccount, readingLimits, done }
    private static let initializeID = 1, accountID = 2, limitsID = 3
    private var phase = Phase.initializing
    private var raw = CodexRawUsage(reportedHome: nil, userID: nil, accountID: nil, limitsResult: [:])
    private(set) var receivedLines = 0
    /// Frames before the answer we are waiting for. A flood of notifications is a protocol problem.
    static let maximumFrames = 400

    init() {}

    mutating func begin() -> [String] {
        [Self.encode(["jsonrpc": "2.0", "id": Self.initializeID, "method": "initialize",
                      "params": ["clientInfo": ["name": "agentswoop-usage", "version": "1"]]])]
    }

    mutating func receive(_ line: Data) -> CodexExchangeAction {
        guard phase != .done else { return .none }
        receivedLines += 1
        guard receivedLines <= Self.maximumFrames else { return fail(.unavailable(.protocolError), "too many frames before a reply") }
        guard let frame = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return .none }
        let method = frame["method"] as? String
        let id = (frame["id"] as? NSNumber).flatMap { CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0.intValue }
        if method != nil {
            // Notification: ignore. Server request: answer that it is unsupported; never supply tokens.
            if let rawID = frame["id"], !(rawID is NSNull) {
                return .send([Self.encode(["jsonrpc": "2.0", "id": rawID, "error": ["code": -32601, "message": "not supported"]])])
            }
            return .none
        }
        guard let id else { return .none }
        switch (phase, id) {
        case (.initializing, Self.initializeID): return handleInitialize(frame)
        case (.readingAccount, Self.accountID): return handleAccount(frame)
        case (.readingLimits, Self.limitsID): return handleLimits(frame)
        default: return .none
        }
    }

    private mutating func handleInitialize(_ frame: [String: Any]) -> CodexExchangeAction {
        if frame["error"] != nil { return fail(.unavailable(.protocolError), "initialize was rejected") }
        guard let result = frame["result"] as? [String: Any] else { return fail(.unavailable(.protocolError), "initialize reply has no result") }
        raw.reportedHome = result["codexHome"] as? String
        phase = .readingAccount
        return .send([Self.encode(["jsonrpc": "2.0", "method": "initialized"]),
                      Self.encode(["jsonrpc": "2.0", "id": Self.accountID, "method": "account/read", "params": ["refreshToken": false]])])
    }

    private mutating func handleAccount(_ frame: [String: Any]) -> CodexExchangeAction {
        if frame["error"] != nil { return fail(.unavailable(.protocolError), "account/read was rejected") }
        guard let result = frame["result"] as? [String: Any] else { return fail(.unavailable(.protocolError), "account/read reply has no result") }
        guard let account = result["account"] else { return fail(.unavailable(.protocolError), "account/read reply has no account field") }
        if account is NSNull { return fail(.authenticationRequired, "no signed-in account in this profile's CODEX_HOME") }
        guard let object = account as? [String: Any], let type = object["type"] as? String else {
            return fail(.unavailable(.protocolError), "account/read account shape not understood")
        }
        // Subscription usage windows exist only for a signed-in ChatGPT account.
        guard type == "chatgpt" else { return fail(.unavailable(.unsupportedAccountType), "signed in with a non-subscription account type") }
        raw.userID = Self.identifier(result["userId"])
        phase = .readingLimits
        return .send([Self.encode(["jsonrpc": "2.0", "id": Self.limitsID, "method": "account/rateLimits/read"])])
    }

    private mutating func handleLimits(_ frame: [String: Any]) -> CodexExchangeAction {
        if let error = frame["error"] as? [String: Any] {
            let code = (error["code"] as? NSNumber)?.intValue
            let message = (error["message"] as? String)?.lowercased() ?? ""
            if message.contains("auth") || message.contains("sign in") || message.contains("log in") || message.contains("unauthorized") {
                return fail(.authenticationRequired, "rate-limit read needs authentication")
            }
            if code == 429 || message.contains("rate limit") || message.contains("too many") {
                let data = error["data"] as? [String: Any]
                let retry = UsageSanitizer.number(data?["retryAfter"] ?? data?["retry_after"])
                return fail(.rateLimited(until: nil), "rate limited by the service", retryAfter: retry)
            }
            return fail(.unavailable(.serverError), "rate-limit read failed (code \(code.map(String.init) ?? "none"))")
        }
        guard let result = frame["result"] as? [String: Any] else { return fail(.unavailable(.invalidResponse), "rate-limit reply has no result") }
        raw.accountID = Self.identifier(result["accountId"])
        raw.limitsResult = result
        phase = .done
        return .finish(.usage(raw))
    }

    private mutating func fail(_ availability: UsageAvailability, _ note: String, retryAfter: TimeInterval? = nil) -> CodexExchangeAction {
        phase = .done
        return .finish(.failure(UsageReadFailure(availability, diagnostic: note, retryAfter: retryAfter)))
    }

    private static func identifier(_ value: Any?) -> String? {
        guard let text = value as? String, !text.isEmpty, text.utf8.count <= 128,
              !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        return text
    }

    static func encode(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }
}

/// Converts the `account/rateLimits/read` result into a measurement. Unknown fields are ignored,
/// unknown window keys are kept, malformed windows are skipped, and nothing is invented.
enum CodexUsageDecoder {
    static func fingerprint(userID: String?, accountID: String?) -> String? {
        guard userID != nil || accountID != nil else { return nil }
        let material = "codex-account\u{0}\(userID ?? "-")\u{0}\(accountID ?? "-")"
        return SHA256.hash(data: Data(material.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func measurement(from raw: CodexRawUsage, at now: Date, staleAfter: TimeInterval) -> UsageReadOutcome {
        let result = raw.limitsResult
        var snapshots: [(id: String, object: [String: Any])] = []
        var general: String?
        if let primary = result["rateLimits"] as? [String: Any] {
            let id = (primary["limitId"] as? String).flatMap { UsageSanitizer.isIdentifier($0) ? $0 : nil } ?? "codex"
            general = id
            snapshots.append((id, primary))
        }
        if let byID = result["rateLimitsByLimitId"] as? [String: Any], byID.count <= 64 {
            for key in byID.keys.sorted() {
                guard UsageSanitizer.isIdentifier(key), let object = byID[key] as? [String: Any] else { continue }
                if let index = snapshots.firstIndex(where: { $0.id == key }) { snapshots[index] = (key, object) } else { snapshots.append((key, object)) }
            }
        }
        if general == nil { general = snapshots.first { $0.id == "codex" }?.id ?? snapshots.first?.id }
        var limits: [QuotaLimit] = []
        for snapshot in snapshots {
            let windows = windows(in: snapshot.object, at: now)
            guard !windows.isEmpty else { continue }
            let name = snapshot.id == general ? nil : UsageSanitizer.displayText(snapshot.object["limitName"])
            limits.append(QuotaLimit(id: snapshot.id, name: name ?? (snapshot.id == general ? nil : snapshot.id), windows: windows))
        }
        guard !limits.isEmpty else {
            return .failure(UsageReadFailure(.unavailable(.noData), diagnostic: "the reply contained no usable usage windows"))
        }
        limits.sort { a, b in
            if (a.id == general) != (b.id == general) { return a.id == general }
            return a.id < b.id
        }
        // The keyed view and the legacy view describe the same general limit; use whichever carries the metadata.
        let generalObject = snapshots.first { $0.id == general }?.object
        let legacy = result["rateLimits"] as? [String: Any]
        let planText = (generalObject?["planType"] as? String) ?? (legacy?["planType"] as? String)
        let plan = planText.flatMap { UsageSanitizer.isIdentifier($0) ? $0 : nil }
        let balance = credits(generalObject?["credits"]) ?? credits(legacy?["credits"])
        let allowed = (result["ordinaryUsageAllowed"] as? NSNumber).flatMap { CFGetTypeID($0) == CFBooleanGetTypeID() ? $0.boolValue : nil }
        return .measurement(UsageMeasurement(limits: limits, balance: balance, plan: plan, usageAllowed: allowed, measuredAt: now,
                                             staleAfter: staleAfter,
                                             accountFingerprint: fingerprint(userID: raw.userID, accountID: raw.accountID)))
    }

    private static func windows(in snapshot: [String: Any], at now: Date) -> [QuotaWindow] {
        let keys = snapshot.keys.sorted { a, b in
            let order = ["primary": 0, "secondary": 1]
            let (x, y) = (order[a] ?? 2, order[b] ?? 2)
            return x == y ? a < b : x < y
        }
        var result: [QuotaWindow] = []
        for key in keys {
            guard let object = snapshot[key] as? [String: Any], let used = UsageSanitizer.number(object["usedPercent"]) else { continue }
            let minutes = UsageSanitizer.number(object["windowDurationMins"]).flatMap { $0.rounded() == $0 && $0 > 0 && $0 <= 525_600 ? Int($0) : nil }
            let reset = UsageSanitizer.number(object["resetsAt"]).flatMap { UsageSanitizer.isPlausible(epoch: $0) ? Date(timeIntervalSince1970: $0) : nil }
            if let window = QuotaWindow(id: key, durationMinutes: minutes, usedPercent: used, resetsAt: reset, measuredAt: now) { result.append(window) }
        }
        return result
    }

    private static func credits(_ raw: Any?) -> UsageBalance? {
        guard let object = raw as? [String: Any] else { return nil }
        let unlimited = (object["unlimited"] as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } ?? false
        var text: String?
        if let balance = object["balance"] as? String, balance.utf8.count <= 16, !balance.isEmpty,
           balance.utf8.allSatisfy({ ($0 >= 0x30 && $0 <= 0x39) || $0 == 0x2E || $0 == 0x2C }) { text = balance }
        guard unlimited || text != nil else { return nil }
        return UsageBalance(text: text, unlimited: unlimited)
    }
}
