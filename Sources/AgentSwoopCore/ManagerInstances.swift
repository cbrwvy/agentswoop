import Foundation

/// Detection of menu bar manager instances: the legacy CodexSwoop app (kept installed as a
/// rollback) and other copies of AgentSwoop. Only these two managers are ever considered;
/// Codex, Claude Desktop, Claude Code and every other process are out of scope by construction.
public struct ManagerInstances: Sendable {
    public static let legacyBundleIdentifier = "io.github.cbrwvy.codexswoop"
    public static let agentBundleIdentifier = "io.github.cbrwvy.agentswoop"

    /// A verified manager process: exact executable inside a bundle with the expected identifier.
    public struct Instance: Equatable, Sendable {
        public let process: RunningProcess
        public let bundleURL: URL
        public init(process: RunningProcess, bundleURL: URL) { self.process = process; self.bundleURL = bundleURL }
    }

    private let inspector: any ProcessInspecting
    private let home: URL

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.inspector = inspector; self.home = home
    }

    /// Installed CodexSwoop bundles (rollback copies). Never modified or deleted.
    public func legacyBundles() -> [ApplicationBundleLocator.Bundle] {
        ApplicationBundleLocator.candidates(named: ["CodexSwoop.app"], home: home)
            .compactMap { ApplicationBundleLocator.inspect($0, bundleIdentifier: Self.legacyBundleIdentifier) }
    }

    /// Running legacy managers, matched by the exact main executable of an installed CodexSwoop bundle.
    public func runningLegacyManagers() -> [Instance] {
        let bundles = legacyBundles()
        let executables = Dictionary(bundles.map { ($0.executableURL.path, $0.url) }, uniquingKeysWith: { first, _ in first })
        return inspector.processes { executables[$0] != nil }
            .compactMap { process in executables[process.executablePath].map { Instance(process: process, bundleURL: $0) } }
    }

    /// Re-verifies, immediately before a quit request, that `instance` is still the same
    /// CodexSwoop process: same PID and start time (no PID reuse), same executable, and that
    /// executable still belongs to a bundle with the CodexSwoop identifier.
    public func verify(_ instance: Instance, reportedBundleIdentifier: String?) -> Bool {
        guard reportedBundleIdentifier == Self.legacyBundleIdentifier,
              inspector.isAlive(instance.process),
              let bundle = ApplicationBundleLocator.inspect(instance.bundleURL, bundleIdentifier: Self.legacyBundleIdentifier),
              bundle.executableURL.path == instance.process.executablePath else { return false }
        return inspector.processes { $0 == instance.process.executablePath }
            .contains { $0.pid == instance.process.pid && $0.startTime == instance.process.startTime }
    }

    /// Duplicate prevention for AgentSwoop itself. Among production (non-test) instances the
    /// oldest keeps running; a newer one should hand over and exit. Ties are broken by PID so
    /// that two simultaneous launches never both exit.
    public static func shouldYield(selfPID: Int32, selfStart: UInt64, others: [RunningProcess]) -> Bool {
        others.contains { other in
            other.pid != selfPID && (other.startTime < selfStart || (other.startTime == selfStart && other.pid < selfPID))
        }
    }

    /// True for disposable QA instances that use test storage; they never count as duplicates.
    public static func isTestInstance(_ process: RunningProcess) -> Bool {
        process.arguments.contains("--test-storage-root")
    }
}
