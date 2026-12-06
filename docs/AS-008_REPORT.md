# AS-008 report: final product polish, notifications and performance

Starting point: `main` at `872b16a` (AgentSwoop 2.4.0, build 12, five providers). Result: AgentSwoop **2.5.0
(build 13)**, commits `00e0af9`, `244fec6`, `b3c91ab`, `d8b0d7d`, `28449af` and the commit that adds this report.
Evidence labels: **live** (observed on this Mac), **static** (help text, documentation, code reading),
**simulated** (XCTest with fake clocks, fake notification centre, fixtures).

## Verdict

**Delivered, with two items that need the owner:**

- The menu bar indicator and the opt-in notifications are implemented and fully unit-tested with synthetic
  readings. **Real macOS banner delivery and the rendering of the indicator in the real menu bar were not
  verified**, because switching notifications on triggers a system permission prompt and the owner's consent was
  not given. Both are on the manual checklist below.
- The performance gains are real but modest; the numbers are given below without rounding in our favour.

## Menu bar indicator

`UsageAlerts.swift` (pure model) and `MenuBarIndicatorController` (renders the status item). Default **icon
only** (every existing install). Modes: low-usage marker, one chosen window's remaining %, lowest of the chosen
windows. Configured in Settings › Menu bar and notifications.

- Stale readings show as `~42%` in the secondary colour and are never coloured as a current warning. Missing,
  unavailable or reset-passed windows show `—`, never 0 % or 100 %. `*` marks "some chosen windows have no
  current reading". Antigravity's tooltip says the numbers come from the CLI and are not verified as the Desktop
  account's.
- It is rebuilt from the cached store: **no extra provider request**, never switches an account, never touches
  Open. The only timer is a 60 s re-check that exists only while an indicator is shown (a test pins that icon-only
  has none).

## Notifications

`UsageAlertEngine` (pure), `UsageAlertController` (preferences, permission, delivery queue) and `UsageNotifier`
(`UNUserNotificationCenter`, alert only, no sound).

- **Permission status:** not requested. The single call site of `requestAuthorization` is the explicit "Usage
  notifications" switch (`setNotificationsEnabled`), pinned by `UsageIndependenceTests`. On denial the switch
  returns to off, Settings explains, and a button opens the system notification settings. **No notification was
  enabled on this Mac.**
- Events: warning (30 %), critical (10 %), exhausted (0 %), confirmed recovery (only after a critical or
  exhausted window and only on a fresh, newer measurement). Thresholds and categories are configurable.
- No bursts: the first reading of each window after launch is a baseline; a notification needs a newer, fresh
  measurement and a worse level; 2-point hysteresis; events after a wake are held for 45 s and coalesced (at most
  two individual notifications plus one summary); stable identifier per window so a newer one replaces the older.
- Text names provider, profile and window, labels Antigravity as agy CLI, and contains no email, path or
  credential.
- **Delivery with the ad hoc signed bundle is unverified** (see checklist). No workaround is attempted if macOS
  declines to deliver for the development signature.

## UI polish (464 pt popover)

- **Refresh All** button in the title row (visible while usage monitoring is on). It uses the same coordinator
  path, so the shared subprocess limit, backoff and rate-limit holds apply; Cursor is not refreshed because it has
  no source.
- **Collapsible provider sections** (chevron, state persisted in `collapsedProviderSections`). A collapsed
  section shows a running dot if something runs, and Open / New Session stay reachable by expanding; collapsing
  never alters launch state (test-pinned).
- A window with no remaining value (reset passed) draws a flat line instead of an empty progress control: a
  demonstrated honesty defect.
- 192 usage renders and 198 setup renders plus 60 layout renders (EN/RU/UZ-Latn, light/dark, 464 pt and minimum
  width) passed.

## Claude usability review

No new defect was demonstrated. The existing code and tests already cover cache separation (default vs isolated,
Desktop vs CLI), statusLine chaining and reversal, consent, and the states not configured, awaiting data, stale and
experimental. The only change is the flat-line fix above. The owner's `~/.claude/settings.json` was neither read
for credentials nor changed (hash before and after: identical). Claude monitoring is **not set up on this Mac**, so
live Claude numbers remain unverified.

