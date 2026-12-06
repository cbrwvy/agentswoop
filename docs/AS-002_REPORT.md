# AS-002 — Runtime Reliability and Claude Multi-Account Verification: Report

Date: 2026-12-05. Host: Apple Silicon, macOS 27, Xcode 27.1, Swift 6.4.
Installed during verification: Codex (ChatGPT.app) 26.1123.101703 (33106), Claude Desktop
18.35363.0, Claude Code CLI 2.1.318 (embedded copy in Claude Desktop 2.1.335), CodexSwoop 1.0.0 (4),
AgentSwoop 2.0.0 (5) → 2.1.0 (6).

Legend: **Implemented** = code exists and is unit-tested; **Verified** = observed on this Mac;
**Static** = concluded from reading application code or documentation, not observed at runtime.

## Baseline (verified, not taken from the AS-001 report)

- `main` at `b27a5a1`, clean working tree; `/Applications/AgentSwoop.app` 2.0.0 (5) running;
  `CodexSwoop.app` 1.0.0 (4) running; Claude Desktop (this session's host) running.
- Migration state v1 (one backup), registry with the two seeded Claude "Main account" profiles,
  two Codex profiles in the adopted CodexSwoop store.
- **Correction to AS-001:** AS-001 stated that the old Close Others & Open path still enforced
  the reviewed Codex build. It does not: the coordinator uses an "unchecked" build fingerprint and
  the app reports Codex as verified whenever it is installed. No production path compared the
  Codex version. AS-002 adds an explicit, non-blocking comparison.

## Implemented changes

| Area | Change | Status |
| --- | --- | --- |
| Codex compatibility | `CodexCompatibility` compares the installed Codex with the reviewed build: reviewed / newer / older / unknown. Open is never blocked; a dismissible note appears once per build; Settings › Codex › Version check shows the result; an unrecognised version disables only Close Others & Open (the path that quits processes). Evaluated afresh on every refresh and Open. | Implemented, unit-tested; live: installed 26.1123.101703 (33106) → "newer", Open works |
| Codex ownership after updates | Owners = any main executable in the installed bundle's `Contents/MacOS`; managed profiles also match a same-named main executable elsewhere (bundle replaced by an update) because their `--user-data-dir` is unique. Activation only. | Implemented, unit-tested; live attribution of both profiles unchanged |
| Claude Desktop launching | Isolated profiles also match a relocated main executable; `-n` documented as required; `otherInstances` explains an undelivered launch ("its own window did not appear; macOS may have shown another Claude window"). Cross-profile activation is impossible by construction and tested both ways. | Implemented, unit-tested; live: default profile attributed to the running Claude (no new instance started) |
| Embedded Claude Code | New capability `embeddedCodeConfiguration`, reported separately from storage isolation: Experimental for Claude Desktop with "not verified" note. | Implemented; evidence static + runtime observation of the default instance |
| Sign-in guidance | Localized guide (EN/RU/UZ) shown once per isolated Claude Desktop profile before its first Open; reopen from ⋯ › Sign-in Guide… and Settings › Applications › Claude Desktop. Replaces the 2.0 one-time alert. | Implemented; rendered and catalog-tested |
| Account notes | Optional user-typed label per profile (Edit Profile…), shown under the name; never verified, never in diagnostics. Experimental profiles carry an orange flask marker that stays visible when the line is truncated. | Implemented, persistence tested |
| Claude Code CLI | Launcher re-checks the executable (exit 127 with a clear message); export happens after login-shell startup files; Show Running Session brings the hosting terminal app forward (session attributed by `CLAUDE_CONFIG_DIR` only); shell configuration audit (names only) in Settings, menu warning and diagnostics. | Implemented, unit-tested, launcher verified live |
| Legacy CodexSwoop | Detection by exact executable of an installed `CodexSwoop.app` with its bundle identifier; one-line notice with **Quit It…**; confirmation; re-verification of PID, start time, executable, on-disk and reported bundle identifier; normal Quit request only. Never automatic, never deletes. | Implemented, unit-tested; live detection verified; quit **not** exercised (requires your confirmation by design) |
| Duplicate AgentSwoop | A newer production instance posts a reopen notification and exits before reading storage; ties broken by PID; test-storage instances exempt. | Implemented, unit-tested, verified live |
| Menu layout | Provider sections scroll together above 300 pt, so many profiles or notices cannot push the menu off a small screen; notices shortened to one line with details in tooltips and Settings. | Implemented; found by the new render (801 pt before the fix) |
| Path containment fix | `StorageLayout.contains` was file-system dependent (`standardizedFileURL` turns an existing `/private/tmp/…` into `/tmp/…`), so a second Open of a profile under a `/private/tmp` root was refused once its folder existed. Now purely lexical. Production roots under `~/Library` were not affected. | Fixed, regression test |
| Version | 2.1.0 (6); no migration step added; registry format backward compatible (optional `accountNote`). | Verified |

Deliberately not done: no new providers; no automatic second Claude Desktop instance; no
callback redirection, token interception, cookie or credential access; no change to Claude.app;
the legacy manager is never quit without your confirmation.

## Automated verification

All runs on this Mac, 2026-12-05.

| Suite | Result | Time |
| --- | --- | --- |
| Full workflow `scripts/check.sh` (lint, localization, project, audit, Python, core checks, SwiftPM tests, bundles, native Xcode test/build/archive) | EXIT 0 | 13 min 52 s |
| Localization | 488 keys, 1469 forms, EN/RU/UZ-Latn complete; 398 literal references | — |
| Repository secret audit (working tree and index) | 0 findings | — |
| Python tooling and isolation lab | 101 OK | 3.8 s |
| Core checks (`agentswoop-checks`) | 532 passed, 0 failed | — |
| XCTest `CodexSwoopCoreTests` (SwiftPM and native Xcode) | 104 passed | 1.3–1.5 s |
| XCTest `AgentSwoopCoreTests` (SwiftPM and native Xcode) | **83 passed** (50 from AS-001 + 33 new) | 0.4–1.0 s |
| Native Xcode | TEST SUCCEEDED; universal Debug and Release BUILD SUCCEEDED; ARCHIVE SUCCEEDED | (within full workflow) |
| Offscreen UI renders (`check-account-setup-ui.sh`) | 210 passed (204 + new "provider-profiles" in EN/RU/UZ × light/dark) | 5 min 14 s |
| Release bundle (`build-app.sh release`) | Built, plist/Mach-O/icon checks PASS, `codesign --verify --deep --strict` valid, ad hoc, arm64 | 3 min 2 s |
| Post-change recheck (SwiftPM tests + native Xcode) | Pass: SwiftPM 104 + 83 tests, 0 failures (21.5 s); native Xcode TEST SUCCEEDED, Debug and Release universal BUILD SUCCEEDED, ARCHIVE SUCCEEDED (8 min 59 s) | — |

New tests (`Tests/AgentSwoopCoreTests/ReliabilityTests.swift`): Codex compatibility for reviewed,
newer, same-version-other-build, older and unknown versions, once-per-build notices and update
re-notification, numeric comparison edge cases; activation after an update renames the executable;
managed instance from a replaced bundle; Claude candidate widening only for isolated profiles;
isolated never activates default and default never activates isolated; repeated clicks on a
windowless owned instance forward without duplicates; undelivered launch then successful retry;
embedded `CLAUDE_CONFIG_DIR` argument placement and capability honesty; launcher order and
executable check (also executed in zsh with a missing CLI → exit 127); CLI session attribution
across three profiles; bounded, loop-safe parent chain; default CLI profile compatibility; shell
audit for every syntax, comments, look-alike names, symbolic links, oversize files, names-only
output; legacy detection by exact executable; legacy re-verification (wrong identifier, PID
reuse, replaced bundle); duplicate-manager policy including simultaneous launches; guidance
complete in three languages; capability reporting; account-note persistence and 2.0 registry
compatibility; diagnostics without names or notes; lexical path containment.

## Real macOS verification

| # | Scenario | Result | Evidence |
| --- | --- | --- | --- |
| L1 | Existing Codex profiles preserved | **PASS** | SHA-256, size, mtime, mode and inode of every CodexSwoop metadata file and environment folder identical before the install and after three AgentSwoop restarts; 2 profiles listed. |
| L2 | Codex Open on both profiles (production path) | **PASS** | Profile 1 → `activated(50553)` 0.34 s; profile 2 → `activated(97990)` 0.46 s. |
| L3 | Repeated and concurrent Open clicks | **PASS** | 3 sequential + 6 concurrent clicks per profile, every one `activated` the correct PID; no new Codex process; both PIDs and start times unchanged. |
| L4 | Codex version mismatch is non-blocking | **PASS** | Installed 26.1123.101703 (33106) evaluated "newer than reviewed"; all Opens above succeeded. |
| L5 | Codex activation after an application update | **PASS (simulated)** | Unit tests with fake bundles; no real Codex update happened during the session. |
| L6 | Claude Desktop detected, default profile attributed | **PASS** | 18.35363.0; "Main account" → running (the existing Claude process). No launch performed. |
| L7 | Second (isolated) Claude Desktop instance and its sign-in | **BLOCKED** | Not started: its safety for the running Claude session (sign-in callbacks, shared Keychain key, updater) could not be established. Manual checklist below. |
| L8 | Embedded Claude Code uses the isolated profile's folder | **NOT VERIFIED (static evidence only)** | See CLAUDE_ISOLATION.md › Embedded Claude Code. Default instance observed: embedded sessions have no `CLAUDE_CONFIG_DIR` (use `~/.claude`). Manual checklist step 7. |
| L9 | Claude Code CLI detected | **PASS** | 2.1.318 at `~/.local/bin/claude`. |
| L10 | CLI launcher environment on this Mac | **PASS** | Generated launchers executed through `zsh -l` with the real startup files and a stand-in executable: isolated → its own `config` folder even when the parent exports another `CLAUDE_CONFIG_DIR`; default → unset; CLI removed → message and exit 127. |
| L11 | Shell configuration risks | **PASS** | `~/.zprofile` and `~/.zshrc` scanned: no watched variable. AgentSwoop's own environment: none (after a clean relaunch, see L15). |
| L12 | Two-account Claude Code sign-in | **BLOCKED (needs your sign-in)** | Manual checklist. Separate config folders and the documented mechanism are not treated as proof. |
| L13 | Legacy CodexSwoop detection | **PASS** | Running `CodexSwoop.app` detected by exact executable; Quit not exercised (needs your confirmation, by design); CodexSwoop kept running and installed. |
| L14 | Duplicate AgentSwoop prevented | **PASS** | A second copy started with `open -n` from `build/release` exited within ~0.5 s; the installed instance kept running; registry and migration files unchanged. |
| L15 | Launch environment | **Finding, fixed** | AgentSwoop launched with `open` from this Claude Code session inherited that session's `ANTHROPIC_BASE_URL` (`open` passes the caller's environment). AgentSwoop does not pass its environment to the apps it opens (`/usr/bin/open` with `PATH` and `LANG` only), but Settings would have shown a false warning. Relaunched with a clean environment (none present); wording corrected; BUILDING.md documents clean launches. |
| L16 | Install, persistence and migration | **PASS** | 2.1.0 (6) installed at `/Applications/AgentSwoop.app` (ad hoc signature valid, arm64), relaunched three times: migration not re-run (one backup, identical `migration.json`), registry byte-identical, preferences unchanged. 2.0.0 kept at `build/rollback/AgentSwoop-2.0.0-5.app`; `CodexSwoop.app` unchanged and running. |
| L17 | Active Claude session uninterrupted | **PASS** | Claude Desktop process unchanged throughout (same PID and start time); no Claude process was quit, signalled, restarted or reconfigured; only single environment variables were read from Claude processes; `~/.claude` and Claude's data folder were not written. |
| L18 | Menu bar UI clicked live | **NOT VERIFIED** | As in AS-001, the status-item popover is not reachable by scripted accessibility; verified by 210 offscreen renders and by exercising the code paths. |

