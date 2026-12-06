# Cursor provider (AgentSwoop 2.3)

AgentSwoop manages **Cursor** (`Cursor.app`, bundle `com.todesktop.230313mzl4w4u92`): it adopts the account
already signed in on this Mac as a "Main account" profile, opens the app and brings its window forward, and
offers **additional isolated profiles as Experimental** using Cursor's documented `--user-data-dir` and
`--extensions-dir`. Usage (2.6, AS-009, Experimental): read from Cursor's own account dashboard inside AgentSwoop's dedicated web
session after the owner signs in and links the profile (see [USAGE_MONITORING.md](USAGE_MONITORING.md)). The
AS-007 research and the AS-009 review of six open-source clients are below.

Evidence is labelled **[live]**, **[static]** (installed bundle, `cursor --help`, product metadata; no
credential values), **[simulated]** (unit tests with mock processes) or **[unverified]**.

## Findings

| Question | Finding | Evidence |
| --- | --- | --- |
| Bundle identifier, executable | `com.todesktop.230313mzl4w4u92`, `Contents/MacOS/Cursor` (informational version 3.32.25). Helpers are `Cursor Helper*.app`. | static |
| Stable CLI entry points | `/usr/local/bin/cursor` (optional symlink created by the user) → `Cursor.app/Contents/Resources/app/bin/code`; the bundle also contains `bin/cursor`, `bin/code`, `cursor-tunnel`. `~/.local/bin/cursor-agent` is the separate Agent CLI. AgentSwoop does not depend on any of them: it launches the bundle through Launch Services. | live (`cursor --help`) |
| Default data directories | `~/Library/Application Support/Cursor` (user data: `User/globalStorage`, `User/settings.json`, caches, window state) and `~/.cursor` (extensions, `argv.json`, MCP, rules, skills, plugins, Agent CLI configuration and `ai-tracking`). | live (names only) |
| Launch arguments | VS Code's set plus `--glass` (Agent Window) and `--classic` (classic editor), `--chat`, `--new-window`, `--reuse-window`, `--profile`, `--user-data-dir`, `--extensions-dir`, `--add-mcp`. AgentSwoop passes `--user-data-dir` and `--extensions-dir` for isolated profiles only, and never `--glass`/`--classic`, so each window keeps the owner's own mode. | live (`cursor --help`) |
| `--user-data-dir`, `--extensions-dir` | Both documented. Cursor itself relaunches with `open -n -a <app> --args --user-data-dir=<folder>` for its "new user" flow. | live help; static |
| Single instance | VS Code style: an IPC socket under the user-data folder (limited to 103 bytes by macOS; see below) (the main process has no Electron `requestSingleInstanceLock`). A different folder is a different instance; a repeated launch on the same folder is handed to the running instance. | static |
| Window activation | AgentSwoop activates the owning PID. A windowless instance is reopened by a forwarded `open -n -a` launch (VS Code hand-off). | static; **[unverified live]** for the windowless case |
| Process ownership | Exact main executable plus the `--user-data-dir` value. Not owners: Electron children (`--type=`), the executable run in Node mode for `cursor .` (`…/out/cli.js`), helpers, other bundles. | simulated |
| Authentication isolation | **Experimental, not verified.** Cursor's own sign-in state is stored in the user-data folder's `User/globalStorage/state.vscdb` (as documented by CodexBar), so a separate folder is expected to start signed out. The Keychain key ("Cursor Safe Storage") is per application and encrypts that data; it does not identify an account. Separate directories alone do not prove separate authentication, and no second account was used. | static / external documentation |
| Shared state | `~/.cursor` (MCP servers, rules, skills, plugins, Agent CLI) is **not** moved by `--user-data-dir` and is shared by every profile. Extensions are separated by `--extensions-dir`. | static |
| URL scheme, sign-in callback | `cursor://` is registered once per bundle (Info.plist and `setAsDefaultProtocolClient`). With several instances running, macOS chooses which one receives a link, so a browser sign-in callback may reach another profile's window. | static |
| Update behavior | Squirrel (`updateUrl` `https://api2.cursor.sh/updates`), downloads in the background and replaces the bundle; a running instance may outlive the replaced bundle. AgentSwoop re-detects on every click; an isolated profile's instance is still attributed after an update because its `--user-data-dir` is unique. | static; simulated |
| Non-secret account/usage interfaces | None that returns usage numbers without credentials. See below. | live, static |

