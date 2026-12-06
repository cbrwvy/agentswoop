import Foundation
import XCTest
@testable import AgentSwoopCore
@testable import CodexSwoopCore

final class ProviderRegistrationTests: XCTestCase {
    func testStandardRegistryHasFiveUniqueProvidersInStableOrder() {
        let registry = ProviderRegistry.standard(inspector: MockProcessInspector())
        XCTAssertEqual(registry.providers.map(\.descriptor.id), [.codex, .claudeDesktop, .claudeCode, .antigravity, .cursor])
        XCTAssertEqual(registry.registryProviderIDs, [.claudeDesktop, .claudeCode, .antigravity, .cursor])
        XCTAssertNil(registry.registryProvider(.codex), "Codex profiles stay in the Codex store")
        XCTAssertNotNil(registry.registryProvider(.claudeDesktop))
        XCTAssertNotNil(registry.registryProvider(.claudeCode))
    }

    func testEveryProviderDeclaresEveryCapabilityExplicitly() {
        for provider in ProviderRegistry.standard(inspector: MockProcessInspector()).providers {
            for capability in ProviderCapability.allCases {
                XCTAssertNotNil(provider.capabilities[capability], "\(provider.descriptor.id) must declare \(capability)")
                XCTAssertFalse(provider.capabilities[capability]!.note.isEmpty)
            }
        }
    }

    func testCapabilityClaimsAreHonest() {
        let desktop = ClaudeDesktopProvider(inspector: MockProcessInspector())
        let cli = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let codex = CodexProvider(inspector: MockProcessInspector())
        // Authentication isolation is only claimed where it is officially documented.
        if case .supported = desktop.capabilities[.isolatedAuthentication]! { XCTFail("Claude Desktop auth isolation is unverified") }
        if case .supported = codex.capabilities[.isolatedAuthentication]! { XCTFail("Codex account identity is unverified") }
        guard case .supported = cli.capabilities[.isolatedAuthentication]! else { return XCTFail("CLAUDE_CONFIG_DIR is documented") }
        // Show Session brings the hosting terminal app forward but cannot select the exact window.
        if case .supported = cli.capabilities[.activateExisting]! { XCTFail("CLI window activation is not exact") }
        XCTAssertFalse(desktop.capabilities[.closeOthers]!.isAvailable)
        XCTAssertFalse(cli.capabilities[.closeOthers]!.isAvailable)
        XCTAssertTrue(codex.capabilities[.closeOthers]!.isAvailable)
    }

    func testCapabilityReportListsEverythingAndContainsNoHomePath() {
        let report = ProviderRegistry.standard(inspector: MockProcessInspector()).capabilityReport()
        for capability in ProviderCapability.allCases { XCTAssertTrue(report.contains(capability.rawValue)) }
        XCTAssertFalse(report.contains(FileManager.default.homeDirectoryForCurrentUser.path))
    }

    func testRegistryProviderLaunchRejectsForeignProfiles() throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let layout = StorageLayout(root: root.url)
        let profile = try ProviderProfile(providerID: .claudeCode, name: "CLI", isolation: .isolated)
        let installation = ProviderInstallation.installed(path: "/Applications/Claude.app", version: "1", identifier: "x")
        XCTAssertThrowsError(try ClaudeDesktopProvider(inspector: MockProcessInspector())
            .launchTarget(for: profile, layout: layout, installation: installation))
    }

    func testCodexResearchEnvironmentIsReportedUnsupported() throws {
        let research = association(kind: .temporaryResearch, home: "/private/tmp/x/home", electron: "/private/tmp/x/electron")
        let installation = CodexInstallation(url: URL(fileURLWithPath: "/Applications/ChatGPT.app"), version: "1")
        XCTAssertThrowsError(try CodexProvider(inspector: MockProcessInspector()).launchTarget(
            profileID: research.profileID, name: "R", association: research, installation: installation,
            validator: EnvironmentValidator())) { error in
            guard case ProviderError.unsupported = error else { return XCTFail("\(error)") }
        }
    }
}

