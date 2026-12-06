import Foundation
import Darwin

// Antigravity usage (AS-007).
//
// Source: the Antigravity command-line tool's own quota report, `agy usage --json` (or, on a tool that only
// has the print-mode slash command, `agy -p "/usage" --output-format json`). Both are read-only and report
// `num_turns: 0` with zero tokens: no model is called. Which of the two forms exists is *probed at run time*
// from the tool's own help text; no application or CLI version is read or compared.
//
// Attribution: the reply carries no account identifier, and no non-secret interface ties the CLI's signed-in
// account to the Desktop application's account. The numbers are therefore always labelled as CLI usage
// (`UsageAttribution.antigravityCLI`), never as a verified Desktop account.

// MARK: Executable

/// Finds `agy` at run time through stable command locations. Every candidate must be a regular executable
/// owned by root or the current user and not writable by group or others. Symbolic links are followed only
/// to check the target; the unresolved, stable path is what gets executed.
public struct AntigravityExecutableResolver: Sendable {
    public let home: URL
    private let stablePaths: [String]?
    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, stableCommandPaths: [String]? = nil) {
        self.home = home; self.stablePaths = stableCommandPaths
    }

    public func resolve() -> URL? {
        let candidates = stablePaths ?? [home.appendingPathComponent(".local/bin/agy").path, "/opt/homebrew/bin/agy", "/usr/local/bin/agy"]
        for path in candidates where CodexExecutableResolver.isSafeExecutable(URL(fileURLWithPath: path)) { return URL(fileURLWithPath: path) }
        return nil
    }
}

/// Identity of the executable file (not a version): a changed file is probed again.
struct AgyFileIdentity: Hashable, Sendable {
    let device: Int64, inode: UInt64, size: Int64, modifiedSeconds: Int64, modifiedNanoseconds: Int64
    static func of(_ url: URL) -> AgyFileIdentity? {
        var info = stat()
        guard stat(url.resolvingSymlinksInPath().path, &info) == 0 else { return nil }
        return AgyFileIdentity(device: Int64(info.st_dev), inode: UInt64(info.st_ino), size: Int64(info.st_size),
                               modifiedSeconds: Int64(info.st_mtimespec.tv_sec), modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec))
    }
}

// MARK: Capability

/// What the installed tool can do, from its own help text.
public enum AntigravityUsageCapability: Equatable, Sendable {
    /// `agy usage [--json]`: a subcommand. An unknown subcommand is an argument error; it can never reach a model.
    case subcommand
    /// `agy -p "/usage" --output-format json`: only when the help documents print-mode slash commands.
    case printSlashCommand
    /// Neither form is documented by this tool: no request is made.
    case unsupported
    /// The tool reported a model turn for a usage request: no further request is made for this file.
    case blocked

    public var arguments: [String]? {
        switch self {
        case .subcommand: ["usage", "--json"]
        case .printSlashCommand: ["-p", "/usage", "--output-format", "json"]
        case .unsupported, .blocked: nil
        }
    }
}

enum AntigravityCapabilityProbe {
    /// Pure parser of `agy --help` (the text goes to standard error on the installed tool; the runner merges it).
    static func capability(fromHelp text: String) -> AntigravityUsageCapability {
        var inSubcommands = false
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            if line.hasPrefix("Available subcommands") { inSubcommands = true; continue }
            if inSubcommands {
                if line.trimmingCharacters(in: .whitespaces).isEmpty { inSubcommands = false; continue }
                let name = line.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1).first.map(String.init)
                if name == "usage" { return .subcommand }
            }
        }
        // Documented print-mode slash commands: the help lists the switch that disables them.
        let hasPrint = text.contains("--print"), hasFormat = text.contains("--output-format")
        if hasPrint, hasFormat, text.contains("--disable-slash-commands") { return .printSlashCommand }
        return .unsupported
    }
}

/// Capability per executable file identity, shared by every read. A changed file (any update) is probed again;
/// nothing here compares versions.
final class AntigravityCapabilityCache: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [AgyFileIdentity: AntigravityUsageCapability] = [:]
    func value(for identity: AgyFileIdentity) -> AntigravityUsageCapability? { lock.withLock { entries[identity] } }
    func store(_ capability: AntigravityUsageCapability, for identity: AgyFileIdentity) {
        lock.withLock { if entries.count > 8 { entries.removeAll() }; entries[identity] = capability }
    }
}

// MARK: Bounded subprocess

