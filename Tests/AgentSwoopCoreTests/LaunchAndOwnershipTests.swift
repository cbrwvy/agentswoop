import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

private let codexExecutable = "/Applications/ChatGPT.app/Contents/MacOS/ChatGPT"
private let claudeExecutable = "/Applications/Claude.app/Contents/MacOS/Claude"

final class ProcessOwnershipTests: XCTestCase {
    func testCodexOwnershipDistinguishesProfilesByDataFolder() {
        let standard = association(kind: .standardExternal, home: "/Users/synthetic/.codex",
                                   electron: "/Users/synthetic/Library/Application Support/Codex")
        let managed = association(kind: .managed, home: "/r/Profiles/a/codex-home", electron: "/r/Profiles/a/electron-user-data")
        let other = association(kind: .managed, home: "/r/Profiles/b/codex-home", electron: "/r/Profiles/b/electron-user-data")
        let processes = [
            process(10, codexExecutable),
            process(20, codexExecutable, ["--user-data-dir=/r/Profiles/a/electron-user-data"]),
            process(30, codexExecutable, ["--user-data-dir=/r/Profiles/a/electron-user-data-old"]),
            process(40, codexExecutable, ["--user-data-dir=/Users/synthetic/Library/Application Support/Codex/"]),
        ]
        XCTAssertEqual(CodexProvider.owners(of: standard, among: processes).map(\.pid), [10, 40])
        XCTAssertEqual(CodexProvider.owners(of: managed, among: processes).map(\.pid), [20], "prefix lookalikes never match")
        XCTAssertEqual(CodexProvider.owners(of: other, among: processes).map(\.pid), [])
    }

    func testCodexHelperProcessesAreNotOwners() throws {
        let inspector = MockProcessInspector()
        inspector.set([
            process(1, "/Applications/ChatGPT.app/Contents/Frameworks/Codex Framework.framework/Helpers/Codex (Renderer).app/Contents/MacOS/Codex (Renderer)",
                    ["--type=renderer", "--user-data-dir=/r/e"]),
            process(2, codexExecutable, ["--user-data-dir=/r/e"]),
        ])
        let installation = CodexInstallation(url: URL(fileURLWithPath: "/Applications/ChatGPT.app"), version: "1")
        let managed = association(kind: .managed, home: "/r/h", electron: "/r/e")
        // Resolve only through the exact main executable path.
        let owners = CodexProvider(inspector: inspector).owners(of: managed, installation: installation)
        XCTAssertTrue(owners.allSatisfy { $0.executablePath.hasSuffix("/MacOS/ChatGPT") })
    }

    func testClaudeDesktopOwnership() {
        let defaultFolder = URL(fileURLWithPath: "/Users/synthetic/Library/Application Support/Claude")
        let isolated = URL(fileURLWithPath: "/s/Providers/claude-desktop/x/user-data")
        let processes = [
            process(1, claudeExecutable),
            process(2, claudeExecutable, ["--user-data-dir=/s/Providers/claude-desktop/x/user-data"]),
            process(3, claudeExecutable, ["--user-data-dir=/s/Providers/claude-desktop/y/user-data"]),
        ]
        XCTAssertEqual(ClaudeDesktopProvider.owners(userData: nil, defaultFolder: defaultFolder, among: processes).map(\.pid), [1])
        XCTAssertEqual(ClaudeDesktopProvider.owners(userData: isolated, defaultFolder: defaultFolder, among: processes).map(\.pid), [2])
    }

    func testClaudeCodeSessionOwnershipUsesConfigDirectory() {
        let defaultFolder = URL(fileURLWithPath: "/Users/synthetic/.claude")
        let profileFolder = URL(fileURLWithPath: "/s/Providers/claude-code/x/config")
        XCTAssertTrue(ClaudeCodeCLIProvider.owns(configValue: nil, configFolder: nil, defaultFolder: defaultFolder))
        XCTAssertTrue(ClaudeCodeCLIProvider.owns(configValue: "/Users/synthetic/.claude/", configFolder: nil, defaultFolder: defaultFolder))
        XCTAssertFalse(ClaudeCodeCLIProvider.owns(configValue: profileFolder.path, configFolder: nil, defaultFolder: defaultFolder))
        XCTAssertTrue(ClaudeCodeCLIProvider.owns(configValue: profileFolder.path, configFolder: profileFolder, defaultFolder: defaultFolder))
        XCTAssertFalse(ClaudeCodeCLIProvider.owns(configValue: nil, configFolder: profileFolder, defaultFolder: defaultFolder))
    }

