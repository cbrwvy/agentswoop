import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

/// Fake application bundle (Info.plist + executable file) inside a temporary root.
@discardableResult
func makeBundle(at url: URL, identifier: String, executable: String, version: String? = "1.0", build: String? = "1") throws -> URL {
    let macOS = url.appendingPathComponent("Contents/MacOS", isDirectory: true)
    try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
    var info: [String: Any] = ["CFBundleIdentifier": identifier, "CFBundleExecutable": executable]
    if let version { info["CFBundleShortVersionString"] = version }
    if let build { info["CFBundleVersion"] = build }
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        .write(to: url.appendingPathComponent("Contents/Info.plist"))
    let binary = macOS.appendingPathComponent(executable)
    try Data("#!/bin/sh\n".utf8).write(to: binary)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
    return binary
}

// MARK: - Version independence (permanent product requirement)

/// "Application versions are informational metadata, never authorization gates for otherwise valid
/// operations." Every provider must keep detecting, launching and activating whatever version is
/// installed. See docs/PROVIDERS.md, "Version independence".
final class VersionIndependenceTests: XCTestCase {
    var root: TemporaryRoot!
    override func setUpWithError() throws { root = try TemporaryRoot() }
    override func tearDown() { root.cleanup() }

    /// Newer, older, unknown, malformed, oversized and missing version metadata, plus changed builds.
    static let versionVariants: [(version: String?, build: String?)] = [
        ("99.9999.99999", "999999"), ("0.0.1", "1"), ("Unknown", "Unknown"), ("26..x-beta", "build-🙂"),
        ("", ""), (String(repeating: "9", count: 200), "1"), ("26.1123.101703", "33106"), (nil, nil), ("1.0", nil)
    ]

    func testCodexDetectionAndLaunchTargetForEveryVersionVariant() async throws {
        for (index, variant) in Self.versionVariants.enumerated() {
            let bundle = root.path("v\(index)/ChatGPT.app")
            try makeBundle(at: bundle, identifier: CodexBundleInspector.bundleIdentifier, executable: "ChatGPT",
                           version: variant.version, build: variant.build)
            let found = try XCTUnwrap(CodexBundleInspector.inspect(bundle), "version \(variant) must still be detected")
            let detected = CodexProvider(inspector: MockProcessInspector(), home: root.path("home"))
                .detectInstallation(preferredPath: bundle.path)
            XCTAssertTrue(detected.isInstalled)
            let store = ProfileStore(root: root.path("v\(index)/store"))
            let profile = try await store.create(name: "Fixture").profiles[0]
            let managed = try await store.prepareManagedEnvironment(profileID: profile.id)
            let target = try CodexProvider(inspector: MockProcessInspector()).launchTarget(
                profileID: profile.id, name: "Fixture", association: managed, installation: found, validator: EnvironmentValidator())
            guard case let .open(arguments) = target.plan.action else { return XCTFail("Open must stay a real launch") }
            XCTAssertTrue(arguments.contains(bundle.path))
        }
    }

    func testCodexOwnershipIgnoresVersionAndBuild() {
        let managed = association(kind: .managed, home: "/r/a/home", electron: "/r/a/electron")
        let standard = association(kind: .standardExternal, home: "/Users/synthetic/.codex", electron: "/Users/synthetic/Library/Application Support/Codex")
        let paths = ["/Applications/ChatGPT.app/Contents/MacOS/ChatGPT", "/private/var/folders/x/ChatGPT.app/Contents/MacOS/ChatGPT",
                     "/Applications/Other.app/Contents/MacOS/ChatGPT", "/Applications/ChatGPT.app/Contents/MacOS/sub/ChatGPT"]
        let reference = CodexInstallation(url: URL(fileURLWithPath: "/Applications/ChatGPT.app"), version: "1", build: "1")
        for variant in Self.versionVariants {
            let other = CodexInstallation(url: reference.url, version: variant.version ?? "Unknown", build: variant.build ?? "Unknown")
            for association in [managed, standard] {
                let before = CodexProvider.candidateFilter(installation: reference, association: association)
                let after = CodexProvider.candidateFilter(installation: other, association: association)
                XCTAssertEqual(paths.map(before), paths.map(after), "process detection must not depend on the version")
            }
        }
    }

    func testCodexUpdateBetweenLaunchesStillActivatesTheRunningInstance() async throws {
        let bundle = root.path("ChatGPT.app")
        try makeBundle(at: bundle, identifier: CodexBundleInspector.bundleIdentifier, executable: "ChatGPT", version: "26.1027.30824", build: "22943")
        let managed = association(kind: .managed, home: "/r/a/home", electron: "/r/a/electron")
        let inspector = MockProcessInspector()
        inspector.set([process(41, bundle.resolvingSymlinksInPath().path + "/Contents/MacOS/ChatGPT", ["--user-data-dir=/r/a/electron"])])
        for (version, build) in [("26.1027.30824", "22943"), ("26.1123.101703", "33106"), ("garbage", "?")] {
            try makeBundle(at: bundle, identifier: CodexBundleInspector.bundleIdentifier, executable: "ChatGPT", version: version, build: build)
            let installation = try XCTUnwrap(CodexBundleInspector.inspect(bundle))
            let actions = MockActions(); actions.windowPIDs = [41]
            let target = LaunchTarget(profileID: managed.profileID, displayName: "A",
                                      plan: LaunchPlan(action: .open(arguments: ["-n"]), activatesExisting: true),
                                      owners: { CodexProvider(inspector: inspector).owners(of: managed, installation: installation) })
            let outcome = try await LaunchService(actions: actions).open(target)
            XCTAssertEqual(outcome, .activated(pid: 41), "Codex \(version) must activate the profile's instance")
        }
    }

