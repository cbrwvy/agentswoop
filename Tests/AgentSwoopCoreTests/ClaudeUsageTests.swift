import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

private let nowDate = Date(timeIntervalSince1970: 1_789_990_000)

/// Synthetic statusLine document in the shape Claude Code sends. Every value is fictional.
private let statusLineJSON = """
{"session_id":"s-123","transcript_path":"/tmp/secret-transcript.jsonl","cwd":"/work/project","model":{"id":"claude-x","display_name":"Model X"},\
"workspace":{"current_dir":"/work"},"version":"2.0.0","cost":{"total_cost_usd":0.01},\
"rate_limits":{"five_hour":{"used_percentage":23.5,"resets_at":1790003600},"seven_day":{"used_percentage":41,"resets_at":1790500000},\
"seven_day_opus":{"used_percentage":3.25,"resets_at":1790500000}}}
"""

private final class StatusBox: @unchecked Sendable {
    private let lock = NSLock(); private var storage: [Int32] = []
    func add(_ value: Int32) { lock.withLock { storage.append(value) } }
    var values: [Int32] { lock.withLock { storage } }
}

private struct HelperRun { let status: Int32; let output: String }

private func runShell(_ arguments: [String], input: String, environment: [String: String]) throws -> HelperRun {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = arguments
    process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"].merging(environment) { $1 }
    let stdin = Pipe(), stdout = Pipe()
    process.standardInput = stdin; process.standardOutput = stdout; process.standardError = FileHandle.nullDevice
    try process.run()
    stdin.fileHandleForWriting.write(Data(input.utf8))
    try stdin.fileHandleForWriting.close()
    let data = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return HelperRun(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
}

class ClaudeFixtureTestCase: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    var home: URL!
    var script: URL!

    override func setUpWithError() throws {
        root = try TemporaryRoot()
        home = root.path("home")
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)
        // A folder name with a space, as in "Application Support", exercises quoting everywhere.
        layout = StorageLayout(root: root.path("Application Support/AgentSwoop"))
        try PrivateDirectory.ensure(layout.root)
        try PrivateDirectory.ensure(layout.helpersURL)
        script = layout.helpersURL.appendingPathComponent(ClaudeStatusLineHelper.fileName)
        try Data(ClaudeStatusLineHelper.script.utf8).write(to: script)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
    }
    override func tearDown() { root.cleanup() }

    func profile(_ provider: ProviderID, _ name: String, _ isolation: ProfileIsolation) throws -> ProviderProfile {
        try ProviderProfile(providerID: provider, name: name, isolation: isolation)
    }

    func scope(_ provider: ProviderID = .claudeCode, name: String = "Work", isolation: ProfileIsolation = .isolated) throws -> ClaudeUsageScope {
        let scope = try XCTUnwrap(ClaudeUsageScope.scope(for: try profile(provider, name, isolation), layout: layout, home: home))
        // Claude creates its configuration folder; the helper checks it exists before recording.
        try FileManager.default.createDirectory(at: scope.configDirectory, withIntermediateDirectories: true)
        return scope
    }

    func helperArguments(_ scope: ClaudeUsageScope, chain: String? = nil) -> [String] {
        var arguments = [script.path, "--scope", scope.scopeID, "--config", scope.configDirectory.path, "--cache", scope.cacheDirectory.path]
        if let chain { arguments += ["--chain", chain] }
        return arguments
    }

    func environment(for scope: ClaudeUsageScope, entrypoint: String = "cli") -> [String: String] {
        ["HOME": home.path, "CLAUDE_CONFIG_DIR": scope.configDirectory.path, "CLAUDE_CODE_ENTRYPOINT": entrypoint]
    }
}

// MARK: - Scopes and paths

final class ClaudeUsageScopeTests: ClaudeFixtureTestCase {
    func testEveryProfileHasItsOwnCachePathBuiltFromItsIdentifierNeverItsName() throws {
        let a = try profile(.claudeCode, "Alice ../../etc \u{1F600}", .isolated), b = try profile(.claudeCode, "Bob", .isolated)
        let scopeA = try XCTUnwrap(ClaudeUsageScope.scope(for: a, layout: layout, home: home))
        let scopeB = try XCTUnwrap(ClaudeUsageScope.scope(for: b, layout: layout, home: home))
        XCTAssertNotEqual(scopeA.cacheDirectory, scopeB.cacheDirectory)
        XCTAssertNotEqual(scopeA.recordURL, scopeB.recordURL)
        XCTAssertTrue(scopeA.cacheDirectory.path.hasSuffix(a.id.uuidString.lowercased()))
        XCTAssertFalse(scopeA.cacheDirectory.path.contains("Alice"))
        XCTAssertTrue(layout.contains(scopeA.configDirectory))
        XCTAssertTrue(scopeA.cacheDirectory.path.hasPrefix(layout.usageURL.path))
    }

