import Foundation
import Darwin
import CryptoKit
import CodexSwoopCore

// Optional, explicit, reversible setup of Claude Code's statusLine for ONE profile.
//
// Nothing here runs unless the owner asks for it for a specific profile and confirms the shown
// plan. Setup never executes an existing statusLine command (it only reads the setting as text),
// never re-serializes the settings file (a byte-preserving edit of one member), keeps a backup in
// AgentSwoop's own storage, and removal only undoes AgentSwoop's own change.

public struct StatusLineSetupPlan: Equatable, Sendable {
    public enum ManualReason: String, Sendable {
        case configFolderMissing, configFolderUnsafe, settingsUnsafe, settingsNotStrictJSON
        case statusLineNotCommand, conflictingSetup, helperUnavailable
    }
    public enum Action: Equatable, Sendable {
        /// No statusLine is configured: add AgentSwoop's.
        case install
        /// A command statusLine exists: AgentSwoop's helper runs first, then the original command with the same input.
        case chain(original: String)
        case alreadyConfigured
        /// Safe automation is not possible; the owner follows `manualInstructions`.
        case manual(ManualReason)
    }

    public let scope: ClaudeUsageScope
    public let settingsURL: URL
    public let helperURL: URL
    public let action: Action
    /// The statusLine command AgentSwoop would write (never executed during setup).
    public let command: String
    /// SHA-256 of the settings file as planned; nil when the file does not exist.
    public let settingsDigest: String?
    /// Human-readable, secret-free description of every change that would be made.
    public let changes: [String]
    public let manualInstructions: String

    public var canApply: Bool {
        switch action { case .install, .chain: true; case .alreadyConfigured, .manual: false }
    }

