import Foundation
import Darwin

// Claude usage through Claude Code's official statusLine mechanism.
//
// Claude Code passes a JSON document to the configured statusLine command; for Claude.ai
// subscribers it contains `rate_limits` (five_hour, seven_day, …, each with `used_percentage` and
// `resets_at`). A small helper (see `ClaudeStatusLineHelper`) stores only those windows in a cache
// file that belongs to exactly one configuration scope. AgentSwoop never starts Claude, never
// calls an API and never forces an update: a refresh only re-reads the cache.

public extension StorageLayout {
    var usageURL: URL { root.appendingPathComponent("Usage", isDirectory: true) }
    var helpersURL: URL { root.appendingPathComponent("Helpers", isDirectory: true) }
}

/// Where one Claude profile's usage data lives and which sessions may feed it.
public struct ClaudeUsageScope: Equatable, Sendable {
    public enum SessionClass: String, Sendable { case cli, desktop }

    /// Profile UUID (lowercased) for an isolated profile; "default" for the shared default folder
    /// `~/.claude`, which the default Claude Code CLI profile and the default Claude Desktop
    /// profile both use. The two session classes keep separate cache files in that case.
    public let scopeID: String
    public let sessionClass: SessionClass
    /// The CLAUDE_CONFIG_DIR a session must have for its data to be recorded.
    public let configDirectory: URL
    public let cacheDirectory: URL

    public var recordURL: URL { cacheDirectory.appendingPathComponent(sessionClass.rawValue + ".json") }
    public var manifestURL: URL { cacheDirectory.appendingPathComponent("setup.json") }

    public init(scopeID: String, sessionClass: SessionClass, configDirectory: URL, cacheDirectory: URL) {
        self.scopeID = scopeID; self.sessionClass = sessionClass
        self.configDirectory = configDirectory; self.cacheDirectory = cacheDirectory
    }

    /// nil for providers that are not Claude profiles, or when the profile's folder cannot be derived safely.
    public static func scope(for profile: ProviderProfile, layout: StorageLayout,
                             home: URL = FileManager.default.homeDirectoryForCurrentUser) -> ClaudeUsageScope? {
        let sessionClass: SessionClass
        let isolatedFolder: String
        switch profile.providerID {
        case .claudeCode: sessionClass = .cli; isolatedFolder = "config"
        case .claudeDesktop: sessionClass = .desktop; isolatedFolder = "claude-code"
        case .codex, .antigravity, .cursor: return nil
        }
        let scopeID: String
        let config: URL
        if let directory = layout.profileDirectory(profile) {
            scopeID = profile.storageIdentifier
            config = directory.appendingPathComponent(isolatedFolder, isDirectory: true)
            guard layout.contains(config) else { return nil }
        } else {
            scopeID = "default"
            config = home.appendingPathComponent(".claude", isDirectory: true)
        }
        return ClaudeUsageScope(scopeID: scopeID, sessionClass: sessionClass, configDirectory: config,
                                cacheDirectory: layout.usageURL.appendingPathComponent("claude", isDirectory: true)
                                    .appendingPathComponent(scopeID, isDirectory: true))
    }
}

/// Reads one scope's cache. Validates everything it reads; never writes.
public struct ClaudeUsageProvider: UsageProvider {
    public let source = UsageSource.claudeStatusLine
    public let cost = UsageProviderCost.localFile
    public static let staleAfter: TimeInterval = 900
    static let maximumBytes = 65_536

    private let web: WebUsageHub?
    private let links: WebUsageLinkStore?

    /// `web`/`links`: optional claude.ai dashboard source (AS-009) for profiles the owner linked explicitly.
    public init(web: WebUsageHub? = nil, links: WebUsageLinkStore? = nil) { self.web = web; self.links = links }

    public func preflight(_ target: UsageTarget) -> UsageReadFailure? { nil }

