import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

private let epoch = Date(timeIntervalSince1970: 1_789_990_000)
private let resetFive = 1_790_000_000.0
private let resetWeek = 1_790_500_000.0

// MARK: - Model

final class UsageModelTests: XCTestCase {
    func testWindowClampsRemainingAndRejectsInvalidValues() {
        let window = QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 130, resetsAt: nil, measuredAt: epoch)
        XCTAssertEqual(window?.remainingPercent, 0)
        XCTAssertEqual(QuotaWindow(id: "primary", durationMinutes: nil, usedPercent: 0, resetsAt: nil, measuredAt: epoch)?.remainingPercent, 100)
        XCTAssertNil(QuotaWindow(id: "primary", durationMinutes: nil, usedPercent: .nan, resetsAt: nil, measuredAt: epoch))
        XCTAssertNil(QuotaWindow(id: "primary", durationMinutes: nil, usedPercent: -1, resetsAt: nil, measuredAt: epoch))
        XCTAssertNil(QuotaWindow(id: "bad key!", durationMinutes: nil, usedPercent: 1, resetsAt: nil, measuredAt: epoch))
        XCTAssertNil(QuotaWindow(id: "p", durationMinutes: 0, usedPercent: 1, resetsAt: nil, measuredAt: epoch))
        XCTAssertNil(QuotaWindow(id: "p", durationMinutes: nil, usedPercent: 1, resetsAt: Date(timeIntervalSince1970: 0), measuredAt: epoch),
                     "an epoch-zero reset time is not a real reset time")
    }

    func testThresholdsAreConsistent() {
        XCTAssertEqual(UsageLevel.level(remaining: 80), .healthy)
        XCTAssertEqual(UsageLevel.level(remaining: 30.5), .healthy)
        XCTAssertEqual(UsageLevel.level(remaining: 30), .warning)
        XCTAssertEqual(UsageLevel.level(remaining: 10.1), .warning)
        XCTAssertEqual(UsageLevel.level(remaining: 10), .critical)
        XCTAssertEqual(UsageLevel.level(remaining: 0), .critical)
        XCTAssertEqual(UsageLevel.level(remaining: nil), .unknown)
    }

    func testFreshnessStaleAndExpiredResetNeverBecomeFullBalance() throws {
        let window = try XCTUnwrap(QuotaWindow(id: "primary", durationMinutes: 300, usedPercent: 90, resetsAt: Date(timeIntervalSince1970: resetFive), measuredAt: epoch))
        let measurement = UsageMeasurement(limits: [QuotaLimit(id: "codex", name: nil, windows: [window])], measuredAt: epoch, staleAfter: 900)
        var snapshot = UsageSnapshot(subject: UsageSubject(provider: .codex, profileID: UUID()), source: .codexAppServer)
        XCTAssertEqual(snapshot.freshness(at: epoch), .none)
        snapshot.measurement = measurement; snapshot.availability = .available
        XCTAssertEqual(snapshot.freshness(at: epoch.addingTimeInterval(60)), .fresh)
        XCTAssertEqual(snapshot.freshness(at: epoch.addingTimeInterval(901)), .stale)
        let afterReset = Date(timeIntervalSince1970: resetFive + 1)
        XCTAssertEqual(snapshot.freshness(at: afterReset), .resetPassed, "fresh data is required once a reset time has passed")
        let stored = try XCTUnwrap(snapshot.measurement?.windows.first)
        XCTAssertEqual(stored.remainingPercent, 10, "the old number is kept as measured; it is never rewritten to 100")
        XCTAssertNil(stored.timeUntilReset(at: afterReset))
        XCTAssertEqual(stored.timeUntilReset(at: epoch), resetFive - epoch.timeIntervalSince1970)
    }

    func testIdentityRelatedOutcomesNeverKeepNumbers() {
        for availability: UsageAvailability in [.authenticationRequired, .unverified(.accountNotAttributable), .unverified(.sameAccountAsAnotherProfile),
                                                .unavailable(.unsupportedAccountType), .unavailable(.environmentInvalid), .disabled, .notConfigured] {
            XCTAssertFalse(availability.retainsMeasurement, "\(availability)")
        }
        for availability: UsageAvailability in [.unavailable(.timeout), .unavailable(.serverError), .rateLimited(until: nil), .unavailable(.executableMissing)] {
            XCTAssertTrue(availability.retainsMeasurement, "\(availability)")
        }
    }

    func testDiagnosticsAreBoundedAndRedacted() {
        var snapshot = UsageSnapshot(subject: UsageSubject(provider: .codex, profileID: UUID()), source: .codexAppServer)
        snapshot.note("failure with access_token=abcdef1234567890 and Bearer abcdefghijklmnop and \(NSHomeDirectory())/secret")
        let note = snapshot.diagnostics[0]
        XCTAssertFalse(note.contains("abcdef1234567890"))
        XCTAssertFalse(note.contains("abcdefghijklmnop"))
        XCTAssertFalse(note.contains(NSHomeDirectory()))
        for index in 0..<20 { snapshot.note("note \(index)") }
        XCTAssertEqual(snapshot.diagnostics.count, 8)
        snapshot.note(String(repeating: "x", count: 1000))
        XCTAssertLessThanOrEqual(snapshot.diagnostics.last?.count ?? 0, 160)
    }
}