struct BoundedProcessResult: Sendable {
    enum End: Sendable { case exited(Int32), timedOut, cancelled, outputTooLarge, startFailed }
    let end: End
    let output: Data
}

/// One bounded child process. Everything it needs is closed or discarded here; it signals only the child it
/// created (and that child's verified descendants), only after re-verifying pid + start time.
enum BoundedProcessRunner {
    static func run(executable: URL, arguments: [String], environment: [String: String], workingDirectory: URL,
                    timeout: TimeInterval, maximumOutput: Int, mergeStandardError: Bool, cancel: UsageCancelFlag) -> BoundedProcessResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingDirectory
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = mergeStandardError ? output : FileHandle.nullDevice
        do { try process.run() } catch { return BoundedProcessResult(end: .startFailed, output: Data()) }
        try? input.fileHandleForWriting.close()   // the tool never receives input: EOF immediately
        let identity = OwnedProcess.identify(process.processIdentifier)
        defer { OwnedProcess.reap(process, identity: identity, graceful: 1.0, input: input, output: output) }

        let readFD = output.fileHandleForReading.fileDescriptor
        _ = fcntl(readFD, F_SETFL, fcntl(readFD, F_GETFL) | O_NONBLOCK)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var data = Data()
        var chunk = [UInt8](repeating: 0, count: 16_384)
        var reachedEOF = false
        while true {
            if cancel.isCancelled { return BoundedProcessResult(end: .cancelled, output: data) }
            if ProcessInfo.processInfo.systemUptime >= deadline { return BoundedProcessResult(end: .timedOut, output: data) }
            if !reachedEOF {
                var descriptor = pollfd(fd: readFD, events: Int16(POLLIN), revents: 0)
                let ready = poll(&descriptor, 1, 100)
                if ready < 0, errno != EINTR { return BoundedProcessResult(end: .exited(-1), output: data) }
                if ready > 0 {
                    let count = chunk.withUnsafeMutableBytes { Darwin.read(readFD, $0.baseAddress, $0.count) }
                    if count > 0 {
                        data.append(contentsOf: chunk[0..<count])
                        if data.count > maximumOutput { return BoundedProcessResult(end: .outputTooLarge, output: Data()) }
                    } else if count == 0 { reachedEOF = true }
                    else if errno != EAGAIN, errno != EINTR { reachedEOF = true }
                }
            } else {
                usleep(10_000)
            }
            if reachedEOF, !process.isRunning { return BoundedProcessResult(end: .exited(process.terminationStatus), output: data) }
            if !process.isRunning, !reachedEOF {
                // The child is gone; whatever is still buffered in the pipe is read on the next iterations.
                var descriptor = pollfd(fd: readFD, events: Int16(POLLIN), revents: 0)
                if poll(&descriptor, 1, 0) <= 0 { return BoundedProcessResult(end: .exited(process.terminationStatus), output: data) }
            }
        }
    }
}

// MARK: Decoder

/// Defensive parser of the usage reply. Unknown fields are ignored, malformed groups and buckets are skipped,
/// nothing is invented. The reply must say it is a usage command with zero model turns.
public enum AntigravityUsageDecoder {
    public enum Result: Equatable, Sendable {
        case measurement(UsageMeasurement)
        case failure(UsageReadFailure)
        /// The tool reported a model turn or tokens for a usage request: stop asking.
        case inferenceReported
    }

    public static let staleAfter: TimeInterval = 900

