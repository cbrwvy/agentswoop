# Usage monitoring (2.2.0; Antigravity and Cursor in 2.4.0; menu bar indicator and notifications in 2.5.0; dashboard sources in 2.6.0)

Per-profile AI usage limits inside the existing profile rows. It supersedes the disabled transport
described in [ACCOUNT_USAGE.md](ACCOUNT_USAGE.md): that design required a Desktop connection and an
independent identity anchor, which no supported interface provides, so it stayed closed. The 2.2.0
design reads usage through interfaces the applications offer for exactly this purpose and proves
attribution differently (below). Reference review: [LMONITOR_REVIEW.md](LMONITOR_REVIEW.md).

Usage is read-only decoration. It is never on the launch path: Open and New Session do not read
usage state, are never disabled by it, and a hung or failing usage read cannot delay them
(`UsageIndependenceTests` scans the sources for this).

## Model

`Sources/AgentSwoopCore/Usage/`

- `UsageModel.swift`: `UsageSubject` (provider + profile id), `UsageSnapshot`, `UsageMeasurement`
  with a variable number of `QuotaWindow`s (id, duration, used %, reset time), optional
  model-specific `QuotaLimit`s and an optional `UsageBalance`. `UsageAvailability` is explicit:
  disabled, pending, available, notConfigured, awaitingData, authenticationRequired,
  `unverified(reason)`, `unavailable(reason)`, rateLimited. `UsageSanitizer` bounds and redacts
  everything that comes from a provider.
- `UsageStore.swift`: value-type store of one snapshot per subject; a failed attempt keeps the last
  numbers (marked stale by age) unless the failure could mean they belong to another account.
- `UsagePresentation.swift`: the single place that decides what is shown (thresholds, wording,
  countdowns, freshness line, "reset passed", secret-free diagnostics). Thresholds are the same
  everywhere: 10 % or less remaining is critical, 30 % or less is a warning.
- `UsageRefreshCoordinator.swift`: scheduling (below).

## Codex (`codex app-server`)

`CodexUsageProtocol.swift`, `CodexUsageProvider.swift`. One short-lived child process per read:

1. `initialize`, `initialized`
2. `account/read` with `refreshToken: false`
3. `account/rateLimits/read`

No login, logout, token refresh, thread, turn or other inference method exists in the code (a test
pins the exact method set). Server-initiated requests are answered "not supported", so the server
can never ask this client for tokens. The reply is parsed leniently: unknown fields are ignored,
unknown window ids are kept, malformed windows are skipped, nothing is invented.

- **Executable.** Resolved at run time: the CLI named by the installed Codex application's own
  `codex-package.json` manifest, then stable command locations. No version is read or compared.
  The bundled CLI may be owned by the administrator who installed the app; command-path candidates
  must be owned by root or the current user. Nothing executable is writable by group or others.