    public func read(_ target: UsageTarget, now: Date) async -> UsageReadOutcome {
        guard case let .claude(scope) = target.location else { return .failure(UsageReadFailure(.unavailable(.environmentInvalid))) }
        let local = Self.read(scope: scope, now: now)
        guard let web, let links,
              let connection = links.connection(forProfile: target.subject.profileID, service: .claude) else {
            return Self.withoutDashboard(local, scope: scope)
        }
        let reading = await web.reading(.claude, dataStoreID: connection.dataStoreID, now: now)
        let current = links.connection(forProfile: target.subject.profileID, service: .claude)
        guard current?.id == connection.id else {
            return Self.withoutDashboard(local, scope: scope)
        }
        return Self.combine(local: local, dashboard: WebUsageAttribution.outcome(reading, connection: current, profileID: target.subject.profileID, now: now))
    }

    /// Claude Desktop runs Claude Code headless (stream-json over stdio): its embedded sessions never execute the
    /// terminal statusLine (verified live in AS-009), so a Desktop profile without a dashboard link is "not
    /// connected" rather than "waiting". A Desktop record, should a future runtime write one, is still used.
    static func withoutDashboard(_ local: UsageReadOutcome, scope: ClaudeUsageScope) -> UsageReadOutcome {
        guard scope.sessionClass == .desktop, case let .failure(failure) = local else { return local }
        switch failure.availability {
        case .notConfigured, .awaitingData:
            return .failure(UsageReadFailure(.notConnected, diagnostic: "Claude Desktop does not run statusLine commands; connect claude.ai"))
        default: return local
        }
    }

    /// Both sources describe the same linked account: a reading with actual quota windows always beats a
    /// metadata-only (no-window) reading; when both have windows, the newer measurement wins; with none, the
    /// dashboard's outcome is reported because it is the source the owner connected for this profile.
    static func combine(local: UsageReadOutcome, dashboard: UsageReadOutcome) -> UsageReadOutcome {
        switch (local, dashboard) {
        case let (.measurement(a), .measurement(b)):
            if a.isEmpty != b.isEmpty { return a.isEmpty ? dashboard : local }
            return b.measuredAt > a.measuredAt ? dashboard : local
        case (.measurement, _): return local
        default: return dashboard
        }
    }

