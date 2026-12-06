import Foundation
import CodexSwoopCore

/// OpenAI Codex desktop application. Codex profile records and their environment
/// associations remain in the existing Codex store (CodexSwoopCore), because managed
/// environments are validated against that store's root and are bound to directory
/// identities. This provider adds the always-available "Open" path on top of it.
public struct CodexProvider: ApplicationProvider {
    public let descriptor = ProviderDescriptor(
        id: .codex, displayName: "Codex", kind: .desktopApplication, symbolName: "sparkles",
        summary: "OpenAI Codex desktop app. Each profile uses its own CODEX_HOME and Electron data folder.")

    public let capabilities: [ProviderCapability: CapabilitySupport] = [
        .multipleProfiles: .supported("Standard environment plus any number of managed environments."),
        .isolatedStorage: .supported("Separate CODEX_HOME and Electron user-data folder per managed profile."),
        .isolatedAuthentication: .experimental("Separate folders are used, but the signed-in account is not verified technically; check it inside Codex."),
        .simultaneousInstances: .supported("Each profile runs as its own Codex instance (verified on this Mac with two profiles)."),
        .launch: .supported("Launch Services with CODEX_HOME, CODEX_ELECTRON_USER_DATA_PATH and --user-data-dir. Any Codex version may be opened; versions are informational only."),
        .activateExisting: .supported("The running instance that owns the profile's data folder is activated by PID, also after a Codex update."),
        .processDetection: .supported("Exact executable path plus the --user-data-dir switch identify the owner."),
        .closeOthers: .supported("Close Others & Open keeps the existing confirmed, ownership-checked flow."),
        .cliIntegration: .unsupported("The Codex CLI is not managed by AgentSwoop."),
        .embeddedCodeConfiguration: .unsupported("Not applicable: Codex has no embedded Claude Code."),
        .usageMetadata: .experimental("Per-profile limits are read through `codex app-server` (account/rateLimits/read) with the profile's own CODEX_HOME. Numbers are shown only when the app-server confirms that folder and a signed-in ChatGPT account; otherwise the profile shows Unverified or Unavailable. The app-server interface is not a published stable API, and any Codex version is accepted."),
    ]

    private let inspector: any ProcessInspecting
    private let home: URL

    public init(inspector: any ProcessInspecting = SystemProcessInspector(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.inspector = inspector; self.home = home
    }

    public func detectInstallation() -> ProviderInstallation {
        detectInstallation(preferredPath: nil)
    }

    public func detectInstallation(preferredPath: String?) -> ProviderInstallation {
        let candidates = (preferredPath.map { [URL(fileURLWithPath: $0)] } ?? [])
            + CodexBundleInspector.standardLocations(home: home)
        guard let found = CodexBundleInspector.detect(candidates: candidates) else {
            return .missing("Codex (ChatGPT.app) was not found in /Applications or ~/Applications.")
        }
        return .installed(path: found.url.path, version: found.version, identifier: found.bundleIdentifier)
    }

    /// Main Codex processes that own `association`'s Electron data folder.
    public func owners(of association: EnvironmentAssociation, installation: CodexInstallation) -> [RunningProcess] {
        let candidates = Self.candidateFilter(installation: installation, association: association)
        return Self.owners(of: association, among: inspector.processes(where: candidates))
    }

    /// Which executables may own a profile. Any main executable of the installed bundle counts,
    /// so an update that renames the executable keeps the running instance activatable. A managed
    /// profile additionally recognises a Codex main executable at another path (for example a
    /// bundle replaced or moved by an update while the instance kept running), because its
    /// `--user-data-dir` value is unique to the profile. The standard profile has no such
    /// distinctive switch and therefore requires the installed bundle path.
    /// Ownership is used for activation only; nothing is ever terminated on this basis.
    public static func candidateFilter(installation: CodexInstallation, association: EnvironmentAssociation) -> @Sendable (String) -> Bool {
        let macOS = installation.url.resolvingSymlinksInPath().appendingPathComponent("Contents/MacOS").path + "/"
        let exact = installation.executableURL.resolvingSymlinksInPath().path
        let suffix = ".app/Contents/MacOS/" + installation.executableName
        let managed = association.kind == .managed
        return { path in
            if path == exact { return true }
            if path.hasPrefix(macOS), !path.dropFirst(macOS.count).contains("/") { return true }
            return managed && path.hasSuffix(suffix)
        }
    }

    /// Pure ownership rule, unit-tested: a process owns a managed environment only when its
    /// --user-data-dir equals the environment's Electron folder. The standard environment also
    /// owns the default instance started without --user-data-dir.
    public static func owners(of association: EnvironmentAssociation, among processes: [RunningProcess]) -> [RunningProcess] {
        processes.filter { process in
            if let value = process.switchValue("user-data-dir") {
                return URL(fileURLWithPath: value).standardizedFileURL.path
                    == URL(fileURLWithPath: association.electronData).standardizedFileURL.path
            }
            return association.kind == .standardExternal
        }
    }

    public func runtimeStatus(of association: EnvironmentAssociation, installation: CodexInstallation) -> ProfileRuntimeStatus {
        let owners = owners(of: association, installation: installation)
        return owners.isEmpty ? .notRunning : .running(pids: owners.map(\.pid))
    }

    /// Builds the always-available Open target. Directory identity is revalidated immediately
    /// before every launch, reusing the existing validator, so a replaced or symlinked folder is refused.
    public func launchTarget(profileID: UUID, name: String, association: EnvironmentAssociation,
                             installation: CodexInstallation, validator: EnvironmentValidator) throws -> LaunchTarget {
        guard association.kind == .managed || association.kind == .standardExternal else {
            throw ProviderError.unsupported("This environment type is for research only and cannot be opened from AgentSwoop.")
        }
        let specification = try DesktopLaunchSpecification(association: association, allowStandardExternal: true,
                                                           applicationURL: installation.url)
        let plan = LaunchPlan(action: .open(arguments: specification.arguments), activatesExisting: true,
                              relaunchForwardsToRunningInstance: false, readinessTimeout: .seconds(20))
        return LaunchTarget(profileID: profileID, displayName: name, plan: plan,
                            owners: { owners(of: association, installation: installation) },
                            preflight: {
                                try validator.revalidate(association)
                                // Re-create the short socket alias if /private/tmp was cleaned since planning.
                                _ = try DesktopLaunchSpecification.prepareShortPathAlias(for: association)
                            })
    }
}
