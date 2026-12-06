# AgentSwoop 2.8.0 Release Notes

- **Version:** 2.8.0 (build 19) — stable local release
- **Platform:** macOS 14.0+ (Apple Silicon `arm64`)
- **Signing:** Local ad hoc signature (not Developer ID signed, not notarized)
- **License:** MIT

## Summary

AgentSwoop 2.8.0 consolidates the complete multi-provider profile management and usage monitoring
architecture (Codex, Claude Desktop, Claude Code CLI, Cursor, and Antigravity) into a verified
stable local release, incorporates owner-reported manual acceptance of simultaneous multi-account
Claude Desktop operation, fixes vertical scrollbar overlap in the menu bar popover, and completes a
full repository security, privacy, and licensing audit in preparation for potential public
distribution.

## Highlights Since 2.7.2 (build 18)

- **Popover scrollbar clearance fix (AS-014 Addendum):**
  - Reserved a dedicated trailing scrollbar gutter in the menu bar popover (`MenuMetrics` +
    `MenuBarView`) using native SwiftUI `contentMargins(.trailing, ..., for: .scrollContent)` and
    dynamic `NSScroller` width measurement.
  - Prevents the vertical scrollbar from overlapping **Open**, **New Session**, **Refresh**,
    **Add Profile (`+`)**, and profile menu (`⋯`) buttons while keeping the scrollbar visible and
    functional.
  - Adapts automatically to both macOS scrollbar preferences (**Automatically / When scrolling**
    overlay scrollbars and **Always** legacy scrollbars) via
    `NSScroller.preferredScrollerStyleDidChangeNotification`.
  - Preserves the 464 pt popover width, consistent cross-provider usage bar alignment, Light/Dark
    appearance, and zero horizontal scrolling.
  - Added automated AppKit geometry regression checks and offscreen inspection renders covering both
    scrollbar modes, 464 pt and 372 pt widths, Light and Dark modes, and all five providers.
- **Owner-reported manual acceptance recorded:**
  - Recorded owner-reported manual acceptance of two simultaneous independent Claude Desktop
    accounts, correct profile activation, account-specific Claude Code behavior where supported by
    the subscription, authentication persistence across restarts, and independent usage monitoring.
  - Clearly distinguished as **owner-reported manual acceptance**, separate from automated
    verification. Undocumented mechanisms remain explicitly labeled **Experimental**.
- **Security, privacy, and repository readiness audit:**
  - Verified zero real credentials, tokens, cookies, private keys, or sensitive runtime files across
    the working tree and full Git history.
  - Removed an example personal email address from a doc comment in `WebUsage.swift` and anonymized
    masked email examples across source comments, tests, and documentation (without rewriting Git
    history automatically).
  - Updated `README.md`, `THIRD_PARTY_NOTICES.md`, `docs/PROVIDERS.md`, and
    `docs/CLAUDE_ISOLATION.md`.

## Cumulative 2.x Capabilities Included in 2.8.0

- **Five integrated providers:** Codex (OpenAI), Claude Code CLI, Claude Desktop, Cursor, and
  Antigravity, with automatic read-only default-account adoption for Cursor and Antigravity and
  in-place migration from CodexSwoop.
- **Version-independent architecture:** Application versions are informational only and never gate
  operations.
- **Always-available Open & New Session:** Launching and activation never depend on usage monitoring
  or stale state; exact process ownership excludes Electron helper/renderer processes.
- **Claude Desktop Sign-in Guide:** Live-status guide explaining `claude://` callback routing,
  in-window email verification code sign-in, and sequential Google/SSO sign-in.
- **Multi-account read-only usage monitoring:**
  - Codex via `codex app-server` (`account/rateLimits/read`, pinned non-inference method set).
  - Claude Code CLI via optional consented `statusLine` cache and/or linked `claude.ai` web
    connection.
  - Claude Desktop via independent per-account `claude.ai` web connections (dedicated
    `WKWebsiteDataStore` per account, supporting both paid and Free plans).
  - Cursor via independent per-account `cursor.com` web connections (unified weekly and legacy
    monthly billing schemas).
  - Antigravity via read-only `agy usage --json` (zero model turns, labeled **agy CLI**).
- **Menu bar indicator, opt-in notifications, and EN/RU/UZ-Latn localization.**

## Verification Summary

- **Automated verification:** Full `./scripts/check.sh --require-xctest` suite (lint, localization,
  project integrity, baseline security audit, startup/isolation checks, CoreChecks, SwiftPM & native
  Xcode `XCTest` suites including `VersionIndependenceTests` and `UsageIndependenceTests`, branding
  and icon validation, Release/Debug app bundles, and Xcode archive checks) plus
  `./scripts/check-account-setup-ui.sh` under both `WhenScrolling` and `Always` scrollbar
  preferences and `./scripts/check-usage-ui.sh`.
- **Owner-reported manual acceptance (not automated):** Simultaneous two-account Claude Desktop
  operation, profile activation, account-specific Claude Code behavior where supported by the
  subscription, authentication persistence across restarts, and independent usage monitoring.

## Known Limitations

- Multi-account Claude Desktop (`--user-data-dir`), extra Cursor profiles, and all dashboard/CLI
  usage monitors remain **Experimental** because they rely on undocumented vendor interfaces or
  unverified isolation assumptions.
- macOS delivers `claude://` callbacks to one running `Claude.app` instance; use the built-in
  Sign-in Guide (in-window email verification code or sequential Google/SSO sign-in).
- Antigravity supports a single account only; its usage is labeled **agy CLI** because desktop
  account attribution is not verified.
- Local builds are ad hoc signed (`codesign --sign -`) and unnotarized; Gatekeeper acceptance for
  public distribution requires Developer ID signing and Apple notarization.
- Existing Git history contains earlier commit author metadata and historical file revisions
  (detailed in `docs/AS-014_REPORT.md`); review before any public push.

## Installation & Rollback

Build locally with `./scripts/build-app.sh release` and install `build/release/AgentSwoop.app` to
`/Applications/AgentSwoop.app`. On the owner's Mac, AgentSwoop **2.7.2 (build 18)** is preserved
under `~/Library/Application Support/AgentSwoop/Backups/app-2.7.2-build18/AgentSwoop.app` for
immediate rollback. All existing profiles, CodexSwoop data, and web usage connections remain intact
in place.
