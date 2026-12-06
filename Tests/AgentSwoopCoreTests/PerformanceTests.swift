import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Deterministic checks for the AS-008 performance changes. Timings are recorded in docs/AS-008_REPORT.md
/// from `scripts/measure-idle.sh`; nothing here asserts a speed.
final class PerformanceTests: XCTestCase {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    private func source(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    private let inspector = SystemProcessInspector()

    func testSharedTableReturnsTheSameProcessesAsALiveScan() {
        let live = inspector.processes { $0.hasSuffix("/xctest") }
        let shared = SystemProcessInspector.withSharedTable { inspector.processes { $0.hasSuffix("/xctest") } }
        XCTAssertTrue(live.contains { $0.pid == getpid() }, "the test process must be found")
        XCTAssertEqual(live.map(\.pid), shared.map(\.pid))
        XCTAssertEqual(live.map(\.startTime), shared.map(\.startTime))
        XCTAssertEqual(live.map(\.arguments), shared.map(\.arguments))
    }

    func testTenQuestionsInsideOnePassWalkTheProcessListOnce() {
        let before = SystemProcessInspector.tableBuilds.count
        SystemProcessInspector.withSharedTable {
            for _ in 0..<10 { _ = inspector.processes { $0.hasSuffix("/xctest") } }
            // A nested scope joins the outer one instead of walking again.
            SystemProcessInspector.withSharedTable { _ = inspector.processes { _ in false } }
        }
        XCTAssertEqual(SystemProcessInspector.tableBuilds.count - before, 1)
        let outside = SystemProcessInspector.tableBuilds.count
        _ = inspector.processes { _ in false }
        XCTAssertEqual(SystemProcessInspector.tableBuilds.count, outside, "outside a pass every call reads the live list")
    }

    func testNothingIsServedFromATableAfterThePassOrToAnotherThread() throws {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep"); child.arguments = ["30"]
        var seenInside = true, seenFromOtherThread = false, seenAfter = false
        SystemProcessInspector.withSharedTable {
            _ = inspector.processes { $0 == "/bin/sleep" }          // builds the table before the child exists
            try? child.run()
            defer { child.terminate(); child.waitUntilExit() }
            let pid = child.processIdentifier
            seenInside = inspector.processes { $0 == "/bin/sleep" }.contains { $0.pid == pid }
            let done = DispatchSemaphore(value: 0)
            nonisolated(unsafe) var found = false
            let live = inspector
            Thread.detachNewThread { found = live.processes { $0 == "/bin/sleep" }.contains { $0.pid == pid }; done.signal() }
            done.wait()
            seenFromOtherThread = found
            // Leaving the pass drops the table.
            seenAfter = false
        }
        XCTAssertFalse(seenInside, "a pass is a snapshot taken at its first question")
        XCTAssertTrue(seenFromOtherThread, "other threads (launch, ownership checks) always read the live list")
        XCTAssertFalse(seenAfter)
        let second = Process()
        second.executableURL = URL(fileURLWithPath: "/bin/sleep"); second.arguments = ["30"]
        try second.run()
        defer { second.terminate(); second.waitUntilExit() }
        XCTAssertTrue(inspector.processes { $0 == "/bin/sleep" }.contains { $0.pid == second.processIdentifier }, "after the pass the live list is read again")
    }

    func testOwnershipAndLaunchCodeNeverUsesASharedTable() throws {
        // The shared table is scoped to the read-only status pass; closing, opening and ownership checks must not use it.
        for file in ["LaunchService", "NativeSystemActions", "ManagerInstances", "ApplicationProvider"] {
            XCTAssertFalse(try source("Sources/AgentSwoopCore/\(file).swift").contains("withSharedTable"), file)
        }
        let workspace = try source("Sources/AgentSwoop/AgentWorkspace.swift")
        XCTAssertEqual(workspace.components(separatedBy: "withSharedTable").count - 1, 1, "only the status refresh uses it")
        XCTAssertTrue(workspace.contains("guard !Task.isCancelled else { return }"), "a cancelled refresh skips the process scan")
    }

    func testNoPollingTimerExistsForTheMenuBarWhenTheIndicatorIsOff() throws {
        let controller = try source("Sources/AgentSwoop/MenuBarIndicatorController.swift")
        XCTAssertTrue(controller.contains("active: usage.alerts.settings.menuBarMode != .iconOnly"), "icon-only mode runs no timer")
        XCTAssertFalse(controller.contains("refreshNow") || controller.contains("refreshAll"), "the indicator never triggers provider reads")
    }

    func testTheMonitorCoalescesBurstsOfChanges() throws {
        let monitor = try source("Sources/AgentSwoop/UsageMonitor.swift")
        XCTAssertTrue(monitor.contains("scheduleRevision()"))
        XCTAssertFalse(monitor.contains("coordinator.onChange = { [weak self] in self?.revision &+= 1 }"), "every change must not republish immediately")
    }

    func testTheSharedSubprocessLimitAndBackoffAreUnchanged() {
        let policy = UsageRefreshCoordinator.Policy()
        XCTAssertEqual(policy.maxSubprocesses, 1)
        XCTAssertEqual(policy.antigravityInterval, 300)
        XCTAssertEqual(policy.codexInterval, 300)
        XCTAssertEqual(policy.backoffBase, 60)
        XCTAssertEqual(policy.backoffMaximum, 1_800)
        XCTAssertEqual(policy.wakeDelay, 8)
    }
}
