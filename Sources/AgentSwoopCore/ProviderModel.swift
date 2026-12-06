import Foundation

/// Stable provider identifiers. Raw values are persisted in the registry and used as
/// directory names, so they must never change once released.
public enum ProviderID: String, Codable, CaseIterable, Sendable, Comparable {
    case codex
    case claudeDesktop = "claude-desktop"
    case claudeCode = "claude-code"
    case antigravity
    case cursor

    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }
}

public enum ProviderKind: String, Codable, Sendable {
    case desktopApplication
    case commandLineTool
}

/// Capabilities a provider must declare explicitly. Unknown or unverified behavior is
/// reported as `.experimental` or `.unsupported`, never silently assumed.
public enum ProviderCapability: String, CaseIterable, Codable, Sendable {
    case multipleProfiles
    case isolatedStorage
    case isolatedAuthentication
    case simultaneousInstances
    case launch
    case activateExisting
    case processDetection
    case closeOthers
    case cliIntegration
    /// Whether a Claude Code runtime embedded in a desktop application follows the profile's
    /// configuration directory. Reported separately from the application's own storage isolation.
    case embeddedCodeConfiguration
    case usageMetadata
}

public enum CapabilitySupport: Equatable, Sendable {
    /// Verified or officially documented.
    case supported(String)
    /// Implemented with an undocumented or unverified mechanism. The note explains the risk.
    case experimental(String)
    /// Not available. The note explains why.
    case unsupported(String)

    public var isAvailable: Bool {
        switch self {
        case .supported, .experimental: true
        case .unsupported: false
        }
    }

    public var note: String {
        switch self {
        case let .supported(note), let .experimental(note), let .unsupported(note): note
        }
    }

    public var label: String {
        switch self {
        case .supported: "Supported"
        case .experimental: "Experimental"
        case .unsupported: "Not supported"
        }
    }
}

public struct ProviderDescriptor: Equatable, Sendable {
    public let id: ProviderID
    public let displayName: String
    public let kind: ProviderKind
    /// SF Symbol fallback used when the application icon cannot be loaded.
    public let symbolName: String
    public let summary: String

    public init(id: ProviderID, displayName: String, kind: ProviderKind, symbolName: String, summary: String) {
        self.id = id; self.displayName = displayName; self.kind = kind
        self.symbolName = symbolName; self.summary = summary
    }
}

public enum ProviderInstallation: Equatable, Sendable {
    case installed(path: String, version: String, identifier: String)
    case missing(String)

    public var isInstalled: Bool { if case .installed = self { true } else { false } }
    public var path: String? { if case let .installed(path, _, _) = self { path } else { nil } }
    public var version: String? { if case let .installed(_, version, _) = self { version } else { nil } }
}

/// How a profile's data is separated from the application's default data.
public enum ProfileIsolation: String, Codable, Sendable {
    /// The application's own default data (the account already signed in on this Mac).
    case system
    /// A profile-owned directory created and managed by AgentSwoop.
    case isolated
}

/// A provider-neutral profile record stored in the AgentSwoop registry.
public struct ProviderProfile: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let providerID: ProviderID
    public var name: String
    public let isolation: ProfileIsolation
    public let createdAt: Date
    public var updatedAt: Date
    /// Optional label typed by the user (for example the email of the account they sign in with)
    /// so that profiles can be told apart. Never read from the application, never verified, and
    /// never included in diagnostics. Absent in registries written by AgentSwoop 2.0.
    public var accountNote: String?

    /// Path component derived only from the UUID, never from user input.
    public var storageIdentifier: String { id.uuidString.lowercased() }

    public init(id: UUID = UUID(), providerID: ProviderID, name: String, isolation: ProfileIsolation, now: Date = Date()) throws {
        self.id = id
        self.providerID = providerID
        self.name = try ProfileName.validated(name)
        self.isolation = isolation
        self.createdAt = now
        self.updatedAt = now
    }
}

public enum AccountNote {
    /// Empty or whitespace-only input clears the note. Otherwise the profile-name rules apply.
    public static func validated(_ value: String?) throws -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return try ProfileName.validated(value)
    }
}

public enum ProfileName {
    /// Same rules as the existing Codex profile names: trimmed, NFC, 1...80 characters,
    /// at most 512 UTF-8 bytes, no control characters except ZWJ/ZWNJ.
    public static func validated(_ value: String) throws -> String {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !name.isEmpty, name.count <= 80, name.utf8.count <= 512,
              name.unicodeScalars.contains(where: {
                  $0.value != 0x200C && $0.value != 0x200D && !CharacterSet.whitespacesAndNewlines.contains($0)
              }),
              !name.unicodeScalars.contains(where: {
                  CharacterSet.controlCharacters.contains($0) && $0.value != 0x200C && $0.value != 0x200D
              }) else {
            throw RegistryError.invalidName
        }
        return name
    }

    public static func key(_ name: String) -> String {
        name.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }
}

/// Observed runtime state. "Not running" is an observation, never a reason to block a launch.
public enum ProfileRuntimeStatus: Equatable, Sendable {
    case notRunning
    case running(pids: [Int32])
    case unknown(String)

    public var isRunning: Bool { if case .running = self { true } else { false } }
}

public enum LaunchOutcome: Equatable, Sendable {
    /// An existing instance owned by this profile was brought to the front.
    case activated(pid: Int32)
    /// The owned instance was activated but shows no window; the app must open one itself.
    case activatedWithoutWindow(pid: Int32)
    /// An owned instance exists but could not be activated. Nothing was terminated or duplicated.
    case notResponding(pid: Int32)
    /// A new instance was launched and observed.
    case launched(pid: Int32)
    /// The launch request was delivered, but the new instance was not observed before the deadline.
    case launchRequested
    /// A new CLI session window was opened.
    case sessionOpened
    /// Another attempt for this profile is already in progress; the click was not lost.
    case alreadyInProgress

    public var message: String {
        switch self {
        case .activated: "Brought the existing window to the front."
        case .activatedWithoutWindow: "The app is running without an open window. Use its Dock icon or menu to open one."
        case .notResponding: "The app is running for this profile but did not respond. Nothing was closed; try again or switch to it from the Dock."
        case .launched: "Opened."
        case .launchRequested: "Open requested. The app may still be starting."
        case .sessionOpened: "Opened a new terminal session."
        case .alreadyInProgress: "Already opening. Bringing it forward when it appears."
        }
    }
}

public enum ProviderError: Error, LocalizedError, Equatable, Sendable {
    case notInstalled(String)
    case unsupported(String)
    case unsafePath
    case launchFailed(String)
    case missingEnvironment

    public var errorDescription: String? {
        switch self {
        case let .notInstalled(name): "\(name) is not installed in /Applications or ~/Applications."
        case let .unsupported(reason): reason
        case .unsafePath: "The profile folder is not a private, regular directory owned by you."
        case let .launchFailed(detail): "The launch request failed: \(detail)"
        case .missingEnvironment: "This profile is not linked to a data folder yet."
        }
    }
}