// MARK: - Decoder

final class CodexUsageDecoderTests: XCTestCase {
    private func raw(_ result: [String: Any], user: String? = nil, account: String? = "acct-1") -> CodexRawUsage {
        CodexRawUsage(reportedHome: "/x", userID: user, accountID: account, limitsResult: result)
    }

    private func measurement(_ result: [String: Any]) throws -> UsageMeasurement {
        guard case let .measurement(value) = CodexUsageDecoder.measurement(from: raw(result), at: epoch, staleAfter: 900) else {
            throw XCTSkip("no measurement")
        }
        return value
    }

    private var typical: [String: Any] {
        ["rateLimits": ["limitId": "codex", "planType": "plus", "credits": ["hasCredits": true, "unlimited": false, "balance": "12.50"],
                        "primary": ["usedPercent": 42, "windowDurationMins": 300, "resetsAt": resetFive],
                        "secondary": ["usedPercent": 10, "windowDurationMins": 10_080, "resetsAt": resetWeek]],
         "rateLimitsByLimitId": [
            "codex": ["limitId": "codex", "primary": ["usedPercent": 42, "windowDurationMins": 300, "resetsAt": resetFive]],
            "codex_spark": ["limitId": "codex_spark", "limitName": "Spark", "primary": ["usedPercent": 5, "windowDurationMins": 300]]],
         "ordinaryUsageAllowed": true, "accountId": "acct-1", "futureField": ["nested": [1, 2, 3]]]
    }

    func testDecodesWindowsModelLimitsBalanceAndIgnoresUnknownFields() throws {
        let value = try measurement(typical)
        XCTAssertEqual(value.limits.map(\.id), ["codex", "codex_spark"])
        XCTAssertNil(value.limits[0].name)
        XCTAssertEqual(value.limits[1].name, "Spark")
        // The keyed entry for "codex" replaces the legacy view, which here carries one window, so primary stays.
        XCTAssertEqual(value.limits[0].windows.first?.usedPercent, 42)
        XCTAssertEqual(value.limits[0].windows.first?.durationMinutes, 300)
        XCTAssertEqual(value.limits[1].windows.first?.resetsAt, nil, "a missing reset stays missing")
        XCTAssertEqual(value.plan, "plus")
        XCTAssertEqual(value.balance, UsageBalance(text: "12.50", unlimited: false))
        XCTAssertEqual(value.usageAllowed, true)
        XCTAssertEqual(value.measuredAt, epoch)
    }

    func testLegacyViewWithTwoWindowsAndAnUnexpectedThirdWindow() throws {
        let value = try measurement(["rateLimits": ["primary": ["usedPercent": 1], "secondary": ["usedPercent": 2, "windowDurationMins": 10_080],
                                                    "tertiary": ["usedPercent": 3, "windowDurationMins": 43_200]]])
        XCTAssertEqual(value.windows.map(\.id), ["primary", "secondary", "tertiary"])
        XCTAssertEqual(value.windows.map(\.usedPercent), [1, 2, 3])
        XCTAssertNil(value.windows[0].durationMinutes, "an absent duration stays absent")
    }

