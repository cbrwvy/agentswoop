# AS-010 report: Fix Cursor quotas and Claude authentication

Starting point: `main` at `8c7f127`, installed AgentSwoop **2.6.0 (build 14)**.
Result: AgentSwoop **2.6.1 (build 15)**, commits `31a41c5`, `8d114ce`, and the commit adding this report.
Evidence labels: **live** (observed on this Mac against AgentSwoop's existing WebKit session), **static** (code, docs and response-schema inspection), **simulated** (XCTest and offscreen UI renders with sanitized synthetic fixtures).

## Overall verdict

**Cursor quota defect fixed and verified live; Claude sign-in flow fixed and ready for owner email sign-in; AgentSwoop 2.6.1 (15) built, verified and installed.**

- **Cursor (verified live):** AgentSwoop now reads the current unified weekly subscription endpoints (`POST /api/dashboard/get-sand-usage-status` and `GET /api/dashboard/v2/usage-status?scope=user`) inside the existing authenticated WebKit session without requiring a new login. The parsed and presented output matches the official Cursor dashboard on every field: **Premium**, **1** quota pool (**Weekly**, 100% used / **0% remaining**, resetting **2026-12-08T15:00:05Z**), **Additional monthly usage: $0.00**, and **Credit balance: $0.00**.
- **Claude (implemented, awaiting owner sign-in):** Identified two real causes of sign-in failure inside the Connect window: (1) Google blocks OAuth 2.0 in embedded user agents (`WKWebView`, `disallowed_useragent`) with no officially supported system-browser session handoff into a separate `WKWebView`, and (2) `SignInNavigationGuard` had an inverted `isMainFrame` guard that cancelled provider subframes (including Cloudflare verification frames) and lacked a `WKUIDelegate` for popup flows. Fixed the navigation/popup guard, surfaced Claude's official **Continue with email** + external-browser **verification code** flow upfront and on any Google OAuth attempt, and added a **Back to Sign-In** recovery control. Live Claude usage retrieval has not occurred yet because the owner has not signed in to `claude.ai` inside AgentSwoop's dedicated session.

## Starting and final commits

- Starting commit: `8c7f127` (`docs: AS-009 report`)
- Implementation commit: `31a41c5` (`fix: Cursor unified weekly quotas, separate balances, and Claude sign-in UX`)
- Version bump commit: `8d114ce` (`chore: version 2.6.1 (build 15)`)
- Report commit: `docs: AS-010 report` (HEAD on `main`; not pushed or published)

## Root cause of incorrect Cursor quotas

In 2.6.0, `BackgroundReader` fetched only `GET /api/auth/me` and `GET /api/usage-summary`. On accounts migrated to Cursor's **The X Subscription** (Plus, Premium, Super, Ultra), `/api/usage-summary` still returns a legacy monthly structure with zeroed counters (`used: 0`, `limit: 4615`, `autoPercentUsed: 0`, `apiPercentUsed: 0`, `totalPercentUsed: 0`) and a monthly `billingCycleEnd` (`2027-01-01T00:00:00Z`, ~25 days away), even when the real weekly included pool is completely exhausted.

Confirming against Cursor's documentation (`cursor.com/docs/models-and-pricing` and `cursor.com/docs/account/pricing/legacy-cursor-plans`), CodexBar (#4545, #4695, #4593), and a read-only same-origin inspection of the existing authenticated WebKit session:

- `POST /api/dashboard/get-sand-usage-status` (empty JSON body `{}`) is the read-only dashboard query returning `isUnified: true`, `cursorPlanName: "Premium"`, `usagePercent: 100`, `currentPeriodStart`, `nextResetTimestampUtc: "2026-12-08T15:00:05.433Z"`, `prepaidAvailableCents: "0"`, and `additionalUsageLimit`.
- `GET /api/dashboard/v2/usage-status?scope=user` is the read-only dashboard query returning `availability: "available"`, `weeklyIncludedUsage` (`usedCents: 4616`, `budgetCents: 4615`, `resetsAt: "2026-12-08T15:00:05.433Z"`), and `monthlyUsage` (`usedCents: 0`, `limitCents: null`, `resetsAt: "2027-01-01T00:00:00.000Z"`).
- Note that the owner's `/api/usage-summary` returned `"membershipType": "premium"` (without a `"unified_"` prefix), confirming that subscription structure must be determined from actual response evidence (`isUnified: true`, `weeklyIncludedUsage`), not plan-name prefixes alone.

## Actual Cursor usage before and after the fix

Verified live on 2026-12-06 using AgentSwoop's existing authenticated WebKit data store (`WKWebsiteDataStore(forIdentifier:)`):

| Field | Official Cursor Dashboard | AgentSwoop 2.6.0 (Before) | AgentSwoop 2.6.1 (After, Live) |
| --- | --- | --- | --- |
| Plan | Premium | Premium | Premium |
| Quota pools shown | 1 (Weekly included) | 3 (Period, Cursor Models, Other Models) | 1 (Weekly included) |
| Used percentage | 100% | 0% (all 3 rows) | 100.0% |
| Remaining percentage | 0% | 100% (all 3 rows) | 0.0% (exhausted red visual state) |
| Quota period | Weekly | Period (monthly cycle) | Weekly (`durationMinutes: 10080`) |
| Reset timestamp | December 8, 2026 | ~25 days (2027-01-01) | `2026-12-08T15:00:05Z` |
| Additional spending | $0 | Not shown (`onDemand.enabled: false`) | Additional monthly usage: `$0.00` (separate line) |
| Credit balance | $0 | Not shown | Credit balance: `$0.00` (separate line) |
| Link attribution | Linked account | Linked account | Verified (`linkDigestMatches=true`, same masked account) |

## Supported subscription schemas

`CursorWebUsage.parse(_:now:)` determines the active schema from actual response evidence:

1. **Current unified weekly subscriptions (The X Subscription):** triggered when `sand.isUnified == true`, `v2usage.availability == "available"` with `weeklyIncludedUsage` / `weeklyIncludedStatus`, or a `unified_` membership prefix. Emits a single `weekly_included` window (`10080` min, explicit **Weekly** label, remaining %, weekly reset timestamp; trial expiry is never misrepresented as a recurring reset), plus separate non-quota lines for **Additional monthly usage** (preferring `v2usage.monthlyUsage`, falling back to `sand.additionalUsageLimit` or enabled `onDemand`) and **Credit balance** (`sand.prepaidAvailableCents`).
2. **Legacy monthly subscriptions:** triggered when unified indicators are absent (`sand.isUnified == false` or unavailable for legacy tiers). Emits a **Monthly** (27–32 day cycle) or **Period** included window, independent **Cursor Models** (`autoPercentUsed`) and **Other Models** (`apiPercentUsed`) pools, optional non-unified **Grok Bot** weekly window when explicitly reported, and separate **On-demand spend** / **Credit balance** lines. `teamUsage` is never substituted for personal usage.
3. **Unknown, ambiguous, or malformed schemas:** if a unified response lacks a valid weekly percentage, if `isUnified` is malformed, if a weekly endpoint returns malformed 2xx content, or if a modern X Subscription tier returns only a zeroed legacy placeholder without weekly endpoint data, AgentSwoop returns `.unusable` (Unavailable) instead of displaying invented 100% remaining values.

## Duplicate quota removal

- Unified weekly subscriptions suppress all legacy `individualUsage.plan` rows (`Period`, `Cursor Models`, `Other Models`), leaving exactly one **Weekly** included-usage progress bar.
- Legacy single-pool responses that repeat the aggregate `totalPercentUsed` in a single sub-pool field (`autoPercentUsed` or `apiPercentUsed`) suppress the duplicate bar rather than displaying one aggregate quota twice.
- Legitimate independent windows (two-pool legacy `Cursor Models` + `Other Models`, non-unified `Grok Bot` weekly pool, and Claude `five_hour` + `seven_day` + model-specific windows) are preserved.
- `ClaudeWebUsage.parse` also excludes `extra_usage` billing metadata from being parsed as a model quota window.

## Claude authentication findings

1. **Google OAuth embedded restriction:** Google rejects OAuth 2.0 authorization inside embedded web views (`WKWebView`) with `disallowed_useragent` per RFC 8252 and Google's native-app OAuth policy.
2. **No supported Google system-browser handoff for `claude.ai`:** `claude.ai` does not offer a third-party callback or session handoff from Safari/Chrome into an isolated `WKWebsiteDataStore`. Opening Google Sign-In in Safari/Chrome only authenticates that external browser and does not authenticate AgentSwoop's dedicated session; no fake handoff, cookie extraction, or user-agent spoofing was implemented.
3. **Navigation guard defect fixed:** In 2.6.0, `SignInNavigationGuard.decidePolicyFor` inverted `action.targetFrame?.isMainFrame != false`, which cancelled subframes outside `signInHosts` (such as Cloudflare verification iframes `https://challenges.cloudflare.com`) while failing to enforce top-level host checks, and had no `WKUIDelegate` to handle `window.open` popups.
4. **Supported official flow (`Continue with email`):** Per Anthropic's official login documentation (`support.claude.com/en/articles/13189465-log-in-to-your-claude-account`), entering the same email address via **Continue with email** works even for accounts that normally use **Continue with Google**—without changing the Google password, disabling passkeys, unlinking Google, or creating a new account. When the emailed login link is opened in an external browser (a separate browser session from AgentSwoop's Connect window), Claude displays a **verification code** to enter directly into the `claude.ai` sign-in page inside AgentSwoop.

