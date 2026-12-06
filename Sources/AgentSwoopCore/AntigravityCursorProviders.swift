import Foundation

/// Instance rules shared by the Electron desktop providers added in 2.3.
public enum DesktopInstanceRules {
    /// A main (GUI) process of the bundle: the bundle's main executable, not an Electron child
    /// (`--type=…`) and not the same executable run in Node mode for a command-line launcher
    /// (`cursor .` runs `…/app/out/cli.js` with the main executable and no `--user-data-dir`).
    public static func isMainInstance(_ process: RunningProcess) -> Bool {
        guard !process.hasSwitch("type") else { return false }
        return !process.arguments.dropFirst().contains { $0.hasSuffix("/out/cli.js") }
    }

    /// Exact ownership: an isolated profile owns the instance whose `--user-data-dir` is its folder.
    /// The default profile owns instances without the switch (or pointing at the default folder).
    /// An instance started with any other folder belongs to no AgentSwoop profile.
    public static func owners(userData: URL?, defaultFolder: URL, among processes: [RunningProcess]) -> [RunningProcess] {
        let standardDefault = defaultFolder.standardizedFileURL.path
        return processes.filter { process in
            guard isMainInstance(process) else { return false }
            let value = process.switchValue("user-data-dir").map { URL(fileURLWithPath: $0).standardizedFileURL.path }
            if let userData { return value == userData.standardizedFileURL.path }
            return value == nil || value == standardDefault
        }
    }

    /// Main executables that may own a profile: the installed bundle's executable always; for an
    /// isolated profile also the same executable name in another bundle path (an update replaced the
    /// bundle while the instance kept running), because its `--user-data-dir` is unique. Activation only.
    public static func candidateFilter(executable: String, executableName: String, isolated: Bool) -> @Sendable (String) -> Bool {
        let suffix = ".app/Contents/MacOS/" + executableName
        return { path in path == executable || (isolated && path.hasSuffix(suffix)) }
    }
}

/// Google Antigravity (com.google.antigravity), the agent desktop application.
///
/// Findings on this Mac (Antigravity 2.38.0), from the installed bundle, its main-process code and
/// the installed `agy` CLI. No credential value was read.
///  - Not a VS Code derivative: a custom Electron app (`dist/main.js`). `agy`, the terminal CLI, is a
///    separate product. "Antigravity IDE.app" (com.google.antigravity-ide) is a different, older
///    VS Code-based application with its own data folders; it is not managed here.
///  - The main process takes Electron's `requestSingleInstanceLock()`; its `second-instance` handler
///    shows or creates a window. A duplicate launch therefore reopens a window and exits.
///  - Core state does not live in Electron's user-data folder. The app resolves it from the home
///    folder (`~/.gemini/<app name>`, `~/.gemini/config`) and starts its language server with that
///    folder name; conversations, projects and settings are there, shared with the `agy` CLI
///    (`~/.gemini/antigravity-cli`). `--user-data-dir` would only move caches, cookies and window state.
///  - No documented switch or environment variable relocates that home-based state. Separate
///    folders alone would therefore NOT separate conversations, settings or the signed-in account.
/// Consequently only the default account is offered; additional profiles are unsupported, and no
/// credentials are ever copied.
public struct AntigravityProvider: RegistryProfileProvider {
    public static let bundleIdentifier = "com.google.antigravity"

    public let descriptor = ProviderDescriptor(
        id: .antigravity, displayName: "Antigravity", kind: .desktopApplication, symbolName: "wand.and.stars",
        summary: "Google Antigravity desktop app. Uses the account already signed in on this Mac.")

