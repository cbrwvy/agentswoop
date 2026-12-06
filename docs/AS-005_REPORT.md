# AS-005 report: compact UI and Claude readiness (AgentSwoop 2.2.1)

**Verdict: DONE for the UI work, PARTIAL for Claude.** The popover is wider and more compact, verified by
offscreen renders (EN/RU/UZ, light/dark, six-provider fixtures). Claude Desktop independent authentication
and live Claude usage numbers remain unverified; nothing in the product claims otherwise.

| | |
| --- | --- |
| Start commit | `2238aa7` (2.2.0 build 9) |
| Final commit | the commit that adds this report (`git log -1`) |
| Version | 2.2.1 (build 10) |
| Popover width | 320 pt before, **464 pt** now (+45 %); clamped to screen width - 24 pt, never below 372 pt |

## UI changes

- One scroll area for Codex and all provider sections; it shrinks to its content and scrolls above
  min(560 pt, screen height - 230 pt). The old fixed 280/300 pt caps and height estimates are removed.
  The popover content size is also clamped to the screen's visible frame when shown.
- One row component (`ProfileRowChrome`) for every provider: icon, name and subtitle, plan column, running
  dot (the spinner for an attempt in flight uses the Open button's own slot), Open (112 pt, always enabled),
  menu. "Not running" is no longer repeated per row; the dot is the indicator.
- Provider header: icon, name, profile count, orange "Not installed" tag only when needed, Add. Versions are
  tooltips and stay in Settings > Applications (informational only).
- Usage: fixed columns window / bar (100 pt) / "72%" / "2h 13m" for every profile; compact freshness and refresh
  at the end of the first line; credits and "Additional limits (n)" only when present. Full wording moved to
  tooltips and accessibility labels. States without numbers are one short line ("Usage: not set up",
  "Unavailable - timed out", ...) with the full sentence as tooltip; a Claude profile that is not set up gets
  a direct **Set Up** link into the existing plan-and-consent dialog.
- Legacy CodexSwoop notice: one tinted line "CodexSwoop is also running" + "Quit It...". Quitting still needs
  explicit confirmation and verified identity; nothing is quit or deleted automatically.

## Claude readiness

Reviewed against AS-001..AS-004: profile creation, default profile handling, isolated launch arguments
(`-n`, `CLAUDE_CONFIG_DIR`, `--user-data-dir`), account notes, process attribution, repeated Open,
statusLine chaining, per-profile caches, shared default folder, standalone versus embedded Claude Code.
Existing tests cover these and pass. Defects found and fixed:

1. The shared `~/.claude` (default Claude Desktop and default Claude Code use the same folder and one
   `statusLine`) was not mentioned in the setup and removal dialogs. Both now say the change applies to both.
2. The profile menu chose Set Up / Remove from the last usage snapshot, so with monitoring switched off it
   offered Set Up for a profile that was already set up. It now reads AgentSwoop's own setup record
   (`StatusLineSetupService.isSetUp`, read-only).
3. Setup is reachable directly from the profile row, not only the menu.

Not changed: the owner's `~/.claude/settings.json` was never touched; setup was never applied to a real profile.

## Verification

| Check | Result |
| --- | --- |
| `scripts/check.sh --require-xctest` (lint, localization 602 keys, project, audits, CoreChecks, 194 XCTest, debug/release/universal/archive, icons, signatures) | PASS, 7 min 32 s (the first attempt failed in 0.5 s: the new source file was not yet registered in the Xcode project) |
| Focused XCTest (UsagePresentation, StatusLineSetup, UsageIndependence, VersionIndependence) | PASS, 38 tests, 29 s |
| `check-account-setup-ui.sh`: 198 account-setup renders + 36 six-provider fixture renders | PASS, 5 min 41 s |
| `check-usage-ui.sh`: 192 usage renders (16 states, EN/RU/UZ, 2 widths, light/dark) | PASS, 1 min 9 s |

Version-independence and usage-independence tests are unchanged and pass (the Open button tests still scan
the same source regions). Renders: before `build/as005/before/`, after `build/as005/after/` (git-ignored;
regenerate with `scripts/check-account-setup-ui.sh`, output in `build/account-setup-ui/` and `.../layout/`).
The live AppKit anchor check (`--with-menu-bar`) was not run; the installed popover was not opened visually.

## Install

Release bundle built by `check.sh` (arm64, ad hoc signature valid), installed at `/Applications/AgentSwoop.app`.
Rollback copy: `~/Library/Application Support/AgentSwoop/Backups/app-2.2.0-build9/`. Only AgentSwoop was quit
(normal Quit event) and relaunched. Claude Desktop, Claude Code runtimes, both ChatGPT/Codex processes and
CodexSwoop had identical PIDs and start times before and after. `registry.json` and the Codex profile store
had identical hashes before and after (2 Claude profiles, 2 Codex profiles).

## Remaining blockers

- No live Claude usage number has been observed for any profile; Desktop-embedded statusLine invocation is
  unverified (static evidence only). Independent Claude Desktop authentication per profile is unverified.
- At the minimum width (372 pt, only on screens narrower than 396 pt) the compact freshness text is squeezed.

## Manual verification

1. Click the AgentSwoop menu bar icon: width about 464 pt, aligned columns, versions only in tooltips.
2. Hover a provider icon/name: installed version tooltip. Settings > Applications: versions listed.
3. On a Claude profile showing "Usage: not set up", click **Set Up**: review the plan, Cancel changes nothing.
4. Only if you choose to: apply, run Claude Code once with that profile, watch the row leave "waiting".
5. With CodexSwoop running: the one-line notice; "Quit It..." asks for confirmation.
6. Rollback: quit AgentSwoop, replace `/Applications/AgentSwoop.app` with the backup copy above.