    func testClaudeDesktopLaunchesAndActivatesForEveryVersionVariant() async throws {
        let layout = StorageLayout(root: root.path("AgentSwoop"))
        let inspector = MockProcessInspector()
        let provider = ClaudeDesktopProvider(inspector: inspector, home: root.path("home"))
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        let bundle = root.path("Claude.app")
        for variant in Self.versionVariants {
            let executable = try makeBundle(at: bundle, identifier: ClaudeDesktopProvider.bundleIdentifier, executable: "Claude",
                                            version: variant.version, build: variant.build).resolvingSymlinksInPath().path
            let installation = provider.detectInstallationForTests(bundle)
            XCTAssertTrue(installation.isInstalled, "Claude \(variant) must still be detected")
            let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout)).path
            inspector.set([process(300, executable, ["--user-data-dir=" + userData])])
            let actions = MockActions(); actions.windowPIDs = [300]
            let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
            let outcome = try await LaunchService(actions: actions).open(target)
            XCTAssertEqual(outcome, .activated(pid: 300))
            inspector.set([])
            let launchActions = MockActions()
            _ = try? await LaunchService(actions: launchActions).open(
                try provider.launchTarget(for: isolated, layout: layout, installation: installation))
            XCTAssertEqual(launchActions.openCount, 1, "with no instance running, Open performs a real launch")
        }
    }

    func testClaudeCodeNewSessionForUnknownVersionsUsesTheStableCommandPath() throws {
        let layout = StorageLayout(root: root.path("AgentSwoop"))
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector(), home: root.path("home"))
        let profile = try ProviderProfile(providerID: .claudeCode, name: "Client", isolation: .isolated)
        for version in ["2.1.318", "unknown", "", "9999.0.0-nightly"] {
            let installation = ProviderInstallation.installed(path: root.path("home/.local/bin/claude").path, version: version,
                                                              identifier: root.path("home/.local/share/claude/versions/\(version)").path)
            let script = try provider.launcherScript(for: profile, layout: layout, installation: installation)
            XCTAssertTrue(script.contains("exec '" + root.path("home/.local/bin/claude").path + "'"),
                          "the launcher must call the stable command, not a version-specific path that an update may remove")
            XCTAssertFalse(script.contains("versions/"))
            XCTAssertNoThrow(try provider.launchTarget(for: profile, layout: layout, installation: installation))
        }
    }

    /// A session started before a CLI update keeps running from the old version's file.
    func testClaudeCodeSessionsAreStillDetectedAfterACLIUpdate() {
        let home = root.path("home")
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector(), home: home)
        let versions = home.appendingPathComponent(".local/share/claude/versions")
        try? FileManager.default.createDirectory(at: versions, withIntermediateDirectories: true)
        let newer = versions.appendingPathComponent("2.2.0")
        FileManager.default.createFile(atPath: newer.path, contents: Data())
        let link = home.appendingPathComponent(".local/bin/claude")
        try? FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.createSymbolicLink(at: link, withDestinationURL: newer)
        let installation = ProviderInstallation.installed(path: link.path, version: "2.2.0", identifier: newer.path)
        let old = versions.resolvingSymlinksInPath().appendingPathComponent("2.1.318").path
        XCTAssertTrue(provider.isCLIExecutable(old, installation: installation))
    }

    func testNoVersionApprovalSurvivesInTheCatalog() throws {
        let catalogURL = repositoryRoot.appendingPathComponent("Resources/Localization/catalog.json")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: catalogURL)) as? [String: Any])
        for key in catalog.keys {
            XCTAssertFalse(key.lowercased().contains("compat"), "\(key): no compatibility notices or approvals")
            XCTAssertFalse(key.hasSuffix(".unverified") && key.contains("codex"), key)
        }
        let english = catalog.values.compactMap { ($0 as? [String: Any])?["en"] as? String }
        for phrase in ["reviewed build", "version hasn't been verified", "compatibility review", "Compatibility not confirmed"] {
            XCTAssertFalse(english.contains { $0.localizedCaseInsensitiveContains(phrase) }, "user-facing text must not gate on versions: \(phrase)")
        }
    }

    /// Static guard against reintroducing version gates in production code. Comparisons of
    /// AgentSwoop's own storage formats (schema and migration versions) are the only exceptions.
    func testProductionSourcesContainNoVersionGates() throws {
        let banned = ["ReviewedCodexBuild", "CodexCompatibility", "compatibilityNotice", "minimumSupportedVersion",
                      "supportedVersions", "testedVersions", "versionAllowlist", "reviewedVersion", "reviewedBuild",
                      "permitsClosingOtherInstances", "== journalBuild", "== record.buildFingerprint"]
        let comparison = try NSRegularExpression(pattern:
            #"(\.version|\.build|cliVersion|\bversion|\bbuild)\s*(==|!=|<=|>=|<|>)|(==|!=|<=|>=)\s*[\w.]*(\.version|\.build)\b"#)
        let sources = repositoryRoot.appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "LocalizationCatalog.swift" }
        XCTAssertGreaterThan(files.count, 20)
        var findings: [String] = []
        for file in files {
            for (number, line) in try String(contentsOf: file, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let text = String(line)
                if text.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                for token in banned where text.contains(token) { findings.append("\(file.lastPathComponent):\(number + 1) \(token)") }
                let range = NSRange(text.startIndex..., in: text)
                if comparison.firstMatch(in: text, range: range) != nil,
                   !text.contains("Schema"), !text.contains("MigrationState") {
                    findings.append("\(file.lastPathComponent):\(number + 1) \(text.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        XCTAssertEqual(findings, [], "versions are informational metadata, never authorization gates")
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
}

// MARK: - Activation after application updates

final class UpdateResilienceTests: XCTestCase {
    var root: TemporaryRoot!
    override func setUpWithError() throws { root = try TemporaryRoot() }
    override func tearDown() { root.cleanup() }

    func testCodexInstanceKeepsBeingActivatedAfterAnUpdateRenamesTheExecutable() async throws {
        let bundle = root.path("ChatGPT.app")
        try makeBundle(at: bundle, identifier: CodexBundleInspector.bundleIdentifier, executable: "Codex")
        let updated = try XCTUnwrap(CodexBundleInspector.inspect(bundle))
        let managed = association(kind: .managed, home: "/r/a/home", electron: "/r/a/electron")
        let inspector = MockProcessInspector()
        // Started before the update, from the previous executable name in the same bundle.
        inspector.set([process(41, bundle.resolvingSymlinksInPath().path + "/Contents/MacOS/ChatGPT", ["--user-data-dir=/r/a/electron"])])
        let owners = CodexProvider(inspector: inspector).owners(of: managed, installation: updated)
        XCTAssertEqual(owners.map(\.pid), [41])

        let actions = MockActions(); actions.windowPIDs = [41]
        let target = LaunchTarget(profileID: managed.profileID, displayName: "A",
                                  plan: LaunchPlan(action: .open(arguments: ["-n"]), activatesExisting: true),
                                  owners: { CodexProvider(inspector: inspector).owners(of: managed, installation: updated) })
        let outcome = try await LaunchService(actions: actions).open(target)
        XCTAssertEqual(outcome, .activated(pid: 41))
        XCTAssertEqual(actions.openCount, 0, "no duplicate instance after an update")
    }

    func testManagedInstanceRunningFromAReplacedBundleIsStillItsOwner() {
        let installation = CodexInstallation(url: URL(fileURLWithPath: "/Applications/ChatGPT.app"), version: "2")
        let managed = association(kind: .managed, home: "/r/a/home", electron: "/r/a/electron")
        let standard = association(kind: .standardExternal, home: "/Users/synthetic/.codex", electron: "/Users/synthetic/Library/Application Support/Codex")
        let moved = "/private/var/folders/xy/T/ShipIt.123/ChatGPT.app/Contents/MacOS/ChatGPT"
        let filterManaged = CodexProvider.candidateFilter(installation: installation, association: managed)
        let filterStandard = CodexProvider.candidateFilter(installation: installation, association: standard)
        XCTAssertTrue(filterManaged(moved))
        XCTAssertFalse(filterStandard(moved), "the standard profile has no distinctive switch; exact bundle only")
        XCTAssertTrue(filterStandard("/Applications/ChatGPT.app/Contents/MacOS/ChatGPT"))
        XCTAssertFalse(filterManaged("/Applications/ChatGPT.app/Contents/Frameworks/X.framework/Helpers/ChatGPT Helper.app/Contents/MacOS/ChatGPT Helper"))
        XCTAssertFalse(filterManaged("/Applications/ChatGPT.app/Contents/MacOS/sub/ChatGPT"))
        // A moved process still needs the profile's exact data folder to be an owner.
        let processes = [process(1, moved, ["--user-data-dir=/r/a/electron"]), process(2, moved, ["--user-data-dir=/r/b/electron"])]
        XCTAssertEqual(CodexProvider.owners(of: managed, among: processes.filter { filterManaged($0.executablePath) }).map(\.pid), [1])
    }

    func testClaudeCandidateFilterOnlyWidensForIsolatedProfiles() {
        let exact = "/Applications/Claude.app/Contents/MacOS/Claude"
        let isolated = ClaudeDesktopProvider.candidateFilter(executable: exact, executableName: "Claude", isolated: true)
        let standard = ClaudeDesktopProvider.candidateFilter(executable: exact, executableName: "Claude", isolated: false)
        let moved = "/private/var/folders/a/Claude.app/Contents/MacOS/Claude"
        XCTAssertTrue(isolated(moved)); XCTAssertFalse(standard(moved))
        XCTAssertTrue(standard(exact))
        XCTAssertFalse(isolated("/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper"))
    }
}

// MARK: - Claude Desktop launch and cross-profile ownership

final class ClaudeDesktopReliabilityTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    var bundle: URL!
    var executable: String!
    let inspector = MockProcessInspector()

    override func setUpWithError() throws {
        root = try TemporaryRoot()
        layout = StorageLayout(root: root.path("AgentSwoop"))
        bundle = root.path("Claude.app")
        executable = try makeBundle(at: bundle, identifier: ClaudeDesktopProvider.bundleIdentifier, executable: "Claude")
            .resolvingSymlinksInPath().path
    }
    override func tearDown() { root.cleanup() }

    private var provider: ClaudeDesktopProvider { ClaudeDesktopProvider(inspector: inspector, home: root.path("home")) }
    private var installation: ProviderInstallation { provider.detectInstallationForTests(bundle) }

    func testIsolatedProfileNeverActivatesTheDefaultInstance() async throws {
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        inspector.set([process(100, executable)])  // only the default account is running
        let actions = MockActions(); actions.windowPIDs = [100]
        let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout)).path
        actions.onOpen = { [inspector, executable] in inspector.add(process(200, executable!, ["--user-data-dir=" + userData])) }
        let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
        let outcome = try await LaunchService(actions: actions).open(target)
        XCTAssertEqual(outcome, .launched(pid: 200))
        XCTAssertFalse(actions.activated.contains(100), "another profile's window is never brought forward")
        XCTAssertEqual(actions.openCalls.first?.prefix(2), ["-n", "-a"])
        XCTAssertEqual(provider.otherInstances(than: isolated, layout: layout, installation: installation).map(\.pid), [100])
    }

    func testDefaultProfileNeverActivatesAnIsolatedInstance() async throws {
        let main = try ProviderProfile(providerID: .claudeDesktop, name: "Main account", isolation: .system)
        inspector.set([process(300, executable, ["--user-data-dir=/somewhere/user-data"])])
        let actions = MockActions()
        actions.onOpen = { [inspector, executable] in inspector.add(process(301, executable!)) }
        let target = try provider.launchTarget(for: main, layout: layout, installation: installation)
        guard case let .open(arguments) = target.plan.action else { return XCTFail() }
        XCTAssertEqual(arguments.first, "-n", "without -n Launch Services would activate the isolated instance")
        XCTAssertFalse(arguments.contains("--env"), "the default profile's configuration is untouched")
        let outcome = try await LaunchService(actions: actions).open(target)
        XCTAssertEqual(outcome, .launched(pid: 301))
        XCTAssertFalse(actions.activated.contains(300))
    }

    func testRepeatedClicksOnAWindowlessOwnedInstanceForwardInsteadOfDuplicating() async throws {
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout)).path
        inspector.set([process(400, executable, ["--user-data-dir=" + userData])])
        let actions = MockActions()  // running, no window
        let service = LaunchService(actions: actions)
        for _ in 0..<3 {
            let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
            let outcome = try await service.open(target)
            XCTAssertEqual(outcome, .activated(pid: 400), "the same instance; the app reopens its window")
        }
        XCTAssertEqual(actions.openCount, 3, "each click is a real attempt (forwarded by the single-instance lock)")
        XCTAssertEqual(inspector.processes { _ in true }.count, 1, "no duplicate process")
    }

    func testUndeliveredLaunchIsReportedAndRetryWorks() async throws {
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        inspector.set([process(500, executable)])
        let actions = MockActions()
        let service = LaunchService(actions: actions)
        let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
        let first = try await service.open(target)
        XCTAssertEqual(first, .launchRequested, "macOS accepted the request, but the profile's instance never appeared")
        let isInFlight = await service.isInFlight(isolated.id)
        XCTAssertFalse(isInFlight, "a failed attempt never blocks the next click")
        let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout)).path
        actions.onOpen = { [inspector, executable] in inspector.add(process(501, executable!, ["--user-data-dir=" + userData])) }
        let second = try await service.open(target)
        XCTAssertEqual(second, .launched(pid: 501))
    }

    func testEmbeddedClaudeCodeConfigurationIsPassedAndReportedSeparately() throws {
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second", isolation: .isolated)
        let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
        guard case let .open(arguments) = target.plan.action else { return XCTFail() }
        let code = try XCTUnwrap(provider.claudeCodeFolder(for: isolated, layout: layout))
        let envIndex = try XCTUnwrap(arguments.firstIndex(of: "--env"))
        XCTAssertEqual(arguments[envIndex + 1], "CLAUDE_CONFIG_DIR=" + code.path)
        XCTAssertLessThan(envIndex, try XCTUnwrap(arguments.firstIndex(of: "--args")), "an open option, not an app argument")
        XCTAssertTrue(layout.contains(code))
        XCTAssertNotEqual(code.standardizedFileURL.path, root.path("home/.claude").path)
        // Static evidence only: never reported as verified, and separate from storage isolation.
        guard case .experimental = provider.capabilities[.embeddedCodeConfiguration]! else { return XCTFail() }
        XCTAssertTrue(provider.capabilities[.embeddedCodeConfiguration]!.note.contains("not verified"))
        if case .supported = provider.capabilities[.isolatedAuthentication]! { XCTFail("Desktop sign-in isolation is unverified") }
    }
}

