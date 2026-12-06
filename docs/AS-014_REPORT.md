# AS-014 Report — Stable Release 2.8.0

- **Baseline:** `main` at `0d07023`, installed AgentSwoop **2.7.2 (build 18)**
- **Final version:** AgentSwoop **2.8.0 (build 19)** (stable local release, Apple Silicon `arm64`, local ad hoc signature)
- **Commits on `main` (local only, not pushed):**
  - `38508cb` — `fix: reserve trailing scrollbar gutter in popover for overlay and always-visible styles`
  - `5d3e252` — `docs: record owner manual acceptance, privacy hygiene, and 2.8.0 release docs`
  - `80508bb` — `chore: version 2.8.0 (build 19)`
  - This commit — `docs: AS-014 report`

## Overall Verdict

**AgentSwoop 2.8.0 (build 19) is verified, built, and safely installed locally with 2.7.2 (build 18) preserved for rollback, the popover scrollbar overlap defect is fixed and regression-tested across both macOS scrollbar modes and Light/Dark appearances, owner-reported manual acceptance is recorded separately from automated verification, and the repository is audited and prepared for potential public distribution without pushing or publishing.**

## 1. Automated Verification vs Owner-Reported Manual Acceptance

| Verification Type | Scope & Outcome |
| --- | --- |
| **Owner-reported manual acceptance (not automated)** | Completed by the owner on their Mac against their live accounts: (1) two independent Claude Desktop accounts running simultaneously, (2) correct profile activation, (3) account-specific Claude Code behavior where supported by the subscription, (4) authentication persistence across restarts, and (5) independent usage monitoring. Recorded in `docs/CLAUDE_ISOLATION.md`, `docs/PROVIDERS.md`, `README.md`, `docs/RELEASE_NOTES_v2.8.0.md`, and `ClaudeDesktopProvider` capability notes while preserving **Experimental** status. |
| **Automated verification** | Full `./scripts/check.sh --require-xctest`, `./scripts/check-account-setup-ui.sh` (both `WhenScrolling` overlay and `Always` legacy scrollbar modes), `./scripts/check-usage-ui.sh`, full Git history & working-tree privacy/secret audit, and installed-bundle signature & `--diagnostics` checks. |

## 2. Popover Scrollbar Overlap Fix (AS-014 Addendum)

### Root cause

`MenuBarView` applied uniform `14 pt` horizontal padding to the outer popover `VStack`, placing `ScrollView(.vertical, showsIndicators: true)` with `0 pt` trailing content inset. On macOS, the vertical `NSScroller` (measured at `17 pt` wide on macOS 27 and `15 pt` on macOS 14–15) floats over the trailing edge of the scroll viewport in overlay ("Automatically / When scrolling") mode and crowds trailing controls in legacy ("Always") mode, overlapping `+` (Add Profile), `⋯` (profile menu), and per-profile Refresh buttons.

### Implemented native SwiftUI/AppKit fix

- **`Sources/AgentSwoop/MenuMetrics.swift`:**
  - Preserved `preferredWidth = 464 pt` and `minimumWidth = 372 pt`.
  - Added `popoverHorizontalPadding` (`14 pt`), `scrollViewTrailingMargin` (`2 pt`), `scrollbarClearance` (`4 pt`), dynamic `verticalScrollerWidth(for:)` via `NSScroller.scrollerWidth(for: .regular, scrollerStyle:)`, and pure `scrollContentTrailingMargin(scrollerStyle:scrollerWidth:isScrollable:)`.
- **`Sources/AgentSwoop/MenuBarView.swift`:**
  - Kept fixed header, notices, outer dividers, and footer at `14 pt` horizontal padding.
  - Placed `ScrollView` with `14 pt` leading padding and `2 pt` trailing margin (giving a `448 pt` scroll viewport inside the `464 pt` popover), and applied native `.contentMargins(.trailing, scrollTrailingMargin, for: .scrollContent)`.
  - Observed `NSScroller.preferredScrollerStyleDidChangeNotification` (and `onAppear` / `NSPopover.willShowNotification`) so switching System Settings › Appearance › Show scroll bars updates the margin dynamically.
  - Under both overlay (`WhenScrolling`) and legacy (`Always`) preferences on macOS 27 (`scrollerWidth = 17 pt`), the scroll document occupies the exact same `427 pt` width (`x = 14...441`), the vertical scrollbar sits in `x = 445...462`, leaving a clean `4 pt` minimum gutter (`8 pt` to row `⋯` / Refresh buttons) with zero overlap, zero horizontal scrolling, and identical cross-provider usage bar alignment.