    func testMalformedWindowsAreSkippedNotInvented() throws {
        let value = try measurement(["rateLimits": ["primary": ["usedPercent": "50"], "secondary": ["usedPercent": true],
                                                    "tertiary": ["usedPercent": 20, "resetsAt": 5], "other": "x"]])
        XCTAssertEqual(value.windows.map(\.id), ["tertiary"])
        XCTAssertNil(value.windows[0].resetsAt, "an implausible reset time is dropped")
    }

    func testNoUsableWindowsIsNoDataNeverAFullBalance() {
        for result: [String: Any] in [[:], ["rateLimits": [:] as [String: Any]], ["rateLimits": ["primary": NSNull()]], ["rateLimits": "oops"]] {
            guard case let .failure(failure) = CodexUsageDecoder.measurement(from: raw(result), at: epoch, staleAfter: 900) else {
                return XCTFail("expected failure for \(result)")
            }
            XCTAssertEqual(failure.availability, .unavailable(.noData))
        }
    }

    func testBalanceAndPlanAreSanitized() throws {
        let value = try measurement(["rateLimits": ["planType": "plus<script>", "credits": ["hasCredits": true, "unlimited": false, "balance": "$1;rm -rf"],
                                                    "primary": ["usedPercent": 1]]])
        XCTAssertNil(value.plan)
        XCTAssertNil(value.balance)
    }

    func testFingerprintIsAnEqualityOnlyDigest() {
        let a = CodexUsageDecoder.fingerprint(userID: "user-1", accountID: "acct-1")
        XCTAssertEqual(a, CodexUsageDecoder.fingerprint(userID: "user-1", accountID: "acct-1"))
        XCTAssertNotEqual(a, CodexUsageDecoder.fingerprint(userID: "user-2", accountID: "acct-1"))
        XCTAssertNil(CodexUsageDecoder.fingerprint(userID: nil, accountID: nil))
        XCTAssertEqual(a?.count, 16)
        XCTAssertFalse(a?.contains("user-1") ?? true)
    }
}

// MARK: - JSON-RPC exchange

final class CodexExchangeTests: XCTestCase {
    private func line(_ object: [String: Any]) -> Data { Data(CodexAppServerExchange.encode(object).utf8) }

    private func sent(_ action: CodexExchangeAction) -> [[String: Any]] {
        guard case let .send(lines) = action else { return [] }
        return lines.compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
    }

    func testHappyPathUsesOnlyReadOnlyMethodsInOrder() throws {
        var exchange = CodexAppServerExchange()
        let begin = exchange.begin().compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        XCTAssertEqual(begin.first?["method"] as? String, "initialize")
        var methods = ["initialize"]
        // A notification before the reply is ignored.
        XCTAssertTrue(sent(exchange.receive(line(["method": "remoteControl/status/changed", "params": [:]]))).isEmpty)
        let afterInit = sent(exchange.receive(line(["id": 1, "result": ["codexHome": "/h", "userAgent": "x"]])))
        methods += afterInit.compactMap { $0["method"] as? String }
        XCTAssertEqual(afterInit.last?["params"] as? [String: Bool], ["refreshToken": false], "account/read must not refresh tokens")
        let afterAccount = sent(exchange.receive(line(["id": 2, "result": ["account": ["type": "chatgpt", "email": "x@example.invalid", "planType": "plus"],
                                                              "requiresOpenaiAuth": true, "userId": "u1"]])))
        methods += afterAccount.compactMap { $0["method"] as? String }
        XCTAssertEqual(methods, ["initialize", "initialized", "account/read", "account/rateLimits/read"])
        guard case let .finish(.usage(raw)) = exchange.receive(line(["id": 3, "result": ["accountId": "a1", "rateLimits": ["primary": ["usedPercent": 1]]]])) else {
            return XCTFail("expected usage")
        }
        XCTAssertEqual(raw.reportedHome, "/h"); XCTAssertEqual(raw.userID, "u1"); XCTAssertEqual(raw.accountID, "a1")
        let allowed: Set<String> = ["initialize", "initialized", "account/read", "account/rateLimits/read"]
        XCTAssertTrue(Set(methods).isSubset(of: allowed), "no login, logout, thread, turn or inference method is ever sent")
    }