extension ClaudeDesktopProvider {
    func detectInstallationForTests(_ bundle: URL) -> ProviderInstallation {
        guard let found = ApplicationBundleLocator.inspect(bundle, bundleIdentifier: Self.bundleIdentifier) else { return .missing("") }
        return .installed(path: found.url.path, version: found.version, identifier: found.identifier)
    }
}

// MARK: - Claude Code CLI

final class ClaudeCodeReliabilityTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    override func setUpWithError() throws { root = try TemporaryRoot(); layout = StorageLayout(root: root.url) }
    override func tearDown() { root.cleanup() }

    func testLauncherChecksTheExecutableAndExportsAfterShellStartup() throws {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let profile = try ProviderProfile(providerID: .claudeCode, name: "Second", isolation: .isolated)
        let installation = ProviderInstallation.installed(path: "/Users/synthetic/.local/bin/claude", version: "2", identifier: "x")
        let script = try provider.launcherScript(for: profile, layout: layout, installation: installation)
        let export = try XCTUnwrap(script.range(of: "export CLAUDE_CONFIG_DIR="))
        let check = try XCTUnwrap(script.range(of: "if [ ! -x '/Users/synthetic/.local/bin/claude' ]"))
        let exec = try XCTUnwrap(script.range(of: "exec '/Users/synthetic/.local/bin/claude'"))
        XCTAssertLessThan(export.lowerBound, exec.lowerBound)
        XCTAssertLessThan(check.lowerBound, exec.lowerBound)
        XCTAssertTrue(script.contains("exit 127"))
    }

    func testMissingCLIScriptFailsClearlyWithoutRunningAnything() throws {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let profile = try ProviderProfile(providerID: .claudeCode, name: "Second", isolation: .isolated)
        let missing = root.path("not-installed/claude").path
        let script = try provider.launcherScript(for: profile, layout: layout,
                                                 installation: .installed(path: missing, version: "2", identifier: "x"))
        // Run only the safety check, under a non-login shell with an empty environment.
        let body = script.components(separatedBy: "\n").filter { !$0.hasPrefix("#!") && !$0.hasPrefix("printf") && !$0.hasPrefix("cd ") }
            .joined(separator: "\n")
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-f", "-c", body]
        shell.environment = ["PATH": "/usr/bin:/bin"]
        let output = Pipe(); shell.standardOutput = output; shell.standardError = output
        try shell.run(); shell.waitUntilExit()
        XCTAssertEqual(shell.terminationStatus, 127)
        XCTAssertTrue(String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).contains("was not found"))
    }

    func testSessionAttributionNeverCrossesProfiles() throws {
        let inspector = MockProcessInspector()
        let provider = ClaudeCodeCLIProvider(inspector: inspector, home: URL(fileURLWithPath: "/Users/synthetic"))
        let installation = ProviderInstallation.installed(path: "/usr/local/bin/claude", version: "2", identifier: "/usr/local/bin/claude")
        let first = try ProviderProfile(providerID: .claudeCode, name: "A", isolation: .isolated)
        let second = try ProviderProfile(providerID: .claudeCode, name: "B", isolation: .isolated)
        let main = try ProviderProfile(providerID: .claudeCode, name: "Main", isolation: .system)
        let a = try XCTUnwrap(provider.configFolder(for: first, layout: layout)).path
        inspector.set([process(1, "/usr/local/bin/claude"), process(2, "/usr/local/bin/claude"), process(3, "/usr/local/bin/claude")],
                      environments: [1: ["CLAUDE_CONFIG_DIR": a], 2: [:], 3: ["CLAUDE_CONFIG_DIR": a + "-other"]])
        XCTAssertEqual(provider.sessions(for: first, layout: layout, installation: installation).map(\.pid), [1])
        XCTAssertEqual(provider.sessions(for: second, layout: layout, installation: installation).map(\.pid), [])
        XCTAssertEqual(provider.sessions(for: main, layout: layout, installation: installation).map(\.pid), [2])
    }

    func testAncestorChainIsBoundedAndLoopSafe() {
        let inspector = MockProcessInspector()
        inspector.setParents([50: 40, 40: 30, 30: 1])
        let provider = ClaudeCodeCLIProvider(inspector: inspector)
        XCTAssertEqual(provider.ancestors(of: 50), [40, 30], "launchd is excluded")
        inspector.setParents([7: 8, 8: 7])
        XCTAssertEqual(provider.ancestors(of: 7), [8, 7], "a cycle stops at the first repeated PID")
        var long: [Int32: Int32] = [:]
        for pid in Int32(100)..<Int32(200) { long[pid] = pid + 1 }
        inspector.setParents(long)
        XCTAssertEqual(provider.ancestors(of: 100).count, 16)
    }

    func testDefaultProfileCompatibility() throws {
        let provider = ClaudeCodeCLIProvider(inspector: MockProcessInspector(), home: URL(fileURLWithPath: "/Users/synthetic"))
        let main = try ProviderProfile(providerID: .claudeCode, name: "Main", isolation: .system)
        let installation = ProviderInstallation.installed(path: "/usr/local/bin/claude", version: "2", identifier: "x")
        XCTAssertTrue(try provider.launcherScript(for: main, layout: layout, installation: installation).contains("unset CLAUDE_CONFIG_DIR"))
        XCTAssertEqual(provider.shellCommand(for: main, layout: layout, installation: installation), "env -u CLAUDE_CONFIG_DIR '/usr/local/bin/claude'")
        XCTAssertNil(provider.configFolder(for: main, layout: layout))
    }
}

