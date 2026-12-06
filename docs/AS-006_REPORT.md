# AS-006 report: Antigravity and Cursor profile management

Starting point: `main` at `349ebb7` (AgentSwoop 2.2.1, build 10). Result: AgentSwoop **2.3.0 (build 11)**, five providers.
Evidence labels: **live** (observed on this Mac), **static** (installed bundle, CLI help, no credential value),
**simulated** (XCTest with mock processes), **unverified**.

## Verdict

**Delivered, with two honest limits.**

- Antigravity: one adopted "Main account" profile; additional profiles are **unsupported** for a specific technical
  reason (core state lives in `~/.gemini`, outside `--user-data-dir`).
- Cursor: adopted "Main account" plus **Experimental** isolated profiles through `--user-data-dir` and
  `--extensions-dir`. Separate sign-in is **not verified** (no second account was used) and `~/.cursor` is shared.
- Usage monitoring is not implemented (AS-007); both provider documents record the research.

## Results per provider

| | Antigravity | Cursor |
| --- | --- | --- |
| Bundle | `com.google.antigravity` (the older "Antigravity IDE" is a different bundle and is never matched) | `com.todesktop.230313mzl4w4u92` |
| Default profile | adopted automatically, once | adopted automatically, once |
| Additional profiles | unsupported (reason in the UI and in `docs/ANTIGRAVITY_PROVIDER.md`) | Experimental, `c/<8 hex>/{u,e}` folders, 0700 |
| Open | activates the owning PID, else `open -n -a` | same; isolated adds `--user-data-dir`/`--extensions-dir` |
| Usage line | "Usage not monitored" | "Usage not monitored" |

## Default registration (live)

Two restarts of the installed 2.3.0 app produced exactly four profiles: the pre-existing Codex and Claude
profiles plus one "Main account" each for Antigravity and Cursor; `adoptedDefaults` recorded both providers.
Nothing was moved, copied, re-authenticated or recreated. Removing a default and **Restore default account**
are covered by tests (simulated).

## Isolation findings

- Antigravity (static): `getAppDataDir()` resolves `~/.gemini/<app>` from the home directory and the language
  server receives that name; `--user-data-dir` moves only caches, cookies and window state. No safe relocation
  exists (overriding `HOME` would also move SSH, Git and tool configuration). Result: single account.
- Cursor (live): isolated instances start and stay running when the user-data path is short.
  **Live finding fixed in this task:** Cursor's single-instance socket is `<user-data>/3.32-main.sock`, and macOS
  limits a socket path to 103 bytes. A UUID-named folder under `Application Support/AgentSwoop/Providers/cursor`
  (about 134 characters) made the instance exit within seconds. Isolated Cursor folders now live under
  `Application Support/AgentSwoop/c/<first 8 hex of the profile id>/` (`u` = user data, `e` = extensions),
  about 83 characters for a typical account name, and Open refuses, with the exact length, a path that would
  exceed the limit instead of starting an instance that dies.
- Authentication isolation of Cursor profiles stays **unverified**: separate folders do not prove separate sign-in.

## Live launch results

| Check | Result | Evidence |
| --- | --- | --- |
| Antigravity Open with the app already running | activated the owner's PID; nothing started or stopped | live |
| Second Open during startup attributed the short-lived duplicate process as `launched` | **found and fixed** (`LaunchService` prefers an owner that existed before the click); regression test added | live, simulated |
| Cursor default Open | activated the owner's PID | live |
| Disposable isolated Cursor, scratch layout | `launched`, owned by exactly its own PID, the default instance unchanged, second Open `activated` the same PID | live |
| Disposable isolated Cursor with the old long path | exited within seconds | live (root cause above) |
| Owner's Claude Code, Claude Desktop, Codex, Antigravity and Cursor | never quit, restarted or signed out; pids and start times unchanged | live |

The UI click itself was not driven: computer-use access to AgentSwoop could not be granted (the app is not
indexed). The same provider, `LaunchService` and `NativeSystemActions` code path was exercised by a headless
harness instead (static/live hybrid, labelled as such).

## Authentication limitations

No credential, token, cookie or Keychain value was read. No second account was used, so multi-account
authentication isolation is **not claimed** for Cursor. Browser sign-in callbacks (`cursor://`) may reach any
running Cursor instance. Antigravity has one account by design.

## AS-007 research summary

- Antigravity: `agy -p "/usage" --output-format json` is read-only and uses zero model turns (live). The
  `agy usage --json` command used by lmonitor commit `c6dd9ac` no longer exists. Output has no account identifier,
  so numbers must be labelled "from the agy CLI".
- Cursor: no credential-free personal usage API. The Admin API is for team admins. Unofficial dashboard endpoints
  need a browser session token or the app's token, which AgentSwoop will not read. Recommended: dashboard link,
  optional owner-chosen CSV export, team Admin API only with a Keychain key the owner supplies.
- Details: `docs/ANTIGRAVITY_PROVIDER.md`, `docs/CURSOR_PROVIDER.md`.

## Tests and checks

| Run | Result | Time | Evidence |
| --- | --- | --- | --- |
| Focused provider, launch, ownership and independence tests | 0 failures | about 1 s | simulated |
| `scripts/check.sh --require-xctest` (lint, localization 610 keys EN/RU/UZ, project consistency, security scans, native XCTest, Debug/Release/Archive, signature, offscreen UI renders) | PASS | 8 min 12 s | live build |
| XCTest | 215 run, 1 skipped, 0 failures | 18.8 s | simulated |
| Offscreen layout renders (five providers, scrolling and full, 464 pt and minimum width, EN/RU/UZ, light/dark) | PASS | within the check | static render |

`VersionIndependenceTests` and `UsageIndependenceTests` are unchanged (Antigravity/Cursor sources were added to the scanned list).
The skipped test is the opt-in live probe that already existed.

## Build and install

2.3.0 (build 11), signature verified. Installed over `/Applications/AgentSwoop.app` after a normal quit of
AgentSwoop only. Rollback copy of 2.2.1 (build 10): `~/Library/Application Support/AgentSwoop/Backups/app-2.2.1-build10`.
Nothing was pushed or published.

## Preservation (live)

- Registry after install and restart: Claude Desktop, Claude Code CLI, Antigravity and Cursor "Main account"
  profiles; `adoptedDefaults` = antigravity, cursor; no duplicates. The Codex store (separate file set) is byte-identical (hashes).
- Size and modification time of the app data files checked (Cursor state database, Antigravity local state,
  `~/.gemini` and `~/.cursor` configuration) are identical to the baseline: no authentication data changed.
- Pre-existing Claude, ChatGPT/Codex and CodexSwoop processes have unchanged pids and start times. Two new `codex`
  helper processes started by ChatGPT itself at 12:05 appeared during the session; they are not related to AgentSwoop.
- The owner's Antigravity and Cursor kept running with the same start times; this Claude
  Code session was never interrupted. Only disposable Cursor instances started from scratch folders were terminated
  (path verified before each signal).

## Remaining limits

1. Cursor profile sign-in isolation is unverified; no second account was used.
2. Clicking Open inside the AgentSwoop UI was not driven (computer-use access to the app was unavailable); the same code path was driven headlessly.
3. Windowless-instance recovery for both apps is static/simulated only.
4. Cursor isolated paths are limited to 86 characters; an unusually long account name makes Open refuse with the exact length.
5. Usage monitoring is deferred to AS-007.
