import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

final class JSONObjectTextTests: XCTestCase {
    private func edit(_ text: String, _ body: (JSONObjectText) -> [UInt8]?) -> String? {
        guard let object = JSONObjectText(Array(text.utf8)), let result = body(object) else { return nil }
        let output = String(decoding: result, as: UTF8.self)
        XCTAssertNotNil(try? JSONSerialization.jsonObject(with: Data(result)), "result must stay valid JSON: \(output)")
        return output
    }

    func testInsertMatchesIndentationAndKeepsEveryOtherByte() {
        XCTAssertEqual(edit("{\n    \"a\": 1,\n    \"b\": [1, 2]\n}\n") { $0.inserting(key: "statusLine", valueText: "{}") },
                       "{\n    \"statusLine\": {},\n    \"a\": 1,\n    \"b\": [1, 2]\n}\n")
        XCTAssertEqual(edit("{\"a\":1}") { $0.inserting(key: "k", valueText: "2") }, "{\"k\": 2, \"a\":1}")
        XCTAssertEqual(edit("{\n\t\"a\": 1\n}") { $0.inserting(key: "k", valueText: "2") }, "{\n\t\"k\": 2,\n\t\"a\": 1\n}")
        XCTAssertEqual(edit("{}") { $0.inserting(key: "k", valueText: "2") }, "{\n  \"k\": 2\n}")
    }

    func testRemoveFirstMiddleLastAndOnlyMember() {
        let text = "{\n  \"a\": 1,\n  \"b\": {\"x\": \"}\"},\n  \"c\": [1]\n}"
        XCTAssertEqual(edit(text) { $0.removing("a") }, "{\n  \"b\": {\"x\": \"}\"},\n  \"c\": [1]\n}")
        XCTAssertEqual(edit(text) { $0.removing("b") }, "{\n  \"a\": 1,\n  \"c\": [1]\n}")
        XCTAssertEqual(edit(text) { $0.removing("c") }, "{\n  \"a\": 1,\n  \"b\": {\"x\": \"}\"}\n}")
        XCTAssertEqual(edit("{\"only\": 1}") { $0.removing("only") }, "{\n}")
        XCTAssertNil(edit(text) { $0.removing("missing") })
    }

    func testReplaceValueTouchesOnlyThatValue() {
        let text = "{ \"a\" : \"x, }\\\" y\" ,\n  \"b\": 12345678901234567890,\n \"é\": null }"
        XCTAssertEqual(edit(text) { $0.replacingValue(of: "a", with: "\"new\"") }, "{ \"a\" : \"new\" ,\n  \"b\": 12345678901234567890,\n \"é\": null }")
        XCTAssertEqual(JSONObjectText(Array(text.utf8))?.members.map(\.key), ["a", "b", "é"])
    }

    func testOnlyStrictSingleObjectsAreAccepted() {
        for bad in ["", "[]", "{\"a\":1,}", "{\"a\":1} x", "{'a':1}", "{\"a\":1 // c\n}", "{/* c */\"a\":1}", "{\"a\":1,\"a\":2}", "{\"a\"}", "{\"a\":}", "\"s\"", "{\"a\":nul}"] {
            XCTAssertNil(JSONObjectText(Array(bad.utf8)), bad)
        }
        XCTAssertNotNil(JSONObjectText(Array(" \n{\"a\":[{\"b\":\"]}\"}]}\n ".utf8)))
    }

    func testStringLiteralRoundTrips() throws {
        for value in ["plain", "with \"quotes\" and \\ backslash", "slash/ and 'single' and $dollar", "line\nbreak\ttab", "ünïcode \u{1F600}"] {
            let literal = JSONObjectText.stringLiteral(value)
            XCTAssertEqual(try JSONSerialization.jsonObject(with: Data(literal.utf8), options: [.fragmentsAllowed]) as? String, value)
        }
        XCTAssertFalse(JSONObjectText.stringLiteral("a/b").contains("\\/"))
    }
}

final class StatusLineSetupTests: ClaudeFixtureTestCase {
    var service: StatusLineSetupService!
    override func setUpWithError() throws {
        try super.setUpWithError()
        try FileManager.default.removeItem(at: script)   // setup must install the helper itself
        service = StatusLineSetupService(layout: layout, now: { Date(timeIntervalSince1970: 1_789_990_000) })
    }

    private let original = "{\n    \"theme\": \"dark\",\n    \"permissions\": { \"allow\": [\"Bash(ls)\"] },\n    \"model\":\"opus\"  ,\n    \"big\": 12345678901234567890,\n    \"float\": 1.50\n}\n"

