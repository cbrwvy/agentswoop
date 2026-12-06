import Foundation

/// The contract every integrated application implements. Providers declare capabilities
/// explicitly; the core never assumes two applications behave the same way.
public protocol ApplicationProvider: Sendable {
    var descriptor: ProviderDescriptor { get }
    var capabilities: [ProviderCapability: CapabilitySupport] { get }
    /// Read-only discovery. Must not launch the application or read user data.
    func detectInstallation() -> ProviderInstallation
}

/// Providers whose profiles live in the AgentSwoop registry.
public protocol RegistryProfileProvider: ApplicationProvider {
    /// Whether a profile using the application's default data may be registered.
    var supportsSystemProfile: Bool { get }
    /// Whether AgentSwoop registers the application's existing account as a "Main account" profile
    /// once the application is installed (see `ProfileRegistry.adoptDefaultProfiles`).
    var adoptsDefaultAccountAutomatically: Bool { get }
    /// Builds a launch target. Must not perform side effects other than validating paths.
    func launchTarget(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) throws -> LaunchTarget
    /// Observes running instances owned by the profile. Read-only.
    func runtimeStatus(for profile: ProviderProfile, layout: StorageLayout, installation: ProviderInstallation) -> ProfileRuntimeStatus
    /// Folders that hold the profile's data, for display and "Show in Finder". Never deleted automatically.
    func dataLocations(for profile: ProviderProfile, layout: StorageLayout) -> [URL]
}

public extension RegistryProfileProvider {
    var adoptsDefaultAccountAutomatically: Bool { false }
}

public struct ProviderRegistry: Sendable {
    public let providers: [any ApplicationProvider]

    public init(providers: [any ApplicationProvider]) {
        precondition(Set(providers.map(\.descriptor.id)).count == providers.count, "duplicate provider identifier")
        self.providers = providers.sorted { $0.descriptor.id < $1.descriptor.id }
    }

    public static func standard(inspector: any ProcessInspecting = SystemProcessInspector(),
                                home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ProviderRegistry {
        ProviderRegistry(providers: [
            CodexProvider(inspector: inspector, home: home),
            ClaudeDesktopProvider(inspector: inspector, home: home),
            ClaudeCodeCLIProvider(inspector: inspector, home: home),
            AntigravityProvider(inspector: inspector, home: home),
            CursorProvider(inspector: inspector, home: home),
        ])
    }

    /// Whether additional (isolated) profiles may be added. Declared by the provider, never assumed.
    public func canAddProfiles(_ id: ProviderID) -> Bool {
        registryProvider(id) != nil && provider(id)?.capabilities[.multipleProfiles]?.isAvailable == true
    }

    public func provider(_ id: ProviderID) -> (any ApplicationProvider)? {
        providers.first { $0.descriptor.id == id }
    }

    public func registryProvider(_ id: ProviderID) -> (any RegistryProfileProvider)? {
        provider(id) as? any RegistryProfileProvider
    }

    public var registryProviderIDs: [ProviderID] {
        providers.compactMap { $0 is any RegistryProfileProvider ? $0.descriptor.id : nil }
    }

    /// Plain-text, secret-free capability report for diagnostics and documentation checks.
    public func capabilityReport() -> String {
        var lines: [String] = []
        for provider in providers {
            lines.append("\(provider.descriptor.displayName) [\(provider.descriptor.id.rawValue)]")
            for capability in ProviderCapability.allCases {
                let support = provider.capabilities[capability] ?? .unsupported("Not declared.")
                lines.append("  \(capability.rawValue): \(support.label) — \(support.note)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

/// Shared bundle discovery for desktop applications.
public enum ApplicationBundleLocator {
    public struct Bundle: Equatable, Sendable {
        public let url: URL
        public let executableURL: URL
        public let version: String
        public let identifier: String
    }

    public static func candidates(named names: [String], home: URL) -> [URL] {
        [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")].flatMap { directory in
            names.map { directory.appendingPathComponent($0) }
        }
    }

    /// Reads Info.plist with a size bound and checks the bundle identifier and a regular executable.
    public static func inspect(_ url: URL, bundleIdentifier: String) -> Bundle? {
        let plist = url.appendingPathComponent("Contents/Info.plist")
        guard url.pathExtension.lowercased() == "app",
              let attributes = try? FileManager.default.attributesOfItem(atPath: plist.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue <= 1_048_576,
              let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == bundleIdentifier,
              let executable = info["CFBundleExecutable"] as? String,
              !executable.isEmpty, !executable.contains("/"), executable != ".", executable != ".." else { return nil }
        let real = url.resolvingSymlinksInPath()
        let executableURL = real.appendingPathComponent("Contents/MacOS/\(executable)")
        guard FileManager.default.isExecutableFile(atPath: executableURL.path) else { return nil }
        let raw = info["CFBundleShortVersionString"] as? String ?? "unknown"
        let version = raw.count <= 80 && !raw.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) ? raw : "unknown"
        return Bundle(url: real, executableURL: executableURL, version: version, identifier: bundleIdentifier)
    }

    public static func locate(bundleIdentifier: String, names: [String], home: URL, preferred: URL? = nil) -> Bundle? {
        let list = (preferred.map { [$0] } ?? []) + candidates(named: names, home: home)
        return list.lazy.compactMap { inspect($0, bundleIdentifier: bundleIdentifier) }.first
    }
}

/// POSIX single-quote escaping for generated shell scripts and copyable commands.
public enum ShellQuoting {
    public static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