final class ProfileRegistryTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    override func setUpWithError() throws { root = try TemporaryRoot(); layout = StorageLayout(root: root.url) }
    override func tearDown() { root.cleanup() }

    func testCreateRenameRemoveAndPersistAcrossRestart() async throws {
        let registry = ProfileRegistry(layout: layout)
        let main = try await registry.create(provider: .claudeDesktop, name: "Main account", isolation: .system)
        let second = try await registry.create(provider: .claudeDesktop, name: "Second account", isolation: .isolated)
        XCTAssertNil(layout.profileDirectory(main))
        let directory = try XCTUnwrap(layout.profileDirectory(second))
        XCTAssertTrue(PrivateDirectory.isPrivate(directory), "isolated profile folder must be 0700")
        XCTAssertTrue(layout.contains(directory))

        _ = try await registry.rename(id: second.id, name: "Work")
        // A new registry instance simulates restarting AgentSwoop.
        let reloaded = try await ProfileRegistry(layout: layout).load()
        XCTAssertEqual(reloaded.profiles.map(\.name), ["Main account", "Work"])
        XCTAssertEqual(reloaded.profiles.map(\.id), [main.id, second.id])

        let retained = try await registry.remove(id: second.id)
        XCTAssertEqual(retained, directory)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path), "removal never deletes profile data")
        let afterRemoval = try await registry.load()
        XCTAssertEqual(afterRemoval.profiles.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: layout.registryBackupURL.path))
    }

    func testNamesAreUniquePerProviderCaseInsensitively() async throws {
        let registry = ProfileRegistry(layout: layout)
        _ = try await registry.create(provider: .claudeCode, name: "Work", isolation: .isolated)
        do { _ = try await registry.create(provider: .claudeCode, name: " work ", isolation: .isolated); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .duplicateName) }
        // The same name for a different application is fine.
        _ = try await registry.create(provider: .claudeDesktop, name: "Work", isolation: .isolated)
    }

    func testOnlyOneDefaultAccountProfilePerProvider() async throws {
        let registry = ProfileRegistry(layout: layout)
        _ = try await registry.create(provider: .claudeCode, name: "A", isolation: .system)
        do { _ = try await registry.create(provider: .claudeCode, name: "B", isolation: .system); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .systemProfileExists) }
    }

    func testInvalidNamesAreRejectedAndEmojiAccepted() async throws {
        let registry = ProfileRegistry(layout: layout)
        for bad in ["", "   ", "a\u{0007}b", String(repeating: "x", count: 81)] {
            do { _ = try await registry.create(provider: .claudeCode, name: bad, isolation: .isolated); XCTFail(bad) }
            catch { XCTAssertEqual(error as? RegistryError, .invalidName) }
        }
        _ = try await registry.create(provider: .claudeCode, name: "👩‍💻 Team", isolation: .isolated)
    }

    func testSeedingIsIdempotent() async throws {
        let registry = ProfileRegistry(layout: layout)
        for _ in 0..<3 { try await registry.seedSystemProfiles([.claudeDesktop, .claudeCode], name: "Main account") }
        let catalog = try await registry.load()
        XCTAssertEqual(catalog.profiles.count, 2)
        XCTAssertTrue(catalog.profiles.allSatisfy { $0.isolation == .system })
    }

    func testConcurrentCreatesProduceAConsistentCatalog() async throws {
        let registry = ProfileRegistry(layout: layout)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<24 {
                group.addTask { _ = try await registry.create(provider: index.isMultiple(of: 2) ? .claudeCode : .claudeDesktop,
                                                             name: "Profile \(index)", isolation: .isolated) }
            }
            try await group.waitForAll()
        }
        // Two independent registry instances (as two processes would) also serialize via flock.
        let other = ProfileRegistry(layout: layout)
        async let a: Void = { for i in 0..<5 { _ = try await registry.create(provider: .claudeCode, name: "X\(i)", isolation: .isolated) } }()
        async let b: Void = { for i in 0..<5 { _ = try await other.create(provider: .claudeCode, name: "Y\(i)", isolation: .isolated) } }()
        _ = try await (a, b)
        let catalog = try await registry.load()
        XCTAssertEqual(catalog.profiles.count, 34)
        XCTAssertEqual(Set(catalog.profiles.map(\.id)).count, 34)
        XCTAssertNoThrow(try catalog.validate())
    }

    func testCorruptAndNewerRegistriesAreNeverOverwritten() async throws {
        try PrivateDirectory.ensure(layout.root)
        try Data("{not json".utf8).write(to: layout.registryURL)
        do { _ = try await ProfileRegistry(layout: layout).create(provider: .claudeCode, name: "A", isolation: .isolated); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .corrupted) }
        XCTAssertEqual(try Data(contentsOf: layout.registryURL), Data("{not json".utf8))

        try Data(#"{"schemaVersion": 9, "revision": 1, "profiles": []}"#.utf8).write(to: layout.registryURL)
        do { _ = try await ProfileRegistry(layout: layout).load(); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .unsupportedVersion) }
    }

    func testSymbolicLinkRootIsRefused() async throws {
        let target = root.path("target"); try PrivateDirectory.ensure(target)
        let link = root.path("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        do { _ = try await ProfileRegistry(layout: StorageLayout(root: link)).load(); XCTFail() }
        catch { XCTAssertEqual(error as? RegistryError, .unsafePath) }
    }

    func testProfilePathsCannotEscapeTheProviderArea() throws {
        let profile = try ProviderProfile(providerID: .claudeCode, name: "../../etc", isolation: .isolated)
        let directory = try XCTUnwrap(layout.profileDirectory(profile))
        XCTAssertEqual(directory.lastPathComponent, profile.id.uuidString.lowercased(), "names never become paths")
        XCTAssertTrue(layout.contains(directory))
        XCTAssertFalse(layout.contains(layout.root))
        XCTAssertFalse(layout.contains(URL(fileURLWithPath: "/etc")))
        XCTAssertFalse(layout.contains(layout.providersURL.appendingPathComponent("../registry.json")))
        XCTAssertFalse(layout.contains(URL(fileURLWithPath: layout.providersURL.path + "-evil/x")))
    }

    func testIsolatedProfilesOfTheSameProviderDoNotShareStorage() async throws {
        let registry = ProfileRegistry(layout: layout)
        let one = try await registry.create(provider: .claudeCode, name: "One", isolation: .isolated)
        let two = try await registry.create(provider: .claudeCode, name: "Two", isolation: .isolated)
        let cli = ClaudeCodeCLIProvider(inspector: MockProcessInspector())
        let a = try XCTUnwrap(cli.configFolder(for: one, layout: layout))
        let b = try XCTUnwrap(cli.configFolder(for: two, layout: layout))
        XCTAssertNotEqual(a, b)
        XCTAssertFalse(EnvironmentValidator.overlaps(a.path, b.path))
        let desktop = ClaudeDesktopProvider(inspector: MockProcessInspector())
        let d1 = try await registry.create(provider: .claudeDesktop, name: "One", isolation: .isolated)
        let d2 = try await registry.create(provider: .claudeDesktop, name: "Two", isolation: .isolated)
        let u1 = try XCTUnwrap(desktop.userDataFolder(for: d1, layout: layout))
        let u2 = try XCTUnwrap(desktop.userDataFolder(for: d2, layout: layout))
        XCTAssertFalse(EnvironmentValidator.overlaps(u1.path, u2.path))
        XCTAssertFalse(EnvironmentValidator.overlaps(u1.path, desktop.defaultDataFolder.path))
    }
}