    private func settingsURL(_ scope: ClaudeUsageScope) -> URL { scope.configDirectory.appendingPathComponent("settings.json") }
    private func writeSettings(_ text: String, for scope: ClaudeUsageScope, mode: Int = 0o640) throws {
        try Data(text.utf8).write(to: settingsURL(scope))
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: settingsURL(scope).path)
    }
    private func text(_ scope: ClaudeUsageScope) throws -> String { try String(contentsOf: settingsURL(scope), encoding: .utf8) }
    private func apply(_ plan: StatusLineSetupPlan) throws { try service.apply(plan, consent: StatusLineConsent(confirming: plan)) }
    private func remove(_ scope: ClaudeUsageScope) throws {
        let plan = service.removalPlan(for: scope)
        try service.remove(plan, consent: StatusLineConsent(planFingerprint: plan.fingerprint))
    }

    func testSharedDefaultFolderIsDisclosedAndSetUpStateIsReadFromTheRecord() throws {
        L10n.setSessionLanguage(.english)
        let shared = try scope(.claudeDesktop, isolation: .system)
        XCTAssertEqual(shared.scopeID, "default")
        XCTAssertFalse(service.isSetUp(shared))
        let plan = service.plan(for: shared)
        XCTAssertTrue(plan.changes.contains(L10n.text("usage.setup.change.shared")), "the shared ~/.claude folder is stated before consent")
        try apply(plan)
        XCTAssertTrue(service.isSetUp(shared), "the profile menu can offer Remove without any usage switch being on")
        XCTAssertTrue(service.removalPlan(for: shared).changes.contains(L10n.text("usage.setup.change.shared")))
        let isolated = try scope()
        XCTAssertFalse(service.plan(for: isolated).changes.contains(L10n.text("usage.setup.change.shared")), "isolated profiles do not share a folder")
        XCTAssertFalse(service.isSetUp(isolated))
        try remove(shared)
        XCTAssertFalse(service.isSetUp(shared))
    }

    func testPlanningIsReadOnly() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        let before = try FileManager.default.attributesOfItem(atPath: settingsURL(scope).path)[.modificationDate] as? Date
        let plan = service.plan(for: scope)
        XCTAssertEqual(plan.action, .install)
        XCTAssertTrue(plan.canApply)
        XCTAssertFalse(plan.changes.isEmpty)
        XCTAssertEqual(try text(scope), original)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: settingsURL(scope).path)[.modificationDate] as? Date, before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: layout.usageURL.path), "no storage is created while planning")
        XCTAssertFalse(FileManager.default.fileExists(atPath: service.helperURL.path))
    }

    func testInstallChangesOnlyTheStatusLineMemberAndIsFullyReversible() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        let plan = service.plan(for: scope)
        try apply(plan)
        let after = try text(scope)
        XCTAssertNotEqual(after, original)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(after.utf8)) as? [String: Any])
        let statusLine = try XCTUnwrap(object["statusLine"] as? [String: Any])
        XCTAssertEqual(statusLine["type"] as? String, "command")
        XCTAssertEqual(statusLine["command"] as? String, plan.command)
        // Every other byte of the user's file is untouched: removing the inserted member restores the original text.
        XCTAssertEqual(try text(scope).replacingOccurrences(of: "    \"statusLine\": {\"type\": \"command\", \"command\": \(JSONObjectText.stringLiteral(plan.command))},\n", with: ""), original)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: settingsURL(scope).path)[.posixPermissions] as? Int, 0o640, "the file's mode is preserved")
        // Artifacts: helper, backup, record.
        XCTAssertEqual(try String(contentsOf: service.helperURL, encoding: .utf8), ClaudeStatusLineHelper.script)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: service.helperURL.path)[.posixPermissions] as? Int, 0o700)
        let backups = try FileManager.default.contentsOfDirectory(at: scope.cacheDirectory.appendingPathComponent("backups"), includingPropertiesForKeys: nil)
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try String(contentsOf: backups[0], encoding: .utf8), original, "the backup is the exact original")
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: backups[0].path)[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(service.plan(for: scope).action, .alreadyConfigured)
        XCTAssertThrowsError(try apply(service.plan(for: scope)), "an applied setup is not applied twice")
        // Removal restores the original bytes.
        try remove(scope)
        XCTAssertEqual(try text(scope), original)
        XCTAssertEqual(service.removalPlan(for: scope).action, .notSetUp)
    }

    func testExistingCommandIsChainedWithoutBeingExecutedAndRestoredExactly() throws {
        let scope = try scope()
        let marker = root.path("must-not-exist")
        let chained = "{\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \"touch '\(marker.path)'; cat\",\n    \"padding\": 2\n  },\n  \"other\": true\n}\n"
        try writeSettings(chained, for: scope)
        let plan = service.plan(for: scope)
        guard case let .chain(originalCommand) = plan.action else { return XCTFail("\(plan.action)") }
        XCTAssertEqual(originalCommand, "touch '\(marker.path)'; cat")
        XCTAssertTrue(plan.command.hasSuffix("--chain " + ShellQuoting.quote(originalCommand)))
        try apply(plan)
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path), "setup never runs the existing command")
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(try text(scope).utf8)) as? [String: Any])
        let statusLine = try XCTUnwrap(object["statusLine"] as? [String: Any])
        XCTAssertEqual(statusLine["padding"] as? Int, 2, "other statusLine fields are preserved")
        XCTAssertEqual(object["other"] as? Bool, true)
        XCTAssertEqual(statusLine["command"] as? String, plan.command)
        try remove(scope)
        XCTAssertEqual(try text(scope), chained, "the original command is restored byte for byte")
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
    }

    func testRemovalDoesNotOverwriteUnrelatedChangesMadeAfterSetup() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        try apply(service.plan(for: scope))
        var edited = try text(scope).replacingOccurrences(of: "\"theme\": \"dark\"", with: "\"theme\": \"light\"")
        edited = edited.replacingOccurrences(of: "\"float\": 1.50", with: "\"float\": 1.50,\n    \"added\": \"later\"")
        try writeSettings(edited, for: scope)
        try remove(scope)
        let result = try text(scope)
        XCTAssertTrue(result.contains("\"theme\": \"light\""))
        XCTAssertTrue(result.contains("\"added\": \"later\""))
        XCTAssertFalse(result.contains("statusLine"))
        XCTAssertNotNil(try? JSONSerialization.jsonObject(with: Data(result.utf8)))
    }

    func testRemovalRefusesWhenTheStatusLineWasEditedAfterSetup() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        try apply(service.plan(for: scope))
        let command = service.plan(for: scope).command
        let edited = try text(scope).replacingOccurrences(of: JSONObjectText.stringLiteral(command), with: "\"my-own-line.sh\"")
        try writeSettings(edited, for: scope)
        let plan = service.removalPlan(for: scope)
        guard case .manual = plan.action else { return XCTFail("\(plan.action)") }
        XCTAssertFalse(plan.canApply)
        XCTAssertThrowsError(try service.remove(plan, consent: StatusLineConsent(planFingerprint: plan.fingerprint)))
        XCTAssertEqual(try text(scope), edited, "an edited statusLine is never touched")
    }

    func testRemovalWhenTheSettingIsAlreadyGoneOnlyForgetsTheRecord() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        try apply(service.plan(for: scope))
        try writeSettings(original, for: scope)   // the owner removed it by hand
        XCTAssertEqual(service.removalPlan(for: scope).action, .forgetSetupRecord)
        try remove(scope)
        XCTAssertEqual(try text(scope), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scope.manifestURL.path))
    }

    func testNothingChangesWithoutMatchingConsentOrWithAStalePlan() throws {
        let scope = try scope(isolation: .system)
        try writeSettings(original, for: scope)
        let plan = service.plan(for: scope)
        XCTAssertThrowsError(try service.apply(plan, consent: StatusLineConsent(planFingerprint: "something-else"))) {
            XCTAssertEqual($0 as? StatusLineSetupError, .consentMissing)
        }
        XCTAssertEqual(try text(scope), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: scope.manifestURL.path))
        // The file changes after the plan was shown: the plan must not be applied.
        let changed = original.replacingOccurrences(of: "opus", with: "sonnet")
        try writeSettings(changed, for: scope)
        XCTAssertThrowsError(try apply(plan)) { XCTAssertEqual($0 as? StatusLineSetupError, .settingsChanged) }
        XCTAssertEqual(try text(scope), changed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: service.helperURL.path), "no helper is installed by a refused apply")
    }

    func testUnsupportedSettingsFallBackToManualInstructionsAndNeverChange() throws {
        let scope = try scope(isolation: .system)
        let cases: [(String, StatusLineSetupPlan.ManualReason)] = [
            ("not json", .settingsNotStrictJSON), ("[1]", .settingsNotStrictJSON), ("{\"a\":1, // c\n\"b\":2}", .settingsNotStrictJSON),
            ("{\"a\":1,\"a\":2}", .settingsNotStrictJSON),
            ("{\"statusLine\": \"just a string\"}", .statusLineNotCommand),
            ("{\"statusLine\": {\"type\": \"other\", \"command\": \"x\"}}", .statusLineNotCommand),
            ("{\"statusLine\": {\"type\": \"command\"}}", .statusLineNotCommand),
            ("{\"statusLine\": {\"type\": \"command\", \"command\": \"\"}}", .statusLineNotCommand),
            ("{\"statusLine\": {\"type\": \"command\", \"command\": \(JSONObjectText.stringLiteral(ShellQuoting.quote(service.helperURL.path) + " --scope other --config /x --cache /y"))}}", .conflictingSetup),
        ]
        for (content, reason) in cases {
            try writeSettings(content, for: scope)
            let plan = service.plan(for: scope)
            XCTAssertEqual(plan.action, .manual(reason), content)
            XCTAssertFalse(plan.canApply)
            XCTAssertTrue(plan.manualInstructions.contains("statusLine"))
            XCTAssertThrowsError(try apply(plan), content)
            XCTAssertEqual(try text(scope), content, "unsupported settings are never modified")
        }
        // A symbolic link is never followed.
        try FileManager.default.removeItem(at: settingsURL(scope))
        let target = root.path("elsewhere.json")
        try Data("{}".utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: settingsURL(scope), withDestinationURL: target)
        XCTAssertEqual(service.plan(for: scope).action, .manual(.settingsUnsafe))
    }

    func testFolderValidation() throws {
        // An isolated scope whose folder is not inside AgentSwoop's storage.
        let outside = ClaudeUsageScope(scopeID: UUID().uuidString.lowercased(), sessionClass: .cli, configDirectory: root.path("outside"),
                                       cacheDirectory: layout.usageURL.appendingPathComponent("claude/x"))
        XCTAssertEqual(service.plan(for: outside).action, .manual(.configFolderUnsafe))
        // The default folder must already exist (Claude creates it); setup does not invent it.
        try FileManager.default.removeItem(at: home.appendingPathComponent(".claude"))
        let system = try XCTUnwrap(ClaudeUsageScope.scope(for: profile(.claudeCode, "Main", .system), layout: layout, home: home))
        XCTAssertEqual(service.plan(for: system).action, .manual(.configFolderMissing))
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appendingPathComponent(".claude").path))
    }

    func testMissingSettingsFileIsCreatedPrivatelyAndRemovalLeavesValidJSON() throws {
        let scope = try scope()
        let plan = service.plan(for: scope)
        XCTAssertEqual(plan.action, .install); XCTAssertNil(plan.settingsDigest)
        try apply(plan)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: settingsURL(scope).path)[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(service.removalPlan(for: scope).action, .deleteStatusLine)
        try remove(scope)
        let object = try JSONSerialization.jsonObject(with: Data(try text(scope).utf8)) as? [String: Any]
        XCTAssertEqual(object?.isEmpty, true)
    }

    func testInstalledCommandWorksEndToEndThroughTheShellWithSpacesInThePath() throws {
        let scope = try scope()
        try writeSettings("{\n  \"statusLine\": {\"type\": \"command\", \"command\": \"printf 'ORIG:'; cat\"}\n}\n", for: scope)
        let plan = service.plan(for: scope)
        try apply(plan)
        XCTAssertTrue(plan.command.contains("Application Support"))
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(try text(scope).utf8)) as? [String: Any])
        let command = try XCTUnwrap((object["statusLine"] as? [String: Any])?["command"] as? String)
        let input = #"{"rate_limits":{"five_hour":{"used_percentage":7,"resets_at":1790003600}}}"# + "\n"
        let run = try runShell(["-c", command], input: input, environment: environment(for: scope))
        XCTAssertEqual(run.output, "ORIG:" + input, "the original statusLine output is unchanged")
        XCTAssertEqual(run.status, 0)
        guard case let .measurement(value) = ClaudeUsageProvider.read(scope: scope, now: Date()) else { return XCTFail("no cache written") }
        XCTAssertEqual(value.windows.map(\.usedPercent), [7])
    }

    func testTheRealUserConfigurationIsNeverReferencedByTests() {
        // Guard: fixtures use a temporary home; the planner never falls back to the real one.
        XCTAssertTrue(home.path.hasPrefix("/private/tmp/"))
        XCTAssertNotEqual(home.path, FileManager.default.homeDirectoryForCurrentUser.path)
    }
}

private func runShell(_ arguments: [String], input: String, environment: [String: String]) throws -> (output: String, status: Int32) {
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
    return (String(decoding: data, as: UTF8.self), process.terminationStatus)
}