## Implemented login flow

- Fixed `SignInNavigationGuard` so provider subframes are allowed while top-level navigations and `window.open` popups (`WKUIDelegate`) are evaluated by `WebUsageService.signInNavigationDecision(for:)`.
- Added `WebSignInNavigationDecision.blockedEmbeddedGoogleOAuth` detection for `accounts.google.com` and `disallowed_useragent` URLs: clicking **Continue with Google** cancels the blocked Google navigation cleanly (preventing dead-end Google 403 screens) and displays localized guidance (`EN`, `RU`, `UZ-Latn`) explaining why embedded Google sign-in is blocked and how to sign in with **Continue with email** + verification code.
- Made Claude's email sign-in instructions discoverable immediately in the Connect window intro and signed-out state, and added a **Back to Sign-In** recovery button.
- Updated `UsagePresentation` so an expired `claude.ai` dashboard session shows `Signed out · Reconnect` cleanly alongside Cursor.
- Preserved full multi-profile linking: `WebUsageService.claude.linkableProviders` covers both **Claude Desktop** and **Claude Code CLI**, sharing one cached `WebUsageHub` read every 5 minutes when the owner links both profiles.

## Actual Claude usage verification

- **Live claude.ai dashboard usage:** Not yet observed, because AgentSwoop's dedicated `claude.ai` session is not signed in and AgentSwoop/the agent must never sign in on the owner's behalf or extract credentials from browsers or Claude apps.
- **Pipeline & multi-profile verification (simulated):** Covered by `WebUsageTests` (`five_hour`, `seven_day`, model-specific limits, `extra_usage` exclusion, plan extraction, actual `resets_at`, `claude.ai` source label, and explicit linking to both Claude Desktop and Claude Code CLI profiles).
- **Existing Claude statusLine setup:** Verified preserved intact in `~/Library/Application Support/AgentSwoop/Usage/claude/default/` (`setup.json` and backup untouched).