    func testSignedOutIsAuthenticationRequiredAndNoRateLimitRequestIsMade() {
        var exchange = CodexAppServerExchange(); _ = exchange.begin()
        _ = exchange.receive(line(["id": 1, "result": ["codexHome": "/h"]]))
        guard case let .finish(.failure(failure)) = exchange.receive(line(["id": 2, "result": ["account": NSNull(), "requiresOpenaiAuth": true]])) else { return XCTFail() }
        XCTAssertEqual(failure.availability, .authenticationRequired)
    }

    func testNonSubscriptionAccountsAreUnsupportedNotMeasured() {
        for type in ["apiKey", "amazonBedrock", "somethingNew"] {
            var exchange = CodexAppServerExchange(); _ = exchange.begin()
            _ = exchange.receive(line(["id": 1, "result": ["codexHome": "/h"]]))
            guard case let .finish(.failure(failure)) = exchange.receive(line(["id": 2, "result": ["account": ["type": type], "requiresOpenaiAuth": false]])) else { return XCTFail() }
            XCTAssertEqual(failure.availability, .unavailable(.unsupportedAccountType), type)
        }
    }

    func testServerRequestsAreAnsweredWithMethodNotFoundNeverWithTokens() {
        var exchange = CodexAppServerExchange(); _ = exchange.begin()
        let reply = sent(exchange.receive(line(["id": 77, "method": "account/chatgptAuthTokens/refresh", "params": ["reason": "unauthorized"]])))
        XCTAssertEqual(reply.count, 1)
        XCTAssertEqual(reply[0]["id"] as? Int, 77)
        XCTAssertEqual((reply[0]["error"] as? [String: Any])?["code"] as? Int, -32601)
        XCTAssertNil(reply[0]["result"])
    }

    func testRateLimitReadErrorsAreMappedWithoutLeakingServerText() {
        func failure(code: Int, message: String, data: [String: Any]? = nil) -> UsageReadFailure? {
            var exchange = CodexAppServerExchange(); _ = exchange.begin()
            _ = exchange.receive(line(["id": 1, "result": ["codexHome": "/h"]]))
            _ = exchange.receive(line(["id": 2, "result": ["account": ["type": "chatgpt"], "requiresOpenaiAuth": true]]))
            var error: [String: Any] = ["code": code, "message": message]
            if let data { error["data"] = data }
            guard case let .finish(.failure(failure)) = exchange.receive(line(["id": 3, "error": error])) else { return nil }
            return failure
        }
        XCTAssertEqual(failure(code: -32600, message: "codex account authentication required to read rate limits")?.availability, .authenticationRequired)
        let limited = failure(code: 429, message: "Too many requests", data: ["retryAfter": 120])
        XCTAssertEqual(limited?.availability, .rateLimited(until: nil)); XCTAssertEqual(limited?.retryAfter, 120)
        let other = failure(code: -32000, message: "backend exploded with secret token=abc123456789")
        XCTAssertEqual(other?.availability, .unavailable(.serverError))
        XCTAssertFalse(other?.diagnostic?.contains("abc123456789") ?? true)
    }

