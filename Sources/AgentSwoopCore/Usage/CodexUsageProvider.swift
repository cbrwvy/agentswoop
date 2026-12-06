import Foundation
import Darwin

/// Finds the `codex` executable at run time. No version is read, compared or required.
///
/// Order: the CLI shipped inside the installed Codex application (named by that bundle's own
/// `codex-package.json` manifest, so a changed layout or version keeps working), then the stable
/// command locations. Every candidate must be a regular, executable file owned by root or the
/// current user and not writable by group or others. The one exception is the CLI inside the Codex
/// application bundle itself: an application installed by another administrator account is owned by
/// that account, and the Codex application already runs that same binary as the current user, so
/// launching it adds no exposure (it must still not be writable by group or others). Symbolic links
/// are followed only to check the target; the unresolved, stable path is what gets executed.
public struct CodexExecutableResolver: Sendable {
    public struct Resolved: Equatable, Sendable {
        public enum Origin: String, Sendable { case applicationBundle, commandPath }
        public let url: URL
        public let origin: Origin
    }

    public let applicationURL: URL?
    public let home: URL
    private let stablePaths: [String]?

    public init(applicationURL: URL?, home: URL = FileManager.default.homeDirectoryForCurrentUser, stableCommandPaths: [String]? = nil) {
        self.applicationURL = applicationURL; self.home = home; self.stablePaths = stableCommandPaths
    }

    public func resolve() -> Resolved? {
        if let bundled = bundledExecutable() { return Resolved(url: bundled, origin: .applicationBundle) }
        let stable = stablePaths ?? ["/opt/homebrew/bin/codex", "/usr/local/bin/codex",
                                     home.appendingPathComponent(".local/bin/codex").path,
                                     home.appendingPathComponent(".npm-global/bin/codex").path]
        for path in stable where Self.isSafeExecutable(URL(fileURLWithPath: path)) {
            return Resolved(url: URL(fileURLWithPath: path), origin: .commandPath)
        }
        return nil
    }

    private func bundledExecutable() -> URL? {
        guard let applicationURL else { return nil }
        let base = applicationURL.appendingPathComponent("Contents/Resources/codex-cli", isDirectory: true)
        let manifest = base.appendingPathComponent("codex-package.json")
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: manifest.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = attributes[.size] as? NSNumber, size.intValue <= 65_536,
              let data = try? Data(contentsOf: manifest),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entrypoint = object["entrypoint"] as? String,
              !entrypoint.isEmpty, !entrypoint.hasPrefix("/"), !entrypoint.split(separator: "/").contains("..") else { return nil }
        let candidate = base.appendingPathComponent(entrypoint)
        let realBase = base.resolvingSymlinksInPath().path + "/"
        guard candidate.resolvingSymlinksInPath().path.hasPrefix(realBase), Self.isSafeExecutable(candidate, allowingForeignOwner: true) else { return nil }
        return candidate
    }

    static func isSafeExecutable(_ url: URL, allowingForeignOwner: Bool = false) -> Bool {
        let real = url.resolvingSymlinksInPath()
        var info = stat()
        guard stat(real.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              allowingForeignOwner || info.st_uid == 0 || info.st_uid == getuid(),
              info.st_mode & 0o022 == 0, access(real.path, X_OK) == 0 else { return false }
        return true
    }
}

/// The environment of the usage subprocess. Built from nothing: only these variables exist, so an
/// inherited CODEX_HOME, API key, endpoint override or credential variable can never leak in and
/// the profile cannot fall back to another account's folder.
public enum CodexUsageEnvironment {
    private static let passthrough: Set<String> = [
        "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy",
        "SSL_CERT_FILE", "SSL_CERT_DIR",
    ]

    public static func make(codexHome: URL, userHome: URL, inherited: [String: String]) -> [String: String] {
        var environment: [String: String] = [
            "CODEX_HOME": codexHome.path, "HOME": userHome.path,
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8",
        ]
        for (key, value) in inherited where passthrough.contains(key) { environment[key] = value }
        return environment
    }
}

/// Cooperative cancellation flag shared with the blocking subprocess loop.
final class UsageCancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func cancel() { lock.withLock { value = true } }
    var isCancelled: Bool { lock.withLock { value } }
}

/// Runs one bounded app-server exchange. The process, its pipes and any children it spawned are
/// owned by this call: they are the only processes it may ever signal, and only after their
/// identity (pid + start time) is verified again.
enum CodexAppServerRunner {
    struct Limits: Sendable {
        var timeout: TimeInterval = 20
        var maximumLineBytes = 1_048_576
        var maximumTotalBytes = 4_194_304
        var gracefulExit: TimeInterval = 1.5
    }