## Performance

Measured on this Mac (MacBookPro18,3, load average 6–10 from other work, so absolute CPU figures are noisy).

| Measure | 2.4.0 (before) | 2.5.0 (after) |
| --- | --- | --- |
| Idle CPU, 60 s, mean / peak | 0.12 % / 0.6 % | 0.00 % / 0.0 % (two runs) |
| Idle wakeups per 10 s | 8.0 | 0.0 |
| Threads | 5 | 3–4 |
| Open file descriptors | 68 | 41 |
| Child processes at idle | 0 | 0 |
| Resident memory | 45 MB (after 71 min uptime) | 67–68 MB (after 2–6 min uptime) |
| Full process-list walks when the popover opens | about 10, on the main thread | 1 per status pass |
| Ten process questions in one pass (micro-benchmark) | about 65 ms | about 30 ms |

Honest reading: idle CPU and wakeups were already tiny; the measurable gain is the removal of repeated process
walks when the popover opens or a refresh runs (shared table scoped to one pass, plus a cancelled-refresh guard
that avoids a duplicate scan). **Resident memory is higher in this snapshot**, but the two runs are not
comparable (a long-running process versus a fresh one, and 2.5.0 loads the notification framework); no leak was
demonstrated, and a like-for-like comparison would need the same uptime. Not changed: the shared one-at-a-time
subprocess limit, 60 s to 30 min backoff, rate-limit holds, the 8 s wake hold, no wake catch-up bursts, no extra
API requests, no new dependency. Burst coalescing in `UsageMonitor` publishes at most one view update per 150 ms.

## Side-effect review

- **Antigravity (`agy`):** every start writes a ~13 KB log file in `~/.gemini/antigravity-cli/log` (2,421 files,
  about 35 MB on this Mac). The roughly 5-minute cadence is reasonable; AgentSwoop now waits 10 minutes after two
  identical readings (still inside the 15-minute freshness window; a change or a wake restores the normal
  cadence). AgentSwoop never deletes the tool's files. Live: new log files appeared at launch.
- **Codex (`codex app-server`):** each read starts a short-lived `codex app-server` the application may use to
  refresh its own auth or state files. This is a limitation of the only interface Codex offers; AgentSwoop never
  reads those files and never writes them.
- **Cursor:** no supported source; **no workaround was added**.

## Obsolete code removed

`UsageCoordinator` (production-dead since 2.2.0) with its checks, `BlockedAccountUsageProvider`, the `usage`
property and `refreshUsage` of `ProfileManager`, `UsageViewState`, `UsageStatus.localizedTitle`, and 60 unused
localization keys (605 remain; `ObsoleteCodeTests` fails if a key is unreferenced). Kept as historical evidence
and rollback: the usage decoders and `AccountUsage` types, `OwnedAppServerAccountBoundary`, the closed
`UsageIntegrationPolicy` gates, the opening journal, migration and rollback code, security checks.

## Tests and times

| Tier | Result | Time |
| --- | --- | --- |
| Fast tier (`scripts/check-fast.sh`) | pass | about 42 s |
| Usage UI renders (`check-usage-ui.sh`) | 192 renders pass | 76 s |
| Setup UI renders (`check-account-setup-ui.sh`) | 198 + 60 renders pass | 540 s |
| **Full (`scripts/check.sh --require-xctest`), run once** | **pass, exit 0** | **638 s** |

Full run detail: lint and project consistency; 605 localization keys, 1,824 forms; 499 CoreChecks; 101 Python
tests; XCTest 315 `AgentSwoopCoreTests` (1 skipped, 0 failures) and 107 `CodexSwoopCoreTests` (0 failures);
native Xcode universal Debug, Release and Archive builds; ad hoc signature checks. `VersionIndependenceTests`
and `UsageIndependenceTests` were extended, not weakened.

