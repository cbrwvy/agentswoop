import Foundation
import XCTest
import CryptoKit
@testable import AgentSwoopCore
@testable import CodexSwoopCore

final class MigrationTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    var legacy: URL!
    var defaults: UserDefaults!
    var legacyDefaults: UserDefaults!
    let newDomain = "agentswoop.tests.new.\(UUID().uuidString)"
    let oldDomain = "agentswoop.tests.old.\(UUID().uuidString)"

    override func setUpWithError() throws {
        root = try TemporaryRoot()
        layout = StorageLayout(root: root.path("AgentSwoop"))
        legacy = root.path("CodexSwoop")
        defaults = UserDefaults(suiteName: newDomain)
        legacyDefaults = UserDefaults(suiteName: oldDomain)
    }
    override func tearDown() {
        defaults.removePersistentDomain(forName: newDomain)
        legacyDefaults.removePersistentDomain(forName: oldDomain)
        root.cleanup()
    }

    /// A synthetic CodexSwoop store: two profiles, environment references and a managed environment
    /// folder containing a stand-in sign-in file that must never be copied or modified.
    private func makeLegacyStore() throws -> [String: Data] {
        try PrivateDirectory.ensure(legacy)
        let files: [String: Data] = [
            "profiles.json": Data(#"{"profiles":[{"id":"A","name":"Main"},{"id":"B","name":"Second"}],"revision":4,"schemaVersion":1}"#.utf8),
            "environments.json": Data(#"{"associations":[],"revision":4,"schemaVersion":1}"#.utf8),
            "opening-journal.json": Data(#"{"revision":1}"#.utf8),
        ]
        for (name, data) in files { try data.write(to: legacy.appendingPathComponent(name)) }
        let environment = legacy.appendingPathComponent("Profiles/0a1b2c3d/codex-home")
        try FileManager.default.createDirectory(at: environment, withIntermediateDirectories: true)
        try Data("synthetic-session-placeholder".utf8).write(to: environment.appendingPathComponent("auth.json"))
        try Data().write(to: legacy.appendingPathComponent("metadata.lock"))
        return files
    }

    private func service() -> MigrationService {
        MigrationService(layout: layout, legacyRoot: legacy, legacyDefaultsDomain: oldDomain)
    }

    func testFreshInstallUsesAgentSwoopStorageForCodex() async throws {
        let result = try await service().run(newDefaults: defaults, seedProviders: [.claudeDesktop, .claudeCode])
        XCTAssertEqual(result.kind, .freshInstall)
        XCTAssertFalse(result.state.adoptedLegacyStore)
        XCTAssertEqual(result.state.codexStoreRoot, layout.providerDirectory(.codex).path)
        XCTAssertTrue(PrivateDirectory.isPrivate(layout.providerDirectory(.codex)))
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path), "nothing is created at the old location")
    }

    func testMigrationAdoptsTheLegacyStoreInPlaceWithAVerifiedBackup() async throws {
        let files = try makeLegacyStore()
        legacyDefaults.set("ru", forKey: "interfaceLanguage")
        legacyDefaults.set("/Applications/ChatGPT.app", forKey: "codexApplicationPath")
        let result = try await service().run(newDefaults: defaults, seedProviders: [.claudeDesktop, .claudeCode])

        XCTAssertEqual(result.kind, .migrated)
        XCTAssertTrue(result.state.adoptedLegacyStore)
        XCTAssertEqual(result.state.codexStoreRoot, legacy.path, "Codex profiles keep their store, paths and identities")
        for (name, data) in files {
            XCTAssertEqual(try Data(contentsOf: legacy.appendingPathComponent(name)), data, "\(name) is never rewritten")
        }
        XCTAssertEqual(try Data(contentsOf: legacy.appendingPathComponent("Profiles/0a1b2c3d/codex-home/auth.json")),
                       Data("synthetic-session-placeholder".utf8))

        let backup = layout.backupsURL.appendingPathComponent(try XCTUnwrap(result.state.backupName))
        let manifest = try JSONDecoder.iso.decode(MigrationBackupManifest.self, from: Data(contentsOf: backup.appendingPathComponent("manifest.json")))
        XCTAssertEqual(Set(manifest.files.map(\.name)), Set(files.keys))
        for entry in manifest.files {
            let copy = try Data(contentsOf: backup.appendingPathComponent(entry.name))
            XCTAssertEqual(copy, files[entry.name])
            XCTAssertEqual(SHA256.hash(data: copy).map { String(format: "%02x", $0) }.joined(), entry.sha256)
        }
        let backedUp = try FileManager.default.subpathsOfDirectory(atPath: backup.path)
        XCTAssertFalse(backedUp.contains { $0.contains("Profiles") || $0.contains("auth") }, "sign-in data is never copied")
        XCTAssertTrue(PrivateDirectory.isPrivate(backup))

        XCTAssertEqual(defaults.string(forKey: "interfaceLanguage"), "ru")
        XCTAssertEqual(Set(result.state.importedPreferences), ["interfaceLanguage", "codexApplicationPath"])
        let catalog = try await ProfileRegistry(layout: layout).load()
        XCTAssertEqual(catalog.profiles.map(\.providerID), [.claudeDesktop, .claudeCode])
    }

    func testMigrationIsIdempotent() async throws {
        _ = try makeLegacyStore()
        let first = try await service().run(newDefaults: defaults, seedProviders: [.claudeDesktop, .claudeCode])
        let registryBytes = try Data(contentsOf: layout.registryURL)
        for _ in 0..<3 {
            let again = try await service().run(newDefaults: defaults, seedProviders: [.claudeDesktop, .claudeCode])
            XCTAssertEqual(again.kind, .alreadyMigrated)
            XCTAssertEqual(again.state, first.state)
        }
        XCTAssertEqual(try Data(contentsOf: layout.registryURL), registryBytes, "no duplicated profiles")
        XCTAssertEqual(service().backups().count, 1, "no repeated backups")
    }

    func testExistingNewPreferencesAreNotOverwritten() async throws {
        _ = try makeLegacyStore()
        legacyDefaults.set("ru", forKey: "interfaceLanguage")
        defaults.set("en", forKey: "interfaceLanguage")
        let result = try await service().run(newDefaults: defaults, seedProviders: [])
        XCTAssertEqual(defaults.string(forKey: "interfaceLanguage"), "en")
        XCTAssertFalse(result.state.importedPreferences.contains("interfaceLanguage"))
    }

    func testFailedBackupRollsBackAndLeavesLegacyDataUntouched() async throws {
        let files = try makeLegacyStore()
        let unreadable = legacy.appendingPathComponent("profiles.json")
        chmod(unreadable.path, 0o000)
        defer { chmod(unreadable.path, 0o600) }
        do { _ = try await service().run(newDefaults: defaults, seedProviders: [.claudeCode]); XCTFail() }
        catch { XCTAssertEqual(error as? MigrationError, .backupFailed("profiles.json")) }
        XCTAssertNil(try service().currentState(), "no commit record after a failure")
        XCTAssertEqual(service().backups(), [], "partial backup removed")
        chmod(unreadable.path, 0o600)
        for (name, data) in files { XCTAssertEqual(try Data(contentsOf: legacy.appendingPathComponent(name)), data) }
        // Retrying after the cause is fixed succeeds.
        let retry = try await service().run(newDefaults: defaults, seedProviders: [.claudeCode])
        XCTAssertEqual(retry.kind, .migrated)
    }

    func testSymlinkedLegacyStoreIsRefused() async throws {
        let real = root.path("elsewhere"); try PrivateDirectory.ensure(real)
        try FileManager.default.createSymbolicLink(at: legacy, withDestinationURL: real)
        do { _ = try await service().run(newDefaults: defaults, seedProviders: []); XCTFail() }
        catch { XCTAssertEqual(error as? MigrationError, .unsafeLegacyStore) }
    }

    func testRollbackRestoresLegacyMetadataAndCanItselfBeUndone() async throws {
        let files = try makeLegacyStore()
        let result = try await service().run(newDefaults: defaults, seedProviders: [])
        let changed = Data(#"{"profiles":[],"revision":9,"schemaVersion":1}"#.utf8)
        try changed.write(to: legacy.appendingPathComponent("profiles.json"))
        let restored = try service().restoreLegacyMetadata(backupName: try XCTUnwrap(result.state.backupName))
        XCTAssertEqual(Set(restored), Set(files.keys))
        XCTAssertEqual(try Data(contentsOf: legacy.appendingPathComponent("profiles.json")), files["profiles.json"])
        let preRestore = try XCTUnwrap(service().backups().first { $0.hasPrefix("pre-restore") })
        XCTAssertEqual(try Data(contentsOf: layout.backupsURL.appendingPathComponent(preRestore).appendingPathComponent("profiles.json")), changed)
        XCTAssertThrowsError(try service().restoreLegacyMetadata(backupName: "../CodexSwoop"))
    }

    func testCorruptMigrationRecordFailsClosed() async throws {
        try PrivateDirectory.ensure(layout.root)
        try Data("garbage".utf8).write(to: layout.migrationStateURL)
        do { _ = try await service().run(newDefaults: defaults, seedProviders: []); XCTFail() }
        catch { XCTAssertEqual(error as? MigrationError, .stateUnreadable) }
    }
}

final class ClaudeConfigurationTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    override func setUpWithError() throws { root = try TemporaryRoot(); layout = StorageLayout(root: root.url) }
    override func tearDown() { root.cleanup() }

    func testClaudeDesktopIsolatedLaunchUsesItsOwnFoldersAndNoShell() throws {
        let provider = ClaudeDesktopProvider(inspector: MockProcessInspector(), home: URL(fileURLWithPath: "/Users/synthetic"))
        let profile = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        let installation = ProviderInstallation.installed(path: "/Applications/Claude.app", version: "1", identifier: ClaudeDesktopProvider.bundleIdentifier)
        let target = try provider.launchTarget(for: profile, layout: layout, installation: installation)
        guard case let .open(arguments) = target.plan.action else { return XCTFail() }
        let userData = try XCTUnwrap(provider.userDataFolder(for: profile, layout: layout)).path
        let code = try XCTUnwrap(provider.claudeCodeFolder(for: profile, layout: layout)).path
        XCTAssertEqual(arguments, ["-n", "-a", "/Applications/Claude.app", "--env", "CLAUDE_CONFIG_DIR=" + code,
                                   "--args", "--user-data-dir=" + userData])
        XCTAssertFalse(arguments.contains { $0.contains("CLAUDE_USER_DATA_DIR") }, "signed builds ignore it; never used")
        XCTAssertTrue(target.plan.relaunchForwardsToRunningInstance)
        try target.preflight()
        XCTAssertTrue(PrivateDirectory.isPrivate(URL(fileURLWithPath: userData)))
        XCTAssertTrue(PrivateDirectory.isPrivate(URL(fileURLWithPath: code)))
    }

    func testClaudeDesktopDefaultProfileUsesTheAppsOwnData() throws {
        let provider = ClaudeDesktopProvider(inspector: MockProcessInspector())
        let profile = try ProviderProfile(providerID: .claudeDesktop, name: "Main account", isolation: .system)
        let target = try provider.launchTarget(for: profile, layout: layout,
            installation: .installed(path: "/Applications/Claude.app", version: "1", identifier: "x"))
        guard case let .open(arguments) = target.plan.action else { return XCTFail() }
        XCTAssertEqual(arguments, ["-n", "-a", "/Applications/Claude.app"])
        XCTAssertEqual(provider.dataLocations(for: profile, layout: layout), [provider.defaultDataFolder])
    }

    func testClaudeCodeLauncherScriptQuotesEverything() throws {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let profile = try ProviderProfile(providerID: .claudeCode, name: "O'Brien $(rm -rf ~) `x`", isolation: .isolated)
        let installation = ProviderInstallation.installed(path: "/Users/synthetic/.local/bin/claude", version: "2", identifier: "x")
        let script = try provider.launcherScript(for: profile, layout: layout, installation: installation)
        let config = try XCTUnwrap(provider.configFolder(for: profile, layout: layout)).path
        XCTAssertTrue(script.hasPrefix("#!/bin/zsh -l\n"))
        XCTAssertTrue(script.contains("export CLAUDE_CONFIG_DIR=" + ShellQuoting.quote(config)))
        XCTAssertTrue(script.contains(ShellQuoting.quote("Claude Code — O'Brien $(rm -rf ~) `x`")))
        XCTAssertTrue(script.contains("exec '/Users/synthetic/.local/bin/claude'"))
        XCTAssertFalse(script.contains("$(rm -rf ~) `x`\n"), "the name only ever appears inside single quotes")
        XCTAssertEqual(ShellQuoting.quote("a'b"), "'a'\\''b'")

        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "printf %s " + ShellQuoting.quote("O'Brien $(echo pwned) `id`")]
        let pipe = Pipe(); shell.standardOutput = pipe
        try shell.run(); shell.waitUntilExit()
        XCTAssertEqual(String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self), "O'Brien $(echo pwned) `id`")
    }

    func testClaudeCodeDefaultProfileUnsetsTheVariable() throws {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let profile = try ProviderProfile(providerID: .claudeCode, name: "Main account", isolation: .system)
        let installation = ProviderInstallation.installed(path: "/usr/local/bin/claude", version: "2", identifier: "x")
        let script = try provider.launcherScript(for: profile, layout: layout, installation: installation)
        XCTAssertTrue(script.contains("unset CLAUDE_CONFIG_DIR"))
        XCTAssertEqual(provider.shellCommand(for: profile, layout: layout, installation: installation), "env -u CLAUDE_CONFIG_DIR '/usr/local/bin/claude'")
        let target = try provider.launchTarget(for: profile, layout: layout, installation: installation)
        guard case let .terminalScript(url, _) = target.plan.action else { return XCTFail() }
        XCTAssertTrue(layout.contains(url))
        XCTAssertFalse(target.plan.activatesExisting)
    }

    func testClaudeCodeSessionsAreCountedPerProfile() throws {
        let home = URL(fileURLWithPath: "/Users/synthetic")
        let inspector = MockProcessInspector()
        let versions = "/Users/synthetic/.local/share/claude/versions"
        let provider = ClaudeCodeCLIProvider(inspector: inspector, home: home)
        let second = try ProviderProfile(providerID: .claudeCode, name: "Second", isolation: .isolated)
        let main = try ProviderProfile(providerID: .claudeCode, name: "Main", isolation: .system)
        let config = try XCTUnwrap(provider.configFolder(for: second, layout: layout)).path
        inspector.set([process(1, versions + "/2.1.0"), process(2, versions + "/2.1.0"), process(3, versions + "/2.0.9"),
                       process(4, "/Users/synthetic/Library/Application Support/Claude/claude-code/2.1.0/claude")],
                      environments: [2: ["CLAUDE_CONFIG_DIR": config], 3: ["CLAUDE_CONFIG_DIR": config]])
        // Installation path cannot be resolved in a test sandbox; identify the versions folder directly.
        let installation = ProviderInstallation.installed(path: versions + "/2.1.0", version: "2.1.0", identifier: "x")
        XCTAssertTrue(provider.isCLIExecutable(versions + "/2.0.9", installation: installation), "older versions still running count")
        let mainSessions = provider.sessions(for: main, layout: layout, installation: installation).map(\.pid)
        let secondSessions = provider.sessions(for: second, layout: layout, installation: installation).map(\.pid)
        XCTAssertEqual(mainSessions, [1], "Claude Desktop's embedded copy (4) is not a CLI session")
        XCTAssertEqual(secondSessions, [2, 3])
    }
}