    public let capabilities: [ProviderCapability: CapabilitySupport] = [
        .multipleProfiles: .unsupported("Antigravity keeps conversations, projects and sign-in under ~/.gemini, outside --user-data-dir, so a separate data folder would not separate accounts."),
        .isolatedStorage: .unsupported("Only caches, cookies and window state follow --user-data-dir; core state is read from the home folder."),
        .isolatedAuthentication: .unsupported("No supported way to give a second profile its own sign-in; the default account is used as is."),
        .simultaneousInstances: .unsupported("Antigravity allows one instance per user (Electron single-instance lock)."),
        .launch: .supported("Launch Services starts the installed app; a duplicate launch is handed to the running instance."),
        .activateExisting: .supported("The running instance that owns the default data is activated by PID."),
        .processDetection: .supported("The bundle's main executable without a --user-data-dir switch identifies the default instance."),
        .closeOthers: .unsupported("AgentSwoop never quits Antigravity."),
        .cliIntegration: .unsupported("The agy command is a separate tool that shares ~/.gemini state; AgentSwoop does not wrap it."),
        .embeddedCodeConfiguration: .unsupported("Not applicable."),
        .usageMetadata: .experimental("Quota groups and windows from the agy command-line tool (read-only, no model turn). The numbers are labelled CLI usage: nothing non-secret ties the CLI account to the desktop app's account. Usage never affects Open."),
    ]