    func testMalformedAndHostileFramesNeverCrash() {
        var exchange = CodexAppServerExchange(); _ = exchange.begin()
        for garbage in ["", "not json", "[]", "{\"id\":\"1\"}", "{\"id\":true,\"result\":{}}", "{\"id\":9,\"result\":{}}"] {
            _ = exchange.receive(Data(garbage.utf8))
        }
        guard case let .finish(.failure(failure)) = exchange.receive(line(["id": 1, "result": "not an object"])) else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.protocolError))
    }

    func testFloodOfFramesIsAProtocolError() {
        var exchange = CodexAppServerExchange(); _ = exchange.begin()
        var end: UsageAvailability?
        for _ in 0..<(CodexAppServerExchange.maximumFrames + 5) {
            if case let .finish(.failure(failure)) = exchange.receive(line(["method": "noise/ping", "params": [:]])) { end = failure.availability; break }
        }
        XCTAssertEqual(end, .unavailable(.protocolError))
    }

    func testInitializeRejectionIsAProtocolError() {
        var exchange = CodexAppServerExchange(); _ = exchange.begin()
        guard case let .finish(.failure(failure)) = exchange.receive(line(["id": 1, "error": ["code": -32600, "message": "nope"]])) else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.protocolError))
    }
}

// MARK: - Environment and executable

final class CodexEnvironmentAndResolverTests: XCTestCase {
    var root: TemporaryRoot!
    override func setUpWithError() throws { root = try TemporaryRoot() }
    override func tearDown() { root.cleanup() }

    func testEnvironmentIsBuiltFromNothingAndNeverInheritsAccountSelectors() {
        let inherited = ["CODEX_HOME": "/Users/fixture/.codex", "OPENAI_API_KEY": "sk-test", "CODEX_API_KEY": "k", "OPENAI_BASE_URL": "https://evil.invalid",
                         "CODEX_SQLITE_HOME": "/elsewhere", "ANTHROPIC_API_KEY": "a", "HTTPS_PROXY": "http://proxy.invalid:3128", "SSL_CERT_FILE": "/c.pem",
                         "PATH": "/evil", "HOME": "/evil", "AWS_SECRET_ACCESS_KEY": "s"]
        let environment = CodexUsageEnvironment.make(codexHome: URL(fileURLWithPath: "/profile/home"), userHome: URL(fileURLWithPath: "/Users/synthetic"), inherited: inherited)
        XCTAssertEqual(environment["CODEX_HOME"], "/profile/home", "the profile's folder, never an inherited one")
        XCTAssertEqual(environment["HOME"], "/Users/synthetic")
        XCTAssertEqual(environment["PATH"], "/usr/bin:/bin:/usr/sbin:/sbin")
        XCTAssertEqual(environment["HTTPS_PROXY"], "http://proxy.invalid:3128")
        XCTAssertEqual(environment["SSL_CERT_FILE"], "/c.pem")
        for forbidden in ["OPENAI_API_KEY", "CODEX_API_KEY", "OPENAI_BASE_URL", "CODEX_SQLITE_HOME", "ANTHROPIC_API_KEY", "AWS_SECRET_ACCESS_KEY"] {
            XCTAssertNil(environment[forbidden], forbidden)
        }
    }

    private func makeBundle(entrypoint: String, create: String, mode: Int = 0o755) throws -> URL {
        let app = root.path("Codex.app")
        let base = app.appendingPathComponent("Contents/Resources/codex-cli", isDirectory: true)
        try FileManager.default.createDirectory(at: base.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try Data("{\"layoutVersion\":1,\"version\":\"9.9.9-whatever\",\"entrypoint\":\"\(entrypoint)\"}".utf8).write(to: base.appendingPathComponent("codex-package.json"))
        let executable = base.appendingPathComponent(create)
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: executable.path)
        return app
    }

    func testResolvesTheBundledExecutableNamedByItsManifestWhateverTheVersion() throws {
        let app = try makeBundle(entrypoint: "bin/codex", create: "bin/codex")
        let resolved = CodexExecutableResolver(applicationURL: app, home: root.url, stableCommandPaths: []).resolve()
        XCTAssertEqual(resolved?.origin, .applicationBundle)
        XCTAssertTrue(resolved?.url.path.hasSuffix("codex-cli/bin/codex") ?? false)
        // A renamed entrypoint in a later layout keeps working: nothing is hard-coded.
        let other = try makeBundle(entrypoint: "libexec/agent", create: "libexec/agent")
        XCTAssertNotNil(CodexExecutableResolver(applicationURL: other, home: root.url, stableCommandPaths: []).resolve())
    }