// MARK: - Antigravity and Cursor (AS-006)

/// Fake home with the two applications' data folders, so adoption can be shown not to touch them.
private func makeSentinels(home: URL) throws -> [URL] {
    let files = ["Library/Application Support/Cursor/User/globalStorage/state.vscdb", "Library/Application Support/Antigravity/Local State",
                 ".cursor/cli-config.json", ".gemini/antigravity/conversations/one.pb", ".gemini/config/config.json"]
    return try files.map { relative in
        let url = home.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("sentinel-\(relative)".utf8).write(to: url)
        return url
    }
}

private func tree(_ root: URL) -> [String: Data] {
    var result: [String: Data] = [:]
    for case let url as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) ?? NSEnumerator() {
        if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { result[url.path] = try? Data(contentsOf: url) }
    }
    return result
}

final class AntigravityCursorRegistrationTests: XCTestCase {
    func testRegistrationAndCapabilityDeclarations() {
        let registry = ProviderRegistry.standard(inspector: MockProcessInspector())
        XCTAssertEqual(registry.registryProviderIDs.filter { [.antigravity, .cursor].contains($0) }, [.antigravity, .cursor])
        XCTAssertFalse(registry.canAddProfiles(.antigravity), "Antigravity's state is outside any profile folder")
        XCTAssertTrue(registry.canAddProfiles(.cursor))
        XCTAssertFalse(registry.canAddProfiles(.codex), "Codex profiles belong to the Codex store")
        let antigravity = AntigravityProvider(inspector: MockProcessInspector())
        let cursor = CursorProvider(inspector: MockProcessInspector())
        for capability in [ProviderCapability.multipleProfiles, .isolatedStorage, .isolatedAuthentication, .simultaneousInstances] {
            XCTAssertFalse(antigravity.capabilities[capability]!.isAvailable, "Antigravity \(capability) is unsupported")
        }
        for provider in [antigravity.capabilities, cursor.capabilities] {
            XCTAssertTrue(provider[.launch]!.isAvailable); XCTAssertTrue(provider[.activateExisting]!.isAvailable)
            XCTAssertTrue(provider[.processDetection]!.isAvailable)
            XCTAssertFalse(provider[.closeOthers]!.isAvailable)
        }
        // AS-007: Antigravity reports CLI usage (experimental: account attribution to the app is unverified).
        // AS-009: Cursor usage comes from its undocumented dashboard interface in AgentSwoop's own web session: experimental.
        guard case .experimental = antigravity.capabilities[.usageMetadata]! else { return XCTFail("Antigravity usage is experimental") }
        guard case .experimental = cursor.capabilities[.usageMetadata]! else { return XCTFail("Cursor dashboard usage is experimental") }
        // Separate folders alone never prove a separate sign-in.
        guard case .experimental = cursor.capabilities[.isolatedAuthentication]! else { return XCTFail("Cursor authentication isolation is unverified") }
        if case .supported = cursor.capabilities[.multipleProfiles]! { XCTFail("not an official feature") }
        XCTAssertTrue(antigravity.adoptsDefaultAccountAutomatically && cursor.adoptsDefaultAccountAutomatically)
        XCTAssertFalse(ClaudeDesktopProvider(inspector: MockProcessInspector()).adoptsDefaultAccountAutomatically)
    }

