# AS-007 report: Antigravity and Cursor usage monitoring

Starting point: `main` at `a3114af` (AgentSwoop 2.3.0, build 11, five providers, 464 pt popover, all verified at
the start). Result: AgentSwoop **2.4.0 (build 12)**.
Evidence labels: **live** (observed on this Mac), **static** (help text, documentation), **simulated** (XCTest with
fake `agy` scripts, fixtures and a fake clock).

## Verdict

**Delivered.**

- **Antigravity:** real quota data (two shared groups, 5-hour and weekly windows) from the `agy` command-line
  tool, read through the existing coordinator, store and presentation. The numbers are labelled **agy CLI**,
  because no non-secret mechanism links the CLI's account to the Desktop app's account.
- **Cursor:** no supported source exists for personal usage, so the supported fallback ships. The row says
  "Usage: not available" and links to the dashboard. Nothing is requested or scheduled, and there is no refresh
  control. No import was built (reason below).
- **Not verified:** that the Antigravity CLI and Desktop app use the same account.

## Antigravity implementation

`Sources/AgentSwoopCore/Usage/AntigravityUsage.swift` (new), reusing `UsageProvider`, `UsageSnapshot`,
`UsageStore`, `UsageRefreshCoordinator`, `UsageAvailability` and `UsagePresentation`; no second scheduler.

| Requirement | Implementation |
| --- | --- |
| Stable entry point | `~/.local/bin/agy`, `/opt/homebrew/bin/agy`, `/usr/local/bin/agy`; regular, owner root/user, not group/other-writable. No `PATH` search, no versioned path. |
| Capability at run time, no versions | `agy --help` is parsed once per executable *file identity* (device, inode, size, mtime). `usage` in the subcommand list selects `agy usage --json`. Otherwise `agy -p "/usage" --output-format json` is used **only if the help documents print-mode slash commands**. Otherwise `unsupported`: no request, no prompt. |
| No inference | The reply must have `command.name == "usage"`, `num_turns == 0` and zero tokens. Any model turn or token marks the file `blocked` and stops all further requests for it. The only argument vectors are pinned by a test: `["usage","--json"]`, `["-p","/usage","--output-format","json"]`, `["--help"]`. |
| Defensive parsing | Unknown fields ignored; malformed groups, buckets and mixed arrays skipped; `remaining_fraction` outside 0...1 or non-numeric skipped (never clamped into a number); unparsable or epoch resets become "no reset"; duplicate ids made unique; the tab-separated `response` text is never parsed. |
| Groups and shared quotas | One named `QuotaLimit` per group; the group's model list is its tooltip. No per-model limit is invented. |
| Windows | `Nm/Nh/Nd/Nw`, `daily`, `weekly`, `monthly`; an unknown window keeps its id and no invented duration. |
| Plan and credits | Only if explicitly returned (`plan`/`tier`, `credits`); the current reply has neither, so none is shown. |
| Bounds, environment, cleanup | 20 s, 256 KiB. Environment built from nothing (`HOME`, minimal `PATH`, `LANG`, proxy/CA variables; no API keys). stdin closed, stderr discarded. Cancellation honoured. Only the child this call created and its verified descendants are signalled (pid + start time re-verified; SIGTERM, then SIGKILL). |
| No login, no settings changes | The code contains no login, logout, update, install, prompt or `--version` argument (test-pinned). |
| Cross-profile prevention | `UsageTarget.antigravity(for:)` returns a target only for the adopted default (system) Antigravity profile. A hand-edited isolated profile gets nothing. |

An untouched window (100 % remaining) gets **no reset countdown**. The tool reports a reset that moves with the
clock for such windows (the Gemini weekly reset differed by hours between runs; the Claude/GPT 5 h reset is the
epoch). Showing it would be an invented countdown.

### Finding: the CLI changed on the day of the task