    static func run(executable: URL, arguments: [String], environment: [String: String], workingDirectory: URL,
                    limits: Limits, cancel: UsageCancelFlag) -> CodexExchangeEnd {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = workingDirectory
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        // Standard error is discarded: it may carry paths or account details and is never logged.
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch {
            return .failure(UsageReadFailure(.unavailable(.startFailed), diagnostic: "the codex executable could not be started"))
        }
        let pid = process.processIdentifier
        let identity = OwnedProcess.identify(pid)
        defer { OwnedProcess.reap(process, identity: identity, graceful: limits.gracefulExit, input: input, output: output) }

        let writeFD = input.fileHandleForWriting.fileDescriptor
        let readFD = output.fileHandleForReading.fileDescriptor
        _ = fcntl(writeFD, F_SETNOSIGPIPE, 1)
        _ = fcntl(readFD, F_SETFL, fcntl(readFD, F_GETFL) | O_NONBLOCK)

        var exchange = CodexAppServerExchange()
        func send(_ lines: [String]) -> Bool {
            for line in lines {
                let bytes = Array((line + "\n").utf8)
                var offset = 0
                while offset < bytes.count {
                    let count = bytes[offset...].withUnsafeBytes { Darwin.write(writeFD, $0.baseAddress, $0.count) }
                    if count < 0, errno == EINTR { continue }
                    if count < 0, errno == EAGAIN { usleep(2_000); continue }
                    guard count > 0 else { return false }
                    offset += count
                }
            }
            return true
        }
        guard send(exchange.begin()) else {
            return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "the server closed its input immediately"))
        }

        let deadline = ProcessInfo.processInfo.systemUptime + limits.timeout
        var buffer = Data()
        var total = 0
        var chunk = [UInt8](repeating: 0, count: 65_536)
        while true {
            if cancel.isCancelled { return .failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "cancelled")) }
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            if remaining <= 0 { return .failure(UsageReadFailure(.unavailable(.timeout), diagnostic: "no complete reply within \(Int(limits.timeout)) s")) }
            var descriptor = pollfd(fd: readFD, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, Int32(min(remaining, 0.1) * 1000) + 1)
            if ready < 0 { if errno == EINTR { continue }; return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "poll failed")) }
            if ready == 0 { continue }
            let count = chunk.withUnsafeMutableBytes { Darwin.read(readFD, $0.baseAddress, $0.count) }
            if count < 0 { if errno == EAGAIN || errno == EINTR { continue }; return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "read failed")) }
            if count == 0 { return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "the server closed its output before replying")) }
            total += count
            if total > limits.maximumTotalBytes { return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "reply exceeded the size bound")) }
            buffer.append(contentsOf: chunk[0..<count])
            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer.removeSubrange(buffer.startIndex...newline)
                if line.isEmpty { continue }
                if line.count > limits.maximumLineBytes { return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "a frame exceeded the size bound")) }
                switch exchange.receive(line) {
                case .none: break
                case let .send(lines): if !send(lines) { return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "the server closed its input")) }
                case let .finish(end): return end
                }
            }
            if buffer.count > limits.maximumLineBytes { return .failure(UsageReadFailure(.unavailable(.protocolError), diagnostic: "a frame exceeded the size bound")) }
        }
    }
}

/// Identity-checked termination of a subprocess this app created, plus its descendants.
enum OwnedProcess {
    struct Identity: Equatable, Sendable { let pid: Int32; let start: UInt64 }

    static func identify(_ pid: Int32) -> Identity? {
        SystemProcessInspector.bsdInfo(pid).map { Identity(pid: pid, start: $0.pbi_start_tvsec * 1_000_000 + $0.pbi_start_tvusec) }
    }

    static func isSame(_ identity: Identity) -> Bool { identify(identity.pid) == identity }

    static func children(of pid: Int32) -> [Identity] {
        var buffer = [Int32](repeating: 0, count: 256)
        // The return value's unit (bytes or entries) is not relied on: the zero-initialised buffer is read directly.
        guard proc_listchildpids(pid, &buffer, Int32(buffer.count * MemoryLayout<Int32>.size)) > 0 else { return [] }
        return buffer.filter { $0 > 0 }.compactMap(identify)
    }

    /// Children, grandchildren, … (bounded).
    static func descendants(of pid: Int32) -> [Identity] {
        var found: [Identity] = []
        var queue = [pid]
        while let next = queue.popLast(), found.count < 64 {
            for child in children(of: next) where !found.contains(child) { found.append(child); queue.append(child.pid) }
        }
        return found
    }

    /// Ends the exchange: closes stdin, allows a short graceful exit, then signals only verified
    /// processes: SIGTERM first, SIGKILL only if the same process is still alive afterwards.
    static func reap(_ process: Process, identity: Identity?, graceful: TimeInterval, input: Pipe, output: Pipe) {
        try? input.fileHandleForWriting.close()
        let descendantsBefore = process.isRunning ? descendants(of: process.processIdentifier) : []
        waitForExit(process, seconds: graceful)
        if process.isRunning, let identity, isSame(identity) {
            kill(identity.pid, SIGTERM)
            waitForExit(process, seconds: 1.0)
            if process.isRunning, isSame(identity) {
                kill(identity.pid, SIGKILL)
                waitForExit(process, seconds: 1.0)
            }
        }
        for child in descendantsBefore where isSame(child) {
            kill(child.pid, SIGTERM)
        }
        if !descendantsBefore.isEmpty {
            let until = ProcessInfo.processInfo.systemUptime + 1.0
            while ProcessInfo.processInfo.systemUptime < until, descendantsBefore.contains(where: isSame) { usleep(20_000) }
            for child in descendantsBefore where isSame(child) { kill(child.pid, SIGKILL) }
        }
        try? output.fileHandleForReading.close()
    }