    public static func read(scope: ClaudeUsageScope, now: Date) -> UsageReadOutcome {
        let configured = regularFileExists(scope.manifestURL)
        var info = stat()
        guard lstat(scope.recordURL.path, &info) == 0 else {
            // Not set up is a normal, optional state; set up but silent means Claude has not reported yet.
            return .failure(UsageReadFailure(configured ? .awaitingData : .notConfigured))
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_mode & 0o022 == 0,
              info.st_size >= 0, Int(info.st_size) <= maximumBytes,
              let data = try? Data(contentsOf: scope.recordURL) else {
            return .failure(UsageReadFailure(.unavailable(.cacheUnreadable), diagnostic: "the usage cache is not a private regular file"))
        }
        return decode(data, scope: scope, now: now)
    }

    static func regularFileExists(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }

    /// Pure and deterministic (tested with synthetic data).
    public static func decode(_ data: Data, scope: ClaudeUsageScope, now: Date) -> UsageReadOutcome {
        func corrupted(_ note: String) -> UsageReadOutcome {
            .failure(UsageReadFailure(.unavailable(.cacheCorrupted), diagnostic: note))
        }
        guard data.count <= maximumBytes, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return corrupted("the usage cache is not valid JSON")
        }
        guard (root["schema"] as? NSNumber)?.intValue == 1 else { return corrupted("unknown cache schema") }
        guard root["scope"] as? String == scope.scopeID else {
            return .failure(UsageReadFailure(.unverified(.wrongSession), diagnostic: "the cache belongs to a different scope"))
        }
        let entrypoint = root["entrypoint"] as? String ?? ""
        // Desktop-embedded and terminal sessions are never mixed: their account association is separate.
        let writerClass: ClaudeUsageScope.SessionClass = entrypoint == "claude-desktop" ? .desktop : .cli
        guard writerClass == scope.sessionClass else {
            return .failure(UsageReadFailure(.unverified(.wrongSession), diagnostic: "the cache was written by a different kind of Claude session"))
        }
        guard let recorded = UsageSanitizer.number(root["recordedAt"]), UsageSanitizer.isPlausible(epoch: recorded),
              recorded <= now.timeIntervalSince1970 + 300 else { return corrupted("the cache timestamp is not plausible") }
        guard let rawWindows = root["windows"] as? [Any], rawWindows.count <= 16 else { return corrupted("the cache has no window list") }
        let measuredAt = Date(timeIntervalSince1970: recorded)
        var general: [QuotaWindow] = [], extra: [QuotaLimit] = []
        for entry in rawWindows {
            guard let object = entry as? [String: Any], let id = object["id"] as? String,
                  let used = UsageSanitizer.number(object["usedPercentage"]) else { continue }
            let reset = UsageSanitizer.number(object["resetsAt"]).flatMap { UsageSanitizer.isPlausible(epoch: $0) ? Date(timeIntervalSince1970: $0) : nil }
            let minutes: Int? = ["five_hour": 300, "seven_day": 10_080, "seven_day_opus": 10_080, "seven_day_sonnet": 10_080][id]
            guard let window = QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: reset, measuredAt: measuredAt) else { continue }
            switch id {
            case "five_hour", "seven_day": general.append(window)
            case "seven_day_opus": extra.append(QuotaLimit(id: id, name: "Opus", windows: [window]))
            case "seven_day_sonnet": extra.append(QuotaLimit(id: id, name: "Sonnet", windows: [window]))
            default: extra.append(QuotaLimit(id: id, name: id, windows: [window]))
            }
        }
        general.sort { ($0.durationMinutes ?? Int.max) < ($1.durationMinutes ?? Int.max) }
        var limits: [QuotaLimit] = []
        if !general.isEmpty { limits.append(QuotaLimit(id: "claude", name: nil, windows: general)) }
        limits += extra.sorted { $0.id < $1.id }
        guard !limits.isEmpty else { return .failure(UsageReadFailure(.awaitingData, diagnostic: "the cache holds no usable window")) }
        return .measurement(UsageMeasurement(limits: limits, measuredAt: measuredAt, staleAfter: staleAfter))
    }
}

/// The statusLine helper installed by the explicit, optional setup action.
///
/// POSIX sh plus macOS `plutil` only (no Python, no network). Properties enforced by tests:
///  - stores `rate_limits` windows only: never the statusLine document, conversation, model or credentials;
///  - records only when the session's configuration folder equals the profile's (no cross-profile data);
///  - one cache file per scope and session class, written atomically with owner-only permissions;
///  - a directory lock serializes concurrent writers; an older writer never replaces a newer record;
///  - any failure is silent and never changes the statusLine output or exit status;
///  - a chained command receives the exact same standard input and its output and status are passed through.
public enum ClaudeStatusLineHelper {
    public static let fileName = "claude-statusline.sh"