The `agy` binary was updated at 11:25 that day. In AS-006 `agy usage --json` exited 2; it now works and `usage`
is listed as a subcommand, next to the still-working `-p "/usage"` form. This is the version-independence case in
practice. AgentSwoop reads the capability from the tool's own help text and prefers the subcommand, because an
unknown subcommand is an argument error and can never be mistaken for a model prompt.

## Actual Antigravity quota values observed (live, 2026-12-06 ~12:35, production provider, two consecutive reads)

| Group (models share these limits) | 5 h | Weekly |
| --- | --- | --- |
| Gemini Models (Gemini 4 Neon/Carbon/Hydrogen, Orchestrators) | 100 % remaining, no active window | 100 % remaining, no active window |
| Claude and GPT models (Claude Opus 5.5, Sonnet 5.5) | 100 % remaining, no active window | **33.9 % remaining**, resets 2026-12-09 06:59 UTC |

Plan and credits: not returned. Each read took about 3.5 s. Both reads gave the same values.

## Account attribution status

**CLI usage, Desktop account not verified.** The reply has no account identifier. `agy conversations`, `models`,
`remote-control status` and `mcp list` expose none either. Comparing the two applications' accounts would require
reading their credential state, which AgentSwoop never does. Therefore:

- the row shows "agy CLI" next to the freshness, and the tooltip says the numbers are not verified as the app's;
- diagnostics print `attribution=antigravityCLI-desktopAccountNotVerified`;
- the capability is declared **experimental**;
- numbers are never attached to another profile.

## Cursor

Re-checked: `cursor --help` has no usage command; `cursor-agent` offers `status|whoami`, `about`, `models`, `team`,
`login`, `logout` and none reports quota (account commands were not run). The dashboard has a personal CSV export
of usage events (confirmed by forum posts and a staff reply only; official docs cover team analytics). It lists
events with an "Included" cost, with **no limit, remaining percentage or reset time**, and its endpoint and
columns have changed without notice. An import could not produce a quota meter, so none was built. Not
attempted: `state.vscdb`, cookies, Keychain, private dashboard endpoints and team Admin APIs.

Shipped fallback: `CursorUsageFallback.dashboardURL` (`https://cursor.com/dashboard`, no query, test-pinned); a
row line "Usage: not available" plus **Open dashboard**; Settings explains why; `usageMetadata` is declared
**unsupported**; Cursor never appears in the coordinator or the usage store. Cursor Open and profile management
are untouched.

## Background refresh behavior

| Rule | Value |
| --- | --- |
| Antigravity interval | 5 minutes after the previous read **ended** |
| Concurrency | one subprocess at a time across Codex **and** Antigravity (shared slot); never two refreshes for one profile |
| Backoff | 60 s doubling to 30 min; the base interval wins when longer; success resets |
| Rate limit | the server's delay is honoured, also for manual refresh |
| Manual refresh | per profile, 5 s cooldown |
| Sleep/wake | no catch-up burst; one staggered refresh per profile after an 8 s hold |
| Startup | subprocess profiles staggered by 3 s |
| Unavailable tool | no request; re-checked every 10 minutes. A file probed as unsupported or blocked starts no process |
| Switches | new "Antigravity profile" switch in Settings; master switch off means no process; Codex and Claude are independent |
| Cursor | nothing scheduled |

## UI

- Antigravity shows both groups inline (group title, then the 5 h and weekly windows in the aligned columns).
  Freshness, "agy CLI" and the refresh button sit on the first group's title line, so there is no extra line.
  A third or later group goes under the existing "Additional limits (n)" disclosure.
- The 464 pt width is preserved; five providers fit the scroll area (60 synthetic renders: EN/RU/UZ-Latn, light
  and dark, 464 pt and minimum width).
- Stale numbers stay orange and keep the "agy CLI" label. No unsupported value is shown as 0 or 100 %.
- 14 new strings in EN/RU/UZ-Latn (622 keys). The two "not monitored" strings are removed.

## Tests