    func testDiscoveryRequiresTheExactBundleIdentifier() throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        try makeBundle(at: root.path("Antigravity.app"), identifier: AntigravityProvider.bundleIdentifier, executable: "Antigravity", version: "2.38.0")
        try makeBundle(at: root.path("Cursor.app"), identifier: CursorProvider.bundleIdentifier, executable: "Cursor", version: "3.32.25")
        try makeBundle(at: root.path("Antigravity IDE.app"), identifier: "com.google.antigravity-ide", executable: "Electron")
        XCTAssertNotNil(ApplicationBundleLocator.inspect(root.path("Antigravity.app"), bundleIdentifier: AntigravityProvider.bundleIdentifier))
        XCTAssertNotNil(ApplicationBundleLocator.inspect(root.path("Cursor.app"), bundleIdentifier: CursorProvider.bundleIdentifier))
        XCTAssertNil(ApplicationBundleLocator.inspect(root.path("Antigravity IDE.app"), bundleIdentifier: AntigravityProvider.bundleIdentifier),
                     "the separate Antigravity IDE is a different application")
        XCTAssertNil(ApplicationBundleLocator.inspect(root.path("Cursor.app"), bundleIdentifier: AntigravityProvider.bundleIdentifier))
    }

    func testAdoptionRegistersOneDefaultProfileAndIsIdempotent() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let registry = ProfileRegistry(layout: StorageLayout(root: root.path("AgentSwoop")))
        try await registry.seedSystemProfiles([.claudeDesktop, .claudeCode], name: "Main account")
        var created = try await registry.adoptDefaultProfiles([.antigravity, .cursor], name: "Main account")
        XCTAssertEqual(created, [.antigravity, .cursor])
        for _ in 0..<3 {
            created = try await registry.adoptDefaultProfiles([.antigravity, .cursor], name: "Main account")
            XCTAssertEqual(created, [], "restarts, updates and reinstalls never add another profile")
        }
        let catalog = try await registry.load()
        XCTAssertEqual(catalog.profiles.count, 4)
        for provider in [ProviderID.antigravity, .cursor] {
            XCTAssertEqual(catalog.profiles(for: provider).map(\.isolation), [.system])
            XCTAssertEqual(catalog.profiles(for: provider).first?.name, "Main account")
        }
        XCTAssertEqual(catalog.profiles(for: .claudeDesktop).count, 1)
    }

    func testARemovedDefaultProfileIsNotRecreatedAndCanBeRestoredByHand() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let registry = ProfileRegistry(layout: StorageLayout(root: root.path("AgentSwoop")))
        try await registry.adoptDefaultProfiles([.cursor], name: "Main account")
        let profile = try await registry.load().profiles(for: .cursor)[0]
        try await registry.remove(id: profile.id)
        let again = try await registry.adoptDefaultProfiles([.cursor], name: "Main account")
        XCTAssertEqual(again, [])
        let afterRestart = try await ProfileRegistry(layout: registry.layout).load()
        XCTAssertTrue(afterRestart.profiles(for: .cursor).isEmpty, "removal is respected across restarts")
        _ = try await registry.create(provider: .cursor, name: "Main account", isolation: .system)
        let restored = try await registry.load().profiles(for: .cursor).count
        XCTAssertEqual(restored, 1)
    }

    func testAdoptionKeepsAnExistingDefaultAndOlderRegistriesLoad() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let registry = ProfileRegistry(layout: StorageLayout(root: root.path("AgentSwoop")))
        _ = try await registry.create(provider: .cursor, name: "Mine", isolation: .system)
        let created = try await registry.adoptDefaultProfiles([.cursor], name: "Main account")
        XCTAssertEqual(created, [], "an existing default profile is only marked")
        let kept = try await registry.load().profiles(for: .cursor).map(\.name)
        XCTAssertEqual(kept, ["Mine"])
        // A 2.2.1 registry has no adoption record and still decodes; the record is optional for older readers too.
        var plain = RegistryCatalog(); plain.profiles = try await registry.load().profiles
        let data = try JSONEncoder().encode(plain)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("adoptedDefaults"))
        XCTAssertNoThrow(try JSONDecoder().decode(RegistryCatalog.self, from: data))
    }

    func testAdoptionAndLaunchPreparationNeverChangeTheApplicationsOwnData() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let home = root.path("home")
        _ = try makeSentinels(home: home)
        let before = tree(home)
        let layout = StorageLayout(root: root.path("AgentSwoop"))
        let registry = ProfileRegistry(layout: layout)
        try await registry.adoptDefaultProfiles([.antigravity, .cursor], name: "Main account")
        let catalog = try await registry.load()
        let inspector = MockProcessInspector()
        let installation = ProviderInstallation.installed(path: "/Applications/X.app", version: "1", identifier: "x")
        for (provider, id) in [(AntigravityProvider(inspector: inspector, home: home) as any RegistryProfileProvider, ProviderID.antigravity),
                               (CursorProvider(inspector: inspector, home: home), .cursor)] {
            let profile = try XCTUnwrap(catalog.profiles(for: id).first)
            let target = try provider.launchTarget(for: profile, layout: layout, installation: installation)
            try target.preflight()
            XCTAssertEqual(provider.runtimeStatus(for: profile, layout: layout, installation: .missing("")), .unknown("Not installed"))
            XCTAssertNil(layout.profileDirectory(profile), "the default profile adopts the application's own folders in place")
            XCTAssertTrue(provider.dataLocations(for: profile, layout: layout).allSatisfy { $0.path.hasPrefix(home.path) })
        }
        XCTAssertEqual(tree(home), before, "no application file was created, moved, copied or modified")
        XCTAssertFalse(FileManager.default.fileExists(atPath: layout.providersURL.appendingPathComponent("cursor").path))
    }
}