final class RedactionTests: XCTestCase {
    func testSecretsAndHomePathsAreRedacted() {
        // Secret-shaped values are assembled at runtime so the repository secret audit sees no literal.
        let bearer = "abcdefghijklmnop" + "1234"
        let anthropic = "sk-" + "ant-oat01-" + "SECRETSECRET"
        let openAI = "sk-" + "proj-" + "ABCDEFGHIJKLMNOPQRST"
        let github = "gh" + "p_" + "ABCDEFGHIJKLMNOPQRSTUVWX"
        let jwtSignature = "SflKxwRJ" + "SMeKKF2QT4fw"
        let text = """
        error: Authorization: \("Bear" + "er") \(bearer) token \(anthropic) and \(openAI)
        refresh_token=xyz123456 password: "hunter2" \(github) path /Users/synthetic/.codex/auth.json
        jwt \("ey" + "JhbGciOiJIUzI1").\("ey" + "JzdWIiOiIxMjM0").\(jwtSignature)
        """
        let redacted = Redaction.redact(text, home: "/Users/synthetic")
        for secret in [bearer, "SECRETSECRET", "ABCDEFGHIJKLMNOPQRST", "xyz123456", "hunter2",
                       github, jwtSignature, "/Users/synthetic"] {
            XCTAssertFalse(redacted.contains(secret), "leaked: \(secret)")
        }
        XCTAssertTrue(redacted.contains("~/.codex/auth.json"))
    }

    func testDiagnosticsNeverIncludeProfileNamesOrHomePaths() {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let diagnostics = ProviderDiagnostics(provider: provider,
            installation: .installed(path: home + "/.local/bin/claude", version: "2", identifier: "x"),
            profiles: [("Secret Client Name", .isolated, .running(pids: [1, 2]))])
        XCTAssertFalse(diagnostics.text.contains("Secret Client Name"))
        XCTAssertFalse(diagnostics.text.contains(home))
        XCTAssertTrue(diagnostics.text.contains("running (2 processes)"))
    }
}

extension JSONDecoder {
    static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