- **Regression coverage (`Tests/UI/LayoutFixtureChecks.swift`, `scripts/check-account-setup-ui.sh`, `Tests/AgentSwoopCoreTests/UsageIndependenceTests.swift`):**
  - Added offscreen borderless `NSWindow` AppKit geometry assertions under both `-AppleShowScrollBars WhenScrolling` and `-AppleShowScrollBars Always`, verifying visible vertical scrollbar, absent horizontal scrollbar, zero horizontal overflow, `>= 4 pt` clearance from document edge and every `NSPopUpButton` (`⋯`) menu control, across 5-provider and 6-provider fixtures, `464 pt` and `372 pt` widths, and Light and Dark appearances.
  - Visually inspected representative Light and Dark renders for both overlay and always-visible scrollbar modes and the full 5-provider layout.

## 3. Security, Privacy, Reliability, and Git History Audit

### Working tree (`HEAD`) audit

- `scripts/audit-baseline.py` (working tree and staged): **263 candidates, 31 ignore checks, 0 findings**.
- Full pattern scan across all tracked files for private keys, OpenAI/Anthropic/GitHub/AWS/Slack keys, JWTs, bearer headers, URL credentials, cookie tokens, absolute personal paths, and personal email domains/usernames: **0 secret findings**.
- **Privacy findings identified and remediated in `HEAD`:**
  1. Removed a personal email example from a doc comment in `Sources/AgentSwoopCore/Usage/WebUsage.swift` and replaced it with a fictional `@example.com` example.
  2. Replaced personal-domain masked email examples across `Sources/AgentSwoopCore/Usage/WebUsage.swift`, `Sources/AgentSwoopCore/Usage/UsageModel.swift`, `Tests/AgentSwoopCoreTests/WebUsageTests.swift`, `Tests/UI/LayoutFixtureChecks.swift`, `Tests/UI/UsageRenderingChecks.swift`, `docs/USAGE_MONITORING.md`, and `docs/AS-011_REPORT.md`–`docs/AS-013_REPORT.md` with fictional `@example.com` examples or neutral `Account A` / `Account B` labels.
  3. Re-scan after remediation confirmed **0 personal username or personal email-domain hits** across the entire working tree.

### Full Git history audit (879 historical blobs across all commits; history NOT rewritten)

- **Real secrets / credentials / sensitive files:** **0 findings** across all 879 historical blobs (2 heuristic hits in `Tests/IsolationLab/test_isolation_lab.py` and `test_same_user_lab.py` were verified to be synthetic test fixture strings). **0 sensitive runtime filenames** (`auth.json`, `Cookies`, `credentials`, `.env`, `.keychain`, `profiles.json`, `connections.json`, `.har`) ever committed.
- **Historical privacy items noted for owner review before publication (not auto-rewritten):**
  1. Earlier revisions of `Sources/AgentSwoopCore/Usage/WebUsage.swift` (introduced in `0011e50`) contain the personal email doc-comment example removed from `HEAD` in `5d3e252`.
  2. Earlier revisions of `Tests/CodexSwoopCoreTests/OpeningSafetyTests.swift` (in `bb7b2be`, previously remediated in `d435313`) contain a local macOS user path in an old socket-length test.
  3. Earlier revisions of `docs/AS-011_REPORT.md`–`docs/AS-013_REPORT.md`, `docs/USAGE_MONITORING.md`, and test files contain masked personal-domain email labels (`c•••@…`, `p•••@…`) removed from `HEAD` in `5d3e252`.
  4. All 50+ historical commits carry the owner's personal commit author email address in Git commit metadata.

## 4. Monitoring Independence & Zero-Quota-Consumption Verification

Verified statically and via `UsageIndependenceTests` + `VersionIndependenceTests`:

- **Launch independence:** `Open` and `New Session` (`AgentWorkspace` Open section, `LaunchService`, providers, `ProcessInspector`) never reference `UsageSnapshot`, `UsageMonitor`, `UsageRefreshCoordinator`, or `WebUsage`; `OpenButton` is never disabled by any state.
- **Zero intentional inference consumption:**
  - Codex (`CodexUsageProtocol.swift`): pinned to `initialize`, `initialized`, `account/read` (`refreshToken: false`), and `account/rateLimits/read`; zero `thread/start`, `turn/start`, login/logout, or inference methods.
  - Claude `statusLine`: passive local cache read only; never starts Claude or makes API requests; `~/.claude/settings.json` is never modified without explicit plan-bound consent.
  - Antigravity (`AntigravityUsage.swift`): invokes only read-only `agy usage --json` (or `agy -p "/usage" --output-format json` when `--help` confirms slash commands), rejects any reply where `num_turns != 0` or tokens `!= 0`, and permanently blocks the binary if inference is ever detected.
  - Cursor & `claude.ai` web usage (`WebUsage.swift`, `WebUsageSession.swift`): read-only same-origin dashboard API calls inside isolated per-account `WKWebsiteDataStore(forIdentifier:)` containers with conservative cadence (10 min Cursor / 5 min Claude) and exponential backoff; zero inference endpoints, zero cookie/Keychain/app-state extraction.

## 5. Third-Party Attribution & Licensing Verification

- `LICENSE`: MIT License verified intact.
- `Package.swift` and `Sources/` imports: **zero external Swift package or third-party binary dependencies**; links exclusively to Apple system frameworks (`Foundation`, `AppKit`, `SwiftUI`, `Combine`, `WebKit`, `CryptoKit`, `ServiceManagement`, `ApplicationServices`, `UserNotifications`, `CoreFoundation`, `CoreGraphics`, `Darwin`).
- `THIRD_PARTY_NOTICES.md`: Preserves full MIT attribution and license text for `lmonitor` (Alex Kornev), documents the MIT-licensed references (`CursorMeter`, `CodexBar`, `cursorbar`, `usagenow`) consulted solely for Cursor dashboard field semantics (zero code copied), and includes third-party trademark disclaimers (OpenAI, Anthropic, Anysphere/Cursor, Google).

## 6. Updated Provider Capability Matrix (2.8.0)

| Capability | Codex | Claude Code CLI | Claude Desktop | Antigravity | Cursor |
| --- | --- | --- | --- | --- | --- |
| Detect installation | Verified | Verified | Verified | Verified | Verified |
| Open / New Session (always enabled) | Verified | Verified | Verified (activation also owner-accepted) | Verified | Verified |
| Separate profiles | Supported (Verified) | Supported (documented) | **Experimental** (`--user-data-dir` + `CLAUDE_CONFIG_DIR`; owner-accepted) | Unsupported (`~/.gemini`) | **Experimental** (`--user-data-dir` + `--extensions-dir`) |
| Default account adopted | n/a (CodexSwoop profiles) | n/a | n/a | Verified | Verified |
| Simultaneous instances | Supported (Verified) | Supported (Verified) | **Experimental** (verified live + owner-accepted for 2 accounts) | Unsupported | **Experimental** |
| Independent auth & persistence | **Experimental** (identity not verified technically) | Supported (`CLAUDE_CONFIG_DIR`) | **Experimental** (owner-reported manual acceptance across restarts; undocumented) | Unsupported | **Experimental** (not verified live) |
| Embedded Claude Code | n/a | n/a | **Experimental** (`CLAUDE_CONFIG_DIR` verified on process; owner-reported behavior where subscription supports it) | n/a | n/a |
| Usage monitoring | **Experimental** (`codex app-server`, verified live) | **Experimental** (`statusLine` + optional `claude.ai`) | **Experimental** (per-account `claude.ai`, Pro & Free, verified live + owner-accepted) | **Experimental** (`agy usage --json`, labelled **agy CLI**, verified live) | **Experimental** (`cursor.com` unified weekly & legacy, verified live) |
| Close Others & Open | Supported (confirmed, ownership-checked) | Unsupported | Unsupported | Unsupported | Unsupported |

## 7. Automated Verification Results

