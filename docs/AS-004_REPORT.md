# AS-004 report: per-profile AI usage monitoring (AgentSwoop 2.2.0)

**Verdict: PARTIAL.** Codex usage works per profile and was verified live on both configured
profiles. Claude usage is implemented, tested with simulated input and safe to enable, but no live
Claude number was observed, and statusLine invocation inside Claude Desktop's Code tab is not
verified. Nothing in the product claims otherwise.

| | |
| --- | --- |
| Start commit | `59e23df` (2.1.2 build 8) |
| Final commit | the commit that adds this report (`git log -1`); code is complete at `237bec1` |
| Reference project | [mrxzotic/lmonitor](https://github.com/mrxzotic/lmonitor) at `c6dd9ac91e506f5f7572ed26deb4aeffb32246c9`, MIT |
| Version | 2.2.0 (build 9) |

## Reuse and license

No lmonitor source file was copied; the repository was read from a temporary clone outside this
repository and nothing was built or run (install scripts untouched). Interface facts and ideas were
taken (the `account/rateLimits/read` method, the statusLine `rate_limits` fields, chaining an existing
statusLine, cadence, a minimal child environment). Attribution and the full MIT text are in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md). The comparison and the evaluation of Antigravity,
DeepSeek, menu bar indicators, availability detection, manual refresh shortcut, wake refresh,
VPN/egress, login at startup and Homebrew are in [LMONITOR_REVIEW.md](LMONITOR_REVIEW.md); none of the
unadopted features was implemented.

## Architecture

Details in [USAGE_MONITORING.md](USAGE_MONITORING.md). Summary: a provider-neutral snapshot model
(`Sources/AgentSwoopCore/Usage/`) with one snapshot per provider and profile, a variable number of
windows, optional model limits and optional balance; a Codex provider over `codex app-server`; a
Claude provider over a per-profile statusLine cache; a consent-based, reversible statusLine setup;
a fake-clock-testable refresh coordinator; and a single presentation layer shared by the rows and
diagnostics. The old `UsageCoordinator` / `BlockedAccountUsageProvider` were audited and left
unused (not re-enabled, not deleted; see [DECISIONS.md](DECISIONS.md)).

## Verification status

### Verified live (2026-12-06)

- **Codex, both profiles**, through the production provider and executable resolver (an opt-in test,
  `LiveCodexUsageProbe`, enabled with `AGENTSWOOP_LIVE_USAGE_PROBE=1`; it prints only states and
  percentages): two distinct accounts, strict attribution accepted, no cross-profile fallback.
  Profile 1: plus plan, a 300-minute window (about 7-8 % used) and a 10080-minute window (48 %), credits present.
  Profile 2: free plan, one 43200-minute window (10 % used). Each read took about 2-4 s and left no
  child process behind.
- **Install**: the 2.2.0 release bundle was verified (`codesign --verify --deep --strict`, arm64,
  version 2.2.0/9), the 2.1.2 build was copied to
  `~/Library/Application Support/AgentSwoop/Backups/app-2.1.2-build8/AgentSwoop.app` as a rollback
  (signature verified), only AgentSwoop was quit (a normal Quit request) and relaunched. Claude
  Desktop, both ChatGPT/Codex instances and the Claude Code runtime processes had identical PIDs and
  start times before and after. After launch AgentSwoop started its own `codex app-server` children
  (one per Codex profile, staggered) and they were gone within seconds; the owner's own
  `app-server` processes were never signaled.
- The resolver finding: the bundled Codex CLI is owned by a different local account than the current
  user, so the bundle-origin candidate accepts a foreign owner (never group/other-writable); command-path
  candidates still require root or the current user.

### Simulated (deterministic tests)

192 XCTest cases (1 skipped: the live probe) pass in the `AgentSwoopCoreTests` bundle; the full
`scripts/check.sh --require-xctest` (lint, localization, project, baseline audit, CoreChecks, XCTest,
debug/release/universal/archive builds, icons, signatures) passed in 8 min 38 s.

- Codex failure modes with a fake `codex` script: signed out, API-key login, wrong or missing home
  evidence, no account evidence, two profiles on one account, hang, EOF, oversized frame, stray child
  processes, inherited `CODEX_HOME`/API key. The protocol method set is pinned.