## Manual acceptance checklist

Run these after this session. You never need to share passwords, tokens or recovery codes with
anyone; all sign-ins happen in the official Codex and Claude windows. **Stop conditions** are
marked ⛔: if one occurs, stop, do not continue with that application, and report what you saw
(Copy Diagnostics in Settings contains no names, paths or secrets).

### Codex

1. Click the AgentSwoop menu bar icon. Under **Codex**, click **Open** on the first profile. Its
   Codex window comes forward (or starts).
2. Click **Open** on the second profile. A separate Codex window comes forward (or starts).
3. In each Codex window, check the signed-in account (profile menu). They must be the accounts
   you expect, and different.
   ⛔ Both windows show the same account, or one profile shows the other's account.
4. Click **Open** on each profile five times quickly. Each time the right window comes forward;
   no extra Codex window appears; the buttons never stay disabled.
   ⛔ A click opens the other profile's window, or a duplicate window of the same profile.
5. If a one-time note says the Codex version differs from the reviewed build, click **OK**; it
   must not come back for the same version.

### Claude Desktop (experimental)

Before you start, save your work in Claude. You may quit Claude yourself first; AgentSwoop never
quits it for you.

1. In AgentSwoop, under **Claude Desktop**, click **+**, name the profile (for example "Second"),
   optionally type an account note (for example the second email), and click **Create**.