    public static let script = #"""
    #!/bin/sh
    # AgentSwoop usage capture for Claude Code's statusLine. Generated by AgentSwoop; edits are overwritten.
    # Usage: claude-statusline.sh --scope ID --config DIR --cache DIR [--chain 'command']
    LC_ALL=C; export LC_ALL
    scope=; config=; cache=; chain=
    while [ $# -gt 0 ]; do
      case $1 in
        --scope) scope=$2; shift 2 ;;
        --config) config=$2; shift 2 ;;
        --cache) cache=$2; shift 2 ;;
        --chain) chain=$2; shift 2 ;;
        *) shift ;;
      esac
    done
    # Keep standard input byte-exact so a chained command sees what Claude Code sent.
    input=$(cat; echo x); input=${input%x}

    capture() {
      [ -n "$scope" ] && [ -n "$config" ] && [ -n "$cache" ] || return 0
      case $scope in default) ;; ''|*[!0-9a-f-]*) return 0 ;; esac
      # Attribution guard: only a session using this profile's configuration folder may record.
      actual=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
      a=$(cd "$actual" 2>/dev/null && pwd -P) || return 0
      e=$(cd "$config" 2>/dev/null && pwd -P) || return 0
      [ "$a" = "$e" ] || return 0
      ep=${CLAUDE_CODE_ENTRYPOINT:-unknown}
      case $ep in ''|*[!A-Za-z0-9_.-]*) ep=unknown ;; esac
      [ ${#ep} -le 40 ] || ep=unknown
      case $ep in claude-desktop) class=desktop ;; *) class=cli ;; esac
      keys=$(printf '%s' "$input" | /usr/bin/plutil -extract rate_limits raw -o - - 2>/dev/null) || return 0
      [ -n "$keys" ] || return 0
      now=$(date +%s)
      windows=; n=0
      for k in $keys; do
        case $k in ''|*[!a-z0-9_]*) continue ;; esac
        [ ${#k} -le 40 ] || continue
        n=$((n + 1)); [ $n -le 8 ] || break
        used=$(printf '%s' "$input" | /usr/bin/plutil -extract "rate_limits.$k.used_percentage" raw -o - - 2>/dev/null) || continue
        case $used in ''|.|*[!0-9.]*|*.*.*) continue ;; esac
        whole=${used%%.*}
        [ ${#whole} -le 3 ] || continue
        reset=$(printf '%s' "$input" | /usr/bin/plutil -extract "rate_limits.$k.resets_at" raw -o - - 2>/dev/null) || reset=
        reset=${reset%%.*}
        case $reset in ''|*[!0-9]*) reset=null ;; esac
        [ -z "$windows" ] || windows="$windows,"
        windows="$windows{\"id\":\"$k\",\"usedPercentage\":$used,\"resetsAt\":$reset}"
      done
      [ -n "$windows" ] || return 0
      umask 077
      [ ! -L "$cache" ] || return 0
      mkdir -p "$cache" 2>/dev/null || return 0
      file=$cache/$class.json
      lock=$cache/.$class.lock
      tries=0
      until mkdir "$lock" 2>/dev/null; do
        tries=$((tries + 1))
        if [ $tries -gt 100 ]; then return 0; fi
        # A writer killed mid-update leaves its lock behind; break one that is clearly stale.
        m=$(stat -f %m "$lock" 2>/dev/null) || m=$now
        [ $((now - m)) -gt 10 ] && rmdir "$lock" 2>/dev/null
        sleep 0.02
      done
      if [ -f "$file" ] && [ ! -L "$file" ]; then
        prev=$(/usr/bin/plutil -extract recordedAt raw -o - "$file" 2>/dev/null) || prev=0
        case $prev in ''|*[!0-9]*) prev=0 ;; esac
        # Never let an older measurement replace a newer one.
        if [ "$prev" -gt "$now" ]; then rmdir "$lock" 2>/dev/null; return 0; fi
      fi
      tmp=$cache/.$class.$$.tmp
      if printf '{"schema":1,"scope":"%s","entrypoint":"%s","recordedAt":%s,"windows":[%s]}\n' "$scope" "$ep" "$now" "$windows" > "$tmp" 2>/dev/null; then
        mv -f "$tmp" "$file" 2>/dev/null || rm -f "$tmp"
      else
        rm -f "$tmp"
      fi
      rmdir "$lock" 2>/dev/null
      return 0
    }

    capture >/dev/null 2>&1 || true

    if [ -n "$chain" ]; then
      printf '%s' "$input" | /bin/sh -c "$chain"
      exit $?
    fi
    exit 0

    """#
}