final class CursorProfileTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    var executable: String!
    var bundle: URL!
    let inspector = MockProcessInspector()
    override func setUpWithError() throws {
        root = try TemporaryRoot()
        layout = StorageLayout(root: root.path("AgentSwoop"))
        bundle = root.path("Cursor.app")
        executable = try makeBundle(at: bundle, identifier: CursorProvider.bundleIdentifier, executable: "Cursor", version: "3.32.25")
            .resolvingSymlinksInPath().path
    }
    override func tearDown() { root.cleanup() }
    /// Temporary roots are long; the socket limit has its own test with the production limit.
    private var provider: CursorProvider { CursorProvider(inspector: inspector, home: root.path("home"), maximumUserDataPathLength: 4_096) }
    private var installation: ProviderInstallation {
        let found = ApplicationBundleLocator.inspect(bundle, bundleIdentifier: CursorProvider.bundleIdentifier)!
        return .installed(path: found.url.path, version: found.version, identifier: found.identifier)
    }

    func testIsolatedProfilesGetIndependentOwnerOnlyFolders() async throws {
        let registry = ProfileRegistry(layout: layout)
        let one = try await registry.create(provider: .cursor, name: "One", isolation: .isolated)
        let two = try await registry.create(provider: .cursor, name: "Two", isolation: .isolated)
        let folders = [provider.userDataFolder(for: one, layout: layout), provider.extensionsFolder(for: one, layout: layout),
                       provider.userDataFolder(for: two, layout: layout), provider.extensionsFolder(for: two, layout: layout)].compactMap { $0 }
        XCTAssertEqual(Set(folders.map(\.path)).count, 4)
        for folder in folders {
            XCTAssertTrue(layout.contains(folder))
            XCTAssertTrue(folder.path.contains(String(one.storageIdentifier.prefix(8))) || folder.path.contains(String(two.storageIdentifier.prefix(8))))
            XCTAssertFalse(folder.path.contains("One") || folder.path.contains("Two"), "folders come from identifiers, never names")
        }
        try provider.launchTarget(for: one, layout: layout, installation: installation).preflight()
        for folder in folders.prefix(2) { XCTAssertTrue(PrivateDirectory.isPrivate(folder), "owner-only (0700)") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: folders[2].path), "another profile's folders are not created by this launch")
        XCTAssertNotEqual(provider.dataLocations(for: one, layout: layout), provider.dataLocations(for: two, layout: layout))
    }

    func testPreflightRefusesASymbolicLinkInPlaceOfAProfileFolder() async throws {
        let profile = try await ProfileRegistry(layout: layout).create(provider: .cursor, name: "One", isolation: .isolated)
        let userData = try XCTUnwrap(provider.userDataFolder(for: profile, layout: layout))
        try FileManager.default.createDirectory(at: userData.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: userData, withDestinationURL: root.path("elsewhere"))
        XCTAssertThrowsError(try provider.launchTarget(for: profile, layout: layout, installation: installation).preflight())
    }

    func testLaunchArgumentsSeparateDefaultFromIsolated() throws {
        let main = try ProviderProfile(providerID: .cursor, name: "Main account", isolation: .system)
        let second = try ProviderProfile(providerID: .cursor, name: "Second", isolation: .isolated)
        guard case let .open(defaultArguments) = try provider.launchTarget(for: main, layout: layout, installation: installation).plan.action,
              case let .open(isolatedArguments) = try provider.launchTarget(for: second, layout: layout, installation: installation).plan.action
        else { return XCTFail() }
        XCTAssertEqual(defaultArguments, ["-n", "-a", installation.path!], "the default profile is launched exactly as the app would be")
        XCTAssertEqual(Array(isolatedArguments.prefix(4)), ["-n", "-a", installation.path!, "--args"])
        let userData = try XCTUnwrap(provider.userDataFolder(for: second, layout: layout)).path
        let extensions = try XCTUnwrap(provider.extensionsFolder(for: second, layout: layout)).path
        XCTAssertEqual(Array(isolatedArguments.suffix(2)), ["--user-data-dir=" + userData, "--extensions-dir=" + extensions])
        XCTAssertFalse(isolatedArguments.contains { $0.hasPrefix("--env") }, "no environment variables or credentials are passed")
    }

    func testOwnershipIsExactAndIgnoresHelpersAndCommandLineRuns() {
        let isolated = try! ProviderProfile(providerID: .cursor, name: "Second", isolation: .isolated)
        let mine = (provider.userDataFolder(for: isolated, layout: layout)!).path
        let table = [
            process(10, executable),                                                         // default instance
            process(11, executable, ["--user-data-dir=" + mine, "--extensions-dir=/x"]),     // the isolated profile
            process(12, executable, ["--user-data-dir=/elsewhere"]),                          // someone else's folder
            process(13, executable, ["--type=renderer", "--user-data-dir=" + mine]),          // Electron child
            process(14, executable, [bundle.path + "/Contents/Resources/app/out/cli.js", "."]), // `cursor .` in Node mode
            process(15, "/Applications/Other.app/Contents/MacOS/Cursor"),                      // another bundle
        ]
        inspector.set(table)
        let main = try! ProviderProfile(providerID: .cursor, name: "Main account", isolation: .system)
        XCTAssertEqual(provider.owners(of: main, layout: layout, installation: installation).map(\.pid), [10])
        XCTAssertEqual(provider.owners(of: isolated, layout: layout, installation: installation).map(\.pid), [11])
        XCTAssertEqual(provider.runtimeStatus(for: main, layout: layout, installation: installation), .running(pids: [10]))
    }

    func testOpenNeverActivatesAnotherProfileAndRecoversFromAFailedLaunch() async throws {
        let isolated = try ProviderProfile(providerID: .cursor, name: "Second", isolation: .isolated)
        let userData = try XCTUnwrap(provider.userDataFolder(for: isolated, layout: layout)).path
        inspector.set([process(100, executable)])  // only the default account is running
        let actions = MockActions(); actions.windowPIDs = [100]; actions.failOpen = true
        let service = LaunchService(actions: actions)
        let target = try provider.launchTarget(for: isolated, layout: layout, installation: installation)
        do { _ = try await service.open(target); XCTFail("a failed launch is reported") } catch {}
        XCTAssertFalse(actions.activated.contains(100), "the default instance is never an undocumented fallback")
        let inFlight = await service.isInFlight(isolated.id)
        XCTAssertFalse(inFlight, "a failed attempt never blocks the next click")
        actions.failOpen = false
        actions.onOpen = { [inspector, executable] in inspector.add(process(200, executable!, ["--user-data-dir=" + userData])) }
        let outcome = try await service.open(try provider.launchTarget(for: isolated, layout: layout, installation: installation))
        XCTAssertEqual(outcome, .launched(pid: 200))
        XCTAssertEqual(actions.activated, [200])
        // Once running, the next click activates that instance and launches nothing.
        actions.windowPIDs = [100, 200]
        let again = try await service.open(try provider.launchTarget(for: isolated, layout: layout, installation: installation))
        XCTAssertEqual(again, .activated(pid: 200)); XCTAssertEqual(actions.openCount, 2)
    }

    func testDefaultProfileDoesNotActivateAnIsolatedInstanceAndReopensAWindowlessOne() async throws {
        let main = try ProviderProfile(providerID: .cursor, name: "Main account", isolation: .system)
        inspector.set([process(300, executable, ["--user-data-dir=/somewhere/user-data"])])
        let actions = MockActions(); actions.windowPIDs = [300]
        actions.onOpen = { [inspector, executable] in inspector.add(process(301, executable!)) }
        let outcome = try await LaunchService(actions: actions).open(try provider.launchTarget(for: main, layout: layout, installation: installation))
        XCTAssertEqual(outcome, .launched(pid: 301)); XCTAssertFalse(actions.activated.contains(300))
        // A windowless default instance gets a forwarded launch (VS Code single-instance hand-off), not a second process.
        let windowless = MockActions(); actions.windowPIDs = []
        let again = try await LaunchService(actions: windowless).open(try provider.launchTarget(for: main, layout: layout, installation: installation))
        XCTAssertEqual(windowless.openCount, 1)
        if case .activatedWithoutWindow = again { XCTFail("forwarding is enabled for Cursor") }
    }

    /// Live finding: Cursor stores its single-instance socket (`<user-data>/3.32-main.sock`) in the folder, and
    /// macOS limits a socket path to 103 bytes; an instance whose folder was longer exited at startup.
    func testIsolatedFoldersStayWithinTheSingleInstanceSocketLimit() async throws {
        let home = URL(fileURLWithPath: "/Users/synthetic", isDirectory: true)
        let realLayout = StorageLayout(root: home.appendingPathComponent("Library/Application Support/AgentSwoop", isDirectory: true))
        let profile = try ProviderProfile(providerID: .cursor, name: "Client", isolation: .isolated)
        let strict = CursorProvider(inspector: inspector, home: root.path("home"))
        let userData = try XCTUnwrap(strict.userDataFolder(for: profile, layout: realLayout))
        XCTAssertLessThanOrEqual(userData.path.utf8.count + "/3.32-main.sock".utf8.count, 103, userData.path)
        XCTAssertNoThrow(try strict.launchTarget(for: profile, layout: realLayout, installation: installation))
        XCTAssertTrue(realLayout.contains(userData))
        // A longer root is refused with a specific reason instead of starting an instance that dies.
        let deep = StorageLayout(root: URL(fileURLWithPath: "/" + String(repeating: "x", count: 80) + "/AgentSwoop", isDirectory: true))
        XCTAssertThrowsError(try strict.launchTarget(for: profile, layout: deep, installation: installation)) { error in
            guard case let ProviderError.unsupported(reason) = error else { return XCTFail("\(error)") }
            XCTAssertTrue(reason.contains("single-instance socket"))
        }
    }

    func testRemovingAProfileKeepsItsData() async throws {
        let registry = ProfileRegistry(layout: layout)
        let profile = try await registry.create(provider: .cursor, name: "Second", isolation: .isolated)
        try provider.launchTarget(for: profile, layout: layout, installation: installation).preflight()
        let keep = try XCTUnwrap(provider.userDataFolder(for: profile, layout: layout)).appendingPathComponent("User/settings.json")
        try FileManager.default.createDirectory(at: keep.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: keep)
        let remaining = try await registry.remove(id: profile.id)
        XCTAssertNotNil(remaining)
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(layout.compactDirectory(profile)).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keep.path), "removing the record never deletes data or sign-in")
    }
}

