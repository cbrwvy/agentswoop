import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Manual live check of the production Codex usage provider against this Mac's real profiles.
/// Skipped unless AGENTSWOOP_LIVE_USAGE_PROBE=1. It starts one read-only `codex app-server` per profile
/// (sequentially), prints only states and percentages, and never reads or prints credentials or account ids.
final class LiveCodexUsageProbe: XCTestCase {
    func testReadsEveryConfiguredCodexProfile() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["AGENTSWOOP_LIVE_USAGE_PROBE"] == "1", "live probe disabled")
        let store = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/CodexSwoop")
        let catalog = try JSONDecoder().decode(AssociationCatalog.self, from: Data(contentsOf: store.appendingPathComponent("environments.json")))
        let application = environment["AGENTSWOOP_LIVE_CODEX_APP"].map { URL(fileURLWithPath: $0) }
        let resolver = CodexExecutableResolver(applicationURL: application)
        let resolved = resolver.resolve()
        print("LIVE resolver: origin=\(resolved.map { $0.origin.rawValue } ?? "none")")
        let provider = CodexUsageProvider(resolver: { CodexExecutableResolver(applicationURL: application) })
        let validator = EnvironmentValidator()
        var fingerprints: [String: String] = [:]
        let now = Date()
        for (index, association) in catalog.associations.enumerated() where association.kind != .temporaryResearch {
            let target = UsageTarget(subject: UsageSubject(provider: .codex, profileID: association.profileID),
                                     location: .codex(home: URL(fileURLWithPath: association.codexHome), validate: { try validator.revalidate(association) }))
            let started = Date()
            XCTAssertNil(provider.preflight(target))
            let outcome = await provider.read(target, now: now)
            let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
            switch outcome {
            case let .measurement(measurement):
                let windows = measurement.limits.flatMap { limit in limit.windows.map { "\(limit.id)/\($0.id) \($0.durationMinutes.map(String.init) ?? "?")min used=\($0.usedPercent)% reset_in=\($0.timeUntilReset(at: now).map { "\(Int($0 / 60))min" } ?? "unknown")" } }
                print("LIVE profile#\(index + 1) kind=\(association.kind.rawValue) OK in \(seconds)s plan=\(measurement.plan ?? "-") windows=\(windows.count) allowed=\(String(describing: measurement.usageAllowed)) credits=\(measurement.balance != nil)")
                for line in windows { print("LIVE   \(line)") }
                fingerprints["#\(index + 1)"] = measurement.accountFingerprint
            case let .failure(failure):
                print("LIVE profile#\(index + 1) kind=\(association.kind.rawValue) FAILURE in \(seconds)s availability=\(failure.availability) note=\(failure.diagnostic ?? "-")")
            }
        }
        let distinct = Set(fingerprints.values.compactMap { $0 })
        print("LIVE profiles_with_account_evidence=\(fingerprints.count) distinct_accounts=\(distinct.count)")
    }
}
