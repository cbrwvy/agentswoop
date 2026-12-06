# Architecture Overview

AgentSwoop is a native macOS Swift 6 application built with SwiftUI and AppKit and **zero third-party dependencies**. It links exclusively against Apple system frameworks (`Foundation`, `AppKit`, `SwiftUI`, `Combine`, `WebKit`, `CryptoKit`, `ServiceManagement`, `ApplicationServices`, `UserNotifications`, `CoreFoundation`, `CoreGraphics`, `Darwin`).

## Module Structure

```
AgentSwoop
├── Sources/
│   ├── CodexSwoopCore/        # Proven Codex engine (profile store, directory identity,
│   │                          # confirmed Close Others & Open coordinator, opening journal,
│   │                          # compiled EN/RU/UZ-Latn localization catalog)
│   ├── AgentSwoopCore/        # Provider abstraction, ProfileRegistry, ProcessInspector,
│   │   │                      # LaunchService, MigrationService, ShellEnvironmentAudit,
│   │   │                      # Redaction, and provider implementations:
│   │   │                      # Codex, Claude Desktop, Claude Code CLI, Antigravity, Cursor
│   │   └── Usage/             # Read-only usage monitoring side channel:
│   │                          # UsageModel, UsageStore, UsageRefreshCoordinator,
│   │                          # CodexUsageProvider, ClaudeUsage + StatusLineSetup,
│   │                          # AntigravityUsage, WebUsage, UsageAlerts
│   └── AgentSwoop/            # Native SwiftUI/AppKit menu bar app:
│                              # AgentSwoopApp, AgentWorkspace, ProfileManager,
│                              # MenuBarView, MenuMetrics, ProviderViews, SettingsView,
│                              # UsageMonitor, UsageViews, WebUsageSession,
│                              # MenuBarIndicatorController, UsageNotifier
├── Resources/                 # Info.plist, Dual Spark icons, Localization/catalog.json
├── Tests/                     # Unit tests (CodexSwoopCoreTests, AgentSwoopCoreTests),
│                              # standalone CoreChecks, offscreen UI & scrollbar checks,
│                              # isolation lab and baseline security audit Python suites
└── scripts/                   # Build, test, lint, localization, icon, and audit scripts
```

## Core Design Principles

1. **Strict separation of Launching and Usage Monitoring**
   - `LaunchService` and `AgentWorkspace` open/activate profiles without ever reading `UsageSnapshot`, `UsageMonitor`, or `UsageRefreshCoordinator`.
   - Every **Open** and **New Session** button remains enabled at all times; rapid clicks coalesce safely and stale attempts time out without blocking subsequent clicks.
   - Enforced statically by `UsageIndependenceTests`.

2. **Version Independence**
   - Vendor application versions are treated purely as display metadata in tooltips, Settings, and diagnostics.
   - Operations are gated only on concrete runtime checks (bundle identity, executable validity, directory identity, exact process ownership, explicit user confirmation).
   - Enforced statically and functionally by `VersionIndependenceTests`.

3. **Exact Process Ownership**
   - `ProcessInspector` inspects only processes owned by the current UID.
   - Desktop apps are matched strictly by detected bundle main executable + `--user-data-dir` (filtering out Electron `--type=` helpers and Node CLI invocations).
   - Claude Code CLI sessions are matched strictly by standalone CLI path + `CLAUDE_CONFIG_DIR` (reading only that single environment variable).

4. **Local-First, Owner-Only Storage**
   - All AgentSwoop metadata lives under `~/Library/Application Support/AgentSwoop/` (`0700` directories, `0600` files) with symlink rejection, nonblocking file locks, atomic writes, and automatic backups.
   - Existing CodexSwoop metadata under `~/Library/Application Support/CodexSwoop/` is backed up and adopted in place without touching authentication data.
   - Removing a profile deletes only its registry record, never its on-disk data folder.

5. **Read-Only, Non-Inference Usage Side Channel**
   - `UsageRefreshCoordinator` manages staggered, bounded background reads with concurrency limits (one subprocess at a time across Codex and Antigravity; one web dashboard read at a time), exponential failure backoff, rate-limit honoring, and sleep/wake handling.
   - Web usage connections (`claude.ai` and `cursor.com`) use dedicated per-account `WKWebsiteDataStore(forIdentifier:)` containers—never browser cookies, Keychain items, or vendor app databases.

## Deep-Dive Technical Documentation

- [Providers & Capability Matrix](PROVIDERS.md) — Provider protocol, launch policy, storage layout, and adding new providers.
- [Usage Monitoring](USAGE_MONITORING.md) — Codex app-server protocol, Claude statusLine helper, Antigravity CLI probing, Cursor & claude.ai web sessions, scheduling, indicators, and notifications.
- [Claude Isolation](CLAUDE_ISOLATION.md) — Claude Desktop vs. CLI isolation research, `claude://` callback routing, and embedded Claude Code findings.
- [Antigravity Provider](ANTIGRAVITY_PROVIDER.md) & [Cursor Provider](CURSOR_PROVIDER.md) — Provider-specific isolation research and constraints.
- [Security & Threat Model](SECURITY.md) — Storage boundaries, redaction, authentication boundaries, and audit controls.
- [Migration & Rollback](MIGRATION.md) — In-place CodexSwoop adoption and safe rollback.
- [Building & Verification](BUILDING.md) — Build scripts, SwiftPM/Xcode configuration, and test tiers.