    public static func decode(_ data: Data, now: Date) -> Result {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(UsageReadFailure(.unavailable(.invalidResponse), diagnostic: "the usage reply was not a JSON object"))
        }
        if let turns = UsageSanitizer.number(object["num_turns"]), turns != 0 { return .inferenceReported }
        if let usage = object["usage"] as? [String: Any] {
            for key in ["total_tokens", "input_tokens", "output_tokens", "thinking_tokens"] {
                if let tokens = UsageSanitizer.number(usage[key]), tokens != 0 { return .inferenceReported }
            }
        }
        if let status = object["status"] as? String, status != "SUCCESS" {
            let upper = status.uppercased()
            if upper.contains("AUTH") || upper.contains("LOGIN") {
                return .failure(UsageReadFailure(.authenticationRequired, diagnostic: "the tool reported that sign-in is required"))
            }
            return .failure(UsageReadFailure(.unavailable(.serverError), diagnostic: "the tool reported status " + (UsageSanitizer.displayText(status, limit: 32) ?? "unknown")))
        }
        guard let command = object["command"] as? [String: Any], (command["name"] as? String) == "usage" else {
            return .failure(UsageReadFailure(.unavailable(.invalidResponse), diagnostic: "the reply was not a usage command reply"))
        }
        guard let payload = command["data"] as? [String: Any], let rawGroups = payload["groups"] as? [Any] else {
            return .failure(UsageReadFailure(.unavailable(.noData), diagnostic: "the usage reply had no quota groups"))
        }
        let groups = rawGroups.compactMap { $0 as? [String: Any] }
        var limits: [QuotaLimit] = []
        var usedGroupIDs = Set<String>()
        for (index, group) in groups.prefix(16).enumerated() {
            guard let buckets = (group["buckets"] as? [Any])?.compactMap({ $0 as? [String: Any] }) else { continue }
            var windows: [QuotaWindow] = []
            var usedWindowIDs = Set<String>()
            for (bucketIndex, bucket) in buckets.prefix(16).enumerated() {
                guard let window = window(from: bucket, fallbackIndex: bucketIndex, used: &usedWindowIDs, now: now) else { continue }
                windows.append(window)
            }
            guard !windows.isEmpty else { continue }
            let name = UsageSanitizer.displayText(group["name"], limit: 48)
            let id = unique(slug(name) ?? "group\(index + 1)", in: &usedGroupIDs)
            let detail = UsageSanitizer.displayText(group["description"], limit: 240)
            limits.append(QuotaLimit(id: id, name: name ?? "Group \(index + 1)", windows: windows.sorted(by: windowOrder), detail: detail))
        }
        guard !limits.isEmpty else {
            return .failure(UsageReadFailure(.unavailable(.noData), diagnostic: "no usable quota windows in the usage reply"))
        }
        return .measurement(UsageMeasurement(
            limits: limits, balance: balance(from: payload), plan: plan(from: payload),
            measuredAt: now, staleAfter: staleAfter, attribution: .antigravityCLI))
    }

    // MARK: Pieces

    private static func window(from bucket: [String: Any], fallbackIndex: Int, used: inout Set<String>, now: Date) -> QuotaWindow? {
        guard let fraction = UsageSanitizer.number(bucket["remaining_fraction"]), fraction >= -1e-6, fraction <= 1 + 1e-6 else { return nil }
        let remaining = min(1, max(0, fraction))
        let windowName = (bucket["window"] as? String) ?? ""
        let rawID = (bucket["id"] as? String).flatMap { UsageSanitizer.isIdentifier($0) ? $0 : slug($0) } ?? slug(windowName) ?? "window\(fallbackIndex + 1)"
        let id = unique(rawID, in: &used)
        // An untouched window reports a reset time that moves with the clock (or the epoch): there is no
        // active window to count down to, so no reset is shown rather than an invented countdown.
        let reset = remaining >= 1 - 1e-9 ? nil : parseTime(bucket["reset_time"])
        return QuotaWindow(id: id, durationMinutes: minutes(forWindow: windowName), usedPercent: (1 - remaining) * 100, resetsAt: reset, measuredAt: now)
    }

    static func parseTime(_ raw: Any?) -> Date? {
        guard let text = raw as? String, text.utf8.count <= 40 else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        var date = formatter.date(from: text)
        if date == nil { formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; date = formatter.date(from: text) }
        guard let date, UsageSanitizer.isPlausible(epoch: date.timeIntervalSince1970) else { return nil }
        return date
    }

    /// "5h", "weekly", "daily", "monthly", "30m", "2d", "1w". Anything else keeps no duration (title from the id).
    static func minutes(forWindow name: String) -> Int? {
        switch name.lowercased() {
        case "weekly": return 10_080
        case "daily": return 1_440
        case "monthly": return 43_200
        default: break
        }
        let lower = name.lowercased()
        guard lower.utf8.count >= 2, lower.utf8.count <= 5, let unit = lower.last,
              let value = Int(lower.dropLast()), value > 0, value <= 999 else { return nil }
        switch unit {
        case "m": return value
        case "h": return value * 60
        case "d": return value * 1_440
        case "w": return value * 10_080
        default: return nil
        }
    }

    /// Longest windows last, so a group reads "5 h, week" the same way for every provider.
    private static func windowOrder(_ a: QuotaWindow, _ b: QuotaWindow) -> Bool {
        switch (a.durationMinutes, b.durationMinutes) {
        case let (x?, y?): return x < y
        case (_?, nil): return true
        default: return false
        }
    }

    private static func slug(_ text: String?) -> String? {
        guard let text else { return nil }
        let mapped = text.lowercased().unicodeScalars.map { scalar -> Character in
            (scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar))) ? Character(scalar) : "-"
        }
        let collapsed = String(mapped).split(separator: "-", omittingEmptySubsequences: true).joined(separator: "-")
        let bounded = String(collapsed.prefix(40))
        return bounded.isEmpty ? nil : bounded
    }

    private static func unique(_ candidate: String, in used: inout Set<String>) -> String {
        var value = candidate, counter = 2
        while used.contains(value) { value = candidate + "-\(counter)"; counter += 1 }
        used.insert(value)
        return value
    }

    /// Plan and credits only when the tool says so explicitly (the current reply has neither).
    private static func plan(from payload: [String: Any]) -> String? {
        for key in ["plan", "plan_name", "tier"] {
            if let text = UsageSanitizer.displayText(payload[key], limit: 32) { return text }
        }
        return nil
    }

    private static func balance(from payload: [String: Any]) -> UsageBalance? {
        if let credits = payload["credits"] as? [String: Any] {
            if (credits["unlimited"] as? Bool) == true { return UsageBalance(text: nil, unlimited: true) }
            if let number = UsageSanitizer.number(credits["balance"] ?? credits["remaining"]), number >= 0, number < 1e12 {
                return UsageBalance(text: formatted(number), unlimited: false)
            }
            if let text = UsageSanitizer.displayText(credits["balance"] ?? credits["remaining"], limit: 24) { return UsageBalance(text: text, unlimited: false) }
            return nil
        }
        if let number = UsageSanitizer.number(payload["credits"]), number >= 0, number < 1e12 { return UsageBalance(text: formatted(number), unlimited: false) }
        return nil
    }

    private static func formatted(_ number: Double) -> String {
        number == number.rounded() ? String(Int(number)) : String(format: "%.2f", number)
    }
}

