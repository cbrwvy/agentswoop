import Foundation
import XCTest
@testable import AgentSwoopCore

/// Owner-authorized, one-time live setup of Claude usage monitoring for the shared default folder `~/.claude`
/// (default Claude Desktop and default Claude Code profiles). Skipped unless AGENTSWOOP_LIVE_CLAUDE_SETUP=apply
/// (or =plan for a read-only dry run). It uses the production `StatusLineSetupService` unchanged: the plan is
/// computed read-only, consent is created from exactly that plan, the original file is backed up in AgentSwoop's
/// storage, and only the `statusLine` member changes. It prints the plan kind and file digests, never the file.
final class LiveClaudeStatusLineSetup: XCTestCase {
    func testConfiguresSharedDefaultFolderOnce() throws {
        let mode = ProcessInfo.processInfo.environment["AGENTSWOOP_LIVE_CLAUDE_SETUP"]
        try XCTSkipUnless(mode == "apply" || mode == "plan", "live setup disabled")
        let layout = StorageLayout(root: StorageLayout.defaultRoot)
        let profile = try ProviderProfile(id: UUID(uuidString: "2B0152EA-0094-4E86-A68F-6F9680EC406A")!, providerID: .claudeCode,
                                      name: "Main account", isolation: .system)
        let scope = try XCTUnwrap(ClaudeUsageScope.scope(for: profile, layout: layout))
        XCTAssertEqual(scope.scopeID, "default")
        let service = StatusLineSetupService(layout: layout)
        let plan = service.plan(for: scope)
        let settings = service.settingsURL(for: scope)
        let before = try? Data(contentsOf: settings)
        print("LIVE plan=\(Self.kind(plan.action)) canApply=\(plan.canApply) settingsDigest=\(before.map(StatusLineSetupService.digest)?.prefix(12) ?? "none")")
        guard mode == "apply", plan.canApply else { return }
        try service.apply(plan, consent: StatusLineConsent(confirming: plan))
        let after = try Data(contentsOf: settings)
        // Everything but statusLine must be byte-for-byte equivalent as JSON.
        try StatusLineSetupService.verify(before: before ?? Data("{}".utf8), after: after, command: plan.command)
        let manifest = try XCTUnwrap(service.loadManifest(scope))
        print("LIVE applied newDigest=\(StatusLineSetupService.digest(after).prefix(12)) backup=\(manifest.backupPath != nil) chained=\(manifest.originalCommandLiteral != nil)")
        XCTAssertEqual(service.plan(for: scope).action, .alreadyConfigured)
    }

    private static func kind(_ action: StatusLineSetupPlan.Action) -> String {
        switch action {
        case .install: "install"
        case .chain: "chain"
        case .alreadyConfigured: "alreadyConfigured"
        case let .manual(reason): "manual.\(reason.rawValue)"
        }
    }
}