| Check / Suite | Result | Details |
| --- | --- | --- |
| `./scripts/check-account-setup-ui.sh` | **PASS** | 198 offscreen account-setup renders + 60 static layout renders + **16 AppKit scrollbar clearance assertions** (8 overlay `WhenScrolling` + 8 legacy `Always`, `scrollerWidth=17pt`, 464 pt & 372 pt, Light & Dark, 5-provider & 6-provider layouts) + representative PNG renders visually verified |
| `./scripts/check-usage-ui.sh` | **PASS** | 240 offscreen Usage renders (20 states, EN/RU/UZ-Latn, narrow & normal width, Light/Dark) |
| `./scripts/check.sh --require-xctest` | **PASS** | Lint, 680 localization keys (2,049 EN/RU/UZ-Latn forms), static Xcode project checks, baseline audit (0 findings), startup/isolation Python suites, `agentswoop-checks` CoreChecks, `CodexSwoopCoreTests` (107 tests, 0 failures) & `AgentSwoopCoreTests` (350 tests, 2 live opt-in probes skipped, 0 failures) in both SwiftPM and native Xcode, branding/icon checks, Debug/Release app bundles, universal Debug/Release, unsigned Xcode Archive, and local ad hoc signature verification |

## 8. Build, Installation, Rollback, and State Preservation

- **Installed application:** `/Applications/AgentSwoop.app` — **2.8.0 (build 19)**, `codesign --verify --deep --strict` passed, `--diagnostics` clean (all 5 providers detected), running cleanly as a menu bar accessory app launched with a clean environment.
- **Rollback preserved:** `~/Library/Application Support/AgentSwoop/Backups/app-2.7.2-build18/AgentSwoop.app` — **2.7.2 (build 18)**, `codesign --verify --deep --strict` passed.
- **Uninterrupted sessions:** Both running Claude Desktop instances and Antigravity remained untouched throughout; only `/Applications/AgentSwoop.app/Contents/MacOS/AgentSwoop` was gracefully restarted during swap.
- **Preservation check:**
  - All 3 authenticated web usage connections (`Usage/web/connections.json`, mode `0600`: Cursor + 2 independent Claude connections) and Claude `statusLine` setup (`Usage/claude/default/setup.json`) are intact.
  - All CodexSwoop profiles (`2`) and AgentSwoop registry files (`registry.json` and `registry.backup.json`) were preserved untouched by the 2.8.0 build/test/install process.
  - **Transparent note:** At `19:01:12` (before any AS-014 code edits, tests, or installation, while the owner was manually testing 2.7.2), `registry.json` was updated from 5 registry profiles to 4 (removing the `claude-code` default profile record; `registry.backup.json` retains the 5-profile snapshot from `19:01:12`), leaving 6 active profiles (`2` Codex + `4` registry). No files or data folders were deleted; if that removal was accidental (for example due to the scrollbar overlap in 2.7.2), the owner can restore it immediately via **Restore default account** under Claude Code CLI in the popover.

## 9. Known Limitations & Remaining Publication Requirements

### Known limitations

- Claude Desktop multi-account profiles, extra Cursor profiles, and all usage monitoring interfaces remain **Experimental** (undocumented vendor behavior or unverified isolation boundaries).
- macOS delivers `claude://` callbacks to one running `Claude.app` instance (use the built-in Sign-in Guide).
- Antigravity supports one account only and its CLI usage is not attributed to the Desktop app account.
- Local builds are Apple Silicon (`arm64`), macOS 14+, ad hoc signed, and unnotarized.

### Remaining publication requirements (owner decision; NOT performed in AS-014)

1. **Git history review:** Decide whether to rewrite/squash history before making the repository public (to remove historical personal email doc comments, old test user path, masked email hints in older reports, and personal Git commit author email metadata).
2. **Code signing & notarization:** Obtain an Apple Developer ID Application certificate, sign with hardened runtime + secure timestamp, notarize and staple the release app/DMG, and verify Gatekeeper acceptance on a clean Mac (per `docs/DISTRIBUTION.md`).
3. **Screenshots (optional):** Generate and approve sanitized AgentSwoop 2.8.0 Light/Dark screenshots (using fictional data via `./scripts/check-account-setup-ui.sh`) and register them in `scripts/audit-baseline.py` if desired for the public README.
4. **Private security disclosure channel:** Configure GitHub Private Vulnerability Reporting or a dedicated `SECURITY.md` contact before public distribution.
5. **Remote & GitHub release:** Configure remote, push `main`, adjust repository visibility, create the `v2.8.0` tag/GitHub release, and upload signed/notarized artifacts when ready.