    /// Identifies exactly this plan (action, command and the settings content it was computed from).
    public var fingerprint: String {
        let material = [scope.scopeID, settingsURL.path, command, settingsDigest ?? "none", String(describing: action)].joined(separator: "\u{0}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Created only after the owner confirmed one specific plan.
public struct StatusLineConsent: Sendable {
    public let planFingerprint: String
    public init(confirming plan: StatusLineSetupPlan) { planFingerprint = plan.fingerprint }
    public init(confirming plan: StatusLineRemovalPlan) { planFingerprint = plan.fingerprint }
    init(planFingerprint: String) { self.planFingerprint = planFingerprint }
}

public struct StatusLineRemovalPlan: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// Put the original command back (the rest of the file is untouched).
        case restoreOriginalCommand
        /// Delete the statusLine entry AgentSwoop created.
        case deleteStatusLine
        /// The setting is already gone; only AgentSwoop's setup record is deleted.
        case forgetSetupRecord
        /// The statusLine was edited after setup; AgentSwoop will not touch it.
        case manual(String)
        case notSetUp
    }
    public let scope: ClaudeUsageScope
    public let settingsURL: URL
    public let action: Action
    public let settingsDigest: String?
    public let changes: [String]
    public var canApply: Bool {
        switch action { case .restoreOriginalCommand, .deleteStatusLine, .forgetSetupRecord: true; case .manual, .notSetUp: false }
    }
    public var fingerprint: String {
        let material = [scope.scopeID, settingsURL.path, settingsDigest ?? "none", String(describing: action)].joined(separator: "\u{0}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

public enum StatusLineSetupError: Error, LocalizedError, Equatable, Sendable {
    case notApplicable, consentMissing, settingsChanged, unsafeStorage, writeFailed, verificationFailed
    public var errorDescription: String? {
        switch self {
        case .notApplicable: L10n.text("usage.error.notApplicable")
        case .consentMissing: L10n.text("usage.error.consentMissing")
        case .settingsChanged: L10n.text("usage.error.settingsChanged")
        case .unsafeStorage: L10n.text("usage.error.unsafeStorage")
        case .writeFailed: L10n.text("usage.error.writeFailed")
        case .verificationFailed: L10n.text("usage.error.verificationFailed")
        }
    }
}

struct StatusLineManifest: Codable, Equatable {
    var schema = 1
    var scopeID: String
    var configDirectory: String
    var settingsPath: String
    /// The exact command AgentSwoop wrote.
    var command: String
    /// JSON string literal of the replaced command; nil when AgentSwoop created the statusLine itself.
    var originalCommandLiteral: String?
    var createdAt: Date
    var backupPath: String?
}

public struct StatusLineSetupService: Sendable {
    public let layout: StorageLayout
    private let now: @Sendable () -> Date
    static let maximumSettingsBytes = 1_048_576

    public init(layout: StorageLayout, now: @escaping @Sendable () -> Date = { Date() }) {
        self.layout = layout; self.now = now
    }

    public var helperURL: URL { layout.helpersURL.appendingPathComponent(ClaudeStatusLineHelper.fileName) }

    public func settingsURL(for scope: ClaudeUsageScope) -> URL { scope.configDirectory.appendingPathComponent("settings.json") }

    // MARK: Plan (read-only)

    public func plan(for scope: ClaudeUsageScope) -> StatusLineSetupPlan {
        let settings = settingsURL(for: scope)
        let command = Self.command(helper: helperURL, scope: scope, chain: nil)
        func manual(_ reason: StatusLineSetupPlan.ManualReason, digest: String? = nil, chained: String? = nil) -> StatusLineSetupPlan {
            StatusLineSetupPlan(scope: scope, settingsURL: settings, helperURL: helperURL, action: .manual(reason),
                                command: Self.command(helper: helperURL, scope: scope, chain: chained), settingsDigest: digest, changes: [],
                                manualInstructions: Self.manualInstructions(helper: helperURL, scope: scope, chained: chained))
        }
        if let reason = folderProblem(scope) { return manual(reason) }
        var digest: String?
        var bytes: [UInt8]?
        switch readSettings(settings) {
        case .missing: break
        case .unsafe: return manual(.settingsUnsafe)
        case let .content(data): digest = Self.digest(data); bytes = Array(data)
        }
        guard let bytes else {
            return StatusLineSetupPlan(scope: scope, settingsURL: settings, helperURL: helperURL, action: .install, command: command,
                                       settingsDigest: nil,
                                       changes: installChanges(scope: scope, settings: settings, creating: true, original: nil),
                                       manualInstructions: Self.manualInstructions(helper: helperURL, scope: scope, chained: nil))
        }
        guard let root = JSONObjectText(bytes), (try? JSONSerialization.jsonObject(with: Data(bytes))) is [String: Any] else {
            return manual(.settingsNotStrictJSON, digest: digest)
        }
        guard let existing = root.member("statusLine") else {
            return StatusLineSetupPlan(scope: scope, settingsURL: settings, helperURL: helperURL, action: .install, command: command,
                                       settingsDigest: digest,
                                       changes: installChanges(scope: scope, settings: settings, creating: false, original: nil),
                                       manualInstructions: Self.manualInstructions(helper: helperURL, scope: scope, chained: nil))
        }
        guard let nested = JSONObjectText(Array(root.bytes[existing.valueRange])),
              let type = nested.member("type"), nested.valueText(type) == "\"command\"",
              let commandMember = nested.member("command"),
              let original = try? JSONSerialization.jsonObject(with: Data(nested.bytes[commandMember.valueRange]),
                                                                options: [.fragmentsAllowed]) as? String,
              !original.isEmpty else {
            return manual(.statusLineNotCommand, digest: digest)
        }
        if original.hasPrefix(ShellQuoting.quote(helperURL.path) + " ") {
            // Already AgentSwoop's helper. Same scope: nothing to do; anything else is a conflict.
            let prefix = Self.command(helper: helperURL, scope: scope, chain: nil)
            return original == prefix || original.hasPrefix(prefix + " --chain ")
                ? StatusLineSetupPlan(scope: scope, settingsURL: settings, helperURL: helperURL, action: .alreadyConfigured,
                                      command: original, settingsDigest: digest, changes: [],
                                      manualInstructions: Self.manualInstructions(helper: helperURL, scope: scope, chained: nil))
                : manual(.conflictingSetup, digest: digest)
        }
        let chained = Self.command(helper: helperURL, scope: scope, chain: original)
        return StatusLineSetupPlan(scope: scope, settingsURL: settings, helperURL: helperURL, action: .chain(original: original),
                                   command: chained, settingsDigest: digest,
                                   changes: installChanges(scope: scope, settings: settings, creating: false, original: original),
                                   manualInstructions: Self.manualInstructions(helper: helperURL, scope: scope, chained: original))
    }

    private func installChanges(scope: ClaudeUsageScope, settings: URL, creating: Bool, original: String?) -> [String] {
        var lines = [L10n.text("usage.setup.change.helper", Redaction.redact(helperURL.path)),
                     L10n.text("usage.setup.change.cache", Redaction.redact(scope.cacheDirectory.path))]
        if !creating { lines.append(L10n.text("usage.setup.change.backup")) }
        if let original {
            lines.append(L10n.text("usage.setup.change.chain", Redaction.redact(settings.path), Redaction.redact(original)))
        } else {
            lines.append(L10n.text(creating ? "usage.setup.change.create" : "usage.setup.change.add", Redaction.redact(settings.path)))
        }
        // ~/.claude is one folder for the default Claude Desktop and Claude Code profiles: say so before consent.
        if scope.scopeID == "default" { lines.append(L10n.text("usage.setup.change.shared")) }
        lines.append(L10n.text("usage.setup.change.nothingElse"))
        return lines
    }

    static func command(helper: URL, scope: ClaudeUsageScope, chain: String?) -> String {
        var parts = [ShellQuoting.quote(helper.path), "--scope", ShellQuoting.quote(scope.scopeID),
                     "--config", ShellQuoting.quote(scope.configDirectory.path), "--cache", ShellQuoting.quote(scope.cacheDirectory.path)]
        if let chain { parts += ["--chain", ShellQuoting.quote(chain)] }
        return parts.joined(separator: " ")
    }

    static func manualInstructions(helper: URL, scope: ClaudeUsageScope, chained: String?) -> String {
        let command = Self.command(helper: helper, scope: scope, chain: chained)
        let literal = JSONObjectText.stringLiteral(command)
        return [L10n.text("usage.manual.step1", helper.path),
                L10n.text("usage.manual.step2", scope.configDirectory.appendingPathComponent("settings.json").path)
                    + "\n   \"statusLine\": { \"type\": \"command\", \"command\": \(literal) }",
                L10n.text("usage.manual.step3"),
                L10n.text("usage.manual.step4")].joined(separator: "\n")
    }

    // MARK: Apply

    public func apply(_ plan: StatusLineSetupPlan, consent: StatusLineConsent) throws {
        guard plan.canApply else { throw StatusLineSetupError.notApplicable }
        guard consent.planFingerprint == plan.fingerprint else { throw StatusLineSetupError.consentMissing }
        // Re-plan from the live files: a stale plan must never be applied.
        let current = self.plan(for: plan.scope)
        guard current.fingerprint == plan.fingerprint else { throw StatusLineSetupError.settingsChanged }
        let scope = plan.scope
        do {
            if scope.scopeID != "default" { try PrivateDirectory.ensure(scope.configDirectory) }
            try PrivateDirectory.ensure(layout.root)
            try PrivateDirectory.ensure(layout.helpersURL)
            try PrivateDirectory.ensure(scope.cacheDirectory)
        } catch { throw StatusLineSetupError.unsafeStorage }

        let settings = plan.settingsURL
        let existing: Data?
        if case let .content(data) = readSettings(settings) { existing = data } else { existing = nil }
        var original: String?
        var originalLiteral: String?
        if case let .chain(command) = plan.action {
            original = command
            if let bytes = existing.map(Array.init), let root = JSONObjectText(bytes), let member = root.member("statusLine"),
               let nested = JSONObjectText(Array(root.bytes[member.valueRange])), let commandMember = nested.member("command") {
                originalLiteral = nested.valueText(commandMember)
            }
        }
        let edited = try Self.editedSettings(existing: existing, command: plan.command, expectOriginal: original)

        // Backup (before anything is changed), then the helper, then the record, then the settings.
        var backupPath: String?
        if let existing {
            let backups = scope.cacheDirectory.appendingPathComponent("backups", isDirectory: true)
            do { try PrivateDirectory.ensure(backups) } catch { throw StatusLineSetupError.unsafeStorage }
            let stamp = Self.stamp(now())
            let target = backups.appendingPathComponent("settings-\(stamp).json")
            try Self.atomicWrite(existing, to: target, mode: 0o600, expectedDigest: nil)
            backupPath = target.path
        }
        try Self.atomicWrite(Data(ClaudeStatusLineHelper.script.utf8), to: helperURL, mode: 0o700, expectedDigest: nil)
        let manifest = StatusLineManifest(scopeID: scope.scopeID, configDirectory: scope.configDirectory.path, settingsPath: settings.path,
                                          command: plan.command, originalCommandLiteral: originalLiteral, createdAt: now(), backupPath: backupPath)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        guard let manifestData = try? encoder.encode(manifest) else { throw StatusLineSetupError.writeFailed }
        try Self.atomicWrite(manifestData, to: scope.manifestURL, mode: 0o600, expectedDigest: nil)
        do {
            try Self.atomicWrite(edited, to: settings, mode: existing == nil ? 0o600 : Self.mode(of: settings) ?? 0o600,
                                 expectedDigest: .some(existing.map(Self.digest)))
        } catch {
            try? FileManager.default.removeItem(at: scope.manifestURL)
            throw error
        }
    }

    /// Produces the new settings bytes and proves that nothing but `statusLine.command` changed.
    static func editedSettings(existing: Data?, command: String, expectOriginal: String?) throws -> Data {
        let literal = JSONObjectText.stringLiteral(command)
        guard let existing else {
            let text = "{\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \(literal)\n  }\n}\n"
            return Data(text.utf8)
        }
        let bytes = Array(existing)
        guard let root = JSONObjectText(bytes) else { throw StatusLineSetupError.verificationFailed }
        let edited: [UInt8]
        if let member = root.member("statusLine") {
            guard expectOriginal != nil, let nested = JSONObjectText(Array(root.bytes[member.valueRange])),
                  let replaced = nested.replacingValue(of: "command", with: literal) else { throw StatusLineSetupError.verificationFailed }
            edited = Array(root.bytes[0..<member.valueRange.lowerBound]) + replaced + Array(root.bytes[member.valueRange.upperBound...])
        } else {
            guard expectOriginal == nil else { throw StatusLineSetupError.verificationFailed }
            edited = root.inserting(key: "statusLine", valueText: "{\"type\": \"command\", \"command\": \(literal)}")
        }
        try verify(before: existing, after: Data(edited), command: command)
        return Data(edited)
    }

    static func verify(before: Data, after: Data, command: String?) throws {
        guard let old = try? JSONSerialization.jsonObject(with: before) as? [String: Any],
              let new = try? JSONSerialization.jsonObject(with: after) as? [String: Any] else { throw StatusLineSetupError.verificationFailed }
        var oldRest = old, newRest = new
        let oldStatus = oldRest.removeValue(forKey: "statusLine") as? [String: Any]
        let newStatus = newRest.removeValue(forKey: "statusLine") as? [String: Any]
        guard NSDictionary(dictionary: oldRest).isEqual(to: newRest) else { throw StatusLineSetupError.verificationFailed }
        if let command {
            guard newStatus?["command"] as? String == command, newStatus?["type"] as? String == "command" else { throw StatusLineSetupError.verificationFailed }
            var oldOther = oldStatus ?? [:], newOther = newStatus ?? [:]
            oldOther.removeValue(forKey: "command"); newOther.removeValue(forKey: "command")
            oldOther.removeValue(forKey: "type"); newOther.removeValue(forKey: "type")
            guard NSDictionary(dictionary: oldOther).isEqual(to: newOther) else { throw StatusLineSetupError.verificationFailed }
        }
    }

    /// Read-only: whether AgentSwoop's own setup record exists for this scope. Independent of the usage
    /// switches, so the profile menu offers Remove (not Set Up) even while monitoring is switched off.
    public func isSetUp(_ scope: ClaudeUsageScope) -> Bool { loadManifest(scope) != nil }

    // MARK: Removal

    public func removalPlan(for scope: ClaudeUsageScope) -> StatusLineRemovalPlan {
        let settings = settingsURL(for: scope)
        guard let manifest = loadManifest(scope) else {
            return StatusLineRemovalPlan(scope: scope, settingsURL: settings, action: .notSetUp, settingsDigest: nil, changes: [])
        }
        func plan(_ action: StatusLineRemovalPlan.Action, _ digest: String?, _ changes: [String]) -> StatusLineRemovalPlan {
            StatusLineRemovalPlan(scope: scope, settingsURL: settings, action: action, settingsDigest: digest,
                                  changes: scope.scopeID == "default" && !changes.isEmpty ? changes + [L10n.text("usage.setup.change.shared")] : changes)
        }
        switch readSettings(settings) {
        case .missing:
            return plan(.forgetSetupRecord, nil, [L10n.text("usage.remove.change.fileGone")])
        case .unsafe:
            return plan(.manual(L10n.text("usage.remove.manual.unsafe")), nil, [])
        case let .content(data):
            let digest = Self.digest(data)
            guard let root = JSONObjectText(Array(data)), let member = root.member("statusLine") else {
                return plan(.forgetSetupRecord, digest, [L10n.text("usage.remove.change.settingGone")])
            }
            guard let nested = JSONObjectText(Array(root.bytes[member.valueRange])), let commandMember = nested.member("command"),
                  let current = try? JSONSerialization.jsonObject(with: Data(nested.bytes[commandMember.valueRange]), options: [.fragmentsAllowed]) as? String,
                  current == manifest.command else {
                return plan(.manual(L10n.text("usage.remove.manual.edited")), digest, [])
            }
            if manifest.originalCommandLiteral != nil {
                return plan(.restoreOriginalCommand, digest, [L10n.text("usage.remove.change.restore")])
            }
            let extras = Set(nested.members.map(\.key)).subtracting(["type", "command"])
            guard extras.isEmpty else {
                return plan(.manual(L10n.text("usage.remove.manual.extras")), digest, [])
            }
            return plan(.deleteStatusLine, digest, [L10n.text("usage.remove.change.delete")])
        }
    }

    public func remove(_ plan: StatusLineRemovalPlan, consent: StatusLineConsent) throws {
        guard plan.canApply else { throw StatusLineSetupError.notApplicable }
        guard consent.planFingerprint == plan.fingerprint else { throw StatusLineSetupError.consentMissing }
        let current = removalPlan(for: plan.scope)
        guard current.fingerprint == plan.fingerprint, let manifest = loadManifest(plan.scope) else { throw StatusLineSetupError.settingsChanged }
        if plan.action != .forgetSetupRecord {
            guard case let .content(data) = readSettings(plan.settingsURL), let root = JSONObjectText(Array(data)),
                  let member = root.member("statusLine") else { throw StatusLineSetupError.settingsChanged }
            let edited: [UInt8]
            switch plan.action {
            case .restoreOriginalCommand:
                guard let literal = manifest.originalCommandLiteral, let nested = JSONObjectText(Array(root.bytes[member.valueRange])),
                      let replaced = nested.replacingValue(of: "command", with: literal) else { throw StatusLineSetupError.verificationFailed }
                edited = Array(root.bytes[0..<member.valueRange.lowerBound]) + replaced + Array(root.bytes[member.valueRange.upperBound...])
            case .deleteStatusLine:
                guard let removed = root.removing("statusLine") else { throw StatusLineSetupError.verificationFailed }
                edited = removed
            default: throw StatusLineSetupError.notApplicable
            }
            try Self.verify(before: data, after: Data(edited), command: nil)
            let backups = plan.scope.cacheDirectory.appendingPathComponent("backups", isDirectory: true)
            do { try PrivateDirectory.ensure(backups) } catch { throw StatusLineSetupError.unsafeStorage }
            try Self.atomicWrite(data, to: backups.appendingPathComponent("settings-before-removal-\(Self.stamp(now())).json"), mode: 0o600, expectedDigest: nil)
            try Self.atomicWrite(Data(edited), to: plan.settingsURL, mode: Self.mode(of: plan.settingsURL) ?? 0o600, expectedDigest: .some(Self.digest(data)))
        }
        try? FileManager.default.removeItem(at: plan.scope.manifestURL)
    }

    // MARK: Files

    private enum SettingsRead { case missing, unsafe, content(Data) }

    private func readSettings(_ url: URL) -> SettingsRead {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return errno == ENOENT ? .missing : .unsafe }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_size >= 0,
              Int(info.st_size) <= Self.maximumSettingsBytes, let data = try? Data(contentsOf: url) else { return .unsafe }
        return .content(data)
    }

    private func folderProblem(_ scope: ClaudeUsageScope) -> StatusLineSetupPlan.ManualReason? {
        var info = stat()
        let path = scope.configDirectory.path
        if scope.scopeID != "default" {
            guard layout.contains(scope.configDirectory) else { return .configFolderUnsafe }
            if lstat(path, &info) != 0 { return errno == ENOENT ? nil : .configFolderUnsafe }
            return info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() ? nil : .configFolderUnsafe
        }
        // The default folder is the owner's own; a symbolic link to a folder (dotfile managers) is acceptable.
        guard stat(path, &info) == 0 else { return errno == ENOENT ? .configFolderMissing : .configFolderUnsafe }
        return info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() ? nil : .configFolderUnsafe
    }

    func loadManifest(_ scope: ClaudeUsageScope) -> StatusLineManifest? {
        var info = stat()
        guard lstat(scope.manifestURL.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size <= 65_536, let data = try? Data(contentsOf: scope.manifestURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifest = try? decoder.decode(StatusLineManifest.self, from: data), manifest.schema == 1,
              manifest.scopeID == scope.scopeID else { return nil }
        return manifest
    }

    static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date) + "-" + String(UUID().uuidString.prefix(6)).lowercased()
    }

    static func mode(of url: URL) -> mode_t? {
        var info = stat()
        return lstat(url.path, &info) == 0 ? info.st_mode & 0o777 : nil
    }

    /// Writes next to the destination and renames. `expectedDigest`: nil = do not check; `.some(nil)` =
    /// the destination must not exist; `.some(x)` = the destination must still hold exactly x.
    static func atomicWrite(_ data: Data, to destination: URL, mode: mode_t, expectedDigest: String??) throws {
        let directory = destination.deletingLastPathComponent().path
        var template = Array((directory + "/.agentswoop-write-XXXXXX").utf8CString)
        let descriptor = mkstemp(&template)
        guard descriptor >= 0 else { throw StatusLineSetupError.writeFailed }
        let temporary = String(decoding: template.dropLast().map { UInt8(bitPattern: $0) }, as: UTF8.self)
        var committed = false
        defer { close(descriptor); if !committed { unlink(temporary) } }
        guard fchmod(descriptor, mode) == 0 else { throw StatusLineSetupError.writeFailed }
        var offset = 0
        try data.withUnsafeBytes { buffer in
            while offset < buffer.count {
                let count = Darwin.write(descriptor, buffer.baseAddress?.advanced(by: offset), buffer.count - offset)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { throw StatusLineSetupError.writeFailed }
                offset += count
            }
        }
        guard fsync(descriptor) == 0 else { throw StatusLineSetupError.writeFailed }
        if let expectation = expectedDigest {
            var info = stat()
            let exists = lstat(destination.path, &info) == 0
            switch expectation {
            case .none: guard !exists else { throw StatusLineSetupError.settingsChanged }
            case let .some(expected):
                guard exists, info.st_mode & S_IFMT == S_IFREG, let current = try? Data(contentsOf: destination),
                      digest(current) == expected else { throw StatusLineSetupError.settingsChanged }
            }
        }
        guard rename(temporary, destination.path) == 0 else { throw StatusLineSetupError.writeFailed }
        committed = true
    }
}
