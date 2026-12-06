import Foundation
import Darwin
import CodexSwoopCore

public enum RegistryError: Error, LocalizedError, Equatable, Sendable {
    case invalidName, duplicateName, missingProfile, corrupted, unsupportedVersion
    case unsafePath, busy, unavailable, systemProfileExists

    public var errorDescription: String? {
        switch self {
        case .invalidName: "Enter a name of 1–80 characters without control characters."
        case .duplicateName: "A profile with this name already exists for this application."
        case .missingProfile: "The profile no longer exists."
        case .corrupted: "The AgentSwoop profile registry is damaged. It was not changed."
        case .unsupportedVersion: "The profile registry was written by a newer AgentSwoop. It was not changed."
        case .unsafePath: "An AgentSwoop storage path is not a private, regular directory."
        case .busy: "Another AgentSwoop operation is using the profile registry. Try again."
        case .unavailable: "The profile registry could not be read or written."
        case .systemProfileExists: "This application already has a profile for its default account."
        }
    }
}

/// Persisted registry of provider-neutral profiles (schema 1).
public struct RegistryCatalog: Codable, Equatable, Sendable {
    public static let currentSchema = 1
    public var schemaVersion = RegistryCatalog.currentSchema
    public var revision: UInt64 = 0
    public var profiles: [ProviderProfile] = []
    /// Providers whose existing application account was already offered as a default profile.
    /// Recorded once so that a profile the owner removed on purpose is never recreated. Optional so
    /// that registries written by earlier versions load, and earlier versions ignore it.
    public var adoptedDefaults: [ProviderID]?
    public init() {}

    public func profiles(for provider: ProviderID) -> [ProviderProfile] {
        profiles.filter { $0.providerID == provider }
    }

    public func validate() throws {
        guard schemaVersion == Self.currentSchema else { throw RegistryError.unsupportedVersion }
        guard Set(profiles.map(\.id)).count == profiles.count else { throw RegistryError.corrupted }
        var names = Set<String>()
        var systemProviders = Set<ProviderID>()
        for profile in profiles {
            guard (try? ProfileName.validated(profile.name)) == profile.name,
                  profile.updatedAt >= profile.createdAt,
                  names.insert(profile.providerID.rawValue + "\u{0}" + ProfileName.key(profile.name)).inserted else {
                throw RegistryError.corrupted
            }
            if profile.isolation == .system, !systemProviders.insert(profile.providerID).inserted {
                throw RegistryError.corrupted
            }
        }
    }
}

/// Directory layout for AgentSwoop-owned storage. Every profile path is derived from the
/// provider identifier and the profile UUID only.
public struct StorageLayout: Equatable, Sendable {
    public let root: URL

    public init(root: URL) { self.root = root.standardizedFileURL }

    public static var defaultRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/AgentSwoop", isDirectory: true)
    }

    public var registryURL: URL { root.appendingPathComponent("registry.json") }
    public var registryBackupURL: URL { root.appendingPathComponent("registry.backup.json") }
    public var lockURL: URL { root.appendingPathComponent("registry.lock") }
    public var providersURL: URL { root.appendingPathComponent("Providers", isDirectory: true) }
    public var backupsURL: URL { root.appendingPathComponent("Backups", isDirectory: true) }
    public var migrationStateURL: URL { root.appendingPathComponent("migration.json") }
    public var migrationLockURL: URL { root.appendingPathComponent("migration.lock") }

    public func providerDirectory(_ provider: ProviderID) -> URL {
        providersURL.appendingPathComponent(provider.rawValue, isDirectory: true)
    }

    /// Profile data directory. Returns nil for system profiles, which use the application's defaults.
    public func profileDirectory(_ profile: ProviderProfile) -> URL? {
        guard profile.isolation == .isolated else { return nil }
        return providerDirectory(profile.providerID).appendingPathComponent(profile.storageIdentifier, isDirectory: true)
    }

    /// Short-path area for applications whose single-instance socket lives inside the data folder
    /// (Cursor: `<user-data>/<version>-main.sock`, limited to 103 characters on macOS).
    public var compactURL: URL { root.appendingPathComponent("c", isDirectory: true) }

    /// Compact profile folder: the first eight hex digits of the profile id. Nil for system profiles.
    public func compactDirectory(_ profile: ProviderProfile) -> URL? {
        guard profile.isolation == .isolated else { return nil }
        return compactURL.appendingPathComponent(String(profile.storageIdentifier.prefix(8)), isDirectory: true)
    }

    /// True only when `url` is strictly inside this layout's provider area.
    /// Purely lexical: `standardizedFileURL` consults the file system (it rewrites an existing
    /// "/private/tmp/…" to "/tmp/…"), which made the answer change once a folder was created.
    public func contains(_ url: URL) -> Bool {
        let path = url.path
        return (path.hasPrefix(providersURL.path + "/") || path.hasPrefix(compactURL.path + "/"))
            && !path.split(separator: "/").contains { $0 == ".." || $0 == "." }
    }
}

