import Foundation
import CodexSwoopCore

/// Claude Desktop (com.anthropic.claudefordesktop).
///
/// Findings on this Mac (Claude 18.35363.0), from the installed bundle and launcher code:
///  - Anthropic documents no multi-account or profile feature for Claude Desktop.
///  - Signed builds delete and ignore CLAUDE_USER_DATA_DIR.
///  - Electron's --user-data-dir switch is honored; the app detects it as "userData relocated"
///    and disables local pairing for that instance. It is not on the app's blocked-switch list.
///  - The single-instance lock is taken after the data folder is chosen, so an instance with a
///    different folder does not hand off to the default instance; a duplicate launch on the
///    same folder is forwarded to the running instance ("second-instance" reopens its window).
///  - The claude:// URL scheme is registered once per bundle. With several instances running,
///    macOS chooses which instance receives a deep link, so browser-based sign-in callbacks
///    are not guaranteed to reach the profile that started them.
///  - The Electron safe-storage Keychain key is per application, not per data folder.
///  - Embedded Claude Code (Code tab): the main process resolves its configuration folder as
///    process.env.CLAUDE_CONFIG_DIR, else ~/.claude, and starts the embedded CLI with
///    {...process.env, ...overrides}; the CLI binary is downloaded into the data folder
///    (<user-data>/claude-code/<version>/...). The running default instance was observed to give
///    its embedded sessions no CLAUDE_CONFIG_DIR (so they use ~/.claude). Whether an isolated
///    instance's embedded sessions honor the inherited value was not verified at runtime.
/// Consequently isolated profiles are offered as Experimental, and authentication isolation
/// is never reported as verified.
public struct ClaudeDesktopProvider: RegistryProfileProvider {
    public static let bundleIdentifier = "com.anthropic.claudefordesktop"

    public let descriptor = ProviderDescriptor(
        id: .claudeDesktop, displayName: "Claude Desktop", kind: .desktopApplication, symbolName: "bubble.left.and.bubble.right",
        summary: "Claude desktop app. Additional profiles use a separate Electron data folder (unofficial).")

    public let capabilities: [ProviderCapability: CapabilitySupport] = [
        .multipleProfiles: .experimental("The default account plus isolated profiles; not an Anthropic-supported feature."),
        .isolatedStorage: .experimental("Electron --user-data-dir gives each isolated profile its own cookies, local storage and settings. The embedded Claude Code configuration is reported separately."),
        .isolatedAuthentication: .experimental("Owner-reported manual acceptance on macOS; not an Anthropic-supported feature and not verified automatically. macOS routes claude:// callbacks to one Claude.app instance; use an in-window email verification code, or temporarily quit other Claude windows yourself during Google/SSO sign-in."),
        .simultaneousInstances: .experimental("Different data folders take different single-instance locks (verified live; owner-reported multi-account acceptance); not documented by Anthropic."),
        .launch: .supported("Launch Services new instance; isolated profiles add --user-data-dir and CLAUDE_CONFIG_DIR."),
        .activateExisting: .supported("The instance that owns the profile's data folder is activated by PID."),
        .processDetection: .supported("Exact executable path plus the --user-data-dir switch identify the owner."),
        .closeOthers: .unsupported("AgentSwoop never quits Claude Desktop."),
        .cliIntegration: .unsupported("Use the Claude Code CLI provider for terminal sessions."),
        .embeddedCodeConfiguration: .experimental("Isolated profiles start Claude with CLAUDE_CONFIG_DIR set to the profile's claude-code folder (owner-reported account-specific behavior where supported by subscription; not documented by Anthropic and not verified automatically). The default profile uses ~/.claude."),
        .usageMetadata: .experimental("Claude Desktop runs its embedded Claude Code headless and never executes the statusLine (verified live, AS-009). Usage comes from the claude.ai usage page read in AgentSwoop's own web session, for an account the owner linked to this profile. Claude's credentials are never read."),
    ]

