# AS-009 report: Cursor and Claude usage monitoring

Starting point: `main` at `79deadb`, installed AgentSwoop **2.5.0 (13)**. Result: AgentSwoop **2.6.0 (build 14)**,
commits `3f9d899`, `0011e50`, `daa7848`, `36b582d` and the commit that adds this report. Evidence labels: **live**
(observed on this Mac), **static** (code and binary reading), **simulated** (XCTest with synthetic data).

## Verdict

**Implemented and installed; real numbers need one owner action per service.**

- Cursor and claude.ai usage are now read from the official account dashboards inside AgentSwoop's own WebKit
  session (Experimental). The pipeline is complete, tested and installed, but **no live Cursor or claude.ai number
  was observed**: that requires the owner to sign in once in the Connect window, which AgentSwoop (and the agent)
  must not do on the owner's behalf.
- The authorized Claude statusLine change was applied to `~/.claude/settings.json` through the existing setup
  service, with a private backup. The terminal CLI **does** invoke it (verified live), but the CLI on this Mac is
  **signed out** ("Not logged in · Run /login"), so it cannot report `rate_limits` until the owner signs it in.
- **Claude Desktop never invokes the statusLine** (verified live and statically). Desktop rows now say
  "Usage: not connected" with a Connect link to the claude.ai usage page instead of waiting forever.

So the installed app shows the correct states today ("not connected" with Connect, "not set up"/"waiting"), and
shows real quota bars as soon as the owner completes the Connect step below.

## Cursor: reviewed implementations

All six projects are MIT-licensed. They were cloned shallowly into a scratch folder and read; nothing was built,
installed or executed. No code was copied, so no attribution file is needed; the review is credited in
`docs/CURSOR_PROVIDER.md` and `WebUsage.swift`.

| Project | Interface | Authentication | Pools, period, free plans |
| --- | --- | --- | --- |
| CursorMeter (Swift) | `cursor.com/api/usage-summary`, `/api/auth/me`, `/api/usage` (legacy), dashboard POST endpoints | `WKWebView` sign-in, then **extracts cookies** into an ephemeral `URLSession` (`WorkosCursorSessionToken`); optional `state.vscdb` reader | `autoPercentUsed` = Cursor Models, `apiPercentUsed` = Other Models; `billingCycleEnd` reset; request-based legacy plans via `/api/usage`; 204 on `/api/auth/me` = expired |
| CodexBar (Swift) | same summary plus usage events, "sand"/unified weekly pools, team spend | Cursor.app token from `state.vscdb` (incl. Keychain-encrypted variant) → cached cookie → **browser cookie import** → stored session | monthly primary + Auto/API breakdown; on-demand in USD; team pools labelled separately |
| AgentMeter (Swift) | `/api/usage-summary` | reads `cursorAuth/accessToken` from `state.vscdb` and rebuilds the cookie | plan percentage only |
| cursorbar (Swift) | summary, filtered usage events, user profile | session credentials from the token provider (local state) as a `Cookie` header | `plan`, `onDemand`, `overall` (enterprise), cents |
| usagenow (Swift) | `/api/usage-summary` | non-persistent `WKWebView` sign-in, then **extracts allowlisted cookies** into the Keychain | `plan`/`overall` only, team pools never substituted, Auto/API not averaged |
| cursor-usage-tracker (TypeScript) | `/api/usage`, `/api/auth/stripe`, `api2.cursor.sh` `GetCurrentPeriodUsage` | token from `state.vscdb` | tier from Stripe status; prepaid balance from `customerBalance` |

Findings: there is still **no official personal usage API** (the Admin API is team-only). Every client uses the
undocumented dashboard endpoints; they disagree only on authentication. All of them either read Cursor's local
credentials, import browser cookies, or extract the cookies of an embedded sign-in, which the AS-009 rules forbid.
Compatibility with the installed Cursor (3.32.25) is not the question: the dashboard endpoints are server-side and
independent of the app version. Safely reusable patterns: the embedded official sign-in, the field semantics, 204 as
an expiry signal, ignoring team pools for personal usage, defensive decoding.

## Selected mechanism (Cursor and claude.ai)

Reading the dashboard **inside** a dedicated WebKit session, so no credential ever leaves it:

1. `WKWebsiteDataStore(forIdentifier:)`, one per service: persistent, separate from the default store, Safari,
   Chrome and the apps. AgentSwoop never touches its cookie store.
2. Connect window: the official sign-in page; top-level navigation limited to HTTPS on the provider's and identity
   providers' hosts. The owner signs in, presses Check Sign-in, sees the masked account, ticks profiles, confirms.
3. Background read: windowless, short-lived web view that may only load `https://<host>/robots.txt`, then same-origin
   `fetch` (paths must start with `/api/`) in an isolated script world. 25 s, 256 KiB per reply, one at a time.