// MARK: - Shell configuration audit

final class ShellEnvironmentAuditTests: XCTestCase {
    private let secret = ["sk", "ant", "api03", "SYNTHETIC0000000000"].joined(separator: "-")

    func testDetectsAssignmentsInEveryShellSyntaxWithoutValues() {
        let text = """
        # export ANTHROPIC_API_KEY=commented
        export ANTHROPIC_API_KEY=\(secret)
        ANTHROPIC_AUTH_TOKEN="\(secret)"
        typeset -x CLAUDE_CODE_OAUTH_TOKEN=\(secret)
        echo $ANTHROPIC_BASE_URL
        export ANTHROPIC_API_KEY_HELPER=1
        export PATH="$HOME/bin:$PATH"
        export ANTHROPIC_API_KEY=again
        """
        let findings = ShellEnvironmentAudit.findings(in: text, file: ".zshrc", readByLauncher: false)
        XCTAssertEqual(findings.map(\.variable), ["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_OAUTH_TOKEN"])
        XCTAssertTrue(findings.allSatisfy { $0.risk == .sharedCredential && !$0.affectsLauncher })
        XCTAssertFalse(String(describing: findings).contains(secret), "values are never kept")
        XCTAssertFalse(String(describing: findings).contains("SYNTHETIC"))
    }