final class AntigravityProfileTests: XCTestCase {
    var root: TemporaryRoot!
    var layout: StorageLayout!
    var executable: String!
    var bundle: URL!
    let inspector = MockProcessInspector()
    override func setUpWithError() throws {
        root = try TemporaryRoot()
        layout = StorageLayout(root: root.path("AgentSwoop"))
        bundle = root.path("Antigravity.app")
        executable = try makeBundle(at: bundle, identifier: AntigravityProvider.bundleIdentifier, executable: "Antigravity", version: "2.38.0")
            .resolvingSymlinksInPath().path
    }
    override func tearDown() { root.cleanup() }
    private var provider: AntigravityProvider { AntigravityProvider(inspector: inspector, home: root.path("home")) }
    private var installation: ProviderInstallation {
        let found = ApplicationBundleLocator.inspect(bundle, bundleIdentifier: AntigravityProvider.bundleIdentifier)!
        return .installed(path: found.url.path, version: found.version, identifier: found.identifier)
    }

    func testOnlyTheDefaultAccountCanBeLaunchedAndNothingIsCreated() throws {
        let isolated = try ProviderProfile(providerID: .antigravity, name: "Second", isolation: .isolated)
        XCTAssertThrowsError(try provider.launchTarget(for: isolated, layout: layout, installation: installation)) { error in
            guard case ProviderError.unsupported = error else { return XCTFail("\(error)") }
        }
        let main = try ProviderProfile(providerID: .antigravity, name: "Main account", isolation: .system)
        let target = try provider.launchTarget(for: main, layout: layout, installation: installation)
        guard case let .open(arguments) = target.plan.action else { return XCTFail() }
        XCTAssertEqual(arguments, ["-n", "-a", installation.path!])
        XCTAssertTrue(target.plan.relaunchForwardsToRunningInstance, "second-instance shows or creates a window")
        XCTAssertFalse(FileManager.default.fileExists(atPath: layout.root.path))
        XCTAssertTrue(provider.dataLocations(for: main, layout: layout).map(\.path).contains(root.path("home/.gemini/antigravity").path))
    }