- **Environment.** Built from nothing: `CODEX_HOME` (the profile's folder), `HOME`, a minimal
  `PATH`, `LANG` and the proxy/CA variables. An inherited `CODEX_HOME`, API key or endpoint
  override cannot decide whose numbers are read. Standard error is discarded.
- **Bounds.** 20 s total, 1 MiB per frame, 4 MiB total, 400 frames before an answer.
- **Cleanup.** Only the child this call created, and its verified descendants, are ever signaled:
  stdin is closed, then SIGTERM, then SIGKILL, each only after the process identity (pid plus start
  time) is confirmed again. Cancellation and timeouts take the same path.
- **Attribution.** Numbers are shown only if all hold: the profile's directory identity still
  matches (revalidated right before the read); the server's own `initialize` reply names exactly
  this profile's `CODEX_HOME`; a ChatGPT account is signed in there; the replies carry account
  evidence; and no other Codex profile resolves to the same account. Account evidence is kept only
  as an equality digest. Failures show as Unverified or Unavailable, never as another account's
  numbers.
- **No silent fallback.** An empty `CODEX_HOME` fails closed on the installed CLIs (it does not
  fall back to `~/.codex`).

Known caveats: the app-server interface is not a published stable API (any version is accepted;
unusable replies show as Unavailable). Starting an app-server creates or opens Codex's own state
files inside the profile's `CODEX_HOME`. If the profile's Codex is running and its access token is
stale, the app-server may refresh it, the same thing a second Codex CLI would do. Two profiles that
legitimately share one account both show Unverified, because the numbers cannot be attributed.

## Claude (statusLine)

`ClaudeUsage.swift`, `StatusLineSetup.swift`, `JSONObjectText.swift`. Claude Code passes a JSON
document to its configured `statusLine` command; for Claude.ai subscribers it contains
`rate_limits` (`five_hour`, `seven_day`, ... with `used_percentage` and `resets_at`). A small POSIX
`sh` helper stores only those windows. AgentSwoop never starts Claude, never calls an API and cannot
make Claude send new data: **Refresh for a Claude profile only re-reads the cache** (the tooltip
says so).

- **Cache.** One directory per profile id (`Usage/claude/<profile id>/`), one file per session
  class (`cli.json`, `desktop.json`). The default `~/.claude` is shared by the default Claude Code
  profile and the default Claude Desktop profile, so the classes stay separate. Files are atomic,
  owner-only (0600 in 0700), at most 64 KiB, validated on read, and an older record never replaces
  a newer one (a mkdir lock with stale-lock breaking guards concurrent writers). There is no global
  cache.
- **Attribution.** The helper records only when `CLAUDE_CONFIG_DIR` (or the default folder, when
  unset) is exactly the profile's folder and the session class matches (`CLAUDE_CODE_ENTRYPOINT`
  `claude-desktop` versus other).
- **Minimum data.** Window ids, used percentages and reset times. No conversation, model name,
  cost, path or credential.
- **Staleness.** A record older than 15 minutes is stale; a window whose reset time has passed
  needs fresh data and is never displayed as 100 % remaining.

### Optional setup (per profile, explicit, reversible)

Profile menu, "Set Up Usage Monitoring...". Nothing changes without confirmation, and
`~/.claude/settings.json` is never touched automatically.

1. A plan is computed read-only and shown in full: the helper that will be installed, the cache,
   the backup, and exactly which setting changes.
2. The plan is applied only for a consent value created from that plan's fingerprint. If the
   settings file changed after the plan was shown, nothing is written.
3. The edit is byte-preserving: only the `statusLine` member is inserted or its `command` replaced;
   every other byte (formatting, large numbers, key order) stays. The result is verified to differ
   from the original in that member only. A backup of the original is kept in AgentSwoop's storage.
4. An existing `statusLine` command is chained (`--chain`): the helper stores usage and then runs
   the original command with the same input. The existing command is never executed during setup.
   Other `statusLine` fields (for example `padding`) are preserved.
5. If automation is unsafe (invalid or non-strict JSON, comments, duplicate keys, a symbolic link,
   a configuration folder outside AgentSwoop's storage for isolated profiles, a missing default
   folder, a non-command `statusLine`, a conflicting helper), the dialog gives manual instructions
   instead and nothing is changed.
6. Removal ("Remove Usage Monitoring...") restores the original command or deletes the entry
   AgentSwoop added, and changes only that. Unrelated edits made since stay. If the owner edited the
   `statusLine` after setup, AgentSwoop leaves it alone and says so.

### Claude Desktop (2.6.0: statusLine is never run; claude.ai dashboard instead)

**Verified live (AS-009):** Claude Desktop starts its embedded Claude Code headless (`--input-format` /
`--output-format` stream over stdio, `--setting-sources user,project,local`). It loads the user settings, but
the statusLine runner exists only inside the terminal UI component, so an embedded session never executes
the command: after the owner-authorized setup, several API responses in a Desktop session produced no
`desktop.json`, while a terminal CLI session invoked the helper within seconds (`CLAUDE_CODE_ENTRYPOINT=cli`).
A Desktop profile without another source therefore shows **"Usage: not connected"** with a **Connect** link,
not "waiting". If a future runtime writes a Desktop record, it is still used.