## Live verification (installation of 2.5.0)

- Built bundle `build/release/AgentSwoop.app`: version 2.5.0 (13), `codesign --verify --deep --strict` passes.
  The installed binary is byte-identical to it.
- 2.4.0 backed up to `~/Library/Application Support/AgentSwoop/Backups/app-2.4.0-build12` (signature verified).
  Only AgentSwoop was quit (normal quit) and relaunched; `/Applications/CodexSwoop.app` untouched as rollback.
- Stored state: the SHA-256 of `registry.json`, Codex `profiles.json`, `environments.json`,
  `managed-environments.json` and `migration.json` are **identical** before and after; no migration re-ran
  (`--diagnostics`: "Migration from CodexSwoop: completed").
- `~/.claude/settings.json` hash unchanged.
- Six profiles: two Codex (CodexSwoop store) plus Claude Desktop, Claude Code, Antigravity and Cursor main
  profiles in the AgentSwoop registry; five providers detected as installed.
- Antigravity polling: new `agy` log files at relaunch.
- Owner's processes: of 99 processes recorded before the install, 98 are the same pid with the same start time.
  One Claude Desktop renderer helper process is gone. AgentSwoop never signals other applications, and
  Claude's helper processes start and exit on their own; I cannot prove its cause, but the Claude Desktop main
  process, its Claude Code process, Codex, Antigravity and Cursor are unchanged, and this session continued
  uninterrupted.
- **Not observed:** a Codex limits refresh from the new build in the minutes after launch (the processes seen
  were the ChatGPT application's own); the visual state of the popover and menu bar.

## Provider capability matrix

Verified = observed on this Mac with production code; Implemented = built and tested synthetically;
Experimental = works as documented but a premise is unproven; Unsupported = nothing is attempted.

| | Codex | Claude Code CLI | Claude Desktop | Antigravity | Cursor |
| --- | --- | --- | --- | --- | --- |
| Detect installation | Verified | Verified | Verified | Verified | Verified |
| Open / New Session (always enabled) | Verified | Verified | Verified | Verified | Verified |
| Separate profiles | Verified | Implemented | Experimental | Unsupported | Experimental |
| Usage numbers | Verified (2 profiles) | Implemented, optional setup, not verified live | Implemented, not verified live, experimental | Verified as CLI usage; Desktop account not verified | Unsupported (dashboard link) |
| Indicator and notifications | Implemented | Implemented | Implemented | Implemented, labelled CLI | n/a |

## Remaining limitations

- Real notification delivery with the ad hoc signed bundle and the live menu bar indicator are unverified.
- No live Claude usage numbers; whether Claude Desktop's Code tab reports them is unproven.
- Antigravity CLI and Desktop accounts are not proven to be the same; the label says so.
- Cursor has no usage source. Codex usage depends on `codex app-server`, which may touch the app's own state.
- Memory at 2.5.0 was higher than the 2.4.0 snapshot (not like-for-like; no leak shown).
- Ad hoc signed, not notarized; Gatekeeper may block the first launch on another Mac. Nothing was pushed or
  published.

## Manual acceptance checklist (about 5 minutes)

1. Menu bar shows the AgentSwoop icon alone (default). Settings › Menu bar and notifications › choose "Icon with
   one window's remaining %" and pick a window: a percent appears; set it back to icon only if unwanted.
2. Open the popover: Refresh All spins once and numbers update; collapse and expand a provider section, quit
   and reopen AgentSwoop: the state persists. Open and New Session still work in an expanded section.
3. Settings › turn **Usage notifications** on, allow in the macOS prompt, press **Send test notification**: a
   banner appears. If it does not, note it (ad hoc signature) and turn the switch off. Denying must leave the
   switch off with the guidance shown.
4. Check Claude, Codex and Antigravity rows still show their usual windows; the Antigravity row says agy CLI.
5. Roll back if needed: quit AgentSwoop, copy `Backups/app-2.4.0-build12/AgentSwoop.app` to `/Applications`.