    func testFishCshAndLaunchctlForms() {
        let fish = ShellEnvironmentAudit.findings(in: "set -gx CLAUDE_CONFIG_DIR /tmp/x\nset -x ANTHROPIC_BASE_URL https://example.invalid",
                                                  file: ".config/fish/config.fish", readByLauncher: false)
        XCTAssertEqual(fish.map(\.variable), ["CLAUDE_CONFIG_DIR", "ANTHROPIC_BASE_URL"])
        XCTAssertEqual(fish.map(\.risk), [.configurationOverride, .sharedEndpoint])
        XCTAssertEqual(ShellEnvironmentAudit.findings(in: "setenv CLAUDE_CODE_USE_BEDROCK 1", file: ".profile", readByLauncher: false).map(\.variable),
                       ["CLAUDE_CODE_USE_BEDROCK"])
        XCTAssertEqual(ShellEnvironmentAudit.findings(in: "launchctl setenv ANTHROPIC_API_KEY x", file: ".zprofile", readByLauncher: true).map(\.affectsLauncher),
                       [true])
        XCTAssertTrue(ShellEnvironmentAudit.findings(in: "ANTHROPIC_API_KEY something", file: ".zshrc", readByLauncher: false).isEmpty)
    }

    func testScanReadsOnlySafeFilesAndReportsRelativeNames() throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        try "export ANTHROPIC_API_KEY=\(secret)\n".write(to: root.path(".zprofile"), atomically: true, encoding: .utf8)
        try "export CLAUDE_CONFIG_DIR=/x\n".write(to: root.path("elsewhere"), atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: root.path(".zshrc"), withDestinationURL: root.path("elsewhere"))
        try Data(repeating: 0x41, count: 1_048_577).write(to: root.path(".bashrc"))
        let findings = ShellEnvironmentAudit.scan(home: root.url)
        XCTAssertEqual(findings, [.init(file: ".zprofile", variable: "ANTHROPIC_API_KEY", risk: .sharedCredential, affectsLauncher: true)])
    }

    func testPresentVariablesReportsNamesOnly() {
        let names = ShellEnvironmentAudit.presentVariables(in: ["ANTHROPIC_API_KEY": secret, "CLAUDE_CONFIG_DIR": "", "HOME": "/x"])
        XCTAssertEqual(names, ["ANTHROPIC_API_KEY"])
    }
}