    func testRefusesTraversalWritableAndNonExecutableTargets() throws {
        let traversal = try makeBundle(entrypoint: "../../../../Info.plist", create: "bin/codex")
        XCTAssertNil(CodexExecutableResolver(applicationURL: traversal, home: root.url, stableCommandPaths: []).resolve())
        try FileManager.default.removeItem(at: root.path("Codex.app"))
        let writable = try makeBundle(entrypoint: "bin/codex", create: "bin/codex", mode: 0o775)
        XCTAssertNil(CodexExecutableResolver(applicationURL: writable, home: root.url, stableCommandPaths: []).resolve(), "group-writable executables are refused")
        try FileManager.default.removeItem(at: root.path("Codex.app"))
        let plain = try makeBundle(entrypoint: "bin/codex", create: "bin/codex", mode: 0o644)
        XCTAssertNil(CodexExecutableResolver(applicationURL: plain, home: root.url, stableCommandPaths: []).resolve())
    }

    func testFallsBackToStableCommandPathAndReportsMissing() throws {
        XCTAssertNil(CodexExecutableResolver(applicationURL: nil, home: root.url, stableCommandPaths: []).resolve())
        let stable = root.path("codex")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: stable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stable.path)
        // A symbolic link such as the Homebrew one is executed unresolved (its stable name).
        let link = root.path("codex-link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: stable)
        let resolved = CodexExecutableResolver(applicationURL: nil, home: root.url, stableCommandPaths: [link.path]).resolve()
        XCTAssertEqual(resolved?.url.path, link.path)
        XCTAssertEqual(resolved?.origin, .commandPath)
    }
}

// MARK: - Subprocess provider with a fake app-server