    public let supportsSystemProfile = true
    private let inspector: any ProcessInspecting
    private let home: URL

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.inspector = inspector; self.home = home
    }

    /// Main executables that may own a profile. The installed bundle's main executable always
    /// counts. An isolated profile also recognises a Claude main executable at another path (for
    /// example after an update replaced the bundle while the instance kept running), because its
    /// --user-data-dir value is unique to the profile. The default profile requires the installed
    /// bundle path, so another app's executable can never be mistaken for it. Activation only.
    public static func candidateFilter(executable: String, executableName: String, isolated: Bool) -> @Sendable (String) -> Bool {
        let suffix = ".app/Contents/MacOS/" + executableName
        return { path in path == executable || (isolated && path.hasSuffix(suffix)) }
    }

    public var defaultDataFolder: URL { home.appendingPathComponent("Library/Application Support/Claude", isDirectory: true) }

    public func detectInstallation() -> ProviderInstallation {
        guard let bundle = ApplicationBundleLocator.locate(bundleIdentifier: Self.bundleIdentifier, names: ["Claude.app"], home: home) else {
            return .missing("Claude.app was not found in /Applications or ~/Applications.")
        }
        return .installed(path: bundle.url.path, version: bundle.version, identifier: bundle.identifier)
    }

    public func userDataFolder(for profile: ProviderProfile, layout: StorageLayout) -> URL? {
        layout.profileDirectory(profile)?.appendingPathComponent("user-data", isDirectory: true)
    }

    public func claudeCodeFolder(for profile: ProviderProfile, layout: StorageLayout) -> URL? {
        layout.profileDirectory(profile)?.appendingPathComponent("claude-code", isDirectory: true)
    }

    public func dataLocations(for profile: ProviderProfile, layout: StorageLayout) -> [URL] {
        if let directory = layout.profileDirectory(profile) { return [directory] }
        return [defaultDataFolder]
    }

    /// Pure ownership rule: an isolated profile owns the main GUI instance whose --user-data-dir is its folder;
    /// the default profile owns instances without the switch or pointing at the default folder. Electron child
    /// processes (`--type=…`) are always excluded.
    public static func owners(userData: URL?, defaultFolder: URL, among processes: [RunningProcess]) -> [RunningProcess] {
        let standardDefault = defaultFolder.standardizedFileURL.path
        return processes.filter { process in
            guard !process.hasSwitch("type") else { return false }
            let value = process.switchValue("user-data-dir").map { URL(fileURLWithPath: $0).standardizedFileURL.path }
            if let userData { return value == userData.standardizedFileURL.path }
            return value == nil || value == standardDefault
        }
    }

    private func mainProcesses(_ installation: ProviderInstallation, isolated: Bool) -> [RunningProcess] {
        guard let path = installation.path,
              let bundle = ApplicationBundleLocator.inspect(URL(fileURLWithPath: path), bundleIdentifier: Self.bundleIdentifier) else { return [] }
        return inspector.processes(where: Self.candidateFilter(executable: bundle.executableURL.path,
                                                               executableName: bundle.executableURL.lastPathComponent,
                                                               isolated: isolated))
    }

    /// Running Claude main GUI instances that belong to other profiles (or to no AgentSwoop profile).
    /// Excludes Electron helper/renderer child processes (`--type=…`).
    /// Used only to explain launch/callback routing; never to act on those processes.
    public func otherInstances(than profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> [RunningProcess] {
        let mine = Set(owners(of: profile, layout: layout, installation: installation).map(\.pid))
        return mainProcesses(installation, isolated: false).filter { !$0.hasSwitch("type") && !mine.contains($0.pid) }
    }

    public func owners(of profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> [RunningProcess] {
        let userData = userDataFolder(for: profile, layout: layout)
        return Self.owners(userData: userData, defaultFolder: defaultDataFolder,
                           among: mainProcesses(installation, isolated: userData != nil))
    }

    public func runtimeStatus(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> ProfileRuntimeStatus {
        guard installation.isInstalled else { return .unknown("Not installed") }
        let owners = owners(of: profile, layout: layout, installation: installation)
        return owners.isEmpty ? .notRunning : .running(pids: owners.map(\.pid))
    }

    public func launchTarget(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> LaunchTarget {
        guard profile.providerID == .claudeDesktop else { throw ProviderError.unsupported("Wrong provider.") }
        guard let appPath = installation.path else { throw ProviderError.notInstalled(descriptor.displayName) }
        // "-n" is required for every profile: without it Launch Services would activate whichever
        // Claude instance is already running, which may belong to another profile.
        var arguments = ["-n", "-a", appPath]
        let userData = userDataFolder(for: profile, layout: layout)
        let codeFolder = claudeCodeFolder(for: profile, layout: layout)
        if let userData, let codeFolder {
            guard layout.contains(userData), layout.contains(codeFolder) else { throw ProviderError.unsafePath }
            // Keep the embedded Claude Code configuration (history, settings, plugins) with the profile
            // instead of sharing ~/.claude with the default account.
            arguments += ["--env", "CLAUDE_CONFIG_DIR=" + codeFolder.path, "--args", "--user-data-dir=" + userData.path]
        }
        let plan = LaunchPlan(action: .open(arguments: arguments), activatesExisting: true,
                              relaunchForwardsToRunningInstance: true, readinessTimeout: .seconds(20))
        let installationCopy = installation
        return LaunchTarget(profileID: profile.id, displayName: profile.name, plan: plan,
                            owners: { owners(of: profile, layout: layout, installation: installationCopy) },
                            preflight: {
                                if let userData, let codeFolder {
                                    try PrivateDirectory.ensure(userData)
                                    try PrivateDirectory.ensure(codeFolder)
                                }
                            })
    }
}

/// Live, read-only snapshot of running Claude Desktop instances relevant to authenticating an isolated profile.
public struct ClaudeDesktopSignInState: Equatable, Sendable {
    public let profileName: String
    public let ownInstanceRunning: Bool
    public let otherInstanceCount: Int

    public init(profileName: String, ownInstanceRunning: Bool, otherInstanceCount: Int) {
        self.profileName = profileName
        self.ownInstanceRunning = ownInstanceRunning
        self.otherInstanceCount = max(0, otherInstanceCount)
    }

    /// True when no other Claude Desktop main instance is running, so macOS Launch Services will route
    /// `claude://` callbacks (such as Google Sign-In) directly to this profile's window.
    public var browserCallbacksSafeForThisProfile: Bool { otherInstanceCount == 0 }
}

/// Pure, localized guidance for authenticating an isolated Claude Desktop profile without disturbing
/// other running Claude Desktop sessions (AS-013).
public enum ClaudeDesktopSignInAdvisor {
    public static func state(for profile: ProviderProfile?, provider: ClaudeDesktopProvider,
                             layout: StorageLayout, installation: ProviderInstallation) -> ClaudeDesktopSignInState {
        let name = profile?.name ?? "Claude Desktop"
        guard installation.isInstalled else {
            return ClaudeDesktopSignInState(profileName: name, ownInstanceRunning: false, otherInstanceCount: 0)
        }
        if let profile {
            let own = provider.owners(of: profile, layout: layout, installation: installation)
            let others = provider.otherInstances(than: profile, layout: layout, installation: installation)
            return ClaudeDesktopSignInState(profileName: name, ownInstanceRunning: !own.isEmpty, otherInstanceCount: others.count)
        }
        guard let synthetic = try? ProviderProfile(providerID: .claudeDesktop, name: name, isolation: .isolated) else {
            return ClaudeDesktopSignInState(profileName: name, ownInstanceRunning: false, otherInstanceCount: 0)
        }
        let others = provider.otherInstances(than: synthetic, layout: layout, installation: installation)
        return ClaudeDesktopSignInState(profileName: name, ownInstanceRunning: false, otherInstanceCount: others.count)
    }

    public static func statusBanner(for state: ClaudeDesktopSignInState) -> String {
        if state.otherInstanceCount > 0 {
            return L10n.text("agent.guide.statusConflict", state.otherInstanceCount, state.profileName)
        }
        return L10n.text("agent.guide.statusReady", state.profileName)
    }

    public static func confirmationText(for state: ClaudeDesktopSignInState) -> String {
        statusBanner(for: state) + "\n\n" + L10n.text("agent.guide.body")
    }
}

/// Claude Code command-line tool. Isolation uses CLAUDE_CONFIG_DIR, which Anthropic documents
/// for signing in to multiple accounts: settings, history, plugins and credentials (macOS Keychain
/// entry keyed to the directory, or .credentials.json inside it) follow the directory.
public struct ClaudeCodeCLIProvider: RegistryProfileProvider {
    public let descriptor = ProviderDescriptor(
        id: .claudeCode, displayName: "Claude Code CLI", kind: .commandLineTool, symbolName: "terminal",
        summary: "Claude Code in Terminal. Each profile has its own CLAUDE_CONFIG_DIR.")

    public let capabilities: [ProviderCapability: CapabilitySupport] = [
        .multipleProfiles: .supported("Documented by Anthropic: one configuration directory per account."),
        .isolatedStorage: .supported("CLAUDE_CONFIG_DIR relocates settings, sessions, plugins and .claude.json."),
        .isolatedAuthentication: .supported("Documented: credentials are keyed to CLAUDE_CONFIG_DIR. Console sign-ins without an API key are stored outside it and are shared."),
        .simultaneousInstances: .supported("Each terminal session is an independent process."),
        .launch: .supported("Opens a new terminal window running claude with the profile's CLAUDE_CONFIG_DIR."),
        .activateExisting: .experimental("Show Session brings forward the terminal app that hosts this profile's running session (matched by CLAUDE_CONFIG_DIR); the exact window or tab is not selected. New Session always starts a new one."),
        .processDetection: .supported("Counts running claude processes by their CLAUDE_CONFIG_DIR value."),
        .closeOthers: .unsupported("AgentSwoop never terminates Claude Code sessions."),
        .cliIntegration: .supported("Copy Command gives a shell command for the profile."),
        .embeddedCodeConfiguration: .unsupported("Not applicable: this is the standalone CLI. See Claude Desktop for its embedded copy."),
        .usageMetadata: .experimental("Optional per-profile statusLine setup (explicit consent, reversible) in the profile's CLAUDE_CONFIG_DIR. Claude Code supplies the numbers while a session runs; AgentSwoop only reads its own cache and never calls an API."),
    ]

    public let supportsSystemProfile = true
    private let inspector: any ProcessInspecting
    private let home: URL

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.inspector = inspector; self.home = home
    }

    public var defaultConfigFolder: URL { home.appendingPathComponent(".claude", isDirectory: true) }

    public var candidateExecutables: [URL] {
        [home.appendingPathComponent(".local/bin/claude"), URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
         URL(fileURLWithPath: "/usr/local/bin/claude"), home.appendingPathComponent(".claude/local/claude")]
    }

    /// Discovery without executing the tool (running it could trigger its auto-updater).
    public func detectInstallation() -> ProviderInstallation {
        for candidate in candidateExecutables where FileManager.default.isExecutableFile(atPath: candidate.path) {
            let resolved = candidate.resolvingSymlinksInPath()
            let version = resolved.deletingLastPathComponent().lastPathComponent == "versions" ? resolved.lastPathComponent : "unknown"
            return .installed(path: candidate.path, version: version, identifier: resolved.path)
        }
        return .missing("The claude command was not found in ~/.local/bin, /opt/homebrew/bin, /usr/local/bin or ~/.claude/local.")
    }

    public func configFolder(for profile: ProviderProfile, layout: StorageLayout) -> URL? {
        layout.profileDirectory(profile)?.appendingPathComponent("config", isDirectory: true)
    }

    public func launcherURL(for profile: ProviderProfile, layout: StorageLayout) -> URL {
        layout.providerDirectory(.claudeCode).appendingPathComponent("launchers", isDirectory: true)
            .appendingPathComponent(profile.storageIdentifier + ".command")
    }

    public func dataLocations(for profile: ProviderProfile, layout: StorageLayout) -> [URL] {
        if let directory = layout.profileDirectory(profile) { return [directory] }
        return [defaultConfigFolder]
    }

    /// Shell command that starts a session with this profile (for Copy Command).
    public func shellCommand(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> String {
        let executable = installation.path.map(ShellQuoting.quote) ?? "claude"
        if let config = configFolder(for: profile, layout: layout) {
            return "CLAUDE_CONFIG_DIR=\(ShellQuoting.quote(config.path)) \(executable)"
        }
        return "env -u CLAUDE_CONFIG_DIR \(executable)"
    }

    public func launcherScript(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> String {
        guard let executable = installation.path else { throw ProviderError.notInstalled(descriptor.displayName) }
        let environment: String
        if let config = configFolder(for: profile, layout: layout) {
            guard layout.contains(config) else { throw ProviderError.unsafePath }
            environment = "export CLAUDE_CONFIG_DIR=\(ShellQuoting.quote(config.path))"
        } else {
            environment = "unset CLAUDE_CONFIG_DIR"
        }
        let quotedExecutable = ShellQuoting.quote(executable)
        // The export runs after the login shell's startup files, so a CLAUDE_CONFIG_DIR set there
        // cannot redirect this profile. The executable is re-checked at run time because the CLI
        // may have been removed or updated after AgentSwoop wrote this script.
        return """
        #!/bin/zsh -l
        # Generated by AgentSwoop. Starts Claude Code with one profile's configuration directory.
        # Regenerated on every Open; edits are overwritten.
        \(environment)
        cd "$HOME" || exit 1
        printf '\\033]0;%s\\007' \(ShellQuoting.quote("Claude Code — " + profile.name))
        if [ ! -x \(quotedExecutable) ]; then
          print -r -- 'Claude Code was not found at the path AgentSwoop detected. Reinstall it, then choose New Session again.'
          exit 127
        fi
        exec \(quotedExecutable)

        """
    }

    /// True for executables that belong to the standalone CLI (not the copy embedded in Claude Desktop).
    public func isCLIExecutable(_ path: String, installation: ProviderInstallation) -> Bool {
        let desktopData = home.appendingPathComponent("Library/Application Support/Claude").path + "/"
        guard !path.hasPrefix(desktopData) else { return false }
        if let identifier = installation.path.map({ URL(fileURLWithPath: $0).resolvingSymlinksInPath() }) {
            if path == identifier.path { return true }
            if identifier.deletingLastPathComponent().lastPathComponent == "versions",
               path.hasPrefix(identifier.deletingLastPathComponent().path + "/") { return true }
        }
        return false
    }

    /// Pure ownership rule: CLAUDE_CONFIG_DIR equal to the profile folder; the default profile owns
    /// sessions without the variable or with ~/.claude.
    public static func owns(configValue: String?, configFolder: URL?, defaultFolder: URL) -> Bool {
        let value = configValue.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0).standardizedFileURL.path }
        if let configFolder { return value == configFolder.standardizedFileURL.path }
        return value == nil || value == defaultFolder.standardizedFileURL.path
    }

    public func sessions(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> [RunningProcess] {
        guard installation.isInstalled else { return [] }
        let config = configFolder(for: profile, layout: layout)
        let installationCopy = installation
        return inspector.processes { isCLIExecutable($0, installation: installationCopy) }.filter {
            Self.owns(configValue: inspector.environmentValue(pid: $0.pid, key: "CLAUDE_CONFIG_DIR"),
                      configFolder: config, defaultFolder: defaultConfigFolder)
        }
    }

    /// Parent chain of a session process (nearest first, launchd excluded), used to find the
    /// terminal application that hosts it. Bounded so a damaged process table cannot loop.
    public func ancestors(of pid: Int32) -> [Int32] {
        var chain: [Int32] = []
        var current = pid
        while chain.count < 16, let parent = inspector.parentPID(of: current), parent > 1, !chain.contains(parent) {
            chain.append(parent); current = parent
        }
        return chain
    }

    public func runtimeStatus(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> ProfileRuntimeStatus {
        guard installation.isInstalled else { return .unknown("Not installed") }
        let sessions = sessions(for: profile, layout: layout, installation: installation)
        return sessions.isEmpty ? .notRunning : .running(pids: sessions.map(\.pid))
    }

    public func launchTarget(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> LaunchTarget {
        guard profile.providerID == .claudeCode else { throw ProviderError.unsupported("Wrong provider.") }
        let script = try launcherScript(for: profile, layout: layout, installation: installation)
        let launcher = launcherURL(for: profile, layout: layout)
        let config = configFolder(for: profile, layout: layout)
        let plan = LaunchPlan(action: .terminalScript(url: launcher, contents: script), activatesExisting: false)
        return LaunchTarget(profileID: profile.id, displayName: profile.name, plan: plan,
                            owners: { [] },
                            preflight: { if let config { try PrivateDirectory.ensure(config) } })
    }
}