// MARK: - Legacy manager and duplicate prevention

final class ManagerInstanceTests: XCTestCase {
    var root: TemporaryRoot!
    override func setUpWithError() throws { root = try TemporaryRoot() }
    override func tearDown() { root.cleanup() }

    func testLegacyManagerIsDetectedByExactExecutableOnly() throws {
        let home = root.path("home")
        let executable = try makeBundle(at: home.appendingPathComponent("Applications/CodexSwoop.app"),
                                        identifier: ManagerInstances.legacyBundleIdentifier, executable: "CodexSwoop").resolvingSymlinksInPath().path
        let inspector = MockProcessInspector()
        inspector.set([
            process(10, executable),
            process(11, "/Applications/ChatGPT.app/Contents/MacOS/ChatGPT"),
            process(12, "/Applications/Claude.app/Contents/MacOS/Claude"),
            process(13, root.path("copy/CodexSwoop.app/Contents/MacOS/CodexSwoop").path),
        ])
        let managers = ManagerInstances(inspector: inspector, home: home)
        let found = managers.runningLegacyManagers().filter { $0.bundleURL.path.hasPrefix(root.url.resolvingSymlinksInPath().path) }
        XCTAssertEqual(found.map(\.process.pid), [10], "Codex, Claude and unknown copies are never candidates")
    }

    func testLegacyIdentityIsReverifiedBeforeQuitting() throws {
        let home = root.path("home")
        let bundle = home.appendingPathComponent("Applications/CodexSwoop.app")
        let executable = try makeBundle(at: bundle, identifier: ManagerInstances.legacyBundleIdentifier, executable: "CodexSwoop")
            .resolvingSymlinksInPath().path
        let inspector = MockProcessInspector()
        let original = process(20, executable)
        inspector.set([original])
        let managers = ManagerInstances(inspector: inspector, home: home)
        let instance = try XCTUnwrap(managers.runningLegacyManagers().first { $0.process.pid == 20 })
        XCTAssertTrue(managers.verify(instance, reportedBundleIdentifier: ManagerInstances.legacyBundleIdentifier))
        XCTAssertFalse(managers.verify(instance, reportedBundleIdentifier: "com.anthropic.claudefordesktop"))
        XCTAssertFalse(managers.verify(instance, reportedBundleIdentifier: nil))
        // PID reused by another process: same PID, different start time.
        inspector.set([RunningProcess(pid: 20, executablePath: executable, arguments: [executable], startTime: original.startTime + 1)])
        XCTAssertFalse(managers.verify(instance, reportedBundleIdentifier: ManagerInstances.legacyBundleIdentifier))
        // Bundle replaced by an app with another identifier.
        inspector.set([original])
        try makeBundle(at: bundle, identifier: "com.example.other", executable: "CodexSwoop")
        XCTAssertFalse(managers.verify(instance, reportedBundleIdentifier: ManagerInstances.legacyBundleIdentifier))
    }