The supported alternative is the **claude.ai usage page** (Settings › Usage), read in AgentSwoop's own web
session (below) for an account the owner links explicitly. When a Claude profile has both a statusLine record
and a dashboard link, the newer measurement is shown and the row names its source ("claude.ai").

## Antigravity (`agy usage --json`, 2.4)

`AntigravityUsage.swift`. One short-lived `agy` process per read, for the adopted default profile only
(`UsageTarget.antigravity(for:)` returns nothing for an isolated or other profile, so default-account numbers
can never be shown for another profile).

- **Executable.** Stable command locations only (`~/.local/bin/agy`, `/opt/homebrew/bin/agy`,
  `/usr/local/bin/agy`); regular file, owned by root or the user, not group/other-writable. No `PATH` search,
  no versioned path.
- **Capability, probed at run time.** `agy --help` (merged stdout/stderr, 8 s, 64 KiB) is parsed once per
  executable *file identity* (device, inode, size, mtime; never a version): `usage` in the subcommand list
  selects `agy usage --json`; otherwise the print-mode form `agy -p "/usage" --output-format json` is used
  **only** if the help documents print-mode slash commands (`--disable-slash-commands`). A tool offering
  neither is `unsupported`: **no request is made and no prompt is ever sent as a fallback**. An updated file is
  probed again; a refused command (non-zero exit, no JSON) forgets the cached capability so the next read probes.
- **No inference.** The reply must say `command.name == "usage"`, `num_turns == 0` and zero tokens. If a model
  turn or any token count is reported the read is discarded, the file is marked `blocked` and no further request
  is made for it (`preflight` fails without starting a process). The argument vectors are pinned by a test.
- **Environment.** Built from nothing: `HOME`, a minimal `PATH`, `LANG` and the proxy/CA variables. An inherited
  API key (which would select a connection without account quota), endpoint or home override cannot reach it.
  Standard error is discarded; standard input is closed at once. Working directory: a private scratch folder.
- **Bounds and cleanup.** 20 s, 256 KiB of output, cancellation honoured. Only the child this call created and
  its verified descendants are signalled, after re-verifying pid and start time (SIGTERM, then SIGKILL).
