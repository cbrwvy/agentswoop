# AS-012 report: Free Account Support and Connection Fix

Starting point: `main` at `dd44ff8`, installed AgentSwoop **2.7.0 (build 16)**.
Result: AgentSwoop **2.7.1 (build 17)**, commits `9b50076`, `22deab2`, and the commit adding this report (not pushed or published).
Evidence labels: **live** (observed on this Mac against AgentSwoop's three existing authenticated WebKit sessions), **static** (source, localization, and security-audit inspection), **simulated** (XCTest and offscreen UI renders with sanitized synthetic fixtures).

## Overall verdict

**Fixed and verified live across all three authenticated accounts (Claude Pro, Claude Free, and Cursor Premium); AgentSwoop 2.7.1 (17) built, verified, and installed with AgentSwoop 2.7.0 (16) preserved for rollback.**

## Root cause

In 2.7.0, authentication verification and quota availability were coupled inside `WebUsageReading` and `WebConnectModel`:

1. **Claude Free response shape (verified live on the owner's second dedicated Claude WebKit data store):**
   - `GET /api/account` returns HTTP 200 with a valid account `uuid` and masked email (Account B).
   - `GET /api/organizations` returns HTTP 200 with `analytics_subscription_plan: "claude_free"`, `billing_type: "none"`, `capabilities: ["chat"]`, and `rate_limit_tier: "default_claude_ai"`.
   - `GET /api/organizations/{id}/usage` returns HTTP 200 with `"limits": []`, `"member_dashboard_available": false`, and `null` for `five_hour`, `seven_day`, `seven_day_opus`, `seven_day_sonnet`, `message_limit`, `extra_usage`, and `spend`.
   - Loading `https://claude.ai/settings/usage` on a Free account redirects to `/upgrade` with Anthropic's banner stating that usage settings are available only on Pro, Max, and Ultra plans. No legitimate numerical usage percentage or reset timestamp is exposed for Free accounts.
2. **Why linking failed in 2.7.0:** `ClaudeWebUsage.parse` returned `.unusable("the usage reply has no window")` whenever `limits.isEmpty`, discarding the verified `WebUsageAccount` identity and subscription plan, so `WebConnectModel.apply` entered `.unusable` and never enabled **Use for Selected Profiles**.
3. **Stale Google OAuth notice:** `SignInNavigationGuard` never cleared `signInNotice` when the user proceeded with email sign-in past `/login`, and `WebConnectModel.apply` only cleared `signInNotice` on `.measurement` — leaving obsolete Google OAuth warnings visible after successful email sign-in on a Free account.

## Implemented changes

1. **Separated the five states independently (`UsageModel.swift`, `WebUsage.swift`, `ClaudeUsage.swift`):**
   - **Authentication** (`signedIn` vs `signedOut`), **Account Identity** (`WebUsageAccount` digest + masked label), **Subscription Detection** (`ClaudeWebUsage.detectPlan` / Cursor plan detection), **Profile Association** (`WebUsageConnection`), and **Usage Availability** (`WebUsageReading.measurement` vs `WebUsageReading.authenticatedNoUsage(WebUsageAccount, plan:reason:note:)`).
   - Added `UsageUnavailableReason.usageDetailsUnavailable` (with `retainsMeasurement == false` so downgrading from a paid plan to Free clears stale paid numbers) and `UsageSnapshot.hasDisplayableMetadata`.
   - `ClaudeWebUsage.detectPlan` detects plans from capabilities (`claude_ultra`, `claude_max`, `claude_pro`, `claude_team`/`raven`, `claude_enterprise`), `analytics_subscription_plan` (`claude_free` -> `"free"`, etc.), `plan_display_name`/`plan_display_label`, and `billing_type == "none"` / `chat`-only organizations (falling back to `/api/account`'s `memberships` if needed).
   - `ClaudeWebUsage.parse` still parses any legitimate windows first (including partial responses and a fallback to structured `usage["limits"]` entries if keyed windows are absent) and returns `.authenticatedNoUsage(who, plan: planName, reason: .usageDetailsUnavailable, ...)` when no quota windows exist.
   - Applied the same authentication-versus-usage separation to `CursorWebUsage.parse`: authenticated Cursor accounts without personal quota fields (such as Cursor Free with empty `individualUsage` or `includedLimitZero: true`) authenticate and link cleanly with `.usageDetailsUnavailable`, while malformed/ambiguous/team-only responses preserve AS-010's fail-closed monitoring behavior (`.invalidResponse`, never showing fake 0% or 100%).
   - `WebUsageHub` treats `.authenticatedNoUsage(..., reason: .usageDetailsUnavailable, ...)` as non-failing so connected Free accounts poll at the normal cadence (5 min Claude / 10 min Cursor) with no exponential failure backoff — automatically picking up paid quota bars on the next refresh if the account upgrades to Pro/Max/Ultra without recreating the connection.
   - `WebUsageAttribution.outcome` enforces `account.digest == connection.accountDigest` even when usage windows are empty, preventing any cross-account leakage.
   - `ClaudeUsageProvider.combine` prefers a measurement with actual quota windows over a metadata-only (no-window) dashboard reading.
2. **Connect window and presentation updates (`WebUsageSession.swift`, `UsagePresentation.swift`, `UsageModelView.swift`):**
   - `WebConnectModel.apply` accepts both `.measurement` and `.authenticatedNoUsage`, enables linking without requiring a paid plan, displays clear plan-aware signed-in confirmation, and clears `signInNotice = nil` on authentication (including `.differentAccount`).
   - Added `WebUsageService.shouldClearSignInNotice(afterFinishing:)` in `SignInNavigationGuard.webView(_:didFinish:)` so obsolete Google OAuth warnings clear automatically as soon as email sign-in advances past `/login`.
   - `UsagePresentation.model` renders authenticated metadata-only snapshots cleanly in `.normal` tone with `Free · Usage details unavailable` (EN), `Free · Нет данных об использовании` (RU), and `Free · Foydalanish ma’lumotlari yo‘q` (UZ-Latn), with `model.groups = []`, zero fabricated percentages, and zero alerts.
   - `UsageModelView.statusLine` shows the untruncated `sourceLabel` (`claude.ai` / `cursor.com`) beside the refresh button for connected accounts without numerical bars.
   - Added `guard !Task.isCancelled else { return }` in `BackgroundReader`'s timeout task in `WebUsageSession.swift`.
   - Updated `Resources/Localization/catalog.json` (668 keys, 2,013 forms across EN/RU/UZ-Latn) and regenerated `Sources/CodexSwoopCore/LocalizationCatalog.swift`.
   - Updated `docs/USAGE_MONITORING.md`.

## Live verification results (2026-12-06)

Verified live against the owner's three existing authenticated WebKit data stores without requiring any new login or extracting any cookies/credentials:

| Account / Store | Plan | Live Parser Outcome | Presented Output | Attribution & Isolation |
| --- | --- | --- | --- | --- |
| Claude #2 (Account B, dedicated Free store) | Free | `.authenticatedNoUsage(plan: "free", reason: .usageDetailsUnavailable)` | `Free · Usage details unavailable`, `0` bars, `claude.ai`, `.normal` tone (verified EN/RU/UZ-Latn) | Linked cleanly to `Claude Desktop · Second account` in `Usage/web/connections.json` (`0600`); distinct digest from Claude #1 |
| Claude #1 (Account A, migrated Pro store) | Pro | `.measurement(plan: "pro", 2 windows)` | `5h`: `100%` remaining; `Weekly`: `15%` remaining (`claude.ai`) | Migrated & preserved intact; digest verified; rejects Claude #2 reading (`accountNotAttributable`) |
| Cursor (Account B, migrated Premium store) | Premium | `.measurement(plan: "Premium", 1 weekly pool)` | `Weekly`: `0%` remaining; Additional monthly usage `$0.00`; Credit balance `$0.00` (`cursor.com`) | Migrated & preserved intact; digest verified |

Bidirectional cross-account attribution checks confirmed that feeding Claude #1's live reading into Claude #2's connection (and vice versa) fails closed with `.unverified(.accountNotAttributable)`.

## Automated verification results

| Suite | Result | Details |
| --- | --- | --- |
| Fast checks (`./scripts/check-fast.sh`) | PASS | Formatting, plists, 668 localization keys (2,013 EN/RU/UZ-Latn forms), Xcode project consistency, 0 security findings, 349 `AgentSwoopCoreTests` (32 `WebUsageTests` incl. 6 new AS-012 tests, 2 live probes skipped, 0 failures) |
| Offscreen Usage UI (`./scripts/check-usage-ui.sh`) | PASS | 240 renders across 20 states (including `claude-free-no-usage`), EN/RU/UZ-Latn, 310 pt and 402 pt widths, Light/Dark; visually verified untruncated in all three languages |
| Full release verification (`./scripts/check.sh --require-xctest`) | PASS | `CodexSwoopCoreTests` + 349 `AgentSwoopCoreTests` (SwiftPM + native Xcode), Python test suites, CoreChecks, branding/icons, universal Debug/Release, unsigned Archive, local ad hoc signatures, 0 security findings |

## Build, installation, and preservation

- **Commits on `main` (not pushed):**
  - `9b50076` — `fix: support Free accounts by decoupling web auth from quota availability`
  - `22deab2` — `chore: version 2.7.1 (build 17)`
  - This commit — `docs: AS-012 report`
- **Rollback preserved:** `~/Library/Application Support/AgentSwoop/Backups/app-2.7.0-build16/AgentSwoop.app` (**2.7.0, build 16**, code signature verified).
- **Installed and running:** `/Applications/AgentSwoop.app` (**2.7.1, build 17**, `codesign --verify --deep --strict` passed, `--diagnostics` clean).
- **Sessions preserved:** All three dedicated WebKit data stores (Cursor Premium, Claude #1 Pro, and Claude #2 Free) and `Usage/web/connections.json` (`0600`, 3 connections: 1 Cursor, 2 Claude) preserved intact. No Codex, Claude Desktop, Claude Code, Cursor, or Antigravity sessions were interrupted or restarted.
