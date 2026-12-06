# AS-001 — Transform CodexSwoop into AgentSwoop: Verification Report

Date: 2026-12-04. Host: Apple Silicon, macOS 27, Xcode 27.1, Swift 6.4.
Installed applications during verification: Codex (ChatGPT.app) 26.1123.101703, Claude Desktop
18.35363.0, Claude Code CLI 2.1.318, CodexSwoop 1.0.0 (4).

## Automated verification

| Suite | Result |
| --- | --- |
| Lint, localization (447 keys × EN/RU/UZ-Latn), static project checks, repository secret audit (working tree and index) | PASS, 0 findings |
| Python tooling and isolation-lab tests | 101 PASS; release tooling 18 PASS |
| CoreChecks executable (`agentswoop-checks`) | 532 PASS, 0 failed |
| XCTest via SwiftPM: `CodexSwoopCoreTests` | 104 PASS (1.8 s) |
| XCTest via SwiftPM: `AgentSwoopCoreTests` (new) | 50 PASS (0.3 s); repeated 5×, no flakes |
| XCTest via native Xcode scheme (both targets) | PASS |
| Native Xcode universal (arm64 + x86_64) Debug/Release builds and Release archive, ad hoc signed | PASS (`BUILD SUCCEEDED`, `ARCHIVE SUCCEEDED`) |
| SwiftPM Debug and Release bundles, plist/Mach-O/icon checks, ad hoc signature | PASS |
| Offscreen UI renders (menu and Settings, EN/RU/UZ, light/dark) | 204 PASS |

The new tests cover: provider registration and capability declarations, capability honesty, the
profile registry (create/rename/remove, restart persistence, case-insensitive unique names,
invalid names and emoji, idempotent seeding, 34 concurrent creates from two registry instances,
corrupt and newer files never overwritten, symbolic-link root refused, path traversal), separate
storage per profile, process ownership rules for Codex/Claude Desktop/Claude Code (including PID
reuse and the Claude Desktop embedded CLI), the launch policy (always attempts, activation,
window-less instances, no duplicate launch, failure then retry, stale attempts, rapid-click
coalescing, preflight failure), Claude Desktop and CLI launch arguments and launcher scripts
(quoting, no traversal), migration (fresh install, adoption with verified backup, idempotency,
concurrent runs, failure rollback, symbolic-link legacy store refused, newer state refused,
restore with pre-restore backup, unsafe backup names), redaction and diagnostics without names.
All use temporary folders and mock process tables; none touch real profiles or credentials.

## Live verification on this Mac

| # | Scenario | Result | Evidence |
| --- | --- | --- | --- |
| 1 | Existing Codex profiles survive migration | **PASS** | Installed AgentSwoop migrated on first launch (version 1, CodexSwoop store adopted in place, 10 metadata files backed up, each byte-identical to its source). Before/after snapshot of the CodexSwoop store: identical SHA-256, size, mtime and mode of every metadata file and identical inodes of all environment folders. Both profiles are listed with their environment kinds. |
| 2 | Both existing Codex profiles open independently | **PASS** | Production Open path (`CodexProvider` + `LaunchService` + native actions) on each profile: each activated its own instance (standard → its PID, managed → its PID) in under 1 s. A disposable managed environment in `/private/tmp` was launched through the same path (`launched`, 0.4 s) and attributed to the right process. The menu button itself was verified by offscreen rendering only (see limitations). |
| 3 | Both Codex profiles run simultaneously | **PASS** | Both user profiles were running as separate instances throughout; a third disposable instance ran alongside them. |
| 4 | Closing one Codex profile does not affect another | **PASS (disposable instance)** | A disposable Codex instance was started, verified by owner and `--user-data-dir`, and terminated by its exact PID. Both user instances kept the same PIDs and start times. The user's own instances were deliberately not closed. |
| 5 | Repeated Open clicks remain functional | **PASS** | 6 concurrent and 3 sequential clicks per profile: every click activated the correct instance, no duplicate process. A click during startup reported "running without a window" instead of launching a duplicate. |
| 6 | Claude Desktop is detected | **PASS** | Detected `/Applications/Claude.app` 18.35363.0 by bundle identifier; the running default instance is attributed to the "Main account" profile. |
| 7 | Claude Code CLI is detected | **PASS** | Detected `~/.local/bin/claude` 2.1.318 (version from the install symlink, binary not executed). The Claude Code instance embedded in Claude Desktop (which runs this development session) is correctly not counted as a CLI session. |
| 8 | Two isolated Claude profiles can be configured | **PASS** | Created two isolated Claude Desktop and two isolated Claude Code test profiles in the real registry: separate 0700 folders named by identifier, launch plans with distinct `--user-data-dir` / `CLAUDE_CONFIG_DIR`. Removed afterwards (record removal kept the folders, as designed; the test folders were then deleted). |
| 9 | Each Claude profile uses its own configuration where supported | **PASS (Claude Code)** / **BLOCKED (Claude Desktop live launch)** | Claude Code: `claude auth status` in each test profile's folder wrote its state (`.claude.json`) inside that folder. Claude Desktop: launch arguments verified; a second Claude Desktop instance was not started (see blockers). |
| 10 | Claude authentication isolation verified where possible | **PARTIAL / BLOCKED** | Both new Claude Code profiles report `loggedIn: false` while the main account is signed in: credentials are not inherited. Signing in two different accounts needs a manual sign-in and was not performed; Claude Desktop sign-in isolation is unverified. Not marked PASS. |
| 11 | Profile configuration persists after restarting AgentSwoop | **PASS** | Quit and relaunched AgentSwoop: `registry.json` and `migration.json` byte-identical, migration not re-run (one backup), all profiles present. |
| 12 | Existing user data remains intact | **PASS** | CodexSwoop store identical (scenario 1); `CodexSwoop.app` binary unchanged and still running; Claude's default folders and `~/.claude` were never written by AgentSwoop or the tests (all CLI runs used test folders). |
| 13 | The current Claude Code session remains uninterrupted | **PASS** | This session ran continuously; no Claude process was quit, signalled, restarted or reconfigured; only read-only process inspection touched Claude. |

## Blockers and manual steps

- **Second Claude Desktop instance (scenarios 9/10):** not launched, because sign-in callbacks
  (`claude://`) and shared resources could reach the Claude window running this session. Manual
  procedure: [CLAUDE_ISOLATION.md](CLAUDE_ISOLATION.md#manual-verification-for-a-second-claude-desktop-account).
- **Two-account Claude Code sign-in (scenario 10):** add a Claude Code profile, choose
  **New Session**, run `/login` with the second account, then run `claude auth status --text` in
  both a default and the new session and compare the accounts.
- **Menu button clicks:** macOS did not expose the status-item popover to scripted
  accessibility presses (the same is true for CodexSwoop), so the buttons were verified by
  rendering and by exercising the code they call. Manual check: click the AgentSwoop icon, press
  **Open** on each Codex profile and confirm the window comes forward.
- **New Session in Terminal:** the launcher script and its environment were verified; opening an
  interactive Terminal window was not exercised live to avoid leaving an interactive session
  open.
