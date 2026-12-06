import AppKit
import Foundation
import Darwin

/// Production side effects. Launches go through `/usr/bin/open` (Launch Services) with an
/// argument array: no shell, no string interpolation into commands.
public struct NativeSystemActions: SystemActions {
    public init() {}

    public func runOpen(arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = arguments
        // Minimal, explicit environment for the launcher itself. Values meant for the target
        // application are passed with `open --env`, never inherited by accident.
        process.environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let errorPipe = Pipe()
        process.standardError = errorPipe
        do { try process.run() } catch { throw ProviderError.launchFailed("could not start /usr/bin/open") }
        for _ in 0..<200 where process.isRunning { try? await Task.sleep(for: .milliseconds(50)) }
        if process.isRunning {
            // `open` returns once Launch Services accepted the request; a hung launcher is ours to stop.
            process.terminate()
            throw ProviderError.launchFailed("Launch Services did not respond within 10 seconds")
        }
        guard process.terminationStatus == 0 else {
            let data = (try? errorPipe.fileHandleForReading.readToEnd()) ?? Data()
            let detail = String(decoding: data.prefix(300), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw ProviderError.launchFailed(detail.isEmpty ? "open exited with status \(process.terminationStatus)" : Redaction.redact(detail))
        }
    }

    public func writeScript(_ contents: String, to url: URL) throws {
        try PrivateDirectory.ensure(url.deletingLastPathComponent())
        var info = stat()
        if lstat(url.path, &info) == 0, info.st_mode & S_IFMT != S_IFREG || info.st_uid != getuid() {
            throw ProviderError.unsafePath
        }
        var template = Array(url.deletingLastPathComponent().appendingPathComponent(".launch-XXXXXX").path.utf8CString)
        let descriptor = mkstemp(&template)
        guard descriptor >= 0 else { throw ProviderError.unsafePath }
        let temporary = String(decoding: template.dropLast().map { UInt8(bitPattern: $0) }, as: UTF8.self)
        defer { close(descriptor); unlink(temporary) }
        let data = Array(contents.utf8)
        guard fchmod(descriptor, 0o700) == 0,
              data.withUnsafeBytes({ Darwin.write(descriptor, $0.baseAddress, $0.count) }) == data.count,
              fsync(descriptor) == 0,
              Darwin.rename(temporary, url.path) == 0 else { throw ProviderError.unsafePath }
    }

    public func activate(pid: Int32) async -> Bool {
        for attempt in 0..<20 {
            let done: Bool = await MainActor.run {
                guard let target = NSRunningApplication(processIdentifier: pid), !target.isTerminated else { return false }
                if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { return true }
                NSApplication.shared.yieldActivation(to: target)
                _ = target.activate(options: [.activateAllWindows])
                return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            }
            if done { return true }
            let alive = await MainActor.run { NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false }
            if !alive { return false }
            if attempt < 19 { try? await Task.sleep(for: .milliseconds(50)) }
        }
        // Activation was requested; macOS may defer focus changes. The process is alive and owned.
        return await MainActor.run { NSRunningApplication(processIdentifier: pid).map { !$0.isTerminated } ?? false }
    }

    public func hasVisibleWindow(pid: Int32) async -> Bool {
        // Window owner PIDs and layers only; window titles (which need Screen Recording) are not read.
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        return list.contains { info in
            (info[kCGWindowOwnerPID as String] as? Int32) == pid && (info[kCGWindowLayer as String] as? Int) == 0
        }
    }

    public func sleep(_ duration: Duration) async { try? await Task.sleep(for: duration) }
}