/// Owner-only directory helpers that refuse symbolic links and foreign ownership.
public enum PrivateDirectory {
    /// Ensures `url` is a real (non-symlink) directory owned by the current user with mode 0700.
    /// Missing ancestors are created 0700; existing ancestors (for example /private/tmp or
    /// ~/Library) only need to be directories.
    public static func ensure(_ url: URL) throws {
        let path = url.standardizedFileURL.path
        guard path.hasPrefix("/"), !path.split(separator: "/").contains("..") else { throw RegistryError.unsafePath }
        var info = stat()
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid() else { throw RegistryError.unsafePath }
            if info.st_mode & 0o077 != 0 { guard chmod(path, 0o700) == 0 else { throw RegistryError.unsafePath } }
            return
        }
        guard errno == ENOENT else { throw RegistryError.unsafePath }
        try ensureAncestor(url.standardizedFileURL.deletingLastPathComponent())
        guard mkdir(path, 0o700) == 0 || errno == EEXIST else { throw RegistryError.unavailable }
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid() else {
            throw RegistryError.unsafePath
        }
    }

    private static func ensureAncestor(_ url: URL) throws {
        var info = stat()
        if stat(url.path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFDIR else { throw RegistryError.unsafePath }
            return
        }
        guard errno == ENOENT, url.path != "/" else { throw RegistryError.unsafePath }
        try ensure(url)
    }

    /// Verifies an existing directory without creating or repairing anything.
    public static func isPrivate(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
            && info.st_uid == getuid() && info.st_mode & 0o077 == 0
    }
}