## Remaining owner actions

1. **Verify Cursor visually in the AgentSwoop menu bar popover:** Open AgentSwoop 2.6.1 from the menu bar; Cursor · Main account should automatically refresh using the preserved session and display **Premium**, one **Weekly** bar at **0%** remaining (resetting Dec 8, 2026), **Additional monthly usage: $0.00**, and **Credit balance: $0.00**.
2. **Connect Claude dashboard usage:** Click **Connect** on the Claude Desktop row (or profile menu › **Connect claude.ai Usage…**), enter your email address under **Continue with email** (do not use Continue with Google; use the same email address as your Claude account), click the emailed link in your browser to reveal Claude's **verification code**, enter that code in the Connect window, press **Check Sign-in**, tick **Claude Desktop · Main account** (and **Claude Code · Main account** if you want the same dashboard limits shown on both), and press **Use for Selected Profiles**.

## Test results

| Suite | Result | Details |
| --- | --- | --- |
| Fast tier (`./scripts/check-fast.sh`) | PASS | Lint, 653 localization keys (1,968 forms EN/RU/UZ-Latn), project consistency, 0 security findings, 339 `AgentSwoopCoreTests` (2 live probes skipped, 0 failures) |
| `WebUsageTests` | PASS | 23 tests (unified weekly, legacy monthly, mixed obsolete monthly fields, 100% used / 0% remaining, percentage direction, weekly reset & trial expiry, duplicate suppression, separate spend & credit balance, unknown/malformed fail-closed, pinned data-store UUID persistence, Google embedded OAuth handling, Claude email guidance in EN/RU/UZ-Latn, multi-profile Claude Desktop + CLI linking) |
| `UsageIndependenceTests` & `VersionIndependenceTests` | PASS | Unweakened (strengthened `UsageIndependenceTests` to assert `signInNavigationDecision`, `blockedEmbeddedGoogleOAuth`, and `uiDelegate`) |
| Offscreen Usage UI renders (`./scripts/check-usage-ui.sh`) | PASS | 216 renders (18 states including `cursor-unified-exhausted` and `cursor-legacy-monthly`, EN/RU/UZ-Latn, narrow & normal width, Light/Dark); column widths refined inside the 464 pt popover so source labels (`cursor.com`) and UZ/RU/EN countdowns render without truncation |
| Full release tier (`./scripts/check.sh --require-xctest`) | PASS | 107 `CodexSwoopCoreTests` + 339 `AgentSwoopCoreTests` (both SwiftPM and native Xcode), 101 Python tests, CoreChecks, branding/icons, universal Debug/Release, unsigned Archive, local ad hoc signature checks, 0 security audit findings |