## What AgentSwoop does

- **Adoption.** When `Cursor.app` is installed a "Main account" profile (`isolation: system`) is registered once
  and uses `~/Library/Application Support/Cursor` and `~/.cursor` in place. Nothing is moved, copied or modified
  (tested). The adoption record prevents duplicates and resurrecting a profile the owner removed;
  **Restore default account** re-registers it.
- **Additional profiles (Experimental).** **+** creates a profile whose folders live under
  `~/Library/Application Support/AgentSwoop/c/<first 8 hex of the profile id>/` as `u` (user data) and `e`
  (extensions), mode 0700, symbolic links and foreign owners refused, path containment and creation checked on
  every Open. The folder is deliberately short: Cursor keeps its single-instance socket
  (`<user-data>/3.32-main.sock`) there and macOS limits a socket path to 103 bytes. **Live finding:** a
  UUID-named folder under `Providers/cursor/` (about 134 characters) made the instance exit within seconds;
  Open now refuses a path over the limit, naming its length, instead of starting an instance that dies.
  The profile starts signed out; sign in inside its own window. Credentials are never copied between profiles.
- **Open.** Re-detects on every click. Default: activate the instance without `--user-data-dir`, else
  `open -n -a Cursor.app`. Isolated: activate the instance whose `--user-data-dir` equals the profile folder, else
  `open -n -a Cursor.app --args --user-data-dir=… --extensions-dir=…`. `-n` is always used so that Launch Services
  never activates another profile's instance; another profile's window is never a fallback. Nothing is terminated.
- **Remove** deletes the record only; **Show Data Folder** reveals the profile folder (default: both default folders).

## Usage (2.6, AS-009): dashboard in a dedicated web session

AS-009 reviewed six open-source clients (CursorMeter, CodexBar, AgentMeter, cursorbar, usagenow,
cursor-usage-tracker; all MIT). All of them read `https://cursor.com/api/usage-summary` (plus `/api/auth/me`); none
uses an official personal API, because none exists. They differ only in how they authenticate: AgentMeter,
cursorbar, cursor-usage-tracker and CodexBar's default path read Cursor's access token from `state.vscdb` (or the
Keychain-encrypted variant) and rebuild the `WorkosCursorSessionToken` cookie; CodexBar can also import browser
cookies; CursorMeter and usagenow sign in through a `WKWebView` and then **extract** the cookies into their own
HTTP client. AgentSwoop keeps the sign-in idea and drops the extraction: the reads happen inside the WebKit session
itself, so no credential ever leaves it. Field meanings (Cursor Models = `autoPercentUsed`, Other Models =
`apiPercentUsed`, cents, `billingCycleEnd`, team pools not personal) agree across the clients and are documented in
USAGE_MONITORING.md. No third-party code was copied; no install script was run.

## Usage (2.4, superseded by 2.6): no supported source, dashboard link only

Re-checked on 2026-12-06 (Cursor 3.32.25, `cursor-agent` 2026.10.22): `cursor --help` has no usage command;
`cursor-agent` offers `status|whoami`, `about`, `models`, `team`, `login`, `logout` and none reports quota
(`status`/`about` describe the account and are not run). The dashboard offers a personal "export usage events as
CSV" (confirmed only by forum posts and a staff reply; the official documentation covers team analytics, not a
personal export). That CSV lists events with an "Included" cost for plan usage: it carries **no limit, remaining
percentage or reset time**, its endpoint and columns have changed without notice, and it is not an official
format. Importing it could therefore never produce a quota meter, only a guess, so **no import is implemented**.

What ships: no usage target, no scheduling, no network or process activity for Cursor; the row shows
"Usage: not available" with an **Open dashboard** link (`https://cursor.com/dashboard`, opened by the default
browser, nothing sent) and no refresh control; Settings says why. `usageMetadata` is declared **unsupported**.
Cursor Open, New window and profile management are unaffected (`UsageIndependenceTests`).

## Research for AS-007: usage interfaces (AS-006 findings, still valid)

