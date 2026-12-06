import Foundation
import Darwin

/// A process owned by the current user, described only by non-secret launch facts.
public struct RunningProcess: Equatable, Sendable {
    public let pid: Int32
    public let executablePath: String
    public let arguments: [String]
    /// Microseconds since 1970; distinguishes a reused PID from the original process.
    public let startTime: UInt64

    public init(pid: Int32, executablePath: String, arguments: [String], startTime: UInt64) {
        self.pid = pid; self.executablePath = executablePath; self.arguments = arguments; self.startTime = startTime
    }

    /// Value of `--name=value` (Chromium/Electron switch style). The last occurrence wins, matching Chromium.
    public func switchValue(_ name: String) -> String? {
        let prefix = "--" + name + "="
        return arguments.dropFirst().last(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
    }

    public func hasSwitch(_ name: String) -> Bool {
        arguments.dropFirst().contains { $0 == "--" + name || $0.hasPrefix("--" + name + "=") }
    }
}

public protocol ProcessInspecting: Sendable {
    /// Current-user processes whose executable path satisfies `matches`.
    func processes(where matches: @Sendable (String) -> Bool) -> [RunningProcess]
    /// One environment value of a current-user process. Other variables are discarded unread.
    func environmentValue(pid: Int32, key: String) -> String?
    func isAlive(_ process: RunningProcess) -> Bool
    /// Parent PID of a current-user process, or nil.
    func parentPID(of pid: Int32) -> Int32?
}

/// libproc/sysctl implementation. Reads only processes owned by the current user; never logs.
public struct SystemProcessInspector: ProcessInspecting {
    public init() {}

    public func processes(where matches: @Sendable (String) -> Bool) -> [RunningProcess] {
        if let table = Self.sharedTable() { return table.processes(where: matches) }
        let uid = getuid()
        var result: [RunningProcess] = []
        for pid in Self.allPIDs() where pid > 0 {
            guard let info = Self.bsdInfo(pid), info.pbi_uid == uid,
                  let path = Self.executablePath(pid), matches(path),
                  let parsed = Self.procArgs(pid) else { continue }
            let start = info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec
            result.append(RunningProcess(pid: pid, executablePath: path, arguments: parsed.arguments, startTime: start))
        }
        return result.sorted { $0.startTime < $1.startTime }
    }

    // MARK: Shared table for one synchronous pass

    /// Runs `body` so that every `processes(where:)` call made *on this thread* inside it shares one
    /// enumeration (built on first use) instead of walking the process list again. The table lives only
    /// for the duration of `body`, so nothing is ever served from a stale table, and calls from other
    /// threads (opening, closing, ownership checks) never see it and always read the live process list.
    /// Intended for read-only status passes that ask the same question for several profiles.
    public static func withSharedTable<Result>(_ body: () -> Result) -> Result {
        let dictionary = Thread.current.threadDictionary
        guard dictionary[tableKey] == nil else { return body() }
        let table = ProcessTable()
        dictionary[tableKey] = table
        defer { dictionary.removeObject(forKey: tableKey) }
        return body()
    }

    private static let tableKey = "io.github.cbrwvy.agentswoop.processTable"

    private static func sharedTable() -> ProcessTable? { Thread.current.threadDictionary[tableKey] as? ProcessTable }

    /// Number of full process-list walks performed by shared tables (diagnostic, used by tests).
    static let tableBuilds = BuildCounter()

    final class BuildCounter: @unchecked Sendable {
        private let lock = NSLock(); private var value = 0
        var count: Int { lock.withLock { value } }
        func increment() { lock.withLock { value += 1 } }
    }

    /// One enumeration of the current user's processes: pid, path and start time. Arguments are read
    /// lazily, only for processes some caller's filter accepts, and remembered.
    final class ProcessTable: @unchecked Sendable {
        private struct Entry { let pid: Int32; let path: String; let start: UInt64 }
        private var entries: [Entry]?
        private var arguments: [Int32: [String]] = [:]