    func testOwnershipIgnoresHelpersTheIDEAndOtherUserDataFolders() async throws {
        let main = try ProviderProfile(providerID: .antigravity, name: "Main account", isolation: .system)
        inspector.set([
            process(10, executable),
            process(11, executable, ["--type=renderer"]),
            process(12, executable, ["--user-data-dir=/elsewhere"]),
            process(13, "/Applications/Antigravity IDE.app/Contents/MacOS/Electron"),
            process(14, bundle.path + "/Contents/Resources/bin/language_server"),
        ])
        XCTAssertEqual(provider.owners(of: main, layout: layout, installation: installation).map(\.pid), [10])
        let actions = MockActions(); actions.windowPIDs = [10]
        let outcome = try await LaunchService(actions: actions).open(try provider.launchTarget(for: main, layout: layout, installation: installation))
        XCTAssertEqual(outcome, .activated(pid: 10)); XCTAssertEqual(actions.openCount, 0)
    }

    func testStoppedApplicationIsLaunchedAndAWindowlessOneIsReopened() async throws {
        let main = try ProviderProfile(providerID: .antigravity, name: "Main account", isolation: .system)
        inspector.set([])
        let actions = MockActions(); actions.windowPIDs = [20]
        actions.onOpen = { [inspector, executable] in inspector.add(process(20, executable!)) }
        let service = LaunchService(actions: actions)
        let first = try await service.open(try provider.launchTarget(for: main, layout: layout, installation: installation))
        XCTAssertEqual(first, .launched(pid: 20))
        actions.windowPIDs = []
        _ = try await service.open(try provider.launchTarget(for: main, layout: layout, installation: installation))
        XCTAssertEqual(actions.openCount, 2, "a windowless instance gets a forwarded launch that shows a window")
    }
}