    private static func waitForExit(_ process: Process, seconds: TimeInterval) {
        let until = ProcessInfo.processInfo.systemUptime + seconds
        while process.isRunning, ProcessInfo.processInfo.systemUptime < until { usleep(10_000) }
    }
}

/// Codex usage for one profile: the profile's own CODEX_HOME, one subprocess per read.
///
/// Attribution (why the numbers belong to *this* profile), all of which must hold:
///  1. the target's directory identity validates immediately before the read (`validate`);
///  2. the subprocess environment contains exactly this profile's CODEX_HOME and nothing else
///     that could select another account;
///  3. the app-server itself reports that same folder as its `codexHome`;
///  4. a ChatGPT account is signed in inside that folder, and the reply carries account evidence
///     (`userId` and/or `accountId`) that is kept only as an equality-only digest;
///  5. no other profile resolves to the same digest (the coordinator withholds both if so).
/// Anything else is shown as Unverified or Unavailable, never as numbers.
public struct CodexUsageProvider: UsageProvider {
    public let source = UsageSource.codexAppServer
    public let cost = UsageProviderCost.subprocess
    private let resolver: @Sendable () -> CodexExecutableResolver
    private let userHome: URL
    private let workingDirectory: URL
    private let environmentSource: @Sendable () -> [String: String]
    private let timeout: TimeInterval
    public static let staleAfter: TimeInterval = 900

    public init(resolver: @escaping @Sendable () -> CodexExecutableResolver,
                userHome: URL = FileManager.default.homeDirectoryForCurrentUser,
                workingDirectory: URL? = nil,
                environment: @escaping @Sendable () -> [String: String] = { ProcessInfo.processInfo.environment },
                timeout: TimeInterval = 20) {
        self.resolver = resolver; self.userHome = userHome
        self.workingDirectory = workingDirectory ?? FileManager.default.temporaryDirectory.appendingPathComponent("agentswoop-usage-\(getuid())", isDirectory: true)
        self.environmentSource = environment; self.timeout = timeout
    }

    public func preflight(_ target: UsageTarget) -> UsageReadFailure? {
        guard case .codex = target.location else { return UsageReadFailure(.unavailable(.environmentInvalid)) }
        guard resolver().resolve() != nil else {
            return UsageReadFailure(.unavailable(.executableMissing), diagnostic: "no codex executable was found in the application or at a stable command path")
        }
        return nil
    }

    public func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome {
        guard case let .codex(home, validate) = target.location else { return .failure(UsageReadFailure(.unavailable(.environmentInvalid))) }
        do { try validate() } catch {
            return .failure(UsageReadFailure(.unverified(.folderChanged), diagnostic: "the profile folder no longer matches its validated identity"))
        }
        guard let executable = resolver().resolve() else { return .failure(preflight(target)!) }
        do { try PrivateDirectory.ensure(workingDirectory) } catch {
            return .failure(UsageReadFailure(.unavailable(.environmentInvalid), diagnostic: "the scratch directory is not private"))
        }
        let environment = CodexUsageEnvironment.make(codexHome: home, userHome: userHome, inherited: environmentSource())
        let limits = CodexAppServerRunner.Limits(timeout: timeout)
        let cancel = UsageCancelFlag()
        let workingDirectory = workingDirectory
        let end: CodexExchangeEnd = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(returning: CodexAppServerRunner.run(
                        executable: executable.url, arguments: ["app-server", "--listen", "stdio://"],
                        environment: environment, workingDirectory: workingDirectory, limits: limits, cancel: cancel))
                }
            }
        } onCancel: { cancel.cancel() }
        switch end {
        case let .failure(failure): return .failure(failure)
        case let .usage(raw):
            // Evidence 3: the server's own account of which folder it served.
            guard let reported = raw.reportedHome,
                  Self.canonical(reported) == Self.canonical(home.path) else {
                return .failure(UsageReadFailure(.unverified(.accountNotAttributable), diagnostic: "the app-server did not confirm this profile's CODEX_HOME"))
            }
            // Evidence 4: some account evidence must exist.
            guard raw.userID != nil || raw.accountID != nil else {
                return .failure(UsageReadFailure(.unverified(.accountNotAttributable), diagnostic: "the reply carried no account evidence"))
            }
            return CodexUsageDecoder.measurement(from: raw, at: now, staleAfter: Self.staleAfter)
        }
    }

    static func canonical(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path
    }
}