// MARK: Target

public extension UsageTarget {
    /// The only profile that may be monitored: the adopted default Antigravity profile. The CLI reads the
    /// signed-in default account, so its numbers are never attached to an isolated or non-Antigravity profile
    /// (a hand-edited registry entry cannot inherit them).
    static func antigravity(for profile: ProviderProfile) -> UsageTarget? {
        guard profile.providerID == .antigravity, profile.isolation == .system else { return nil }
        return UsageTarget(subject: UsageSubject(provider: .antigravity, profileID: profile.id), location: .antigravity(profileID: profile.id))
    }
}

// MARK: Provider

/// Antigravity usage for the adopted default profile: one bounded `agy` call per read. Never on the launch path.
public struct AntigravityUsageProvider: UsageProvider {
    public let source = UsageSource.antigravityCLI
    public let cost = UsageProviderCost.subprocess
    private let resolver: AntigravityExecutableResolver
    private let userHome: URL
    private let workingDirectory: URL
    private let environmentSource: @Sendable () -> [String: String]
    private let timeout: TimeInterval
    private let cache: AntigravityCapabilityCache

    public static let maximumOutputBytes = 262_144
    private static let passthrough: Set<String> = [
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy",
        "SSL_CERT_FILE", "SSL_CERT_DIR",
    ]

    public init(resolver: AntigravityExecutableResolver = AntigravityExecutableResolver(),
                userHome: URL = FileManager.default.homeDirectoryForCurrentUser,
                workingDirectory: URL? = nil,
                environment: @escaping @Sendable () -> [String: String] = { ProcessInfo.processInfo.environment },
                timeout: TimeInterval = 20) {
        self.resolver = resolver; self.userHome = userHome
        self.workingDirectory = workingDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("agentswoop-usage-agy-\(getuid())", isDirectory: true)
        self.environmentSource = environment; self.timeout = timeout; self.cache = AntigravityCapabilityCache()
    }