    func testDuplicateManagerPolicyKeepsExactlyOneInstance() {
        let me = RunningProcess(pid: 50, executablePath: "/Applications/AgentSwoop.app/Contents/MacOS/AgentSwoop", arguments: [], startTime: 1000)
        let older = RunningProcess(pid: 60, executablePath: me.executablePath, arguments: [], startTime: 900)
        let newer = RunningProcess(pid: 40, executablePath: me.executablePath, arguments: [], startTime: 1100)
        let tieLowerPID = RunningProcess(pid: 49, executablePath: me.executablePath, arguments: [], startTime: 1000)
        XCTAssertTrue(ManagerInstances.shouldYield(selfPID: 50, selfStart: 1000, others: [older]))
        XCTAssertFalse(ManagerInstances.shouldYield(selfPID: 50, selfStart: 1000, others: [newer]))
        XCTAssertTrue(ManagerInstances.shouldYield(selfPID: 50, selfStart: 1000, others: [tieLowerPID]))
        XCTAssertFalse(ManagerInstances.shouldYield(selfPID: 49, selfStart: 1000, others: [me]), "simultaneous launches never both exit")
        XCTAssertFalse(ManagerInstances.shouldYield(selfPID: 50, selfStart: 1000, others: [me]))
        XCTAssertFalse(ManagerInstances.shouldYield(selfPID: 50, selfStart: 1000, others: []))
        XCTAssertTrue(ManagerInstances.isTestInstance(RunningProcess(pid: 1, executablePath: "x", arguments: ["x", "--test-storage-root", "/private/tmp/agentswoop-a"], startTime: 1)))
        XCTAssertFalse(ManagerInstances.isTestInstance(me))
    }
}

// MARK: - Guidance, capabilities and persistence

final class GuidanceAndPersistenceTests: XCTestCase {
    func testSignInGuidanceIsCompleteInEveryLanguage() throws {
        let guide = try XCTUnwrap(L10n.catalog["agent.guide.body"])
        XCTAssertEqual(Set(guide.keys), ["en", "ru", "uz-Latn"])
        let english = try XCTUnwrap(guide["en"]?["other"])
        for phrase in ["Experimental", "signed-out", "may reach another Claude window", "verification code", "compare the email", "stop"] {
            XCTAssertTrue(english.contains(phrase), phrase)
        }
        for key in ["agent.guide.titleProfile", "agent.guide.open", "agent.action.signInGuide", "agent.outcome.desktopOtherWindow",
                    "agent.guide.statusConflict", "agent.guide.statusReady", "agent.guide.whyTitle", "agent.guide.whyBody",
                    "agent.guide.emailTitle", "agent.guide.emailBody", "agent.guide.sequentialTitle", "agent.guide.sequentialBody",
                    "agent.guide.verifyTitle", "agent.guide.verifyBody", "agent.guide.refreshStatus", "agent.guide.openNamed",
                    "agent.legacy.quitDetail", "agent.codex.versionPolicy", "agent.cli.findingCredential"] {
            XCTAssertEqual(L10n.catalog[key]?.keys.count, 3, key)
        }
        XCTAssertFalse(english.lowercased().contains("password"), "guidance never asks for secrets")
        for key in ["agent.guide.whyBody", "agent.guide.emailBody", "agent.guide.sequentialBody", "agent.guide.verifyBody"] {
            let text = try XCTUnwrap(L10n.catalog[key]?["en"]?["other"])
            XCTAssertFalse(text.lowercased().contains("password"), "\(key) must never ask for secrets")
        }
    }