    func testClaudeCodeDetectionIgnoresTheCopyEmbeddedInClaudeDesktop() {
        let home = URL(fileURLWithPath: "/Users/synthetic")
        let cli = ClaudeCodeCLIProvider(inspector: MockProcessInspector(), home: home)
        let installation = ProviderInstallation.installed(path: "/nonexistent/claude", version: "1", identifier: "x")
        XCTAssertFalse(cli.isCLIExecutable("/Users/synthetic/Library/Application Support/Claude/claude-code/2.0/claude", installation: installation))
    }

    func testProcArgsParserHandlesEmptyArgumentsAndEnvironment() {
        var bytes: [UInt8] = []
        withUnsafeBytes(of: Int32(3).littleEndian) { bytes += $0 }
        bytes += Array("/bin/tool".utf8) + [0, 0, 0]
        bytes += Array("/bin/tool".utf8) + [0] + [0] + Array("--user-data-dir=/x y".utf8) + [0]
        bytes += Array("CLAUDE_CONFIG_DIR=/c".utf8) + [0] + Array("PATH=/usr/bin".utf8) + [0, 0, 0]
        let parsed = SystemProcessInspector.parseProcArgs(bytes)
        XCTAssertEqual(parsed?.arguments, ["/bin/tool", "", "--user-data-dir=/x y"])
        XCTAssertEqual(parsed?.environment, ["CLAUDE_CONFIG_DIR=/c", "PATH=/usr/bin"])
        XCTAssertNil(SystemProcessInspector.parseProcArgs([1, 0]))
    }

    func testSystemInspectorSeesOnlyRealCurrentUserProcessesAndDetectsPIDReuse() {
        let inspector = SystemProcessInspector()
        let own = ProcessInfo.processInfo.processIdentifier
        let path = SystemProcessInspector.executablePath(own) ?? ""
        let found = inspector.processes { $0 == path }.first { $0.pid == own }
        XCTAssertNotNil(found)
        XCTAssertTrue(inspector.isAlive(found!))
        let reused = RunningProcess(pid: own, executablePath: path, arguments: [], startTime: found!.startTime + 1)
        XCTAssertFalse(inspector.isAlive(reused), "a different start time means a different process")
        XCTAssertNotNil(inspector.environmentValue(pid: own, key: "PATH"))
        XCTAssertNil(inspector.environmentValue(pid: 1, key: "PATH"), "processes of other users are not read")
    }
}

final class LaunchServiceTests: XCTestCase {
    private let profileID = UUID()

    private func target(_ inspector: MockProcessInspector, forwards: Bool = false, activates: Bool = true,
                        preflight: @escaping @Sendable () throws -> Void = {}) -> LaunchTarget {
        LaunchTarget(profileID: profileID, displayName: "P",
                     plan: LaunchPlan(action: .open(arguments: ["-n", "-a", "/Applications/X.app"]), activatesExisting: activates,
                                      relaunchForwardsToRunningInstance: forwards, readinessTimeout: .seconds(2)),
                     owners: { inspector.processes { $0 == "/x" } }, preflight: preflight)
    }