    /// Built from nothing: no API key, endpoint override or inherited variable can select another account or
    /// switch the tool to a different connection (an API key connection has no account quota at all).
    static func environment(userHome: URL, inherited: [String: String]) -> [String: String] {
        var environment = ["HOME": userHome.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8"]
        for (key, value) in inherited where passthrough.contains(key) { environment[key] = value }
        return environment
    }

    public func preflight(_ target: UsageTarget) -> UsageReadFailure? {
        guard case .antigravity = target.location else { return UsageReadFailure(.unavailable(.environmentInvalid)) }
        guard let executable = resolver.resolve() else {
            return UsageReadFailure(.unavailable(.executableMissing), diagnostic: "the agy command was not found at a stable command path")
        }
        // A file already probed as unsupported or unsafe is not asked again: no process at all.
        if let identity = AgyFileIdentity.of(executable), let known = cache.value(for: identity), known == .unsupported || known == .blocked {
            return UsageReadFailure(.unavailable(.commandUnsupported), diagnostic: known == .blocked
                ? "the tool reported a model turn for a usage request; requests stopped for this file"
                : "the installed agy does not document a usage command")
        }
        return nil
    }

    public func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome {
        guard case .antigravity = target.location else { return .failure(UsageReadFailure(.unavailable(.environmentInvalid))) }
        guard let executable = resolver.resolve(), let identity = AgyFileIdentity.of(executable) else { return .failure(preflight(target) ?? UsageReadFailure(.unavailable(.executableMissing))) }
        do { try PrivateDirectory.ensure(workingDirectory) } catch {
            return .failure(UsageReadFailure(.unavailable(.environmentInvalid), diagnostic: "the scratch directory is not private"))
        }
        let environment = Self.environment(userHome: userHome, inherited: environmentSource())
        let cancel = UsageCancelFlag()
        let scratch = workingDirectory, timeout = timeout, cache = cache
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<UsageReadOutcome, Never>) in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(returning: Self.exchange(executable: executable, identity: identity, environment: environment,
                                                                  scratch: scratch, timeout: timeout, cache: cache, cancel: cancel, now: now))
                }
            }
        } onCancel: { cancel.cancel() }
    }

    private static func exchange(executable: URL, identity: AgyFileIdentity, environment: [String: String], scratch: URL,
                                 timeout: TimeInterval, cache: AntigravityCapabilityCache, cancel: UsageCancelFlag, now: Date) -> UsageReadOutcome {
        let capability: AntigravityUsageCapability
        if let known = cache.value(for: identity) { capability = known } else {
            let help = BoundedProcessRunner.run(executable: executable, arguments: ["--help"], environment: environment, workingDirectory: scratch,
                                                timeout: min(timeout, 8), maximumOutput: 65_536, mergeStandardError: true, cancel: cancel)
            guard case .exited = help.end else { return .failure(failure(for: help.end, what: "the capability check")) }
            capability = AntigravityCapabilityProbe.capability(fromHelp: String(decoding: help.output, as: UTF8.self))
            cache.store(capability, for: identity)
        }
        guard let arguments = capability.arguments else {
            return .failure(UsageReadFailure(.unavailable(.commandUnsupported), diagnostic: "the installed agy does not document a usage command"))
        }
        let result = BoundedProcessRunner.run(executable: executable, arguments: arguments, environment: environment, workingDirectory: scratch,
                                              timeout: timeout, maximumOutput: maximumOutputBytes, mergeStandardError: false, cancel: cancel)
        guard case let .exited(status) = result.end else { return .failure(failure(for: result.end, what: "the usage request")) }
        switch AntigravityUsageDecoder.decode(result.output, now: now) {
        case let .measurement(measurement): return .measurement(measurement)
        case let .failure(failure):
            // No JSON at all and a non-zero exit: the file no longer accepts this command. Probe again next time.
            if status != 0, failure.availability == .unavailable(.invalidResponse) {
                cache.forget(identity)
                return .failure(UsageReadFailure(.unavailable(.commandUnsupported), diagnostic: "the usage command was refused (exit \(status)); it will be probed again"))
            }
            return .failure(failure)
        case .inferenceReported:
            cache.store(.blocked, for: identity)
            return .failure(UsageReadFailure(.unavailable(.commandUnsupported), diagnostic: "the tool reported a model turn for a usage request; requests stopped for this file"))
        }
    }

    private static func failure(for end: BoundedProcessResult.End, what: String) -> UsageReadFailure {
        switch end {
        case .timedOut: UsageReadFailure(.unavailable(.timeout), diagnostic: "\(what) did not finish in time")
        case .cancelled: UsageReadFailure(.unavailable(.timeout), diagnostic: "cancelled")
        case .outputTooLarge: UsageReadFailure(.unavailable(.protocolError), diagnostic: "\(what) exceeded the output size bound")
        case .startFailed: UsageReadFailure(.unavailable(.startFailed), diagnostic: "the agy command could not be started")
        case .exited: UsageReadFailure(.unavailable(.protocolError), diagnostic: "\(what) ended unexpectedly")
        }
    }
}

extension AntigravityCapabilityCache {
    func forget(_ identity: AgyFileIdentity) { _ = lock.withLock { entries.removeValue(forKey: identity) } }
}