    func testDesktopAndCLIProfilesNeverShareACacheFileOrConfigFolder() throws {
        let cli = try scope(.claudeCode), desktop = try scope(.claudeDesktop)
        XCTAssertNotEqual(cli.cacheDirectory, desktop.cacheDirectory)
        XCTAssertNotEqual(cli.configDirectory, desktop.configDirectory)
        XCTAssertEqual(cli.sessionClass, .cli); XCTAssertEqual(desktop.sessionClass, .desktop)
    }

    func testTheDefaultFolderIsSharedButSessionClassesKeepSeparateRecords() throws {
        let cli = try scope(.claudeCode, isolation: .system), desktop = try scope(.claudeDesktop, name: "Main", isolation: .system)
        XCTAssertEqual(cli.configDirectory, desktop.configDirectory)
        XCTAssertEqual(cli.scopeID, "default")
        XCTAssertEqual(cli.cacheDirectory, desktop.cacheDirectory)
        XCTAssertNotEqual(cli.recordURL, desktop.recordURL, "terminal and desktop-embedded data are never mixed")
        XCTAssertEqual(cli.configDirectory.path, home.appendingPathComponent(".claude").path)
    }

    func testCodexProfilesHaveNoClaudeScope() throws {
        XCTAssertNil(ClaudeUsageScope.scope(for: try profile(.codex, "X", .isolated), layout: layout, home: home))
    }
}

// MARK: - Reader

