# AS-011 report: Multi-account finalization and release readiness

Starting point: `main` at `79d6c6a`, installed AgentSwoop **2.6.1 (build 15)**.
Result: AgentSwoop **2.7.0 (build 16)**, commits `a05fa62`, `8037950`, and the commit adding this report.
Evidence labels: **live** (observed on this Mac against the installed bundles and AgentSwoop's storage), **static** (code, plist and architecture inspection), **simulated** (XCTest and offscreen UI renders with sanitized synthetic fixtures).

## Overall verdict

**Multi-account web usage architecture, popover layout/scroll fixes, security/reliability hardening, and release build 2.7.0 (16) are complete and installed; manual sign-in for the second Claude Desktop account remains with the owner.**

- **Multi-account web sessions (implemented & tested):** Claude and Cursor now support multiple independently authenticated web connections, each backed by its own persistent `WKWebsiteDataStore(forIdentifier:)`, with shared-account poll deduplication, explicit per-profile linking/unlinking, independent disconnection, and zero silent overwrites.
- **Existing sessions preserved (verified live):** Both the owner's existing authenticated Cursor (`cursor.json`) and Claude (`claude.json`) connections and their persistent WebKit data stores migrated read-only with zero reauthentication.
- **Second Claude Desktop profile prepared (verified live & simulated):** Created the isolated `"Second account"` Claude Desktop profile through the production `ProfileRegistry` with owner-only (`0700`) `user-data` and `claude-code` directories, leaving only actual sign-in (Desktop app + second `claude.ai` email connection) to the owner. Independent Claude Desktop authentication is **not** claimed as verified until the owner completes sign-in and observes both accounts side-by-side.
- **UI polish (verified via 486 offscreen renders):** Fixed popover scroll restoration to the middle of the list, clipped scrolled content cleanly between fixed header and footer dividers, synchronized `NSHostingController` content sizing, protected usage source labels (`claude.ai`, `cursor.com`, `agy CLI`) from truncation even when stale in EN/RU/UZ-Latn, and removed redundant isolation text when a linked account label is displayed.

## Starting and final commits

- Starting commit: `79d6c6a` (`docs: AS-010 report`)
- Implementation commit: `a05fa62` (`feat: multi-account web usage sessions, popover scroll fixes, and Claude hardening`)
- Version bump commit: `8037950` (`chore: version 2.7.0 (build 16)`)
- Report commit: `docs: AS-011 report` (HEAD on `main`; not pushed or published)

## Multi-account web session implementation

Replaced the single-store-per-service model from AS-009 with per-account persistent connections across `WebUsage.swift`, `WebUsageSession.swift`, `ClaudeUsage.swift`, `UsageMonitor.swift`, `AgentWorkspace.swift`, and `ProviderViews.swift`:

- **Connection model (`WebUsageConnection`, schema 2):** Each connection carries a stable `id`, `service` (`.claude` / `.cursor`), dedicated `dataStoreID` (`WKWebsiteDataStore(forIdentifier:)`), SHA-256 `accountDigest`, masked `accountLabel`, explicit `profiles` list, and `linkedAt`. Stored privately (`0600` in `0700`) in `~/Library/Application Support/AgentSwoop/Usage/web/connections.json`.
- **Per-connection caching & deduplication (`WebUsageHub`):** Keyed by `WebUsageStoreKey` (`service` + `dataStoreID`). Profiles sharing the same connection reuse one cached fetch per polling interval (5 min Claude, 10 min Cursor). Profiles on different connections refresh, back off, rate-limit, and expire independently.
- **Cache-contamination guard:** Added `webConnectionID` to `UsageTarget` and `UsageTarget.signature`; switching, linking, or unlinking a profile's connection immediately invalidates any cached `UsageSnapshot` and cancels in-flight reads for the previous connection.
- **No silent overwrites:** `WebUsageLinkStore.saveConnection` rejects mismatched account digests on an existing connection ID (`WebUsageConnectionError.accountMismatch`) and rejects duplicate data store IDs (`duplicateDataStore`). Reconnecting an existing session detects if another account was signed in and warns instead of overwriting. Abandoned new-account Connect windows clean up their unused ephemeral `WKWebsiteDataStore`.
- **Flexible association & independent disconnect:** Unlinked rows offer **Connect New Account…** plus one-click reuse (**Use `<service>` (`<masked>`)**) for existing connections; linked rows offer **Reconnect**, **Connect New Account…**, **Unlink** (when shared by multiple profiles), and **Disconnect** (which deletes only that connection's WebKit data store and never affects other connections, apps, or browsers).

## Existing authentication preservation

Verified live against `~/Library/Application Support/AgentSwoop/Usage/web/` and `~/Library/WebKit/io.github.cbrwvy.agentswoop/WebsiteDataStore/`:

- Legacy v1 files (`cursor.json` and `claude.json`) are adopted automatically on read into `WebUsageConnection` records whose `id` and `dataStoreID` equal each service's original fixed identifier, so WebKit continues using both existing authenticated data stores with zero reauthentication.
- First schema-2 write automatically preserves all migrated connections for every service into `connections.json` (`0600`), while leaving legacy v1 files intact unless their migrated connection is explicitly disconnected (keeping rollback to 2.6.1 safe).
- Live post-install check confirmed both existing web connections (`cursor` and `claude`, 1 profile each, matching legacy store IDs) and both WebKit data stores remain intact.

## Claude Desktop isolation results

- **Installed bundle check (static, live):** Verified `/Applications/Claude.app` (`com.anthropic.claudefordesktop`, version `18.35363.2`) still registers a single bundle-wide `claude://` URL scheme. Browser or email deep-link callbacks may be delivered by macOS to any running Claude Desktop instance; signing in with an in-window verification code remains the recommended path for a second instance.
- **Ownership hardening (`ClaudeDesktopProvider.owners`):** Added `!process.hasSwitch("type")` exclusion (matching `DesktopInstanceRules`) so Electron child processes can never be attributed as main GUI instances.
- **Automated disposable-profile verification (simulated):** Verified creation of an isolated profile, owner-only (`0700`) `user-data` and `claude-code` directories inside `Providers/claude-desktop/<id>/`, exact launch arguments (`-n -a /Applications/Claude.app --env CLAUDE_CONFIG_DIR=<isolated>/claude-code --args --user-data-dir=<isolated>/user-data`), `relaunchForwardsToRunningInstance == true`, exact default vs isolated process ownership, separate `ClaudeUsageScope` cache directories, and independent `claude.ai` web usage connections with zero cross-account contamination.
- **Live preparation:** Created the isolated Claude Desktop `"Second account"` profile via `ProfileRegistry` and initialized its private `0700` `user-data` and `claude-code` directories without starting or disturbing the running Claude Desktop session. Independent sign-in persistence remains **Experimental (unverified live)** until the owner signs in and verifies both accounts.

## UI fixes

- **Popover scroll reset on open (`MenuBarView.swift`):** Wrapped the provider list in `ScrollViewReader` anchored to `scrollTopID` and reset scroll position to `.top` on `.onAppear`, `NSPopover.willShowNotification`, and `NSPopover.didShowNotification`, preventing unexpected mid-list scroll restoration or clipped top provider headers.
- **Header/footer clipping & sizing (`MenuBarView.swift`, `MenuMetrics.swift`, `AgentSwoopApp.swift`):** Added a top `Divider()` separating the fixed header from the scrollable region, `.clipped()` on the `ScrollView`, measured content height via `PopoverListContentHeightKey` (`MenuMetrics.scrollHeight`), and enabled `NSHostingController.sizingOptions = [.preferredContentSize]` while keeping the 464 pt popover width and screen bounds.
- **Untruncated usage source labels (`UsagePresentation.swift`, `UsageModelView.swift`):** Split `shortAge` and `sourceLabel` in `trailingControls` with `.fixedSize(horizontal: true, vertical: false).layoutPriority(1)` on `sourceLabel`, keeping `claude.ai`, `cursor.com`, and `agy CLI` completely readable even on long Russian/Uzbek stale strings.
- **Connection identification without repetition (`ProviderViews.swift`):** Profile rows show the linked web connection's masked label cleanly as the subtitle (when no manual account note is set) instead of repeating `"Separate profile · Experimental"`, and show the connection's masked label in the usage source tooltip, profile `⋯` menu, and Settings › Usage monitoring › Profiles (while diagnostics remain strictly secret-free and `@`-free).

## Security audit findings

Audited all five providers (`CodexUsageProvider`, `ClaudeUsageProvider`, `AntigravityUsageProvider`, `WebUsageProvider`, `WebUsageSessionController`, `UsageRefreshCoordinator`, `UsageAlerts`):

- **Zero inference / zero paid actions / zero credential extraction:** Confirmed across all five providers. Codex issues only the 4 pinned read-only JSON-RPC methods (`refreshToken: false`); Antigravity enforces `num_turns == 0` and zero token counts (blocking any file identity that violates this); Claude and Cursor web sessions run read-only same-origin `/api/` fetches inside isolated WebKit stores with zero cookie-store, Keychain, browser-profile, `state.vscdb`, or user-agent overrides.
- **Concrete reliability/security fixes applied during audit:**
  1. Excluded Electron `--type=` child processes in `ClaudeDesktopProvider.owners`.
  2. Fixed `UsageMonitor.refreshAll()` to request refresh on linked web connections (honoring the 60 s manual cooldown and rate-limit pauses) rather than leaving them stale for up to 10 minutes.
  3. Fixed an async race in `UsageMonitor.connect` / `disconnect` so `webHub.reset` and target re-sync complete before `coordinator.refreshNow` fires.
  4. Added cleanup of abandoned ephemeral `WKWebsiteDataStore` instances when a new-account Connect window is closed without linking.
  5. Silenced an unused-result Swift 6 compiler warning in `AntigravityCapabilityCache.forget`.
- **Undocumented interfaces:** Both `claude.ai` and `cursor.com` dashboard sources retain their explicit **Experimental** capability designation; no CAPTCHA, Cloudflare challenge, or Google OAuth restriction is bypassed.

## Monitoring side effects

- **Codex (`codex app-server`):** Short-lived read-only child process every 5 min (serialized, 20 s timeout) against each profile's `CODEX_HOME`; may refresh an already-stale Codex access token inside that `CODEX_HOME` as Codex CLI itself does.
- **Claude Code CLI (`statusLine`):** Local 0600 cache file read every 45 s; zero subprocesses and zero network traffic initiated by AgentSwoop.
- **Antigravity (`agy usage --json`):** Short-lived child process every 5 min, backing off to 10 min quiet cadence after two unchanged readings; each `agy` start writes ~13 KB to `~/.gemini/antigravity-cli/log` (tool's own state, never modified by AgentSwoop).
- **Claude & Cursor web dashboards:** Short-lived windowless `WKWebView` read per unique linked connection every 5 min (Claude) or 10 min (Cursor), strictly serialized, 25 s timeout, 256 KiB reply bound, exponential backoff (60 s–1 h), ≥15 min rate-limit respect, zero reads when unlinked.

## Test results and execution times

| Suite | Result | Execution time | Details |
| --- | --- | --- | --- |
| Fast tier (`./scripts/check-fast.sh`) | PASS | ~55 s | Lint, 662 localization keys (1,995 forms EN/RU/UZ-Latn), project consistency, 0 security findings, 343 `AgentSwoopCoreTests` (2 live probes skipped, 0 failures) |
| `WebUsageTests` | PASS | < 0.1 s | 26 tests covering v1→v2 migration, multi-account sessions, shared-account poll deduplication, different-account isolation, overwrite refusal, session expiry, independent disconnect, `UsageTarget.signature` invalidation, Claude Desktop 2nd-profile isolation & `--type=` child exclusion |
| `UsageIndependenceTests` & `VersionIndependenceTests` | PASS | < 0.3 s | Unweakened; strengthened with popover scroll-reset/clipping/source-label checks |
| Offscreen Usage UI renders (`./scripts/check-usage-ui.sh`) | PASS | ~80 s | 228 renders (19 states incl. `claude-stale-web`, EN/RU/UZ-Latn, narrow & normal width, Light/Dark) |
| Offscreen Account Setup & Layout renders (`./scripts/check-account-setup-ui.sh`) | PASS | ~3.5 min | 198 account-setup renders + 60 multi-provider layout renders (5 real providers + fixture sections, scrolling & full height, 464 pt & 372 pt, EN/RU/UZ-Latn, Light/Dark) + `MenuMetrics.scrollHeight` assertions |
| Full release tier (`./scripts/check.sh --require-xctest`) | PASS | ~12 min 30 s | 107 `CodexSwoopCoreTests` + 343 `AgentSwoopCoreTests` (both SwiftPM and native Xcode), 101 Python tests, CoreChecks, branding/icons, universal Debug/Release, unsigned Archive, local ad hoc signatures, 0 security audit findings |

## Build and installation status

- Version incremented to **2.7.0 (build 16)** in `Resources/Info.plist`, `AgentSwoop.xcodeproj/project.pbxproj`, `scripts/release_artifact.py`, and `README.md`.
- Rollback copy of **2.6.1 (build 15)** saved and signature-verified at `~/Library/Application Support/AgentSwoop/Backups/app-2.6.1-build15/AgentSwoop.app`. Earlier rollback copies and `/Applications/CodexSwoop.app` remain untouched.
- Only AgentSwoop was quit cleanly via AppleScript, `/Applications/AgentSwoop.app` replaced via `ditto` from the verified `build/release/AgentSwoop.app`, signature re-verified (`codesign --verify --deep --strict`), and AgentSwoop relaunched with a clean environment (`env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin open /Applications/AgentSwoop.app`).
- Post-install verification confirmed AgentSwoop **2.7.0 (16)** running, all 7 profiles available (2 Codex + Claude Desktop Main & Second account + Claude Code CLI Main + Antigravity Main + Cursor Main), both existing Cursor and Claude web connections preserved intact, Claude `statusLine` setup intact, and no running Codex, Claude Desktop, Cursor, or Antigravity sessions interrupted.

## Remaining manual authentication steps

1. **Sign in to the second Claude Desktop profile:** In AgentSwoop, click **Open** on **Claude Desktop · Second account** (read the one-time sign-in guide, then sign in inside the new Claude Desktop window using an in-window email verification code rather than a `claude://` deep link if your main Claude Desktop window is open). Confirm the signed-in account under Claude Settings › Account in both windows.
2. **Connect independent usage monitoring for the second Claude account:** Click **Connect** on **Claude Desktop · Second account** (opens a brand-new, separate WebKit session), sign in to your second account on `claude.ai` via **Continue with email** (enter the verification code shown if the emailed link opens in Safari/Chrome), press **Check Sign-in**, keep **Claude Desktop · Second account** ticked, and press **Use for Selected Profiles**.
3. **Optional — share first Claude connection with Claude Code CLI:** Open the `⋯` menu on **Claude Code CLI · Main account** and click **Use `claude.ai` (Account A)** to show your first account's verified `claude.ai` dashboard limits there without extra polling.

## Known limitations

- **Claude Desktop multi-account isolation is Experimental:** Anthropic does not document `--user-data-dir` isolation for Claude Desktop, the Electron safe-storage Keychain entry is app-wide, and the `claude://` URL scheme is registered once per bundle.
- **Google OAuth in embedded web views:** Google blocks `Continue with Google` inside `WKWebView` (`disallowed_useragent`); email sign-in is required inside AgentSwoop's Connect windows.
- **Undocumented dashboard endpoints:** Cursor and `claude.ai` usage endpoints are undocumented internal web endpoints and remain marked **Experimental**; schema changes fail closed to `Unavailable`.
- **Antigravity Desktop vs CLI attribution:** `agy usage --json` reports CLI usage without an account identifier linking it to Antigravity Desktop, and Antigravity's core state in `~/.gemini` prevents separate profiles.
- **Local development signing:** Installed bundles use local ad hoc signing; Developer ID signing, notarization, and clean-machine distribution acceptance remain separate release gates.

## Final provider capability matrix (2.7.0)

| Capability | Codex | Claude Code CLI | Claude Desktop | Antigravity | Cursor |
| --- | --- | --- | --- | --- | --- |
| Detect installation | Verified | Verified | Verified | Verified | Verified |
| Open / New Session (always enabled) | Verified | Verified | Verified | Verified | Verified |
| Separate profiles | Verified | Supported (documented `CLAUDE_CONFIG_DIR`) | Experimental (`--user-data-dir` + `CLAUDE_CONFIG_DIR`) | Unsupported (shared `~/.gemini`) | Experimental (`--user-data-dir` + `--extensions-dir`) |
| Simultaneous instances | Verified | Supported | Experimental | Unsupported | Experimental |
| Usage monitoring | Verified live (`codex app-server`) | Implemented (`statusLine` + linked `claude.ai`) | Verified live (`claude.ai` web, Experimental) | Verified live (`agy` CLI, Experimental) | Verified live (`cursor.com` unified weekly & legacy, Experimental) |
| Multi-account usage | Verified (per-profile `CODEX_HOME`) | Implemented (per-account `claude.ai` connections) | Implemented (per-account `claude.ai` connections) | Unsupported (single default account) | Implemented (per-account `cursor.com` connections) |
| Independent authentication | Verified per profile | Supported (documented) | Experimental (not verified live; 2nd profile prepared) | Unsupported | Experimental (not verified live) |
| Close others | Supported (confirmed, verified ownership) | Unsupported | Unsupported | Unsupported | Unsupported |
