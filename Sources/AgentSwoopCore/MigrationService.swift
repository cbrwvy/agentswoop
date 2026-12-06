import Foundation
import Darwin
import CryptoKit
import CodexSwoopCore

/// Persisted migration state (schema 1). Written last, so it is the commit point.
public struct MigrationState: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var schemaVersion = 1
    /// Highest completed migration version.
    public var version: Int
    public var completedAt: Date
    /// Root of the Codex profile store used by AgentSwoop.
    public var codexStoreRoot: String
    /// True when the CodexSwoop store was adopted in place.
    public var adoptedLegacyStore: Bool
    /// Backup folder name under AgentSwoop/Backups, if a backup was taken.
    public var backupName: String?
    public var importedPreferences: [String]
}

public struct MigrationBackupManifest: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let name: String
        public let size: Int
        public let sha256: String
    }
    public var schemaVersion = 1
    public let createdAt: Date
    public let legacyRoot: String
    public let files: [Entry]
}

public enum MigrationError: Error, LocalizedError, Equatable, Sendable {
    case unsafeLegacyStore, backupFailed(String), backupVerificationFailed(String), stateUnreadable
    case newerState, noBackup, restoreFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsafeLegacyStore: "The CodexSwoop data folder is not a private directory owned by you. It was left untouched."
        case let .backupFailed(name): "Could not back up \(name). Nothing was migrated; CodexSwoop data is unchanged."
        case let .backupVerificationFailed(name): "The backup of \(name) did not match the original. Nothing was migrated."
        case .stateUnreadable: "The AgentSwoop migration record is damaged. CodexSwoop data was not changed."
        case .newerState: "The migration record was written by a newer AgentSwoop."
        case .noBackup: "No CodexSwoop metadata backup exists."
        case let .restoreFailed(name): "Could not restore \(name) from the migration backup."
        }
    }
}

public struct MigrationResult: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case freshInstall, migrated, alreadyMigrated }
    public let kind: Kind
    public let state: MigrationState
}

/// Moves the product from CodexSwoop to AgentSwoop without moving or rewriting user data.
///
/// Design (version 1, "adopt in place"):
///  - The CodexSwoop store (~/Library/Application Support/CodexSwoop) is NOT moved or copied.
///    Managed Codex environments inside it hold sign-in data, are bound to directory identities,
///    may be in use by a running Codex instance, and are validated against that store's root.
///  - Before anything else, top-level metadata files (*.json, no environment folders, no
///    credentials) are copied to AgentSwoop/Backups/<name>/ and verified by SHA-256.
///  - Interface preferences are copied from the old defaults domain when absent in the new one.
///  - The AgentSwoop registry is seeded with a default-account profile per registry provider.
///  - migration.json is written last. A failure before it leaves CodexSwoop data untouched and
///    the next launch retries; repeated runs after it are no-ops (idempotent).
public struct MigrationService: Sendable {
    public let layout: StorageLayout
    public let legacyRoot: URL
    public let legacyDefaultsDomain: String
    public let preferenceKeys: [String]
    private let writer: AtomicMetadataWriter

    public static let legacyDomain = "io.github.cbrwvy.codexswoop"
    public static let defaultPreferenceKeys = ["interfaceLanguage", "codexApplicationPath"]
    public static var defaultLegacyRoot: URL { ProfileStore.defaultRoot }

    public init(layout: StorageLayout, legacyRoot: URL = MigrationService.defaultLegacyRoot,
                legacyDefaultsDomain: String = MigrationService.legacyDomain,
                preferenceKeys: [String] = MigrationService.defaultPreferenceKeys,
                writer: AtomicMetadataWriter = AtomicMetadataWriter()) {
        self.layout = layout; self.legacyRoot = legacyRoot
        self.legacyDefaultsDomain = legacyDefaultsDomain; self.preferenceKeys = preferenceKeys; self.writer = writer
    }