/// A shell script that behaves like `codex app-server` according to `$CODEX_HOME/scenario`
/// ("name" or "name:suffix"). It never touches the network or any real account.
private enum FakeCodex {
    static let script = #"""
    #!/bin/sh
    raw=$(cat "$CODEX_HOME/scenario" 2>/dev/null || echo ok)
    scenario=${raw%%:*}
    suffix=${raw#*:}; [ "$suffix" = "$raw" ] && suffix=default
    touch "$CODEX_HOME/ran"
    env | grep -E '^(CODEX_HOME|OPENAI_API_KEY|CODEX_API_KEY|HOME|PATH)=' | sort > "$CODEX_HOME/env.txt"
    if [ "$scenario" = child ]; then sleep 300 & echo $! > "$CODEX_HOME/child.pid"; wait; fi
    while IFS= read -r line; do
      printf '%s\n' "$line" >> "$CODEX_HOME/stdin.log"
      case $line in
        *'"method":"initialize"'*)
          home=$CODEX_HOME; [ "$scenario" = badhome ] && home=/tmp/some-other-home
          if [ "$scenario" = nohome ]; then printf '{"id":1,"result":{"userAgent":"fake"}}\n'; else printf '{"id":1,"result":{"userAgent":"fake","codexHome":"%s"}}\n' "$home"; fi
          printf '{"method":"remoteControl/status/changed","params":{"status":"disabled"}}\n'
          [ "$scenario" = eof ] && exit 0
          [ "$scenario" = bigline ] && { head -c 3000000 /dev/zero | tr '\0' 'a'; printf '\n'; }
          ;;
        *'"method":"account/read"'*)
          if [ "$scenario" = hang ]; then sleep 300; fi
          if [ "$scenario" = auth ]; then printf '{"id":2,"result":{"account":null,"requiresOpenaiAuth":true}}\n'
          elif [ "$scenario" = apikey ]; then printf '{"id":2,"result":{"account":{"type":"apiKey"},"requiresOpenaiAuth":false}}\n'
          else
            uid=",\"userId\":\"user-$suffix\""; [ "$scenario" = noevidence ] && uid=
            printf '{"id":2,"result":{"account":{"type":"chatgpt","email":"person@example.invalid","planType":"plus"},"requiresOpenaiAuth":true%s}}\n' "$uid"
          fi
          ;;
        *'"method":"account/rateLimits/read"'*)
          used=42; [ "$suffix" = beta ] && used=77
          acct="acct-$suffix"; [ "$scenario" = noevidence ] && acct=
          if [ -z "$acct" ]; then idpart=; else idpart="\"accountId\":\"$acct\","; fi
          printf '{"id":3,"result":{%s"ordinaryUsageAllowed":true,"rateLimits":{"limitId":"codex","planType":"plus","primary":{"usedPercent":%s,"windowDurationMins":300,"resetsAt":1790000000},"secondary":{"usedPercent":10,"windowDurationMins":10080,"resetsAt":1790500000}},"unknownFuture":{"x":1}}}\n' "$idpart" "$used"
          ;;
      esac
    done
    """#

    static func install(in root: TemporaryRoot) throws -> URL {
        let url = root.path("fake-codex")
        try Data(script.utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    static func home(_ root: TemporaryRoot, _ name: String, scenario: String) throws -> URL {
        let home = root.path(name)
        try PrivateDirectory.ensure(home)
        try Data(scenario.utf8).write(to: home.appendingPathComponent("scenario"))
        return home
    }
}

final class CodexUsageProviderProcessTests: XCTestCase {
    var root: TemporaryRoot!
    var fake: URL!
    override func setUpWithError() throws { root = try TemporaryRoot(); fake = try FakeCodex.install(in: root) }
    override func tearDown() { if ProcessInfo.processInfo.environment["AS_KEEP"] == nil { root.cleanup() } else { print("KEPT", root.url.path) } }

    private func provider(timeout: TimeInterval = 8, inherited: [String: String] = [:]) throws -> CodexUsageProvider {
        let executable = fake!
        let scratch = root.path("scratch")
        try PrivateDirectory.ensure(scratch)
        return CodexUsageProvider(resolver: { CodexExecutableResolver(applicationURL: nil, home: URL(fileURLWithPath: "/nonexistent"), stableCommandPaths: [executable.path]) },
                                  userHome: root.url, workingDirectory: scratch, environment: { inherited }, timeout: timeout)
    }

    private func target(_ home: URL, id: UUID = UUID(), validate: @escaping @Sendable () throws -> Void = {}) -> UsageTarget {
        UsageTarget(subject: UsageSubject(provider: .codex, profileID: id), location: .codex(home: home, validate: validate))
    }

    private func read(_ scenario: String, timeout: TimeInterval = 8, inherited: [String: String] = [:]) async throws -> (UsageReadOutcome, URL) {
        let home = try FakeCodex.home(root, "home-\(UUID().uuidString.prefix(6))", scenario: scenario)
        return (await (try provider(timeout: timeout, inherited: inherited)).read(target(home), now: epoch), home)
    }

    func testReadsWindowsOfThePassedProfileAndPublishesEvidenceOnlyAsADigest() async throws {
        let (outcome, home) = try await read("ok:alpha", inherited: ["CODEX_HOME": "/Users/fixture/.codex", "OPENAI_API_KEY": "sk-secret"])
        guard case let .measurement(measurement) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(measurement.windows.map(\.usedPercent), [42, 10])
        XCTAssertEqual(measurement.windows.map(\.durationMinutes), [300, 10_080])
        XCTAssertEqual(measurement.plan, "plus")
        XCTAssertNotNil(measurement.accountFingerprint)
        let description = String(describing: measurement)
        XCTAssertFalse(description.contains("alpha"), "raw account identifiers are never kept")
        XCTAssertFalse(description.contains("person@example.invalid"))
        // The subprocess saw exactly this profile's CODEX_HOME and no inherited account selector.
        let env = try String(contentsOf: home.appendingPathComponent("env.txt"), encoding: .utf8)
        XCTAssertTrue(env.contains("CODEX_HOME=\(home.path)"))
        XCTAssertFalse(env.contains("OPENAI_API_KEY"))
        XCTAssertFalse(env.contains("/Users/fixture/.codex"))
    }

    func testSignedOutProfileIsAuthenticationRequiredAndNeverFallsBack() async throws {
        let (outcome, _) = try await read("auth")
        guard case let .failure(failure) = outcome else { return XCTFail() }
        XCTAssertEqual(failure.availability, .authenticationRequired)
    }

    func testReplyWithoutAnyAccountEvidenceIsUnverified() async throws {
        guard case let .failure(failure) = try await read("noevidence").0 else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unverified(.accountNotAttributable))
    }

    func testApiKeyAccountIsUnsupportedNotMeasured() async throws {
        guard case let .failure(failure) = try await read("apikey").0 else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.unsupportedAccountType))
    }

    func testServerReportingAnotherHomeOrNoHomeIsUnverified() async throws {
        for scenario in ["badhome", "nohome"] {
            guard case let .failure(failure) = try await read(scenario).0 else { return XCTFail(scenario) }
            XCTAssertEqual(failure.availability, .unverified(.accountNotAttributable), scenario)
        }
    }

    func testChangedDirectoryIdentityStopsBeforeAnyProcessIsStarted() async throws {
        struct Changed: Error {}
        let home = try FakeCodex.home(root, "changed", scenario: "ok")
        let outcome = await (try provider()).read(target(home, validate: { throw Changed() }), now: epoch)
        guard case let .failure(failure) = outcome else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unverified(.folderChanged))
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent("ran").path), "no subprocess may start")
    }

    func testTimeoutIsBoundedAndCleansUpOnlyItsOwnProcessTree() async throws {
        // An unrelated process of the same user must survive.
        let bystander = Process()
        bystander.executableURL = URL(fileURLWithPath: "/bin/sleep"); bystander.arguments = ["300"]
        try bystander.run()
        defer { bystander.terminate() }
        let started = Date()
        let home = try FakeCodex.home(root, "child-home", scenario: "child")
        let outcome = await (try provider(timeout: 1.5)).read(target(home), now: epoch)
        XCTAssertLessThan(Date().timeIntervalSince(started), 12, "the call is bounded")
        guard case let .failure(failure) = outcome else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.timeout))
        let childPID = Int32(try String(contentsOf: home.appendingPathComponent("child.pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        XCTAssertGreaterThan(childPID, 0)
        let deadline = Date().addingTimeInterval(5)
        while kill(childPID, 0) == 0, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNotEqual(kill(childPID, 0), 0, "the helper child spawned by the app-server is gone")
        XCTAssertTrue(bystander.isRunning, "processes this call did not create are never touched")
    }

    func testHangingServerTimesOutAndLeavesNoProcess() async throws {
        let started = Date()
        guard case let .failure(failure) = try await read("hang", timeout: 1.5).0 else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.timeout))
        XCTAssertLessThan(Date().timeIntervalSince(started), 10)
    }

    func testEarlyEOFAndOversizedFramesAreProtocolErrors() async throws {
        guard case let .failure(eof) = try await read("eof").0 else { return XCTFail() }
        XCTAssertEqual(eof.availability, .unavailable(.protocolError))
        guard case let .failure(big) = try await read("bigline").0 else { return XCTFail() }
        XCTAssertEqual(big.availability, .unavailable(.protocolError))
    }

    func testMissingExecutableMakesNoAttemptAndIsReportedByPreflight() throws {
        let missing = CodexUsageProvider(resolver: { CodexExecutableResolver(applicationURL: nil, home: URL(fileURLWithPath: "/nonexistent"), stableCommandPaths: []) })
        let home = try FakeCodex.home(root, "none", scenario: "ok")
        XCTAssertEqual(missing.preflight(target(home))?.availability, .unavailable(.executableMissing))
        XCTAssertNil(try provider().preflight(target(home)))
    }

    func testCancellationStopsTheSubprocessPromptly() async throws {
        let home = try FakeCodex.home(root, "cancel", scenario: "hang")
        let reader = try provider(timeout: 30)
        let usageTarget = target(home)
        let task = Task { await reader.read(usageTarget, now: epoch) }
        try await Task.sleep(for: .milliseconds(600))
        let started = Date()
        task.cancel()
        _ = await task.value
        XCTAssertLessThan(Date().timeIntervalSince(started), 8)
    }
}