2. Click **Open** on the new profile. Read the sign-in guide and click **Open Profile**.
3. A new Claude window opens and shows a sign-in screen.
   ⛔ The new window is already signed in to your main account.
4. Sign in with the **second** account inside this new window. If the sign-in screen offers a
   verification code, enter the code in this window. If you use a browser or email link, make sure
   the link completes in the new window.
   ⛔ The link signs in (or signs out) your original Claude window instead.
5. In the original Claude window (opened from **Main account**), open Settings and confirm it is
   still signed in to your original account.
   ⛔ The original window was signed out or switched accounts.
6. In the new window, open Settings and confirm the email is the second account.
7. Embedded Claude Code: in the new window, open the **Code** tab and start a session. In that
   session, run `/status` (it shows the signed-in account and needs no secrets) and confirm it
   shows the second account. Then, in Terminal, run
   `ls "$HOME/Library/Application Support/AgentSwoop/Providers/claude-desktop"/*/claude-code`:
   the profile's `claude-code` folder should now contain files (for example `projects` or
   `.claude.json`).
   ⛔ `/status` in the new window shows your main account, or the folder stays empty while
   `~/.claude` receives the new session.
8. Switch between windows with **Open** in AgentSwoop: **Main account** brings the original
   window forward and **Second** brings the new one forward.
   ⛔ Open on one profile brings the other profile's window forward.