    /// Reads the committed state without creating anything.
    public func currentState() throws -> MigrationState? {
        guard FileManager.default.fileExists(atPath: layout.migrationStateURL.path) else { return nil }
        guard let data = try? Data(contentsOf: layout.migrationStateURL) else { throw MigrationError.stateUnreadable }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let state = try? decoder.decode(MigrationState.self, from: data), state.schemaVersion == 1 else {
            throw MigrationError.stateUnreadable
        }
        guard state.version <= MigrationState.currentVersion else { throw MigrationError.newerState }
        return state
    }

    /// Runs the migration if needed. `newDefaults` receives imported preferences.
    public func run(newDefaults: UserDefaults, seedProviders: [ProviderID], seedName: String = "Main account",
                    now: Date = Date()) async throws -> MigrationResult {
        // The record stores whole seconds (ISO 8601); use the same precision in memory.
        let now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        try PrivateDirectory.ensure(layout.root)
        let lock = try FileLock(url: layout.migrationLockURL)
        defer { lock.unlock() }
        if let state = try currentState(), state.version >= MigrationState.currentVersion {
            return MigrationResult(kind: .alreadyMigrated, state: state)
        }

        let legacyExists = try legacyStoreExists()
        var backupName: String?
        var createdBackup: URL?
        do {
            if legacyExists {
                let backup = try backupLegacyMetadata(now: now)
                backupName = backup.lastPathComponent
                createdBackup = backup
            }
            let imported = importPreferences(into: newDefaults)
            let registry = ProfileRegistry(layout: layout)
            try await registry.seedSystemProfiles(seedProviders, name: seedName)
            let codexRoot = legacyExists ? legacyRoot : layout.providerDirectory(.codex)
            if !legacyExists { try PrivateDirectory.ensure(codexRoot) }
            let state = MigrationState(version: MigrationState.currentVersion, completedAt: now,
                                       codexStoreRoot: codexRoot.path, adoptedLegacyStore: legacyExists,
                                       backupName: backupName, importedPreferences: imported)
            try writeState(state)
            return MigrationResult(kind: legacyExists ? .migrated : .freshInstall, state: state)
        } catch {
            // Roll back only what this attempt created. CodexSwoop data was never modified.
            if let createdBackup { try? FileManager.default.removeItem(at: createdBackup) }
            throw error
        }
    }