| Interface | Availability | Suitable for AgentSwoop? |
| --- | --- | --- |
| Official Admin API (`https://api.cursor.com/teams/…`: `members`, `spend`, `filtered-usage-events`, `daily-usage-data`), HTTP Basic auth with a team admin API key | **Teams/Enterprise administrators only**; not for personal accounts. Documented rate limits disagree between sources (20–60 requests/min). Spend totals reportedly do not always reconcile with the dashboard ([forum](https://forum.cursor.com/t/question-about-discrepancies-between-dashboard-ui-csv-export-and-teams-filtered-usage-events-cost-totals/157091)). Docs: <https://docs.cursor.com/account/teams/admin-api>. | Only if the owner is a team admin and supplies a key through the Keychain-backed credential flow; not a personal path. |
| Personal usage API | **No official personal API was found.** | — |
| `cursor.com/api/usage-summary` and related dashboard endpoints (used by CodexBar) | Unofficial, authenticated with the `WorkosCursorSessionToken` browser cookie or with the app token read from `state.vscdb` (including Cursor 3.27's Keychain-encrypted token). | **No.** Reuses a private browser session or reads Cursor's credentials, which AgentSwoop never does. |
| Cursor CLI | `cursor --help` has no usage command. Installed `cursor-agent` (2026.10.22) offers `status`/`whoami`, `about --format json`, `models`, `team`; none reports quota. `status`/`about` describe the signed-in account (not run: they print account details). | No usage numbers. |
| Local non-secret metadata | `~/.cursor/ai-tracking/ai-code-tracking.db` (AI code attribution), `agent-cli-state.json`. Not inspected; neither is documented as quota data. | Not a quota source. |
| Dashboard CSV/JSON export | The dashboard offers a usage export; CodexBar's `CursorLocalCSVReader` reads exports from a cache folder (tokscale-compatible CSV). | **Possible, user-initiated:** the owner exports and chooses the file; AgentSwoop parses it locally. Lags real use. |
| Official dashboard link | `https://cursor.com/dashboard` (usage tab) | **Yes**, as the honest fallback. |

CodexBar's Cursor provider (`docs/cursor.md`) confirms the above: automatic order is Cursor.app token →
cached cookie → browser cookie import → stored session; there is no credential-free path.

### Recommended path for AS-007 (as decided in AS-007: step 1 only)

1. **Default: a dashboard link per Cursor profile** ("Usage on cursor.com") and a plain status line. The browser
   session belongs to the owner's own browser; AgentSwoop reads nothing.
2. **Optional, explicit:** import of a dashboard usage export chosen by the owner (local parse only, no network,
   attributed to the file, with its date shown).
3. **Teams only:** Admin API with a team admin key stored in the Keychain by the owner, never extracted
   from Cursor, never used for personal accounts.
4. Never read `state.vscdb`, cookies or the Keychain; never call dashboard endpoints with borrowed sessions.
   Per-profile attribution would need a per-profile sign-in the owner confirms; folders alone do not prove it.
5. Usage stays off the launch path (`UsageIndependenceTests` already scans `AntigravityCursorProviders.swift`).

## Verification status

| Claim | Evidence |
| --- | --- |
| Bundle metadata, CLI help, data folder names, `cursor-agent` commands | live, read-only |
| `--user-data-dir` and `--extensions-dir` supported; socket single instance; protocol registration; updater | static + help text |
| Isolated sign-in | **[unverified]**; no second account used |
| Registration, adoption, isolation layout, ownership, cross-profile activation, failed-launch recovery, removal keeps data, version tolerance | simulated (focused XCTest) |
| No usage interface (CLI help, `cursor-agent` commands), dashboard link opens the dashboard URL only | live (read-only) / simulated (URL test) |
| Dashboard usage parsing (paid, free, unlimited, team-only, malformed, expired session), account link, cadence | simulated (`WebUsageTests`) |
| Dashboard usage with the owner's account | **[unverified]**: needs the owner's sign-in in the Connect window |
| Opening the real app (default profile) | live: activated the owner's running instance without touching it |
| Disposable isolated profile (scratch layout, compact path) | live: launched, owned by its own PID only, second Open activated the same PID, default instance unchanged; the old long path exited within seconds |
| Full report | [AS-006 report](AS-006_REPORT.md) |
