import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Owner-only temporary root under /private/tmp; removed after each test.
final class TemporaryRoot {
    let url: URL
    init() throws {
        let base = URL(fileURLWithPath: "/private/tmp/agentswoop-tests-\(getuid())", isDirectory: true)
        try PrivateDirectory.ensure(base)
        url = base.appendingPathComponent(UUID().uuidString.lowercased(), isDirectory: true)
        try PrivateDirectory.ensure(url)
    }
    func cleanup() { try? FileManager.default.removeItem(at: url) }
    func path(_ component: String) -> URL { url.appendingPathComponent(component) }
}

/// Scriptable process table for ownership and launch tests. No real processes are involved.
final class MockProcessInspector: ProcessInspecting, @unchecked Sendable {
    private let lock = NSLock()
    private var table: [RunningProcess] = []
    private var environments: [Int32: [String: String]] = [:]
    private var parents: [Int32: Int32] = [:]

    func set(_ processes: [RunningProcess], environments: [Int32: [String: String]] = [:]) {
        lock.withLock { table = processes; self.environments = environments }
    }
    func add(_ process: RunningProcess) { lock.withLock { table.append(process) } }

    func processes(where matches: @Sendable (String) -> Bool) -> [RunningProcess] {
        lock.withLock { table.filter { matches($0.executablePath) } }
    }
    func environmentValue(pid: Int32, key: String) -> String? { lock.withLock { environments[pid]?[key] } }
    func isAlive(_ process: RunningProcess) -> Bool { lock.withLock { table.contains(process) } }
    func setParents(_ map: [Int32: Int32]) { lock.withLock { parents = map } }
    func parentPID(of pid: Int32) -> Int32? { lock.withLock { parents[pid] } }
}

/// Records side effects; can simulate failures, windowless instances and slow launches.
final class MockActions: SystemActions, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var openCalls: [[String]] = []
    private(set) var activated: [Int32] = []
    private(set) var scripts: [URL: String] = [:]
    var failOpen = false
    var activationSucceeds = true
    var windowPIDs: Set<Int32> = []
    /// Called after a successful `open`, e.g. to make a new process appear.
    var onOpen: (() -> Void)?
    /// Number of sleeps to block inside runOpen (simulates a slow Launch Services response).
    var openDelaySleeps = 0

    var openCount: Int { lock.withLock { openCalls.count } }

    func runOpen(arguments: [String]) async throws {
        lock.withLock { openCalls.append(arguments) }
        for _ in 0..<openDelaySleeps { await Task.yield() }
        if failOpen { throw ProviderError.launchFailed("simulated") }
        onOpen?()
    }
    func writeScript(_ contents: String, to url: URL) throws { lock.withLock { scripts[url] = contents } }
    func activate(pid: Int32) async -> Bool {
        lock.withLock { activated.append(pid) }
        return activationSucceeds
    }
    func hasVisibleWindow(pid: Int32) async -> Bool { lock.withLock { windowPIDs.contains(pid) } }
    func sleep(_ duration: Duration) async { await Task.yield() }
}

func process(_ pid: Int32, _ executable: String, _ arguments: [String] = []) -> RunningProcess {
    RunningProcess(pid: pid, executablePath: executable, arguments: [executable] + arguments, startTime: UInt64(pid) * 1000)
}

func association(kind: EnvironmentKind, home: String, electron: String, id: UUID = UUID()) -> EnvironmentAssociation {
    let identity = DirectoryIdentity(device: 1, inode: 1, owner: getuid(), permissions: 0o700)
    return EnvironmentAssociation(profileID: id, environmentID: id, kind: kind, codexHome: home, electronData: electron,
                                  homeIdentity: identity, electronIdentity: identity,
                                  origin: kind == .standardExternal ? .currentDefaults : .userSelected,
                                  lastCheck: .directoryMetadataVerified, checkedAt: Date())
}