final class AntigravityCursorVersionIndependenceTests: XCTestCase {
    func testBothProvidersLaunchAndActivateForEveryVersionVariantAndAcrossAnUpdate() async throws {
        let root = try TemporaryRoot(); defer { root.cleanup() }
        let layout = StorageLayout(root: root.path("AgentSwoop"))
        let inspector = MockProcessInspector()
        let cases: [(any RegistryProfileProvider, ProviderID, String, String)] = [
            (AntigravityProvider(inspector: inspector, home: root.path("home")), .antigravity, AntigravityProvider.bundleIdentifier, "Antigravity"),
            (CursorProvider(inspector: inspector, home: root.path("home")), .cursor, CursorProvider.bundleIdentifier, "Cursor"),
        ]
        for (provider, id, identifier, name) in cases {
            let profile = try ProviderProfile(providerID: id, name: "Main account", isolation: .system)
            let bundle = root.path("\(name).app")
            for variant in VersionIndependenceTests.versionVariants {
                let executable = try makeBundle(at: bundle, identifier: identifier, executable: name, version: variant.version, build: variant.build)
                    .resolvingSymlinksInPath().path
                let found = try XCTUnwrap(ApplicationBundleLocator.inspect(bundle, bundleIdentifier: identifier), "\(name) \(variant) must still be detected")
                let installation = ProviderInstallation.installed(path: found.url.path, version: found.version, identifier: found.identifier)
                inspector.set([process(300, executable)])
                let actions = MockActions(); actions.windowPIDs = [300]
                let outcome = try await LaunchService(actions: actions).open(try provider.launchTarget(for: profile, layout: layout, installation: installation))
                XCTAssertEqual(outcome, .activated(pid: 300))
                inspector.set([])
                let launch = MockActions()
                _ = try? await LaunchService(actions: launch).open(try provider.launchTarget(for: profile, layout: layout, installation: installation))
                XCTAssertEqual(launch.openCount, 1, "with no instance running, Open performs a real launch")
            }
            // An update that renames the executable: the instance started from the old build is still found.
            let updated = try makeBundle(at: bundle, identifier: identifier, executable: name + "2", version: "100.0", build: "9")
                .resolvingSymlinksInPath().path
            let found = try XCTUnwrap(ApplicationBundleLocator.inspect(bundle, bundleIdentifier: identifier))
            XCTAssertEqual(found.executableURL.path, updated)
            XCTAssertEqual(provider.runtimeStatus(for: profile, layout: layout,
                                                  installation: .installed(path: found.url.path, version: found.version, identifier: identifier)), .notRunning)
        }
    }

    func testNewProviderSourcesAreFreeOfUsageAndVersionGates() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent("Sources/AgentSwoopCore/AntigravityCursorProviders.swift"), encoding: .utf8)
        for forbidden in ["UsageSnapshot", "UsageMonitor", "UsageRefreshCoordinator", "Keychain", "SecItem", "URLSession", "state.vscdb\")", ".credentials"] {
            XCTAssertFalse(text.contains(forbidden), "provider code must not reference \(forbidden)")
        }
        let views = try String(contentsOf: root.appendingPathComponent("Sources/AgentSwoop/ProviderViews.swift"), encoding: .utf8)
        XCTAssertTrue(views.contains("canAddProfiles"), "Add Profile is shown only where the provider supports it")
    }

    func testNewStringsExistInEveryLanguage() {
        for key in ["agent.add.cursorNote", "agent.add.unsupported", "agent.action.restoreDefault", "agent.action.restoreDefaultHelp",
                    "agent.section.singleAccount", "agent.section.singleAccountHelp"] {
            XCTAssertEqual(Set(L10n.catalog[key]?.keys ?? [:].keys), ["en", "ru", "uz-Latn"], key)
        }
    }
}