        func processes(where matches: @Sendable (String) -> Bool) -> [RunningProcess] {
            if entries == nil {
                SystemProcessInspector.tableBuilds.increment()
                let uid = getuid()
                var built: [Entry] = []
                for pid in SystemProcessInspector.allPIDs() where pid > 0 {
                    guard let info = SystemProcessInspector.bsdInfo(pid), info.pbi_uid == uid,
                          let path = SystemProcessInspector.executablePath(pid) else { continue }
                    built.append(Entry(pid: pid, path: path, start: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec))
                }
                entries = built
            }
            var result: [RunningProcess] = []
            for entry in entries ?? [] where matches(entry.path) {
                if arguments[entry.pid] == nil { arguments[entry.pid] = SystemProcessInspector.procArgs(entry.pid)?.arguments }
                guard let parsed = arguments[entry.pid] else { continue }
                result.append(RunningProcess(pid: entry.pid, executablePath: entry.path, arguments: parsed, startTime: entry.start))
            }
            return result.sorted { $0.startTime < $1.startTime }
        }
    }

    public func environmentValue(pid: Int32, key: String) -> String? {
        guard let info = Self.bsdInfo(pid), info.pbi_uid == getuid(), let parsed = Self.procArgs(pid) else { return nil }
        let prefix = key + "="
        return parsed.environment.last(where: { $0.hasPrefix(prefix) }).map { String($0.dropFirst(prefix.count)) }
    }

    public func isAlive(_ process: RunningProcess) -> Bool {
        guard let info = Self.bsdInfo(process.pid) else { return false }
        return info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec == process.startTime
    }

    public func parentPID(of pid: Int32) -> Int32? {
        guard let info = Self.bsdInfo(pid), info.pbi_uid == getuid() else { return nil }
        return Int32(bitPattern: info.pbi_ppid)
    }

    static func allPIDs() -> [Int32] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var buffer = [Int32](repeating: 0, count: Int(estimate) + 64)
        let count = buffer.withUnsafeMutableBufferPointer {
            proc_listallpids($0.baseAddress, Int32($0.count * MemoryLayout<Int32>.size))
        }
        guard count > 0 else { return [] }
        return Array(buffer.prefix(Int(count)))
    }

    static func bsdInfo(_ pid: Int32) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_pid == UInt32(pid) else { return nil }
        return info
    }

    static func executablePath(_ pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// KERN_PROCARGS2: int argc, exec path, padding NULs, argv[argc], environment strings.
    static func procArgs(_ pid: Int32) -> (arguments: [String], environment: [String])? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size, size <= 4 * 1_048_576 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        return parseProcArgs(Array(buffer.prefix(size)))
    }

    /// Pure parser so the layout handling can be unit-tested.
    public static func parseProcArgs(_ bytes: [UInt8]) -> (arguments: [String], environment: [String])? {
        guard bytes.count > 4 else { return nil }
        let argc = Int(Int32(littleEndian: bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }))
        guard argc >= 0, argc < 65_536 else { return nil }
        var index = 4
        // Skip the executable path and the NUL padding that follows it.
        while index < bytes.count, bytes[index] != 0 { index += 1 }
        while index < bytes.count, bytes[index] == 0 { index += 1 }
        func next() -> String {
            let start = index
            while index < bytes.count, bytes[index] != 0 { index += 1 }
            let value = String(decoding: bytes[start..<index], as: UTF8.self)
            index += 1
            return value
        }
        var arguments: [String] = []
        // Arguments may legitimately be empty strings, so read exactly argc of them.
        while arguments.count < argc, index < bytes.count { arguments.append(next()) }
        guard arguments.count == argc else { return nil }
        var environment: [String] = []
        // The environment block ends at the first empty string.
        while index < bytes.count, bytes[index] != 0 { environment.append(next()) }
        return (arguments, environment)
    }
}
