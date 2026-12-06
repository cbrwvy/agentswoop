import Foundation
import Darwin

/// Detects shell configuration that can defeat Claude Code profile isolation, without reading,
/// keeping or reporting any value. Only "file F assigns variable V" is reported.
///
/// Why it matters (Anthropic documentation for Claude Code authentication):
///  - API keys and tokens in the environment take precedence over a profile's own sign-in and
///    apply to every profile;
///  - CLAUDE_CONFIG_DIR exported by the shell redirects sessions started from that shell.
/// AgentSwoop's launcher exports or unsets CLAUDE_CONFIG_DIR after the login shell's startup
/// files, so that variable cannot redirect New Session, but credential variables still apply.
public enum ShellEnvironmentAudit {
    public enum Risk: String, Sendable, CaseIterable {
        /// A credential that every Claude Code profile would use instead of its own sign-in.
        case sharedCredential
        /// Redirects sessions started from the user's own shell (not AgentSwoop's launcher).
        case configurationOverride
        /// Sends every profile to another provider or endpoint.
        case sharedEndpoint
    }

    public struct Finding: Equatable, Sendable {
        /// Path relative to the home folder, for example ".zshrc". Never an absolute personal path.
        public let file: String
        public let variable: String
        public let risk: Risk
        /// True when AgentSwoop's New Session launcher (a zsh login shell) reads this file.
        public let affectsLauncher: Bool
        public init(file: String, variable: String, risk: Risk, affectsLauncher: Bool) {
            self.file = file; self.variable = variable; self.risk = risk; self.affectsLauncher = affectsLauncher
        }
    }

    public static let watchedVariables: [String: Risk] = [
        "ANTHROPIC_API_KEY": .sharedCredential,
        "ANTHROPIC_AUTH_TOKEN": .sharedCredential,
        "CLAUDE_CODE_OAUTH_TOKEN": .sharedCredential,
        "CLAUDE_CONFIG_DIR": .configurationOverride,
        "ANTHROPIC_BASE_URL": .sharedEndpoint,
        "CLAUDE_CODE_USE_BEDROCK": .sharedEndpoint,
        "CLAUDE_CODE_USE_VERTEX": .sharedEndpoint,
    ]

    /// Startup files and whether the launcher's `zsh -l` (login, non-interactive) reads them.
    public static let files: [(name: String, readByLauncher: Bool)] = [
        (".zshenv", true), (".zprofile", true), (".zlogin", true), (".zshrc", false),
        (".bash_profile", false), (".bashrc", false), (".profile", false), (".config/fish/config.fish", false),
    ]

    /// `NAME=…`, `export NAME=…` (also declare/typeset -x), csh `setenv NAME …`, fish `set -gx NAME …`
    /// and `launchctl setenv NAME …`.
    private static let assignments = [
        #"^\s*(?:(?:export|declare\s+-x|typeset\s+-x)\s+)?([A-Z_][A-Z0-9_]*)="#,
        #"^\s*(?:setenv|launchctl\s+setenv|set(?:\s+-[a-zA-Z]+)+)\s+([A-Z_][A-Z0-9_]*)\s+\S"#,
    ].map { try! NSRegularExpression(pattern: $0) }

    /// Scans the user's shell startup files. Unsafe files (symbolic links, not owned by the user,
    /// larger than 1 MB) are skipped. File contents are discarded line by line.
    public static func scan(home: URL) -> [Finding] {
        files.flatMap { entry -> [Finding] in
            let url = home.appendingPathComponent(entry.name)
            guard let text = readBounded(url) else { return [] }
            return findings(in: text, file: entry.name, readByLauncher: entry.readByLauncher)
        }
    }

    /// Pure parser: variable names assigned in `text`. Comments are ignored.
    public static func findings(in text: String, file: String, readByLauncher: Bool) -> [Finding] {
        var seen = Set<String>()
        var result: [Finding] = []
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("#") { continue }
            let range = NSRange(line.startIndex..., in: line)
            guard let match = assignments.lazy.compactMap({ $0.firstMatch(in: line, range: range) }).first,
                  let nameRange = Range(match.range(at: 1), in: line) else { continue }
            let name = String(line[nameRange])
            guard let risk = watchedVariables[name], seen.insert(name).inserted else { continue }
            result.append(Finding(file: file, variable: name, risk: risk, affectsLauncher: readByLauncher))
        }
        return result
    }

    /// Names (never values) of watched variables present in an environment, for example
    /// AgentSwoop's own environment inherited from launchd.
    public static func presentVariables(in environment: [String: String]) -> [String] {
        environment.keys.filter { watchedVariables[$0] != nil && !(environment[$0] ?? "").isEmpty }.sorted()
    }

    private static func readBounded(_ url: URL) -> String? {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(),
              info.st_size <= 1_048_576, let data = FileManager.default.contents(atPath: url.path) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }
}
