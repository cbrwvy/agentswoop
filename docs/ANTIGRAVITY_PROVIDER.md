# Antigravity provider (AgentSwoop 2.3)

AgentSwoop manages **Antigravity** (`Antigravity.app`, bundle `com.google.antigravity`): it adopts the
account already signed in on this Mac as a "Main account" profile, opens the app and brings its window
forward. **Additional profiles are not supported**, for a specific technical reason (below).
Usage monitoring (2.4, AS-007) reads the `agy` command-line tool's quota report; research and implementation notes
are below.

Evidence is labelled **[live]** (observed on this Mac), **[static]** (read from the installed bundle or the
installed CLI's help, no credential values), **[simulated]** (unit tests with mock processes) or
**[unverified]**.

## Three different things called Antigravity

| | Antigravity (managed) | Antigravity IDE (not managed) | `agy` CLI (not managed) |
| --- | --- | --- | --- |
| Bundle / path | `/Applications/Antigravity.app`, `com.google.antigravity`, executable `Antigravity` | `/Applications/Antigravity IDE.app`, `com.google.antigravity-ide`, executable `Electron` | `~/.local/bin/agy` (single binary) |
| Kind | Custom Electron agent app (`app.asar`, `dist/main.js`); **not** a VS Code derivative | VS Code 1.107-based editor with `antigravity-ide` command | Terminal agent |
| Informational version | 2.38.0 | 2.5.5 | 1.5.20 |
| URL scheme | `antigravity://` | `antigravity-ide://` | none |
| State | `~/Library/Application Support/Antigravity`, `~/.gemini/antigravity`, `~/.gemini/config` | `~/Library/Application Support/Antigravity IDE`, `~/.gemini/antigravity-ide`, `~/.antigravity-ide` | `~/.gemini/antigravity-cli` |

The IDE is a separate, older application with its own bundle identifier and data folders; AgentSwoop
matches the bundle identifier exactly, so it never confuses the two (tested). The owner's active
application (data modified this week) is `Antigravity.app`. Versions above are informational only.

## Findings

| Question | Finding | Evidence |
| --- | --- | --- |
| Bundle identifier, executable | `com.google.antigravity`, `Contents/MacOS/Antigravity`. Helpers (`Antigravity Helper*.app`) and the `language_server`, `agy-desktop-*` binaries in `Contents/Resources/bin` are different executables. | static |
| Stable CLI entry points | None for the desktop app. `agy` is a separate tool. AgentSwoop launches the bundle through Launch Services. | static, live (`agy --help`) |
| Default data directories | `~/Library/Application Support/Antigravity` (Electron: cookies, caches, window state, `app_storage.json`) **and** `~/.gemini/antigravity` (conversations, brain, summaries database, state) plus `~/.gemini/config` (`config.json`, `mcp_config.json`, plugins, projects). | live (names and permissions only) |
| Launch arguments | Own parsing only for `--ssh-host=`, `--wsl-distro` and `antigravity://` URLs; otherwise Electron/Chromium switches. AgentSwoop passes none for the default profile. | static |
| `--user-data-dir` | Chromium honors it and the single-instance lock follows it, **but** core state is resolved from the home folder: `getAppDataDir()` returns `~/.gemini/<app name>` and the language server is started with that folder name. The switch would move only caches, cookies and window state. | static (`dist/paths.js`, `dist/languageServer.js`) |
| `--extensions-dir` | Not applicable (no VS Code extension host in this app). | static |
| Relocating `~/.gemini` | No documented switch or environment variable. `os.homedir()` follows `$HOME`, but overriding `HOME` for an application would also move SSH, Git and tool configuration and is not a safe isolation mechanism. | static |
| Single instance | `app.requestSingleInstanceLock()`; a second process quits immediately. The `second-instance` handler calls `showOrCreateWindow` and focuses the app, and handles an `antigravity://` URL argument. | static |
| Window activation | AgentSwoop activates the owning PID. A windowless instance is reopened with a forwarded `open -n -a` (the `second-instance` handler creates the window). | static; **[unverified live]** for the windowless case |
| Process ownership | Exact main executable of the detected bundle, not an Electron child (`--type=`), and no `--user-data-dir` other than the default. The IDE, helpers and `language_server` never match. | simulated |
| Authentication isolation | **Unsupported.** Conversations, projects, settings and the signed-in account live under `~/.gemini`, shared with the CLI and every instance. Separate folders would not make a separate account. | static |
| URL scheme, sign-in callback | `antigravity://` is registered at startup (`setAsDefaultProtocolClient`). With a single instance, a callback always reaches that instance. | static |
| Update behavior | `electron-updater` with a generic feed (`app-update.yml`), `autoDownload = true`, install on quit. The bundle is replaced while the app may keep running. | static |
| Non-secret account/usage interfaces | `agy -p "/usage" --output-format json` (read-only, zero tokens) and `agy models`. No account identifier is returned. See below. | live |

## What AgentSwoop does

- **Adoption.** When `Antigravity.app` is installed, a "Main account" profile (`isolation: system`) is
  registered once. It uses the application's own folders in place; nothing is moved, copied, opened or
  modified (tested: a snapshot of a fake home is identical afterwards). The adoption is recorded in the
  registry (`adoptedDefaults`), so restarts, updates and reinstalls never duplicate the profile, and a
  profile the owner removes is not recreated. **Restore default account** in the section re-registers it.
- **Open.** Every click re-detects the installation and process table. An owned instance is activated by
  PID; otherwise `open -n -a Antigravity.app` starts the app. Nothing is ever terminated, and no other
  profile or the IDE is a fallback.
- **Show Data Folder** reveals both `~/Library/Application Support/Antigravity` and `~/.gemini/antigravity`.
- **Add Profile** is hidden; the section says "One account · separate profiles are not supported" with
  the reason in a tooltip. A hand-edited registry entry with an isolated Antigravity profile is refused at launch.

Capabilities (Settings › Applications): launch, activate existing, process detection **Supported**;
multiple profiles, isolated storage, isolated authentication, simultaneous instances, usage **Not supported**.

## Usage monitoring (2.4)

Implementation: [USAGE_MONITORING.md](USAGE_MONITORING.md#antigravity-agy-usage---json-24). Summary: a bounded
`agy usage --json` call every five minutes for the default profile, parsed defensively into named quota groups
with 5-hour and weekly windows; shown as **agy CLI** usage.

### The `agy` interface (live, 2026-12-06)

The installed CLI was updated on the day AS-007 started, which changed what this document recorded in AS-006:

| Form | AS-006 (before the CLI update) | AS-007 (after) |
| --- | --- | --- |
| `agy usage --json` | exit 2, `unexpected argument "usage"` | **works**; `usage` is listed under "Available subcommands" |
| `agy -p "/usage" --output-format json` | works | works, same reply |

Both returned `status: SUCCESS`, `num_turns: 0` and every token counter `0` in about 3 s: no model call. AgentSwoop
does not assume either form: it **probes the installed file's help text** (see USAGE_MONITORING) and prefers the
subcommand, because an unknown subcommand is an argument error and can never be mistaken for a model prompt. The
print-mode slash form is used only where the help documents slash commands in print mode. This is exactly the
version-independence case: a CLI that changes its command surface keeps working, or reports "no usage command"
without sending anything.

Observed reply (identity-free, abbreviated; values are the owner's real ones on 2026-12-06):

```json
{"status":"SUCCESS","num_turns":0,"usage":{"total_tokens":0},
 "command":{"name":"usage","data":{"groups":[
  {"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon, ...","buckets":[
    {"id":"gemini-weekly","window":"weekly","remaining_fraction":1,"reset_time":"2026-12-13T07:30:10Z"},
    {"id":"gemini-5h","window":"5h","remaining_fraction":1,"reset_time":"2026-12-06T12:30:10Z"}]},
  {"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[
    {"id":"3p-weekly","window":"weekly","remaining_fraction":0.339,"reset_time":"2026-12-09T06:59:03Z"},
    {"id":"3p-5h","window":"5h","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"}]}]}}}
```

- **Shared quotas.** "Within each group, models share a weekly limit and a 5-hour limit": the model list is
  attached to its group and shown as the group title's tooltip; AgentSwoop never presents a per-model limit.
- **Untouched windows.** At 100 % remaining the tool reports a reset that moves with the clock (observed: the
  Gemini weekly reset differed by hours between runs; the Claude/GPT 5 h reset is the epoch). No reset or
  countdown is shown for such a window.
- **Account attribution: not established.** The reply carries no account identifier, and the only ways to compare
  the CLI's and the desktop app's accounts would read their credential state, which AgentSwoop never does.
  `agy conversations`, `models`, `remote-control status` and `mcp list` expose no account either. So the numbers are
  labelled **agy CLI** (row, tooltip, diagnostics) and are never claimed as the Desktop account's. If the two
  applications use different accounts the numbers describe the CLI's account.
- **Subscription/credits.** Not in the reply. A `plan`/`tier` or `credits` field is shown only if a future reply
  carries one.
- **No other interface.** No dashboard fallback for personal quota was identified; the product page is
  `https://antigravity.google`. If `agy` is missing the row says "Unavailable · agy not found".
- lmonitor (pinned commit `c6dd9ac`) mapped `gemini-*` groups to "Gemini 5h/7d" and the other group to
  "Claude & GPT" with the lowest active bucket; AgentSwoop keeps every group and window instead.

## Verification status

| Claim | Evidence |
| --- | --- |
| Bundle metadata, data folders, CLI help, `/usage` output | live, read-only; no credential, token, cookie or Keychain value read |
| `--user-data-dir` does not relocate core state | static (`dist/paths.js`, `dist/languageServer.js`) |
| Single-instance and window handling | static |
| Registration, adoption idempotence, ownership, launch plans, version tolerance | simulated (focused XCTest) |
| Quota report through the production provider (sanitized environment, two consecutive reads, parsed groups and windows) | live (AS-007) |
| Parser: multiple groups, shared quotas, unknown windows, missing/malformed/invalid fields, no-inference guard, capability probe, timeouts, cleanup, environment | simulated (fake `agy` scripts and fixtures) |
| Opening the real app through the AgentSwoop launch code | live: activated the owner's running instance by PID; a second click during startup used to report the short-lived duplicate process, fixed in `LaunchService` with a regression test |
| Full report | [AS-006 report](AS-006_REPORT.md) |