4. `WebUsageHub`: one read per service per 10 min (Cursor) / 5 min (claude.ai), shared by all linked profiles;
   backoff 60 s → 1 h; rate limit ≥ 15 min; manual refresh after 60 s.
5. Attribution: only linked profiles, only while the signed-in account's SHA-256 digest equals the linked one.
   The link file stores the digest, a masked address, profile ids and a date (0600 in 0700).

Compliance and security evaluation: the endpoints are undocumented and may change (hence **Experimental**, defensive
parsing, "Unavailable" on schema change). The reads are what the dashboard itself does for the signed-in owner, at a
lower rate than a person keeping the page open; no CAPTCHA, challenge or provider restriction is bypassed and the user
agent is not changed (Google may refuse embedded sign-in; e-mail sign-in works). No inference is caused.

Cursor fields: plan, included usage (used/limit cents or reported %), **Cursor Models** and **Other Models** pools,
billing-period reset, on-demand spend ("$x of $y", shown as spending, never as a quota), unlimited plans without a
percentage, `overall` only when `plan` is absent; team pools never substituted. Values outside 0…100 % are dropped.

**Actual Cursor values observed: none** (the owner has not signed in to the dedicated session).
**Account attribution:** explicit link required; the Cursor desktop account cannot be read without its credentials,
so the dashboard account is never silently assigned.

## Claude

### Configuration change (owner-authorized)

| Item | Value |
| --- | --- |
| Folder | `~/.claude` (no `CLAUDE_CONFIG_DIR`; shared by the default Claude Desktop and Claude Code profiles) |
| Profiles | `claude-desktop` and `claude-code` "Main account", both `isolation: system` → scope `default` |
| Existing statusLine | none (plan `install`; nothing to chain) |
| Change | `statusLine` member added, every other byte preserved; verified JSON-equal outside `statusLine`; mode 0644 kept |
| Command | AgentSwoop helper `~/Library/Application Support/AgentSwoop/Helpers/claude-statusline.sh --scope default --config ~/.claude --cache …/Usage/claude/default` |
| Backup | `~/Library/Application Support/AgentSwoop/Usage/claude/default/backups/settings-<UTC stamp>.json` (0600, 274 bytes = original) |
| Setup record | `…/Usage/claude/default/setup.json` (0600) |
| Rollback | Claude Code profile menu › **Remove Usage Monitoring…** (deletes only the entry AgentSwoop added), or copy the backup back |
| How | `LiveClaudeStatusLineSetup` (gated by `AGENTSWOOP_LIVE_CLAUDE_SETUP=apply`) calling the production `StatusLineSetupService.plan/apply` with consent created from that exact plan; the consent dialog itself was not weakened |

Digest of the settings file: before `6fdf2737…`, after `69182b59…`. The file contents were never printed.

### Pipeline verification

| Step | Result |
| --- | --- |
| Terminal CLI loads the statusLine and invokes the helper | **Live**: scratch `CLAUDE_CONFIG_DIR` with the real helper and a capture chain; invoked twice in 20 s, `CLAUDE_CODE_ENTRYPOINT=cli`, config dir passed |
| Helper receives `rate_limits` | **Not yet**: the input had no `rate_limits` (documented as present only for signed-in subscribers after the first API response). The owner's terminal CLI reports "Not logged in" with a clean environment, also outside the agent's sandbox |
| Cache ownership and permissions | `Usage/claude/default` 0700, files 0600 (created by setup); record files are written 0600 by the helper (covered by existing simulated tests) |
| Profile and session class selection | scope `default`, class from `CLAUDE_CODE_ENTRYPOINT` (`cli` vs `claude-desktop`) |
| Workspace trust | required by the CLI's statusLine runner; this repository is trusted |
| Runtime reload | settings changes are picked up by running CLI sessions; Desktop sessions load user settings but never run the command |
| Claude Desktop | **Never invokes statusLine (live + static)**: Desktop starts the embedded runtime with `--input-format/--output-format` over stdio; the statusLine runner exists only in the terminal UI component. After setup, this Desktop session made many API calls and no `desktop.json` appeared |
| Real numbers in AgentSwoop | **Not yet** (no source has data until the owner signs in somewhere) |

Ground truth for comparison, read from the Claude Desktop host's own usage tool during this session: plan **Pro**,
5-hour window **67 % used**, weekly (all models) **81 % used**. These numbers are only available inside Desktop
sessions and are not a source AgentSwoop can use.

Account check: the CLI's `~/.claude.json` account and this Desktop session's account are **the same** (UUID
equality only; nothing printed). Sharing a folder alone was not taken as proof. No cross-session sharing of numbers
was implemented: the claude.ai link is explicit per profile instead.

### Desktop alternative implemented