## Build and installation status

- Version incremented to **2.6.1 (build 15)** across `Resources/Info.plist`, `AgentSwoop.xcodeproj/project.pbxproj`, `scripts/release_artifact.py`, and `README.md`.
- Rollback copy of **2.6.0 (build 14)** preserved at `~/Library/Application Support/AgentSwoop/Backups/app-2.6.0-build14/AgentSwoop.app` (verified signature). Earlier backups and `/Applications/CodexSwoop.app` remain untouched.
- Only AgentSwoop was quit cleanly via AppleScript, `/Applications/AgentSwoop.app` replaced with `ditto` from the verified `build/release/AgentSwoop.app`, code signature re-verified (`codesign --verify --deep --strict`), and AgentSwoop relaunched with a clean environment (`env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin open /Applications/AgentSwoop.app`).
- Post-install verification confirmed AgentSwoop **2.6.1 (15)** running, all 6 profiles intact (2 Codex + Claude Desktop, Claude Code CLI, Antigravity, Cursor), and `--diagnostics` clean.

## Preservation confirmations

- **Existing Cursor authentication preserved:** `WebUsageService.cursor.dataStoreIdentifier` (the fixed per-service UUID pinned in `WebUsage.swift` and `WebUsageTests.swift`), `~/Library/WebKit/io.github.cbrwvy.agentswoop/WebsiteDataStore`, and `~/Library/Application Support/AgentSwoop/Usage/web/cursor.json` were preserved untouched across the update and verified live without re-login. No cookies, tokens, or credentials were extracted or read.
- **Active sessions not interrupted:** No Codex, Claude Desktop, Claude Code, Cursor, or Antigravity application or session was quit, restarted, signed out, or reconfigured. Existing Claude `statusLine` configuration (`~/.claude/settings.json` and `Usage/claude/default/setup.json`) was preserved untouched. No push or public release was performed.