final class ClaudeUsageReaderTests: ClaudeFixtureTestCase {
    private func record(scope: ClaudeUsageScope, entrypoint: String = "cli", recordedAt: Double = nowDate.timeIntervalSince1970 - 60,
                        windows: String = #"{"id":"five_hour","usedPercentage":23.5,"resetsAt":1790003600},{"id":"seven_day","usedPercentage":41,"resetsAt":1790500000}"#,
                        scopeID: String? = nil) -> Data {
        Data(#"{"schema":1,"scope":"\#(scopeID ?? scope.scopeID)","entrypoint":"\#(entrypoint)","recordedAt":\#(Int(recordedAt)),"windows":[\#(windows)]}"#.utf8)
    }

    private func outcome(_ data: Data, _ scope: ClaudeUsageScope) -> UsageReadOutcome { ClaudeUsageProvider.decode(data, scope: scope, now: nowDate) }

    func testDecodesWindowsDurationsAndModelSpecificLimits() throws {
        let scope = try scope()
        let windows = #"{"id":"five_hour","usedPercentage":23.5,"resetsAt":1790003600},{"id":"seven_day","usedPercentage":41,"resetsAt":1790500000},{"id":"seven_day_opus","usedPercentage":3.25,"resetsAt":1790500000},{"id":"future_window","usedPercentage":9,"resetsAt":null}"#
        guard case let .measurement(value) = outcome(record(scope: scope, windows: windows), scope) else { return XCTFail() }
        XCTAssertEqual(value.limits.map(\.id), ["claude", "future_window", "seven_day_opus"].sorted { a, b in a == "claude" ? true : (b == "claude" ? false : a < b) })
        XCTAssertEqual(value.limits[0].windows.map(\.id), ["five_hour", "seven_day"])
        XCTAssertEqual(value.limits[0].windows.map(\.durationMinutes), [300, 10_080])
        XCTAssertEqual(value.limits.first { $0.id == "seven_day_opus" }?.name, "Opus")
        XCTAssertNil(value.limits.first { $0.id == "future_window" }?.windows.first?.resetsAt)
        XCTAssertEqual(value.measuredAt.timeIntervalSince1970, nowDate.timeIntervalSince1970 - 60)
    }

    func testStaleAndExpiredResetAreReportedNotRewritten() throws {
        let scope = try scope()
        var snapshot = UsageSnapshot(subject: UsageSubject(provider: .claudeCode, profileID: UUID()), source: .claudeStatusLine)
        guard case let .measurement(value) = outcome(record(scope: scope, recordedAt: nowDate.timeIntervalSince1970 - 3_000), scope) else { return XCTFail() }
        snapshot.measurement = value; snapshot.availability = .available
        XCTAssertEqual(snapshot.freshness(at: nowDate), .stale)
        XCTAssertEqual(snapshot.freshness(at: Date(timeIntervalSince1970: 1_790_003_601)), .resetPassed)
        XCTAssertEqual(value.windows[0].remainingPercent, 76.5, "the measured value is untouched after the reset passed")
    }

    func testWrongSessionClassScopeSchemaAndTimestampAreRejected() throws {
        let cli = try scope(.claudeCode), desktop = try scope(.claudeDesktop)
        guard case let .failure(wrongClass) = outcome(record(scope: desktop, entrypoint: "cli"), desktop) else { return XCTFail() }
        XCTAssertEqual(wrongClass.availability, .unverified(.wrongSession))
        guard case let .failure(wrongClassTwo) = outcome(record(scope: cli, entrypoint: "claude-desktop"), cli) else { return XCTFail() }
        XCTAssertEqual(wrongClassTwo.availability, .unverified(.wrongSession))
        guard case let .failure(wrongScope) = outcome(record(scope: cli, scopeID: "someone-else"), cli) else { return XCTFail() }
        XCTAssertEqual(wrongScope.availability, .unverified(.wrongSession))
        guard case let .failure(schema) = outcome(Data(#"{"schema":2,"scope":"x"}"#.utf8), cli) else { return XCTFail() }
        XCTAssertEqual(schema.availability, .unavailable(.cacheCorrupted))
        guard case let .failure(future) = outcome(record(scope: cli, recordedAt: nowDate.timeIntervalSince1970 + 86_400), cli) else { return XCTFail() }
        XCTAssertEqual(future.availability, .unavailable(.cacheCorrupted))
    }

    func testCorruptedAndEmptyCachesAreHandled() throws {
        let scope = try scope()
        for garbage in ["", "not json", "[]", "{", #"{"schema":1,"scope":"\#(scope.scopeID)","entrypoint":"cli","recordedAt":"x","windows":[]}"#] {
            guard case let .failure(failure) = outcome(Data(garbage.utf8), scope) else { return XCTFail(garbage) }
            XCTAssertEqual(failure.availability, .unavailable(.cacheCorrupted), garbage)
        }
        guard case let .failure(empty) = outcome(record(scope: scope, windows: ""), scope) else { return XCTFail() }
        XCTAssertEqual(empty.availability, .awaitingData)
        guard case let .failure(invalid) = outcome(record(scope: scope, windows: #"{"id":"five_hour","usedPercentage":-4},{"id":"x y","usedPercentage":1},{"id":"seven_day","usedPercentage":true}"#), scope) else { return XCTFail() }
        XCTAssertEqual(invalid.availability, .awaitingData, "invalid windows are dropped, never invented")
    }

    func testMissingFileDistinguishesNotConfiguredFromAwaitingData() throws {
        let scope = try scope()
        guard case let .failure(before) = ClaudeUsageProvider.read(scope: scope, now: nowDate) else { return XCTFail() }
        XCTAssertEqual(before.availability, .notConfigured)
        try PrivateDirectory.ensure(scope.cacheDirectory)
        try Data("{}".utf8).write(to: scope.manifestURL)
        guard case let .failure(after) = ClaudeUsageProvider.read(scope: scope, now: nowDate) else { return XCTFail() }
        XCTAssertEqual(after.availability, .awaitingData)
    }

    func testFileMustBeAPrivateRegularFileOwnedByTheUser() throws {
        let scope = try scope()
        try PrivateDirectory.ensure(scope.cacheDirectory)
        try record(scope: scope).write(to: scope.recordURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: scope.recordURL.path)
        if case .failure = ClaudeUsageProvider.read(scope: scope, now: nowDate) { XCTFail("a private file must be accepted") }
        try FileManager.default.setAttributes([.posixPermissions: 0o666], ofItemAtPath: scope.recordURL.path)
        guard case let .failure(open) = ClaudeUsageProvider.read(scope: scope, now: nowDate) else { return XCTFail() }
        XCTAssertEqual(open.availability, .unavailable(.cacheUnreadable))
        try FileManager.default.removeItem(at: scope.recordURL)
        let target = root.path("elsewhere.json")
        try record(scope: scope).write(to: target)
        try FileManager.default.createSymbolicLink(at: scope.recordURL, withDestinationURL: target)
        guard case let .failure(link) = ClaudeUsageProvider.read(scope: scope, now: nowDate) else { return XCTFail() }
        XCTAssertEqual(link.availability, .unavailable(.cacheUnreadable), "symbolic links are never followed")
    }

    func testOversizedCacheIsRefused() throws {
        let scope = try scope()
        try PrivateDirectory.ensure(scope.cacheDirectory)
        try Data(repeating: 0x20, count: 200_000).write(to: scope.recordURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: scope.recordURL.path)
        guard case let .failure(failure) = ClaudeUsageProvider.read(scope: scope, now: nowDate) else { return XCTFail() }
        XCTAssertEqual(failure.availability, .unavailable(.cacheUnreadable))
    }
}

// MARK: - Helper script (executed for real)

final class ClaudeStatusLineHelperTests: ClaudeFixtureTestCase {
    func testStoresOnlyRateLimitWindowsWithOwnerOnlyPermissions() throws {
        let scope = try scope()
        let run = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: scope))
        XCTAssertEqual(run.status, 0)
        XCTAssertEqual(run.output, "", "the helper prints nothing of its own")
        let data = try Data(contentsOf: scope.recordURL)
        let text = String(decoding: data, as: UTF8.self)
        for secret in ["secret-transcript", "s-123", "project", "claude-x", "Model X", "total_cost", "2.0.0", "/work"] {
            XCTAssertFalse(text.contains(secret), "must not store: \(secret)")
        }
        var info = stat()
        XCTAssertEqual(stat(scope.recordURL.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o777, 0o600)
        XCTAssertEqual(stat(scope.cacheDirectory.path, &info), 0)
        XCTAssertEqual(info.st_mode & 0o077, 0, "the cache directory is owner-only")
        guard case let .measurement(value) = ClaudeUsageProvider.decode(data, scope: scope, now: Date()) else { return XCTFail(text) }
        XCTAssertEqual(value.windows.map(\.id), ["five_hour", "seven_day", "seven_day_opus"])
        XCTAssertEqual(value.windows.map(\.usedPercent), [23.5, 41, 3.25])
        XCTAssertEqual(value.windows[0].resetsAt?.timeIntervalSince1970, 1_790_003_600)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: scope.cacheDirectory.path)
        XCTAssertEqual(leftovers, ["cli.json"], "no temporary or lock files remain")
    }

    func testDesktopEmbeddedSessionsWriteTheirOwnFile() throws {
        let desktop = try scope(.claudeDesktop)
        _ = try runShell(helperArguments(desktop), input: statusLineJSON, environment: environment(for: desktop, entrypoint: "claude-desktop"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: desktop.recordURL.path))
        XCTAssertEqual(desktop.recordURL.lastPathComponent, "desktop.json")
        guard case .measurement = ClaudeUsageProvider.decode(try Data(contentsOf: desktop.recordURL), scope: desktop, now: Date()) else { return XCTFail() }
        // A terminal session for the same profile id would land in cli.json, which a Desktop profile never reads.
        _ = try runShell(helperArguments(desktop), input: statusLineJSON, environment: environment(for: desktop, entrypoint: "cli"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: desktop.cacheDirectory.appendingPathComponent("cli.json").path))
    }

    func testSessionsOfAnotherConfigFolderNeverRecordIntoThisProfile() throws {
        let scope = try scope()
        let other = try self.scope(name: "Other")
        // Wrong CLAUDE_CONFIG_DIR.
        var run = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: other))
        XCTAssertEqual(run.status, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scope.cacheDirectory.path))
        // Variable unset: the default folder is not this profile's folder.
        run = try runShell(helperArguments(scope), input: statusLineJSON, environment: ["HOME": home.path])
        XCTAssertFalse(FileManager.default.fileExists(atPath: scope.cacheDirectory.path))
        // But for the default profile, an unset variable *is* its folder.
        let system = try self.scope(.claudeCode, isolation: .system)
        _ = try runShell(helperArguments(system), input: statusLineJSON, environment: ["HOME": home.path, "CLAUDE_CODE_ENTRYPOINT": "cli"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: system.recordURL.path))
    }