GitHub issues #83534 and #41456 could not be read in this session (budget); the conclusion rests on direct
observation of the installed Desktop runtime instead. No supported Desktop extension exposes quota data to other
applications. Implemented: the **claude.ai usage page** in AgentSwoop's own web session (`/api/account`,
`/api/organizations`, `/api/organizations/{id}/usage`: `five_hour`, `seven_day`, model windows, `utilization`,
`resets_at`). Claude OAuth tokens, Keychain items and Claude.app are never touched. A Claude row shows the newer of
the statusLine record and the dashboard, named by source.

## Interface (464 pt popover unchanged)

- Cursor row: "Usage: not connected · **Connect**"; after linking: Period / Cursor Models / Other Models lines with
  bars, remaining %, reset countdown, "cursor.com" next to the freshness, on-demand spend line, plan column.
- Claude Desktop row: "Usage: not connected · **Connect**" (claude.ai). Claude Code row: unchanged Set Up / waiting.
- Profile menu: Connect / Reconnect / Disconnect `<service>` Usage; Cursor also keeps Open Dashboard.
- States: not connected, signed out · Reconnect, unverified (another account signed in), stale, reset passed,
  unavailable (schema change), rate limited. Settings: Cursor switch, dashboard explanation, link counts in
  diagnostics. EN, RU, UZ-Latn for all 40 new strings (4 obsolete Cursor strings removed; 641 keys).

## Tests and times

| Run | Result | Time |
| --- | --- | --- |
| Focused usage suites during development | pass (90 tests) | about 17 s |
| `WebUsageTests` (15 new: Cursor paid/free/unlimited/team-only/malformed/expiry, claude.ai windows/org choice/signed out, link attribution and account switch, private link store, hub cadence/backoff/cooldown, no request without link, Desktop not-connected and newer-source rule, navigation limits, presentation) | pass | < 1 s |
| Fast tier (`check-fast.sh`) | pass (331 tests, 2 live probes skipped) | about 42 s |
| Usage UI renders (popover and settings, EN/RU/UZ, light/dark) | pass (192) | about 1 min 21 s |
| Full tier (`check.sh --require-xctest`): native XCTest, universal Debug/Release, Archive, signatures, audits | pass (331 tests, 2 live probes skipped) | 12 min 16 s |

Updated, not weakened: `UsageIndependenceTests` replaced the AS-007 assertions "Cursor has no usage target / no
refresh" (now intentionally false) with stronger ones: no cookie-store access, no `Cookie`/authorization header,
no `URLSession`, no `state.vscdb`, no browser cookie files, no Keychain, no user-agent change, no default or
non-persistent store in the web-usage files; same-origin `/api/` reads only; navigation restricted; launch files
know nothing about dashboard usage. `VersionIndependenceTests` unchanged and passing. One capability assertion
moved from "Cursor usage unavailable" to "experimental". The audit also flagged a concrete process id in the AS-008
report, which was replaced by a description.

## Build and installation

- Version 2.6.0, build 14 (`Info.plist`, Xcode project, README, DMG name). `build/release/AgentSwoop.app`
  signature verified before installation.
- Rollback copy of 2.5.0 (13): `~/Library/Application Support/AgentSwoop/Backups/app-2.5.0-build13/AgentSwoop.app`.
- Only AgentSwoop was quit (AppleScript `quit` addressed to AgentSwoop), the bundle in `/Applications` replaced with
  `ditto`, the installed signature verified again, and the app relaunched; a new AgentSwoop process is running.
  CodexSwoop.app and every other application were untouched.
- Registry after relaunch: Claude Desktop, Claude Code, Antigravity and Cursor profiles plus both Codex profiles,
  i.e. all six profiles, unchanged.
- Visual check of the installed popover was not performed: the menu-bar app is not reachable through the
  available desktop-automation index. The same views are covered by the 192 render tests above. The rows show
  "not connected · Connect" until the owner connects; no simulated value is displayed as live data.

## Remaining owner actions

1. **Cursor numbers:** Cursor row › Connect (or profile menu › Connect cursor.com Usage…), sign in with e-mail,
   press Check Sign-in, keep "Cursor · Main account" ticked, press Use for Selected Profiles.
2. **Claude Desktop numbers:** Claude Desktop row › Connect, sign in to claude.ai, Check Sign-in, tick "Claude
   Desktop · Main account" (and "Claude Code · Main account" if wanted), confirm.
3. **Claude Code CLI numbers (optional):** run `claude` in a terminal and `/login`; the statusLine is already set
   up and will record after the first reply.

## Preservation

- Only `~/.claude/settings.json` › `statusLine` was changed (authorized); no other setting, permission, account or
  credential was read or changed. The settings file contents were never printed.
- No Claude, Codex, Cursor or Antigravity process was quit, restarted, signed out or reconfigured; the active Claude
  Code session continued throughout. Verification CLI sessions were the agent's own, ran with a scratch
  configuration or no prompt, sent **no prompt** and exited with `/exit`. No inference request was generated.
- All six profiles (2 Codex, Claude Desktop, Claude Code, Antigravity, Cursor) unchanged. No release published,
  nothing pushed.