    func testClaudeDesktopSignInAdvisorDetectsOtherMainInstancesAndExcludesElectronHelpers() throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let layout = StorageLayout(root: root.url)
        let home = root.path("home")
        let bundle = root.path("Applications/Claude.app")
        let executablePath = try makeBundle(at: bundle, identifier: ClaudeDesktopProvider.bundleIdentifier, executable: "Claude")
            .resolvingSymlinksInPath().path
        let inspector = MockProcessInspector()
        let provider = ClaudeDesktopProvider(inspector: inspector, home: home)
        let installation = provider.detectInstallationForTests(bundle)
        let isolated = try ProviderProfile(providerID: .claudeDesktop, name: "Second account", isolation: .isolated)
        let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout))

        // Both primary and isolated running + Electron --type= helpers: only the 1 other main GUI process counts.
        inspector.set([
            RunningProcess(pid: 100, executablePath: executablePath, arguments: ["Claude"], startTime: 1),
            RunningProcess(pid: 101, executablePath: executablePath, arguments: ["Claude", "--type=renderer"], startTime: 2),
            RunningProcess(pid: 200, executablePath: executablePath, arguments: ["Claude", "--user-data-dir=" + userData.path], startTime: 3),
            RunningProcess(pid: 201, executablePath: executablePath, arguments: ["Claude", "--type=gpu-process", "--user-data-dir=" + userData.path], startTime: 4),
        ])
        XCTAssertEqual(provider.otherInstances(than: isolated, layout: layout, installation: installation).map(\.pid), [100],
                       "otherInstances must exclude Electron helper children and the profile's own main process")
        let conflictState = ClaudeDesktopSignInAdvisor.state(for: isolated, provider: provider, layout: layout, installation: installation)
        XCTAssertTrue(conflictState.ownInstanceRunning)
        XCTAssertEqual(conflictState.otherInstanceCount, 1)
        XCTAssertFalse(conflictState.browserCallbacksSafeForThisProfile)

        // Once the owner quits the primary Claude window, only the isolated instance (plus its helpers) remains -> ready!
        inspector.set([
            RunningProcess(pid: 200, executablePath: executablePath, arguments: ["Claude", "--user-data-dir=" + userData.path], startTime: 3),
            RunningProcess(pid: 201, executablePath: executablePath, arguments: ["Claude", "--type=renderer", "--user-data-dir=" + userData.path], startTime: 4),
        ])
        XCTAssertTrue(provider.otherInstances(than: isolated, layout: layout, installation: installation).isEmpty)
        let readyState = ClaudeDesktopSignInAdvisor.state(for: isolated, provider: provider, layout: layout, installation: installation)
        XCTAssertTrue(readyState.ownInstanceRunning)
        XCTAssertEqual(readyState.otherInstanceCount, 0)
        XCTAssertTrue(readyState.browserCallbacksSafeForThisProfile)

        for language in [AppLanguage.english, .russian, .uzbek] {
            L10n.setSessionLanguage(language)
            let conflictBanner = ClaudeDesktopSignInAdvisor.statusBanner(for: conflictState)
            let readyBanner = ClaudeDesktopSignInAdvisor.statusBanner(for: readyState)
            let confirm = ClaudeDesktopSignInAdvisor.confirmationText(for: conflictState)
            XCTAssertTrue(conflictBanner.contains("Second account"))
            XCTAssertTrue(readyBanner.contains("Second account"))
            XCTAssertTrue(confirm.contains(conflictBanner))
            XCTAssertFalse(conflictBanner.hasPrefix("agent.guide."))
            XCTAssertFalse(readyBanner.hasPrefix("agent.guide."))
        }
        L10n.setSessionLanguage(.english)
    }

    func testCapabilityReportingSeparatesEmbeddedConfiguration() {
        let registry = ProviderRegistry.standard(inspector: MockProcessInspector())
        let report = registry.capabilityReport()
        XCTAssertTrue(report.contains("embeddedCodeConfiguration: Experimental"))
        let cli = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        guard case .experimental = cli.capabilities[.activateExisting]! else { return XCTFail("Show Session selects no exact window") }
        XCTAssertFalse(cli.capabilities[.embeddedCodeConfiguration]!.isAvailable)
    }

    func testAccountNotePersistsAndOlderRegistriesStillLoad() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let layout = StorageLayout(root: root.url)
        let registry = ProfileRegistry(layout: layout)
        let profile = try await registry.create(provider: .claudeDesktop, name: "Work", isolation: .isolated)
        _ = try await registry.update(id: profile.id, name: "Work", accountNote: "  person@example.com ")
        let reloaded = try await ProfileRegistry(layout: layout).load()
        XCTAssertEqual(reloaded.profiles.first { $0.id == profile.id }?.accountNote, "person@example.com")
        _ = try await registry.update(id: profile.id, name: "Work", accountNote: "   ")
        let cleared = try await ProfileRegistry(layout: layout).load()
        XCTAssertNil(cleared.profiles.first { $0.id == profile.id }?.accountNote)
        do { _ = try await registry.update(id: profile.id, name: "Work", accountNote: "bad\u{0007}"); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .invalidName) }

        // A 2.0 registry entry without the field decodes unchanged.
        let legacy = """
        {"id":"\(UUID().uuidString)","providerID":"claude-code","name":"Old","isolation":"isolated","createdAt":0,"updatedAt":0}
        """
        let decoded = try JSONDecoder().decode(ProviderProfile.self, from: Data(legacy.utf8))
        XCTAssertNil(decoded.accountNote)
    }

    func testContainmentDoesNotChangeOnceTheProfileFolderExists() throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        // A layout under /private/tmp whose root does not exist yet (as in fixture storage).
        let layout = StorageLayout(root: root.path("later/AgentSwoop"))
        let profile = try ProviderProfile(providerID: .claudeDesktop, name: "P", isolation: .isolated)
        let directory = try XCTUnwrap(layout.profileDirectory(profile))
        XCTAssertTrue(layout.contains(directory))
        try PrivateDirectory.ensure(directory)
        XCTAssertTrue(layout.contains(directory), "creating the folder must not turn it into an unsafe path")
        XCTAssertFalse(layout.contains(directory.appendingPathComponent("./x")))
    }

    func testDiagnosticsNeverIncludeNamesOrNotes() throws {
        var profile = try ProviderProfile(providerID: .claudeDesktop, name: "Private Name", isolation: .isolated)
        profile.accountNote = "person@example.com"
        let text = ProviderDiagnostics(provider: ClaudeDesktopProvider(inspector: MockProcessInspector()),
                                       installation: .missing("x"),
                                       profiles: [(name: profile.name, isolation: profile.isolation, status: .notRunning)]).text
        XCTAssertFalse(text.contains("Private Name"))
        XCTAssertFalse(text.contains("example.com"))
    }
}