    /// Restores CodexSwoop metadata files from a migration backup. Current files are first saved
    /// to a new "pre-restore" backup, so the restore itself can be undone. Environment folders are
    /// never touched.
    public func restoreLegacyMetadata(backupName: String, now: Date = Date()) throws -> [String] {
        guard backupName.range(of: #"^[A-Za-z0-9._-]{1,128}$"#, options: .regularExpression) != nil,
              backupName != ".", backupName != ".." else { throw MigrationError.noBackup }
        let backup = layout.backupsURL.appendingPathComponent(backupName, isDirectory: true)
        let manifest = try readManifest(backup)
        guard try legacyStoreExists() else { throw MigrationError.unsafeLegacyStore }
        // Cooperate with the Codex store's own writers (same lock file, same flock protocol).
        let storeLock = try FileLock(url: legacyRoot.appendingPathComponent("metadata.lock"))
        defer { storeLock.unlock() }
        _ = try backupLegacyMetadata(now: now, prefix: "pre-restore")
        var restored: [String] = []
        for entry in manifest.files {
            let source = backup.appendingPathComponent(entry.name)
            guard let data = try? Data(contentsOf: source), Self.sha256(data) == entry.sha256 else {
                throw MigrationError.restoreFailed(entry.name)
            }
            do { try writer.write(data, to: legacyRoot.appendingPathComponent(entry.name)) } catch {
                throw MigrationError.restoreFailed(entry.name)
            }
            restored.append(entry.name)
        }
        return restored
    }

    public func backups() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: layout.backupsURL.path)) ?? []
        return names.filter { !$0.hasPrefix(".") }.sorted()
    }

    // MARK: - Steps

    private func legacyStoreExists() throws -> Bool {
        var info = stat()
        guard lstat(legacyRoot.path, &info) == 0 else {
            guard errno == ENOENT else { throw MigrationError.unsafeLegacyStore }
            return false
        }
        guard info.st_mode & S_IFMT == S_IFDIR, info.st_uid == getuid() else { throw MigrationError.unsafeLegacyStore }
        return true
    }

    /// Top-level regular *.json files only: profile names, environment references, journals.
    /// Environment folders (which contain sign-in data) are deliberately excluded.
    func legacyMetadataFiles() throws -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: legacyRoot.path)) ?? []
        return names.filter { name in
            guard name.hasSuffix(".json"), !name.hasPrefix(".") else { return false }
            var info = stat()
            return lstat(legacyRoot.appendingPathComponent(name).path, &info) == 0
                && info.st_mode & S_IFMT == S_IFREG && info.st_size <= 4 * 1_048_576
        }.sorted()
    }

    private func backupLegacyMetadata(now: Date, prefix: String = "codexswoop-migration") throws -> URL {
        try PrivateDirectory.ensure(layout.backupsURL)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withYear, .withMonth, .withDay, .withTime, .withTimeZone]
        let stamp = formatter.string(from: now).replacingOccurrences(of: ":", with: "")
        var name = "\(prefix)-\(stamp)"
        var suffix = 1
        while FileManager.default.fileExists(atPath: layout.backupsURL.appendingPathComponent(name).path) {
            suffix += 1; name = "\(prefix)-\(stamp)-\(suffix)"
        }
        let folder = layout.backupsURL.appendingPathComponent(name, isDirectory: true)
        try PrivateDirectory.ensure(folder)
        var entries: [MigrationBackupManifest.Entry] = []
        do {
            for file in try legacyMetadataFiles() {
                guard let data = try? Data(contentsOf: legacyRoot.appendingPathComponent(file)) else {
                    throw MigrationError.backupFailed(file)
                }
                let destination = folder.appendingPathComponent(file)
                do { try writer.write(data, to: destination) } catch { throw MigrationError.backupFailed(file) }
                guard let copy = try? Data(contentsOf: destination), copy == data else {
                    throw MigrationError.backupVerificationFailed(file)
                }
                entries.append(.init(name: file, size: data.count, sha256: Self.sha256(data)))
            }
            let manifest = MigrationBackupManifest(createdAt: now, legacyRoot: legacyRoot.path, files: entries)
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            do { try writer.write(try encoder.encode(manifest), to: folder.appendingPathComponent("manifest.json")) } catch {
                throw MigrationError.backupFailed("manifest.json")
            }
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return folder
    }

    private func readManifest(_ folder: URL) throws -> MigrationBackupManifest {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
              let manifest = try? decoder.decode(MigrationBackupManifest.self, from: data) else { throw MigrationError.noBackup }
        // Names come from our own manifest but are still checked: plain file names only.
        guard manifest.files.allSatisfy({ !$0.name.contains("/") && $0.name.hasSuffix(".json") && !$0.name.hasPrefix(".") }) else {
            throw MigrationError.noBackup
        }
        return manifest
    }

    private func importPreferences(into defaults: UserDefaults) -> [String] {
        guard let legacy = UserDefaults(suiteName: legacyDefaultsDomain) else { return [] }
        var imported: [String] = []
        for key in preferenceKeys where defaults.object(forKey: key) == nil {
            if let value = legacy.string(forKey: key), value.count <= 4096 {
                defaults.set(value, forKey: key)
                imported.append(key)
            }
        }
        return imported
    }

    private func writeState(_ state: MigrationState) throws {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try writer.write(try encoder.encode(state), to: layout.migrationStateURL)
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Exclusive advisory lock on a private regular file. Blocks briefly, then fails closed.
final class FileLock {
    private let descriptor: Int32
    init(url: URL) throws {
        descriptor = open(url.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw RegistryError.unsafePath }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid() else {
            close(descriptor); throw RegistryError.unsafePath
        }
        var attempts = 0
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            attempts += 1
            guard errno == EWOULDBLOCK, attempts < 200 else { close(descriptor); throw RegistryError.busy }
            usleep(25_000)
        }
    }
    func unlock() { flock(descriptor, LOCK_UN); close(descriptor) }
}