- Claude: the real helper script run in `/bin/sh` with synthetic input (concurrency,
  older-never-replaces-newer, wrong config folder, wrong session class, malformed input); setup with
  chaining, consent bound to the plan, stale plans, rollback that keeps later edits, symbolic links,
  invalid JSON, duplicate keys, byte-for-byte preservation. Real settings were never touched.
- Coordinator with a fake clock: intervals, backoff, rate-limit pause, manual cooldown, wake hold and
  stagger, cancellation of reads that straddled sleep, watchdog, bounded concurrency, switches.
- Presentation: thresholds, expired reset never shown as 100 %, freshness, countdowns, redaction.
- Independence: `UsageIndependenceTests` scans the sources so Open/New Session never read usage;
  `VersionIndependenceTests` is unchanged and passes.
- UI: `scripts/check-usage-ui.sh` (192 offscreen renders, EN/RU/UZ) and
  `scripts/check-account-setup-ui.sh` (198 renders) passed earlier in this task.

### Documented, not observed

- The statusLine `rate_limits` fields (`five_hour`, `seven_day`, `used_percentage`, `resets_at`) are
  documented in the installed Claude Code runtime's own statusLine help text.
- The Claude Desktop settings schema includes `statusLine` (with `padding` and `refreshInterval`).
  `refreshInterval` is a possible future improvement and is not set.

### Unverified

- Any live Claude usage number for any profile: it needs a signed-in session that reports usage, and
  no inference was run to produce one.
- Whether Claude Desktop's embedded Code tab runs the `statusLine` command (static evidence only:
  the embedded runtime contains the statusLine runner tied to settings and workspace trust). The
  Desktop capability stays **experimental** and the row says "Waiting for Claude Code to report usage"
  until data arrives. Desktop support is not inferred from CLI behaviour.
- The 2.2.0 menu was not opened visually on the installed copy in this session. The UI is verified by
  offscreen renders and by the installed app running and reading both Codex profiles.
- Previous Claude multi-account acceptance scenarios are not marked passed; no new evidence for them
  was produced.

## Refresh behaviour

Codex every 5 minutes after the previous read ended; Claude cache every 45 s (a local file); one
Codex process at a time; startup stagger 3 s; failure backoff 60 s doubling to 30 min; rate-limit
delay honoured (also for manual refresh); 5 s manual cooldown per profile; wake hold 8 s then
per-profile stagger, no catch-up burst; 40 s watchdog; switches in Settings (monitoring, Codex,
Claude). Countdowns and ages are recomputed from the clock every 30 s without network access. Claude
Refresh only re-reads the cache, and the tooltip says so.

## UI changes

Usage appears inside the existing profile rows (remaining %, window, bar, reset countdown, plan,
freshness, runtime status, per-profile refresh, Open unchanged and always enabled). Thresholds are
shared (10 % or less critical, 30 % or less warning). Settings gained a "Usage monitoring" section
(switches, Refresh All Now, per-profile status, Copy Usage Diagnostics). The profile menu gained Set
Up / Remove Usage Monitoring for Claude profiles. Every string is in EN, RU and UZ-Latn (576 catalog
keys). No automatic account switching or reordering.

## Build and install

Release bundle `build/release/AgentSwoop.app` built by `scripts/check.sh` from the committed inputs,
arm64, ad hoc signature valid. Installed at `/Applications/AgentSwoop.app` (version 2.2.0, build 9);
rollback copy as above. No push, no remote, no publication, no Developer ID or notarization (unchanged
limitation).

## Blockers and manual steps

1. To get Claude numbers: use Set Up Usage Monitoring on a Claude Code profile, review the plan and
   confirm, then run Claude Code once with that profile. Observe whether the row fills in.
2. To settle Desktop: do the same for a Claude Desktop profile and use its Code tab; report whether the
   row leaves "Waiting". If it does not, set `statusLine.refreshInterval` manually or treat Desktop as
   unsupported.
3. Open the menu on the installed 2.2.0 build and glance at both Codex rows.
4. Rollback if needed: quit AgentSwoop and replace `/Applications/AgentSwoop.app` with the copy in
   `~/Library/Application Support/AgentSwoop/Backups/app-2.1.2-build8/`.

## Future features (not implemented)

Menu bar worst-profile indicator (opt-in), a keyboard shortcut for refresh, Antigravity once a
documented per-account contract exists, Homebrew distribution. DeepSeek balance and VPN/egress probes
are not planned (credential and external-network constraints).