- **Parsing.** `command.data.groups[].buckets[]`: `id`, `window`, `remaining_fraction` (0...1, anything else is
  skipped), `reset_time` (RFC 3339). Unknown fields and malformed groups/buckets are ignored; the tab-separated
  `response` text is never parsed. Each group becomes one named `QuotaLimit` (**models in a group share its
  limits**; the group's model list is the tooltip). Window durations: `Nm`, `Nh`, `Nd`, `Nw`, `daily`, `weekly`,
  `monthly`; any other window name keeps its id and no invented duration. Plan and credits are read only if the
  reply explicitly carries `plan`/`tier` or `credits` (the current reply has neither).
- **Reset times.** A window with nothing consumed (100 % remaining) reports a reset that moves with the clock
  (or the epoch), so no reset or countdown is shown for it. A reset that passes without a newer measurement is
  shown as "—", never as a full balance (shared rule).
- **Attribution.** The reply has no account identifier and nothing non-secret links the CLI's account to the
  desktop app's. Measurements carry `UsageAttribution.antigravityCLI`: the row shows "agy CLI" next to the
  freshness, the tooltip says the Desktop account is not verified, and diagnostics print
  `attribution=antigravityCLI-desktopAccountNotVerified`.
- **Side effect of the tool itself.** Every `agy` start refreshes its own log, cache and conversation-summary
  files in `~/.gemini/antigravity-cli`. AgentSwoop never reads or writes those files, and `config.json` is not
  touched.

## Dashboard sources: Cursor and claude.ai (2.6.0; multi-account connections in 2.7.0, Experimental)

`WebUsage.swift` (parsing, connections, hub, provider) and `Sources/AgentSwoop/WebUsageSession.swift` (WebKit).
Neither provider offers an official personal usage API, so AgentSwoop reads the numbers the official account
dashboards show, the way those dashboards do, inside dedicated sessions the owner signs into:

- **Independent per-account sessions (2.7.0).** Each connected account owns its own persistent
  `WKWebsiteDataStore(forIdentifier:)` (not the default store, not Safari's or Chrome's, not the apps', and
  never shared with a different account). Existing v1 Cursor and claude.ai links (`cursor.json`, `claude.json`)
  migrate seamlessly without reauthentication by keeping their original `dataStoreID`; adding another account
  allocates a new `dataStoreID` and stores the catalog in `Usage/web/connections.json` (0600 in 0700). Cookies
  stay inside WebKit: AgentSwoop never reads the cookie store, never builds a header, never imports a browser
  profile, never reads `state.vscdb`, Claude's files or any Keychain item, and asks for no token.
  `UsageIndependenceTests` scans both files for all of this.
- **Connect & share (updated 2.7.1; owner-accepted in 2.8.0).** Profile menu › *Connect New `<service>` Account…*, *Use `<service>` (`a•••@example.com`)*,
  *Reconnect*, *Unlink*, or *Disconnect*; or the **Connect** link in an unlinked row (which also offers quick
  one-click reuse of already-connected accounts). Authentication, account identity, subscription detection, profile
  association and usage availability are tracked as independent states: an authenticated Free account can be
  connected and linked even when the dashboard exposes no numerical quota percentages (for example `claude.ai` Free
  accounts, whose `/api/organizations/{id}/usage` returns null windows and empty `limits: []`). Rows display
  actual available data, or `Free · Usage details unavailable` without fabricating 0 % or 100 %; upgrading a Free
  account to a paid plan is detected automatically on the next refresh without recreating the connection. Multiple
  profiles belonging to the same account may share one connection; different accounts use separate connections and
  never overwrite one another. Google blocks OAuth sign-in inside embedded web views (`disallowed_useragent`);
  attempts to navigate or open popups to `accounts.google.com` are stopped cleanly with guidance to use **Continue
  with email** (including Claude's verification code when opening the emailed link in an external browser), and the
  Google notice clears automatically once email sign-in advances past the login page or succeeds. CAPTCHAs and
  challenges are the owner's to complete; the user agent is never changed to get around them.
- **Reads & deduplication.** A windowless, short-lived web view loads only `https://<host>/robots.txt` and runs
  same-origin `fetch` calls in an isolated script world: Cursor `/api/auth/me` + `/api/usage-summary` +
  `POST /api/dashboard/get-sand-usage-status` + `/api/dashboard/v2/usage-status?scope=user`; claude.ai
  `/api/account` + `/api/organizations` + `/api/organizations/{id}/usage`. 25 s timeout, 256 KiB per reply,
  one read at a time. `WebUsageHub` deduplicates per unique connection (`service` + `dataStoreID`): at most one
  read per **10 min** (Cursor) or **5 min** (claude.ai) shared by every profile linked to that connection;
  failures back off from 60 s to 1 h; a rate-limit answer waits at least 15 min; a manual refresh may read again
  after 60 s. No linked connection: no request at all.
- **Attribution & isolation.** Numbers go only to profiles explicitly linked to that connection, and only while
  the signed-in dashboard account's SHA-256 digest equals the connection's digest (the raw id and full address
  are never stored). Switching a profile's connection changes its `UsageTarget.signature`, clearing cached numbers
  immediately so cross-account data can never linger. Another account signed in → "Unverified", never its numbers.
  Expired session → "Signed out · Reconnect" (isolated to that connection only).
- **Disconnect / Unlink.** Unlinking removes only that profile from a shared connection. Disconnecting forgets
  only that connection and deletes only its dedicated WebKit data store; other connected accounts, apps and
  browsers stay signed in.

### Cursor fields (undocumented dashboard endpoints; updated 2.6.1)

Cursor accounts use one of two billing schemas, determined from actual response evidence rather than plan name alone:

1. **Current unified weekly subscriptions (The X Subscription):** detected from `POST /api/dashboard/get-sand-usage-status` (`isUnified: true`) or `GET /api/dashboard/v2/usage-status?scope=user` (`availability: "available"` with `weeklyIncludedUsage`).
   - Displays **one** Weekly included-usage progress bar (remaining %, actual weekly `nextResetTimestampUtc` / `weeklyIncludedUsage.resetsAt`). Obsolete monthly `individualUsage.plan` fields from `/api/usage-summary` are suppressed.
   - Additional monthly usage (`monthlyUsage.usedCents` / `limitCents`, fallback `additionalUsageLimit.spentCents`) and prepaid credit balance (`prepaidAvailableCents`) are displayed as separate lines, never as quota bars.
   - If a unified subscription response is missing or malformed, AgentSwoop reports Unavailable instead of falling back to zeroed monthly placeholders.
2. **Legacy monthly plans:** detected when unified weekly indicators are absent (`isUnified: false` or endpoint absent).
   - `individualUsage.plan` (or `overall` when `plan` is absent) forms the Monthly / Period included bar, with independent **Cursor Models** (`autoPercentUsed`) and **Other Models** (`apiPercentUsed`) pools (duplicate single-pool aggregates are suppressed) and optional non-unified Grok Bot weekly allowance when present.
   - `individualUsage.onDemand` is shown as spending ("On-demand spend: $x of $y"). `teamUsage.*` is **never** substituted for personal usage.

Values outside 0…100 % or non-numeric are skipped; a reply without personal fields is "Unavailable". Field
semantics were cross-checked against CursorMeter, CodexBar (including #4545/#4695/#4593), cursorbar and usagenow (MIT); no code was copied.

### claude.ai fields (`/api/organizations/{id}/usage`, undocumented)

`five_hour` and `seven_day` (`utilization` = percent used, `resets_at`) form the general limit (falling back to
the structured `limits` array only when keyed window fields are absent); `seven_day_opus`, `seven_day_sonnet` and
other windows become model limits; `null` windows and `extra_usage` are skipped. The organization with a
`claude_max`/`claude_pro` capability is chosen, then one with `chat`. Plan detection inspects capabilities,
`analytics_subscription_plan` (`claude_free`, `claude_pro`, `claude_max`, `claude_ultra`, …), `plan_display_name`
and `billing_type`, independently of whether quota windows are present. Free accounts return empty `limits: []`
and null windows on `/usage` (and `claude.ai/settings/usage` redirects to `/upgrade`); AgentSwoop keeps them
connected, displays `Free · Usage details unavailable` with no fabricated percentages, and picks up paid windows
automatically if the subscription upgrades later.

The Cursor row keeps an **Open Dashboard** item in its menu (default browser, nothing sent).

## Scheduling

`UsageRefreshCoordinator` (main actor, fake-clock testable):

| Rule | Value |
| --- | --- |
| Codex interval | 5 minutes after the previous read **ended** |
| Antigravity interval | 5 minutes after the previous read **ended** (one small `agy` call); **10 minutes** once two reads in a row repeated the same percentages (2.5.0, below) |
| Claude cache interval | 45 seconds (a small local file); a linked claude.ai dashboard is read through the hub at most every 5 minutes |
| Dashboard interval (2.6.0) | Cursor 10 min, claude.ai 5 min per service, shared by every linked profile; backoff 60 s to 1 h; rate limit ≥ 15 min; manual refresh after 60 s |
| Concurrency | one subprocess at a time **across Codex and Antigravity**; one dashboard read at a time; up to four file reads |
| Overlap | never two refreshes for one profile |
| Startup | Codex profiles staggered by 3 s |
| Failure backoff | 60 s doubling to 30 min; success resets |
| Rate limit | the server's delay is honoured (default 15 min, bounded 1 min to 1 h), also for manual refresh |
| Manual refresh | per profile, 5 s cooldown, never bypasses a rate-limit pause |
| Sleep | no catch-up burst; one refresh per profile after wake |
| Wake | 8 s hold, then Codex profiles 4 s apart; reads that straddled the sleep are cancelled and their late answers dropped; the quiet Antigravity cadence starts over |
| Watchdog | 40 s; a provider that ignores cancellation cannot hold the coordinator |
| Unavailable provider | no request at all, re-checked every 10 min |
| Switches | monitoring, Codex, Claude (incl. claude.ai), Antigravity, Cursor (Settings); off means no process and no read |

Countdowns and "updated ... ago" are recomputed from the clock every 30 s, independent of any
network or process.

**Quiet cadence (2.5.0).** Every `agy` start writes a log file of about 13 KB under
`~/.gemini/antigravity-cli/log` (the tool's own state, which AgentSwoop never deletes). At the
5-minute cadence that is up to 288 files, about 3.9 MB, per day. After two consecutive reads with
identical used percentages the next read waits 10 minutes, which is still inside the 15-minute
freshness window, so numbers never turn stale because of it. A changed percentage, a wake or a manual
refresh returns to 5 minutes. Codex keeps its 5-minute cadence (its subprocess writes into the profile's
own `CODEX_HOME`, see below).

## Interface

- Since 2.2.1 every window is one aligned line of fixed columns: window, bar (100 pt), remaining
  percentage ("72%"), reset countdown ("2h 13m"). Compact freshness ("just now", "Stale - 1 h ago")
  and the refresh button sit at the end of the first line; the full wording ("72% left", "Resets in
  ...", "Updated ...") is the tooltip and the accessibility label. The plan is a column in the
  profile's header row. Model-specific limits are under "Additional limits (n)"; credits only when
  reported. A stale measurement is orange; a window past its reset shows "-" and a short notice.
- Without numbers, one short status line replaces the old paragraphs ("Usage: not set up",
  "Set up - waiting for Claude Code", "Unavailable - timed out", "Unverified - same account"). The
  full sentence is the tooltip. A Claude profile that is not set up gets a direct **Set Up** link
  in that line; it opens the same plan-and-consent dialog as the profile menu. Nothing changes
  without confirmation. The ~/.claude folder is shared by the default Claude Desktop and Claude
  Code profiles, and the plan and the removal dialog both say so.
- Settings: "Usage monitoring" (switches, Refresh All Now, per-profile status, Copy Usage
  Diagnostics). Diagnostics contain states and counts only; no ids, paths, tokens or numbers.
- EN, RU and UZ-Latn for every string, including the setup plan and its errors.
- No automatic account switching, recommendation or reordering by remaining quota.

## Menu bar indicator (2.5.0)

Settings › Menu bar and notifications › **Menu bar indicator** (default: **Icon only**, which is also what
every existing install gets: nothing was stored before).

| Mode | What appears beside the AgentSwoop icon |
| --- | --- |
| Icon only | nothing |
| Icon with a low-usage marker | a coloured dot when any monitored window is at or below the warning level on a **fresh** reading (orange: warning; red: critical or exhausted). Only last-known values that are low show a grey hollow circle |
| Icon with one window's remaining % | e.g. `42%` for the profile window chosen in Settings |
| Icon with the lowest of chosen windows | the lowest remaining % among the windows ticked in Settings |

Honesty rules (all unit-tested with synthetic readings): a last-known value is shown as `~42%` in the
secondary colour and never coloured as a current warning; a window past its reset time, a missing reading
or an unavailable provider is shown as `—`, never as 0 % or 100 %; `*` after the number means some chosen
windows have no current reading; Antigravity numbers say in the tooltip that they come from the CLI and
are not verified as the Desktop account's. The indicator is rebuilt from readings already in the store: it
starts no request, switches no account and has no effect on Open. Colours are system colours (light and
dark). The only timer is a 60-second re-check, present only while an indicator is shown, so a reading that
ages into stale is marked even when nothing new arrives.

## Notifications (2.5.0)

Off by default. **macOS permission is requested only when you switch "Usage notifications" on**
(`requestAuthorization([.alert])`, no sound or badge). If macOS refuses, the switch stays off and Settings
says so, with a button that opens the system notification settings.

| Event | Rule |
| --- | --- |
| Warning | a window's remaining % drops to the warning threshold (default 30 %) |
| Critical | drops to the critical threshold (default 10 %) |
| Exhausted | reaches 0 % |
| Recovered | a **new, fresh** reading is healthy after the window was critical or exhausted. The passing of a reset time alone never produces it: such a window simply has no number until a reading arrives |

Each category can be switched off; warning and critical thresholds are configurable (critical is always
below warning). Rules, all covered by `UsageAlertEngineTests` and `UsageAlertControllerTests`:

- A notification needs a **new measurement** (newer than the last one seen for that window) that is
  **fresh**. Stale values, failed attempts and unchanged readings never notify.
- It fires when the level gets **worse**; staying below a threshold is silent. Going from healthy straight
  to critical sends one critical notification, not two. A 2-point margin keeps a number wobbling around a
  threshold from repeating.
- The first reading of each window after launch is only a baseline, so starting the app, or switching
  notifications on while a window is already low, announces nothing.
- After a wake, events are held for 45 seconds and sent together. More than two at once become two
  notifications and one summary.
- The identifier is stable per profile window, so a newer notification replaces the older one.
- The text names the provider, the profile and the window ("Codex · Work", "5h window: 12% left. Resets in
  1h 1m"). Antigravity says "agy CLI" and that the numbers are not verified as the Desktop account's.
  It never contains an email address, a path, a token or a diagnostic.

### Delivery with the locally signed application

The notification centre call sits behind `UsageNotificationDelivering`; tests use a fake and never show a
notification or a permission prompt. Whether macOS delivers banners for the ad-hoc signed development bundle
could **not** be verified on the owner's Mac without switching notifications on, which needs the owner's
consent (a system prompt). It is on the manual acceptance list: Settings › Usage notifications › on › allow ›
**Send test notification**. If macOS does not deliver for an ad-hoc signed bundle, that is a platform
limitation of the development signature; no workaround (such as AppleScript notifications or another
process) is attempted.

## Verification status

| Area | Status |
| --- | --- |
| Codex limits for both configured profiles through the production provider and resolver | **Verified live** (2026-12-06): two profiles, two distinct accounts, plus and free plans, windows and resets parsed |
| Codex failure modes (signed out, API-key login, wrong home, no home evidence, no evidence, stray children, hang, EOF, oversized frame) | Simulated with a fake `codex` script |
| Claude helper (concurrency, older-never-replaces-newer, wrong config folder, wrong session class, bad input) | Simulated: the real script run in `/bin/sh` with synthetic input |
| Claude setup, chaining, rollback, consent, stale plans, refusal cases | Simulated in temporary folders (the owner's real settings were never touched) |
| Scheduling, backoff, rate limits, wake | Simulated with a fake clock and scripted providers |
| statusLine `rate_limits` fields | Documented: they appear in the installed Claude Code runtime's own statusLine help text |
| Menu bar indicator modes, stale and missing handling, notification thresholds, deduplication, confirmed recovery, wake bursts, permission denial, settings persistence (2.5.0) | Simulated with synthetic readings and a fake notification centre (`UsageAlertsTests`) |
| Delivery of a real macOS notification and the indicator in the real menu bar (2.5.0) | **Not verified**: needs the owner's consent and a manual check |
| Owner-authorized statusLine setup of `~/.claude` (AS-009) | **Applied live** through `StatusLineSetupService` (backup, byte-preserving, only `statusLine` added) |
| Terminal CLI invokes the helper | **Verified live** (scratch `CLAUDE_CONFIG_DIR`): helper runs, `CLAUDE_CODE_ENTRYPOINT=cli`; no `rate_limits` while the CLI is signed out |
| Desktop-embedded statusLine invocation | **Verified live: never invoked** (headless stream-json runtime) |
| Cursor and claude.ai dashboard parsing, attribution, links, cadence, navigation limits | Simulated (`WebUsageTests`) |
| Live dashboard numbers | **Needs the owner's sign-in** in the Connect window (AgentSwoop never enters credentials) |