    func testNotRunningLaunchesAndActivatesTheNewInstance() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        actions.onOpen = { inspector.add(process(77, "/x")) }
        actions.windowPIDs = [77]
        let outcome = try await LaunchService(actions: actions).open(target(inspector))
        XCTAssertEqual(outcome, .launched(pid: 77))
        XCTAssertEqual(actions.openCount, 1)
        XCTAssertEqual(actions.activated, [77])
    }

    func testRunningWithWindowIsActivatedWithoutLaunching() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")]); actions.windowPIDs = [5]
        let outcome = try await LaunchService(actions: actions).open(target(inspector))
        XCTAssertEqual(outcome, .activated(pid: 5))
        XCTAssertEqual(actions.openCount, 0)
    }

    func testWindowlessInstanceIsNeverDuplicatedWhenForwardingIsUnknown() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")])
        let outcome = try await LaunchService(actions: actions).open(target(inspector, forwards: false))
        XCTAssertEqual(outcome, .activatedWithoutWindow(pid: 5))
        XCTAssertEqual(actions.openCount, 0, "Codex-style plans never start a second process on the same data")
    }

    func testWindowlessInstanceIsReopenedWhenTheAppForwardsDuplicateLaunches() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")])
        let outcome = try await LaunchService(actions: actions).open(target(inspector, forwards: true))
        XCTAssertEqual(outcome, .activated(pid: 5))
        XCTAssertEqual(actions.openCount, 1)
    }

    func testForwardedLaunchNeverReportsOrActivatesTheShortLivedDuplicate() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")])
        // The duplicate process appears while the single-instance hand-over runs, then exits.
        actions.onOpen = { inspector.add(process(6, "/x")) }
        let outcome = try await LaunchService(actions: actions).open(target(inspector, forwards: true))
        XCTAssertEqual(outcome, .activated(pid: 5))
        XCTAssertFalse(actions.activated.contains(6))
    }

    func testUnresponsiveOwnerIsReportedAndNothingIsTerminatedOrDuplicated() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")]); actions.activationSucceeds = false
        let outcome = try await LaunchService(actions: actions).open(target(inspector))
        XCTAssertEqual(outcome, .notResponding(pid: 5))
        XCTAssertEqual(actions.openCount, 0)
    }

    func testStaleProcessRecordDoesNotBlockTheNextClick() async throws {
        // The previously running instance exited: the live scan no longer lists it, so Open launches.
        let inspector = MockProcessInspector(); let actions = MockActions()
        inspector.set([process(5, "/x")]); actions.windowPIDs = [5]
        let service = LaunchService(actions: actions)
        _ = try await service.open(target(inspector))
        inspector.set([])
        actions.onOpen = { inspector.add(process(6, "/x")) }; actions.windowPIDs = [6]
        let outcome = try await service.open(target(inspector))
        XCTAssertEqual(outcome, .launched(pid: 6))
    }

    func testFailedLaunchAndFailedPreflightNeverBlockLaterAttempts() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        let service = LaunchService(actions: actions)
        actions.failOpen = true
        do { _ = try await service.open(target(inspector)); XCTFail() } catch {}
        let blocked = await service.isInFlight(profileID)
        XCTAssertFalse(blocked)
        do {
            _ = try await service.open(target(inspector, preflight: { throw ProviderError.unsafePath })); XCTFail()
        } catch { XCTAssertEqual(error as? ProviderError, .unsafePath) }
        actions.failOpen = false
        actions.onOpen = { inspector.add(process(9, "/x")) }
        let outcome = try await service.open(target(inspector))
        XCTAssertEqual(outcome, .launched(pid: 9))
    }

    func testLaunchTimeoutReportsRequestedAndAllowsRetry() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        let service = LaunchService(actions: actions)
        let first = try await service.open(target(inspector))
        XCTAssertEqual(first, .launchRequested)
        let second = try await service.open(target(inspector))
        XCTAssertEqual(second, .launchRequested)
        XCTAssertEqual(actions.openCount, 2, "every click is a genuine attempt")
    }

    func testRapidRepeatedClicksAreCoalescedNotDropped() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        actions.openDelaySleeps = 50
        actions.onOpen = { inspector.add(process(42, "/x")) }
        let service = LaunchService(actions: actions)
        let t = target(inspector)
        let outcomes = try await withThrowingTaskGroup(of: LaunchOutcome.self) { group in
            for _ in 0..<10 { group.addTask { try await service.open(t) } }
            return try await group.reduce(into: [LaunchOutcome]()) { $0.append($1) }
        }
        XCTAssertEqual(outcomes.count, 10, "every click gets an answer")
        XCTAssertEqual(actions.openCount, 1, "only one launch request for concurrent clicks")
        XCTAssertTrue(outcomes.contains(.launched(pid: 42)))
    }

    func testAbandonedAttemptIsReplacedAfterItsAgeLimit() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        actions.openDelaySleeps = 200
        let service = LaunchService(actions: actions, staleAttemptAge: .zero)
        let t = target(inspector)
        async let a = service.open(t)
        async let b = service.open(t)
        _ = try await (a, b)
        XCTAssertEqual(actions.openCount, 2, "a stale in-flight marker never blocks a new attempt")
    }

    func testTerminalScriptPlansWriteTheScriptAndOpenIt() async throws {
        let actions = MockActions()
        let url = URL(fileURLWithPath: "/private/tmp/x.command")
        let plan = LaunchPlan(action: .terminalScript(url: url, contents: "#!/bin/zsh\n"), activatesExisting: false)
        let outcome = try await LaunchService(actions: actions).open(LaunchTarget(profileID: profileID, displayName: "P", plan: plan, owners: { [] }))
        XCTAssertEqual(outcome, .sessionOpened)
        XCTAssertEqual(actions.scripts[url], "#!/bin/zsh\n")
        XCTAssertEqual(actions.openCalls, [[url.path]])
    }

    func testDifferentProfilesLaunchIndependently() async throws {
        let inspector = MockProcessInspector(); let actions = MockActions()
        actions.openDelaySleeps = 20
        let service = LaunchService(actions: actions)
        func make(_ id: UUID) -> LaunchTarget {
            LaunchTarget(profileID: id, displayName: "P", plan: LaunchPlan(action: .open(arguments: [id.uuidString]), activatesExisting: true,
                         readinessTimeout: .milliseconds(250)), owners: { inspector.processes { $0 == "/" + id.uuidString } })
        }
        async let a = service.open(make(UUID()))
        async let b = service.open(make(UUID()))
        _ = try await (a, b)
        XCTAssertEqual(actions.openCount, 2, "one profile's attempt never blocks another")
    }
}