| Run | Result | Time |
| --- | --- | --- |
| Antigravity decoder, presentation, fake-`agy` process, scheduling and independence suites | 0 failures | about 12 s |
| `scripts/check.sh --require-xctest` (lint, localization 622 keys, project consistency, security scans, native XCTest, Debug/Release/Archive, signature) | PASS | 9 min 43 s |
| XCTest total | 254 run, 1 skipped (existing opt-in live probe), 0 failures | 29.6 s |
| Offscreen usage renders (`check-usage-ui.sh`) | 192 renders PASS | 1 min 20 s |
| Offscreen account-setup renders (`check-account-setup-ui.sh`, first run) | 198 PASS; the layout step failed to compile on a stale fixture field, fixed | 8 min 51 s |
| Layout fixtures re-run after the fix | 60 renders PASS | about 1 min |

New coverage: parsing (observed reply, multiple groups, shared quotas, unknown windows, missing/malformed/invalid
fields, invalid resets, no-inference guard, plan/credits only when explicit), capability probe (subcommand,
documented slash form, unsupported, refused command, updated file re-probed), subprocess timeout and
cancellation with descendant cleanup, oversized output, sanitized environment, missing executable, scheduling
(5 min interval, shared slot, backoff, rate limit, cooldown, switches, wake, unavailable tool, stale data, no
cross-profile numbers), source attribution and diagnostics, Cursor dashboard URL and absent target, launch-path
independence, localization. `VersionIndependenceTests` and `UsageIndependenceTests` were extended, not weakened.
The AS-006 assertion "usage is not available" was updated to the new capabilities.

Process note: `check-account-setup-ui.sh` was run in full once before the full release check; a layout fixture
field rename was missed, which cost one rerun of the layout step.

## Live verification

| Check | Result | Evidence |
| --- | --- | --- |
| Production provider against the real `agy` (sanitized env), two reads | groups and windows as in the table above; no process left behind | live |
| `agy` side effects | the tool refreshed its own log, cache and summary files in `~/.gemini/antigravity-cli` on each start; `~/.gemini/config/config.json` unchanged | live |
| Installed 2.4.0 polls `agy` by itself | `agy` was started automatically ~15 s after launch (CLI log updated); a second automatic `agy usage --json` child of the installed AgentSwoop process was observed at the 5-minute mark (13:03 then 13:08) | live |
| Cursor | no usage source; CLI help re-read | live (read-only) |
| Clicking the rows in the real popover | **not driven**: AgentSwoop is not indexed for computer-use access. Rows were verified through production-component renders | simulated |

## Build and installation

2.4.0 (build 12), signature verified. Rollback copy of 2.3.0 (build 11):
`~/Library/Application Support/AgentSwoop/Backups/app-2.3.0-build11` (2.2.1 is also kept). Only AgentSwoop was
quit (normal quit event), replaced and relaunched. Nothing was pushed or published.

## Preservation

- The registry is unchanged after the install: Claude Desktop, Claude Code CLI, Antigravity and Cursor "Main
  account" profiles; `adoptedDefaults` intact; no duplicates.
- The Codex store (separate file set) is byte-identical (hashes before and after).
- All 15 Claude, ChatGPT/Codex, CodexSwoop, Antigravity and Cursor processes sampled before the install have identical pid and start time afterwards.
- No usage preference existed before; the new switch defaults on, the others are unchanged.
- This Claude Code session was never interrupted. Nothing owned by the owner was quit, restarted, signed out or
  reconfigured.
- Codex and Claude monitoring code paths are unchanged apart from shared types; their suites pass. Codex live
  numbers through the installed app were not re-read because the popover was not driven.

## Remaining limitations

1. CLI and Desktop account equality is unverifiable without credentials; numbers are labelled CLI usage.
2. Cursor has no supported usage source; the dashboard is the only path.
3. The installed popover was not clicked through; the app was verified by its observable behavior (it polls `agy`)
   and by production-component renders.
4. Each `agy` start writes the tool's own log and cache files every five minutes.
5. Windows with nothing consumed show no reset by design.
6. Reserved for AS-008: notifications, menu bar indicators, new providers, VPN monitoring.
