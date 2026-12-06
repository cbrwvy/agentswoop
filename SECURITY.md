# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| 2.8.x (current) | Yes |
| < 2.8.0 | No (please upgrade to the latest 2.8.x release) |
| CodexSwoop 1.0 (legacy) | No (superseded by AgentSwoop) |

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues.**

Instead, report security issues privately using **GitHub Private Vulnerability Reporting**:

- Open a private security advisory at <https://github.com/cbrwvy/agentswoop/security/advisories/new>

When reporting a vulnerability, please include:

1. Your AgentSwoop version and build number (for example, `2.8.1 (20)`).
2. Your macOS version and hardware architecture.
3. Clear reproduction steps using disposable profiles or fictional data.
4. Expected vs. actual behavior and potential impact.
5. Optional redacted diagnostics from **Settings › Diagnostics › Copy Diagnostics**.

**Never include** real account credentials, API keys, session tokens, cookies, Keychain exports, browser profiles, or unredacted personal paths or emails in any report.

## Security & Privacy Architecture Summary

AgentSwoop is designed as a strict local-first macOS utility:

- **Zero credential extraction:** Never reads `auth.json`, Claude `.credentials`, Cursor `state.vscdb`, browser profiles, or macOS Keychain items; never copies credentials between profiles.
- **No bundle modification:** Official vendor bundles (`Codex.app`, `Claude.app`, `Cursor.app`, `Antigravity.app`) and CLIs are never modified, patched, or injected into.
- **Isolated optional web usage sessions:** Optional `claude.ai` and `cursor.com` usage connections use isolated per-account `WKWebsiteDataStore(forIdentifier:)` containers; AgentSwoop never reads WebKit cookies or constructs authorization headers.
- **Read-only monitoring, zero inference:** Usage monitoring never triggers model inference, never consumes model quotas, never switches accounts automatically, and never blocks **Open** or **New Session**.
- **Owner-only local storage (`0700` / `0600`):** Profile registries, backups, and caches are stored under `~/Library/Application Support/AgentSwoop` with symlink rejection, file locking, and atomic replacement. Removing a profile never deletes its data directory.
- **Exact process ownership:** Running instances are attributed strictly by bundle main executable plus `--user-data-dir` (or standalone CLI path plus `CLAUDE_CONFIG_DIR`). Nothing is terminated without explicit confirmation and verified ownership.
- **Zero third-party dependencies & no telemetry:** Links exclusively against Apple system frameworks with no analytics, backend server, or auto-updater.

## Code Signing & Gatekeeper Notice

Public releases of AgentSwoop are currently **locally ad hoc signed** (`codesign --sign -`) and are **not** signed with an Apple Developer ID certificate or notarized by Apple. macOS Gatekeeper may warn on first launch for downloaded archives. See [docs/INSTALLATION.md](docs/INSTALLATION.md) for safe installation options, SHA-256 checksum verification, and building from source.

For the full technical threat model, isolation boundaries, and audit controls, see [docs/SECURITY.md](docs/SECURITY.md).