    public let supportsSystemProfile = true
    public let adoptsDefaultAccountAutomatically = true
    private let inspector: any ProcessInspecting
    private let home: URL

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.inspector = inspector; self.home = home
    }

    public var defaultDataFolder: URL { home.appendingPathComponent("Library/Application Support/Antigravity", isDirectory: true) }
    /// Home-based state shared with the agy CLI. Shown to the owner as part of "Show Data Folder".
    public var sharedStateFolder: URL { home.appendingPathComponent(".gemini/antigravity", isDirectory: true) }

    public func detectInstallation() -> ProviderInstallation {
        guard let bundle = ApplicationBundleLocator.locate(bundleIdentifier: Self.bundleIdentifier, names: ["Antigravity.app"], home: home) else {
            return .missing("Antigravity.app was not found in /Applications or ~/Applications.")
        }
        return .installed(path: bundle.url.path, version: bundle.version, identifier: bundle.identifier)
    }

    public func dataLocations(for profile: ProviderProfile, layout: StorageLayout) -> [URL] {
        [defaultDataFolder, sharedStateFolder]
    }

    public func owners(of profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> [RunningProcess] {
        guard let path = installation.path,
              let bundle = ApplicationBundleLocator.inspect(URL(fileURLWithPath: path), bundleIdentifier: Self.bundleIdentifier) else { return [] }
        let candidates = inspector.processes(where: DesktopInstanceRules.candidateFilter(
            executable: bundle.executableURL.path, executableName: bundle.executableURL.lastPathComponent, isolated: false))
        return DesktopInstanceRules.owners(userData: nil, defaultFolder: defaultDataFolder, among: candidates)
    }

    public func runtimeStatus(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> ProfileRuntimeStatus {
        guard installation.isInstalled else { return .unknown("Not installed") }
        let owners = owners(of: profile, layout: layout, installation: installation)
        return owners.isEmpty ? .notRunning : .running(pids: owners.map(\.pid))
    }

    public func launchTarget(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> LaunchTarget {
        guard profile.providerID == .antigravity else { throw ProviderError.unsupported("Wrong provider.") }
        guard profile.isolation == .system else {
            throw ProviderError.unsupported("Antigravity supports only its default account: its sign-in and conversations are not stored in a profile folder.")
        }
        guard let appPath = installation.path else { throw ProviderError.notInstalled(descriptor.displayName) }
        // "-n": a duplicate launch is handed to the running instance (second-instance → show or create a
        // window) and exits; without it Launch Services would only send a reopen event.
        let plan = LaunchPlan(action: .open(arguments: ["-n", "-a", appPath]), activatesExisting: true,
                              relaunchForwardsToRunningInstance: true, readinessTimeout: .seconds(25))
        let installationCopy = installation
        return LaunchTarget(profileID: profile.id, displayName: profile.name, plan: plan,
                            owners: { owners(of: profile, layout: layout, installation: installationCopy) })
    }
}

/// Cursor (com.todesktop.230313mzl4w4u92), a VS Code derivative.
///
/// Findings on this Mac (Cursor 3.32.25), from `cursor --help`, the bundle's product.json and its
/// main-process code. No credential value was read.
///  - `--user-data-dir` and `--extensions-dir` are documented in the CLI help. Cursor itself starts
///    "new user" instances with `open -n -a <Cursor> --args --user-data-dir=<folder>`.
///  - Single instance is VS Code's per-user-data-folder IPC socket (no Electron single-instance lock),
///    so a different folder is a different instance and a duplicate launch on the same folder is
///    forwarded to the running one.
///  - Settings, extension state and the app's sign-in state live in `<user-data>/User/globalStorage`
///    (VS Code layout, per CodexBar's documentation of `state.vscdb`). Extensions default to
///    `~/.cursor/extensions`; `~/.cursor` also holds MCP, rule, skill and Agent-CLI state that
///    `--user-data-dir` does not move and that profiles therefore share.
///  - The `cursor://` URL scheme is registered once per bundle; with several instances running, macOS
///    chooses which one receives a deep link, so a sign-in callback may reach another profile.
/// Consequently additional profiles are Experimental, and authentication isolation is not claimed.
public struct CursorProvider: RegistryProfileProvider {
    public static let bundleIdentifier = "com.todesktop.230313mzl4w4u92"

    public let descriptor = ProviderDescriptor(
        id: .cursor, displayName: "Cursor", kind: .desktopApplication, symbolName: "cursorarrow.rays",
        summary: "Cursor editor. Additional profiles use separate user-data and extensions folders (unofficial).")

    public let capabilities: [ProviderCapability: CapabilitySupport] = [
        .multipleProfiles: .experimental("The default account plus isolated profiles through --user-data-dir and --extensions-dir; not documented as an account feature."),
        .isolatedStorage: .experimental("User data and extensions follow the profile's folders. ~/.cursor (MCP, rules, skills, Agent CLI) is shared."),
        .isolatedAuthentication: .experimental("Not verified. Separate folders alone do not prove a separate sign-in; browser sign-in callbacks (cursor://) may reach another Cursor window."),
        .simultaneousInstances: .experimental("Different user-data folders take different single-instance sockets; not documented."),
        .launch: .supported("Launch Services starts a new instance; isolated profiles add --user-data-dir and --extensions-dir."),
        .activateExisting: .supported("The instance that owns the profile's user-data folder is activated by PID."),
        .processDetection: .supported("The bundle's main executable plus the --user-data-dir switch identify the owner; helpers and CLI runs are ignored."),
        .closeOthers: .unsupported("AgentSwoop never quits Cursor."),
        .cliIntegration: .unsupported("The cursor and cursor-agent commands are not wrapped by AgentSwoop."),
        .embeddedCodeConfiguration: .unsupported("Not applicable."),
        .usageMetadata: .experimental("Read from Cursor's account dashboard (undocumented interface) inside AgentSwoop's own web session after the owner signs in and links profiles. Cursor's credentials, cookies and state files are never read. Usage never affects Open."),
    ]

    public let supportsSystemProfile = true
    public let adoptsDefaultAccountAutomatically = true
    /// A Unix socket path is limited to 103 bytes on macOS; the socket is `<user-data>/<version>-main.sock`
    /// (`3.32-main.sock` today), so the user-data path may use at most 103 − 1 − 16 characters.
    public static let defaultMaximumUserDataPathLength = 86
    private let inspector: any ProcessInspecting
    private let home: URL
    private let maximumUserDataPathLength: Int

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser,
                maximumUserDataPathLength: Int = CursorProvider.defaultMaximumUserDataPathLength) {
        self.inspector = inspector; self.home = home; self.maximumUserDataPathLength = maximumUserDataPathLength
    }

    public var defaultDataFolder: URL { home.appendingPathComponent("Library/Application Support/Cursor", isDirectory: true) }
    public var sharedConfigurationFolder: URL { home.appendingPathComponent(".cursor", isDirectory: true) }

    public func detectInstallation() -> ProviderInstallation {
        guard let bundle = ApplicationBundleLocator.locate(bundleIdentifier: Self.bundleIdentifier, names: ["Cursor.app"], home: home) else {
            return .missing("Cursor.app was not found in /Applications or ~/Applications.")
        }
        return .installed(path: bundle.url.path, version: bundle.version, identifier: bundle.identifier)
    }

    public func userDataFolder(for profile: ProviderProfile, layout: StorageLayout) -> URL? {
        layout.compactDirectory(profile)?.appendingPathComponent("u", isDirectory: true)
    }

    public func extensionsFolder(for profile: ProviderProfile, layout: StorageLayout) -> URL? {
        layout.compactDirectory(profile)?.appendingPathComponent("e", isDirectory: true)
    }

    public func dataLocations(for profile: ProviderProfile, layout: StorageLayout) -> [URL] {
        if let directory = layout.compactDirectory(profile) { return [directory] }
        return [defaultDataFolder, sharedConfigurationFolder]
    }

    public func owners(of profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> [RunningProcess] {
        guard let path = installation.path,
              let bundle = ApplicationBundleLocator.inspect(URL(fileURLWithPath: path), bundleIdentifier: Self.bundleIdentifier) else { return [] }
        let userData = userDataFolder(for: profile, layout: layout)
        let candidates = inspector.processes(where: DesktopInstanceRules.candidateFilter(
            executable: bundle.executableURL.path, executableName: bundle.executableURL.lastPathComponent, isolated: userData != nil))
        return DesktopInstanceRules.owners(userData: userData, defaultFolder: defaultDataFolder, among: candidates)
    }

    public func runtimeStatus(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> ProfileRuntimeStatus {
        guard installation.isInstalled else { return .unknown("Not installed") }
        let owners = owners(of: profile, layout: layout, installation: installation)
        return owners.isEmpty ? .notRunning : .running(pids: owners.map(\.pid))
    }

    public func launchTarget(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> LaunchTarget {
        guard profile.providerID == .cursor else { throw ProviderError.unsupported("Wrong provider.") }
        guard let appPath = installation.path else { throw ProviderError.notInstalled(descriptor.displayName) }
        // "-n" for every profile: without it Launch Services would activate whichever Cursor instance
        // is already running, which may belong to another profile.
        var arguments = ["-n", "-a", appPath]
        let userData = userDataFolder(for: profile, layout: layout)
        let extensions = extensionsFolder(for: profile, layout: layout)
        if let userData, let extensions {
            guard layout.contains(userData), layout.contains(extensions) else { throw ProviderError.unsafePath }
            // Checked on every Open: Cursor's IPC socket lives in the user-data folder and macOS limits it.
            guard userData.path.utf8.count <= maximumUserDataPathLength else {
                throw ProviderError.unsupported("The profile folder path is too long for Cursor's single-instance socket (\(userData.path.utf8.count) characters, at most \(maximumUserDataPathLength)).")
            }
            arguments += ["--args", "--user-data-dir=" + userData.path, "--extensions-dir=" + extensions.path]
        }
        let plan = LaunchPlan(action: .open(arguments: arguments), activatesExisting: true,
                              relaunchForwardsToRunningInstance: true, readinessTimeout: .seconds(25))
        let installationCopy = installation
        return LaunchTarget(profileID: profile.id, displayName: profile.name, plan: plan,
                            owners: { owners(of: profile, layout: layout, installation: installationCopy) },
                            preflight: {
                                if let userData, let extensions {
                                    try PrivateDirectory.ensure(userData)
                                    try PrivateDirectory.ensure(extensions)
                                }
                            })
    }
}
