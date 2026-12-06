import Foundation

/// Removes secrets and personal paths from text before it is shown, copied or logged.
public enum Redaction {
    private static let patterns: [(NSRegularExpression, String)] = [
        (#"sk-ant-[A-Za-z0-9_\-]{8,}"#, "sk-ant-[REDACTED]"),
        (#"sk-[A-Za-z0-9_\-]{16,}"#, "sk-[REDACTED]"),
        (#"(?i)\b(bearer|authorization:?)\s+[A-Za-z0-9._~+/=\-]{8,}"#, "$1 [REDACTED]"),
        (#"\bgh[pousr]_[A-Za-z0-9]{20,}"#, "[REDACTED]"),
        (#"\beyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}"#, "[REDACTED-JWT]"),
        (#"(?i)\b((?:access|refresh|id|session)[_-]?token|api[_-]?key|password|secret|cookie)\s*[=:]\s*("[^"]*"|'[^']*'|[^\s,;]+)"#, "$1=[REDACTED]"),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    public static func redact(_ text: String, home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> String {
        var result = text
        for (expression, template) in patterns {
            result = expression.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result),
                                                         withTemplate: template)
        }
        if home.count > 1 { result = result.replacingOccurrences(of: home, with: "~") }
        return result
    }
}

/// Secret-free diagnostic summary for one provider and its profiles.
public struct ProviderDiagnostics: Sendable {
    public let lines: [String]

    public init(provider: any ApplicationProvider, installation: ProviderInstallation,
                profiles: [(name: String, isolation: ProfileIsolation, status: ProfileRuntimeStatus)]) {
        var lines = ["\(provider.descriptor.displayName):"]
        switch installation {
        case let .installed(path, version, _): lines.append("  installed: \(Redaction.redact(path)) (version \(version))")
        case let .missing(reason): lines.append("  not installed: \(reason)")
        }
        for capability in ProviderCapability.allCases {
            if let support = provider.capabilities[capability] { lines.append("  \(capability.rawValue): \(support.label)") }
        }
        for (index, profile) in profiles.enumerated() {
            let status: String
            switch profile.status {
            case .notRunning: status = "not running"
            case let .running(pids): status = "running (\(pids.count) process\(pids.count == 1 ? "" : "es"))"
            case let .unknown(reason): status = "unknown (\(reason))"
            }
            // Profile names are user content; diagnostics identify profiles by position only.
            lines.append("  profile \(index + 1) [\(profile.isolation.rawValue)]: \(status)")
        }
        self.lines = lines
    }

    public var text: String { lines.joined(separator: "\n") }
}