/// Serializes registry I/O off the main actor; a non-blocking flock serializes cooperating processes.
public actor ProfileRegistry {
    public let layout: StorageLayout
    private let writer: AtomicMetadataWriter
    private static let maximumBytes = 1_048_576

    public init(layout: StorageLayout, writer: AtomicMetadataWriter = AtomicMetadataWriter()) {
        self.layout = layout
        self.writer = writer
    }

    public func load() throws -> RegistryCatalog {
        try withLock { try read() }
    }

    /// Read-only inspection: never creates the root, lock or registry.
    public func inspect() throws -> RegistryCatalog {
        guard FileManager.default.fileExists(atPath: layout.registryURL.path) else { return RegistryCatalog() }
        return try read()
    }

    @discardableResult
    public func create(provider: ProviderID, name: String, isolation: ProfileIsolation, id: UUID = UUID()) throws -> ProviderProfile {
        try withLock {
            var catalog = try read()
            let profile = try ProviderProfile(id: id, providerID: provider, name: name, isolation: isolation)
            try ensureUnique(profile, in: catalog)
            if isolation == .system, catalog.profiles(for: provider).contains(where: { $0.isolation == .system }) {
                throw RegistryError.systemProfileExists
            }
            if let directory = layout.profileDirectory(profile) {
                guard layout.contains(directory) else { throw RegistryError.unsafePath }
                try PrivateDirectory.ensure(directory)
            }
            catalog.profiles.append(profile)
            try save(&catalog)
            return profile
        }
    }

    /// Creates the default-account profile for each provider that has no profile yet.
    /// Idempotent: repeated calls never duplicate profiles.
    @discardableResult
    public func seedSystemProfiles(_ providers: [ProviderID], name: String) throws -> RegistryCatalog {
        try withLock {
            var catalog = try read()
            var changed = false
            for provider in providers where catalog.profiles(for: provider).isEmpty {
                catalog.profiles.append(try ProviderProfile(providerID: provider, name: name, isolation: .system))
                changed = true
            }
            if changed { try save(&catalog) }
            return catalog
        }
    }

    /// Registers the application's existing account as a default profile, once per provider, for each
    /// provider that has not been adopted before. A provider that already has a default profile is
    /// only marked. A provider adopted earlier is never touched again, so a default profile that the
    /// owner removed stays removed. Returns the providers that were newly registered.
    @discardableResult
    public func adoptDefaultProfiles(_ providers: [ProviderID], name: String) throws -> [ProviderID] {
        try withLock {
            var catalog = try read()
            var adopted = catalog.adoptedDefaults ?? []
            var registered: [ProviderID] = []
            for provider in providers where !adopted.contains(provider) {
                adopted.append(provider)
                if !catalog.profiles(for: provider).contains(where: { $0.isolation == .system }) {
                    var candidate = name
                    // A profile of the same name may exist (created by hand): keep both, never fail.
                    if catalog.profiles(for: provider).contains(where: { ProfileName.key($0.name) == ProfileName.key(candidate) }) {
                        candidate = name + " (default)"
                    }
                    catalog.profiles.append(try ProviderProfile(providerID: provider, name: candidate, isolation: .system))
                    registered.append(provider)
                }
            }
            if adopted != (catalog.adoptedDefaults ?? []) {
                catalog.adoptedDefaults = adopted
                try save(&catalog)
            }
            return registered
        }
    }

    @discardableResult
    public func rename(id: UUID, name: String) throws -> ProviderProfile {
        try withLock {
            var catalog = try read()
            guard let index = catalog.profiles.firstIndex(where: { $0.id == id }) else { throw RegistryError.missingProfile }
            var profile = catalog.profiles[index]
            profile.name = try ProfileName.validated(name)
            try ensureUnique(profile, in: catalog, excluding: id)
            profile.updatedAt = max(Date(), profile.createdAt)
            catalog.profiles[index] = profile
            try save(&catalog)
            return profile
        }
    }

    /// Renames a profile and sets or clears its account note in one locked write.
    @discardableResult
    public func update(id: UUID, name: String, accountNote: String?) throws -> ProviderProfile {
        try withLock {
            var catalog = try read()
            guard let index = catalog.profiles.firstIndex(where: { $0.id == id }) else { throw RegistryError.missingProfile }
            var profile = catalog.profiles[index]
            profile.name = try ProfileName.validated(name)
            profile.accountNote = try AccountNote.validated(accountNote)
            try ensureUnique(profile, in: catalog, excluding: id)
            profile.updatedAt = max(Date(), profile.createdAt)
            catalog.profiles[index] = profile
            try save(&catalog)
            return profile
        }
    }

    /// Removes the record only. Profile data stays on disk so that sessions are never destroyed
    /// by a mistaken click; the returned URL (if any) tells the user where it remains.
    @discardableResult
    public func remove(id: UUID) throws -> URL? {
        try withLock {
            var catalog = try read()
            guard let index = catalog.profiles.firstIndex(where: { $0.id == id }) else { throw RegistryError.missingProfile }
            let removed = catalog.profiles.remove(at: index)
            try save(&catalog)
            return layout.profileDirectory(removed)
        }
    }

    /// Re-creates a missing isolated profile directory (for example after manual deletion).
    public func ensureDirectory(for profile: ProviderProfile) throws -> URL? {
        guard let directory = layout.profileDirectory(profile) else { return nil }
        guard layout.contains(directory) else { throw RegistryError.unsafePath }
        try PrivateDirectory.ensure(directory)
        return directory
    }

    // MARK: - Private

    private func ensureUnique(_ profile: ProviderProfile, in catalog: RegistryCatalog, excluding: UUID? = nil) throws {
        let key = ProfileName.key(profile.name)
        if catalog.profiles(for: profile.providerID).contains(where: { $0.id != excluding && ProfileName.key($0.name) == key }) {
            throw RegistryError.duplicateName
        }
    }

    private func read() throws -> RegistryCatalog {
        let url = layout.registryURL
        var info = stat()
        if lstat(url.path, &info) != 0 {
            guard errno == ENOENT else { throw RegistryError.unavailable }
            return RegistryCatalog()
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_size <= Self.maximumBytes else {
            throw RegistryError.unsafePath
        }
        let data: Data
        do { data = try Data(contentsOf: url) } catch { throw RegistryError.unavailable }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let catalog: RegistryCatalog
        do { catalog = try decoder.decode(RegistryCatalog.self, from: data) } catch {
            if let header = try? decoder.decode(SchemaHeader.self, from: data), header.schemaVersion > RegistryCatalog.currentSchema {
                throw RegistryError.unsupportedVersion
            }
            throw RegistryError.corrupted
        }
        try catalog.validate()
        return catalog
    }

    private func save(_ catalog: inout RegistryCatalog) throws {
        catalog.revision += 1
        try catalog.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(catalog)
        guard data.count <= Self.maximumBytes else { throw RegistryError.unavailable }
        // Keep the previous successful snapshot for manual recovery.
        if FileManager.default.fileExists(atPath: layout.registryURL.path),
           let previous = try? Data(contentsOf: layout.registryURL) {
            do { try writer.write(previous, to: layout.registryBackupURL) } catch { throw RegistryError.unavailable }
        }
        do { try writer.write(data, to: layout.registryURL) } catch { throw RegistryError.unavailable }
    }

    private func withLock<T>(_ body: () throws -> T) throws -> T {
        try PrivateDirectory.ensure(layout.root)
        let descriptor = open(layout.lockURL.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw RegistryError.unsafePath }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1, info.st_uid == getuid() else {
            throw RegistryError.unsafePath
        }
        // Brief bounded retry: concurrent UI actions in one process are already serialized by the actor.
        var attempts = 0
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            attempts += 1
            guard errno == EWOULDBLOCK, attempts < 40 else { throw RegistryError.busy }
            usleep(25_000)
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }
}

private struct SchemaHeader: Decodable { let schemaVersion: Int }