    func testMalformedOrIncompleteInputWritesNothingAndNeverFails() throws {
        let scope = try scope()
        let inputs = ["", "not json", "{}", #"{"rate_limits":{}}"#, #"{"rate_limits":{"five_hour":{"used_percentage":"x"}}}"#,
                      #"{"rate_limits":{"five_hour":{"used_percentage":true}}}"#, #"{"rate_limits":{"five_hour":{"used_percentage":-5}}}"#,
                      #"{"rate_limits":{"five_hour":{"used_percentage":1e9}}}"#, #"{"rate_limits":"oops"}"#, #"{"rate_limits":{"BAD KEY!":{"used_percentage":5}}}"#]
        for input in inputs {
            let run = try runShell(helperArguments(scope), input: input, environment: environment(for: scope))
            XCTAssertEqual(run.status, 0, input)
            XCTAssertFalse(FileManager.default.fileExists(atPath: scope.recordURL.path), "nothing may be written for: \(input)")
            try? FileManager.default.removeItem(at: scope.recordURL)
        }
        // A valid window next to an invalid one: only the valid one is kept.
        _ = try runShell(helperArguments(scope), input: #"{"rate_limits":{"five_hour":{"used_percentage":12,"resets_at":1790003600},"seven_day":{"used_percentage":"nope"}}}"#, environment: environment(for: scope))
        guard case let .measurement(value) = ClaudeUsageProvider.decode(try Data(contentsOf: scope.recordURL), scope: scope, now: Date()) else { return XCTFail() }
        XCTAssertEqual(value.windows.map(\.id), ["five_hour"])
    }

    func testChainedCommandSeesIdenticalInputAndKeepsItsOutputAndStatus() throws {
        let scope = try scope()
        for input in [statusLineJSON + "\n", statusLineJSON, statusLineJSON + "\n\n\n"] {
            let chain = "cat; printf '|tail'; exit 3"
            let run = try runShell(helperArguments(scope, chain: chain), input: input, environment: environment(for: scope))
            XCTAssertEqual(run.status, 3, "the chained command's exit status is passed through")
            XCTAssertEqual(run.output, input + "|tail", "stdin is byte-exact and stdout is exactly the chained command's")
        }
        // The chain still runs when nothing is recorded (rejected folder, malformed input).
        let other = try self.scope(name: "Other")
        let rejected = try runShell(helperArguments(scope, chain: "printf 'still-here'"), input: statusLineJSON, environment: environment(for: other))
        XCTAssertEqual(rejected.output, "still-here")
        let malformed = try runShell(helperArguments(scope, chain: "cat"), input: "garbage", environment: environment(for: scope))
        XCTAssertEqual(malformed.output, "garbage")
    }

    func testAnOlderMeasurementNeverReplacesANewerOne() throws {
        let scope = try scope()
        try PrivateDirectory.ensure(scope.cacheDirectory)
        let future = Int(Date().timeIntervalSince1970) + 1_000
        let newer = Data(#"{"schema":1,"scope":"\#(scope.scopeID)","entrypoint":"cli","recordedAt":\#(future),"windows":[{"id":"five_hour","usedPercentage":99,"resetsAt":1790003600}]}"#.utf8)
        try newer.write(to: scope.recordURL)
        _ = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: scope))
        XCTAssertEqual(try Data(contentsOf: scope.recordURL), newer)
        // An ordinary older file is replaced.
        let older = Data(#"{"schema":1,"scope":"\#(scope.scopeID)","entrypoint":"cli","recordedAt":1790000000,"windows":[]}"#.utf8)
        try older.write(to: scope.recordURL)
        _ = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: scope))
        XCTAssertNotEqual(try Data(contentsOf: scope.recordURL), older)
    }