9. Quit both Claude windows yourself (Claude › Quit in each). Reopen each from AgentSwoop.
   Each comes back signed in to its own account.
   ⛔ Either window comes back signed out or with the other account.

If a ⛔ condition occurs: quit the new Claude window, remove the profile in AgentSwoop (⋯ ›
Remove Profile), and, if you want, delete its folder from ⋯ › Show Data Folder before removing.
Your main Claude data is in a different folder and is never touched by AgentSwoop.

### Claude Code CLI

1. Under **Claude Code CLI**, click **+**, create a profile (for example "Second").
2. Click **New Session**. A terminal window opens titled "Claude Code — Second".
3. Run `/login` and sign in with the **second** account in the browser page that opens.
4. In that session, run `/status` and note the account. In a normal terminal (or with **New
   Session** on **Main account**), run `claude auth status --text`. The accounts must differ.
   ⛔ Both show the same account. Check Settings › Applications › Claude Code CLI › Shell
   configuration: an API key or token in your shell files is used by every profile.
5. Close the terminal window. Click **New Session** on "Second" again and run `/status`: still
   the second account, without signing in again.
   ⛔ It asks to sign in again, or shows the main account.
6. With a session running, choose ⋯ › **Show Running Session**: the terminal app comes forward.

## Verdict

**PARTIAL.** Every reliability item is implemented, tested and verified on this Mac where
possible: non-blocking Codex compatibility, update-tolerant activation, cross-profile safety,
launcher hardening, legacy-manager handling and duplicate prevention. The two-account scenarios
(a second Claude Desktop account with its embedded Claude Code, and a second Claude Code account)
need your sign-in. A second Claude Desktop instance could not be shown to be safe for the running
Claude session, so it was not started. Those items are BLOCKED or NOT VERIFIED, not PASS.

## Remaining limitations

- Claude Desktop multi-account use is undocumented by Anthropic (Experimental). Sign-in links can
  reach another Claude window; the Electron safe-storage Keychain key is shared per app.
- Embedded Claude Code isolation for isolated Desktop profiles rests on static evidence until
  checklist step 7 is done.
- Show Running Session brings the terminal app forward, not the exact window or tab.
- Codex account identity and Claude account identity are never read; account notes are labels.
- The menu buttons were verified by rendering and code-path tests, not by live clicks.
- AgentSwoop 2.0 would drop an account note if it saved that profile again (downgrade only).
