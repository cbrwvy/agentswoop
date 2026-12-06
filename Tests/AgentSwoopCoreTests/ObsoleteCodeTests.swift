import Foundation
import XCTest

/// Guards the AS-008 clean-up: the CodexSwoop-era Desktop usage coordinator stays gone, and the
/// localization catalog carries no key that nothing references.
final class ObsoleteCodeTests: XCTestCase {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }

    private func swiftFiles(_ folder: String) throws -> [URL] {
        let base = root.appendingPathComponent(folder)
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        return walker.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "LocalizationCatalog.swift" }
    }

    func testTheOldDisabledUsageCoordinatorIsNotPartOfTheProduct() throws {
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Sources/CodexSwoopCore/UsageCoordinator.swift").path))
        for file in try swiftFiles("Sources") {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertFalse(text.contains("UsageCoordinator"), "\(file.lastPathComponent) still references the removed coordinator")
            XCTAssertFalse(text.contains("BlockedAccountUsageProvider"), "\(file.lastPathComponent)")
            XCTAssertFalse(text.contains("UsageViewState"), "\(file.lastPathComponent)")
        }
        let manager = try String(contentsOf: root.appendingPathComponent("Sources/AgentSwoop/ProfileManager.swift"), encoding: .utf8)
        XCTAssertFalse(manager.contains("usageRevision") || manager.contains("refreshUsage") || manager.contains("usageState"))
    }

    func testTheDormantCodexTransportAndTheirGatesRemainClosedAndPreserved() throws {
        // Historical evidence and the closed gates are kept: only the unused coordinator layer was removed.
        let usage = try String(contentsOf: root.appendingPathComponent("Sources/CodexSwoopCore/AccountUsage.swift"), encoding: .utf8)
        XCTAssertTrue(usage.contains("public static let liveEnabled = false"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Sources/CodexSwoopCore/OpeningOperationJournal.swift").path), "opening journal compatibility")
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("Sources/AgentSwoopCore/MigrationService.swift").path), "migration and rollback")
    }

    func testEveryLocalizationKeyIsReferenced() throws {
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Localization/catalog.json"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var text = ""
        for folder in ["Sources", "Tests"] { for file in try swiftFiles(folder) { text += try String(contentsOf: file, encoding: .utf8) + "\n" } }
        let unused = catalog.keys.filter { !text.contains("\"\($0)\"") }.sorted()
        XCTAssertEqual(unused, [], "remove unreferenced keys from Resources/Localization/catalog.json")
    }
}