    func testConcurrentWritersAlwaysLeaveAValidCache() throws {
        let scope = try scope()
        try PrivateDirectory.ensure(scope.cacheDirectory)
        let group = DispatchGroup()
        let box = StatusBox()
        let arguments = helperArguments(scope), variables = environment(for: scope)
        for index in 0..<12 {
            group.enter()
            DispatchQueue.global().async {
                let input = #"{"rate_limits":{"five_hour":{"used_percentage":\#(index + 1),"resets_at":1790003600}}}"#
                box.add((try? runShell(arguments, input: input, environment: variables))?.status ?? -1)
                group.leave()
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 60), .success)
        XCTAssertEqual(box.values, Array(repeating: 0, count: 12))
        guard case let .measurement(value) = ClaudeUsageProvider.decode(try Data(contentsOf: scope.recordURL), scope: scope, now: Date()) else { return XCTFail() }
        XCTAssertTrue((1...12).contains(Int(value.windows[0].usedPercent)), "one complete record, never a mixture")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scope.cacheDirectory.path), ["cli.json"])
    }

    func testAStaleLockLeftByAKilledWriterIsBroken() throws {
        let scope = try scope()
        try PrivateDirectory.ensure(scope.cacheDirectory)
        let lock = scope.cacheDirectory.appendingPathComponent(".cli.lock")
        try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-120)], ofItemAtPath: lock.path)
        _ = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: scope))
        XCTAssertTrue(FileManager.default.fileExists(atPath: scope.recordURL.path))
    }

    func testASymbolicLinkedCacheDirectoryIsNeverWrittenThrough() throws {
        let scope = try scope()
        let target = root.path("victim")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try PrivateDirectory.ensure(scope.cacheDirectory.deletingLastPathComponent())
        try FileManager.default.createSymbolicLink(at: scope.cacheDirectory, withDestinationURL: target)
        _ = try runShell(helperArguments(scope), input: statusLineJSON, environment: environment(for: scope))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target.path), [])
    }
}
