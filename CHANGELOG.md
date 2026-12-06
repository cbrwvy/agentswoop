# Changelog

All notable changes to AgentSwoop are documented in this file.

## [2.8.1] — 2026-12-06 (Build 20) — Public Open-Source Release

### Added
- Public open-source release under the MIT License at `https://github.com/cbrwvy/agentswoop`.
- Polished, sanitized Retina screenshots of AgentSwoop (Light/Dark overview, multi-account management, multi-provider usage monitoring, and Settings) in `docs/screenshots/`, pinned in `scripts/audit-baseline.py`.
- Comprehensive open-source documentation suite: redesigned `README.md`, `FEATURES.md`, `CONTRIBUTING.md`, `CONTRIBUTORS.md`, `SECURITY.md`, `CHANGELOG.md`, `docs/INSTALLATION.md`, `docs/ARCHITECTURE.md`, and `docs/RELEASE_NOTES_v2.8.1.md`.
- GitHub issue templates (bug report, feature request) and pull request template under `.github/`.
- Direct GitHub Release distribution archive (`AgentSwoop-v2.8.1-macos-arm64.zip`) with `SHA256SUMS.txt`.

### Changed
- Updated `LICENSE` copyright notice to include AgentSwoop contributors while preserving original CodexSwoop contributor attribution.
- Replaced legacy CodexSwoop baseline screenshots (`docs/assets/screenshots/`) with current sanitized AgentSwoop screenshots.
- Updated CI workflow (`.github/workflows/ci.yml`) and baseline audit allowlist (`scripts/audit-baseline.py`) for public open-source readiness.
- Published clean, privacy-audited public Git history using GitHub noreply commit metadata while preserving the original private development history in a local backup.

### Preserved
- Full backwards compatibility with existing user profiles (including respecting intentionally removed default profiles), CodexSwoop storage adoption, web usage connections, settings, and all security/independence invariants.

---

## [2.8.0] — 2026-12-06 (Build 19)

### Fixed
- Reserved a dedicated trailing scrollbar gutter in `MenuBarView` / `MenuMetrics` using native SwiftUI `contentMargins(.trailing, ..., for: .scrollContent)` and dynamic `NSScroller` width measurement so the vertical scrollbar never overlaps **Open**, **New Session**, **Refresh**, `+`, or `⋯` buttons in either overlay ("When scrolling") or always-visible ("Always") macOS scrollbar modes.

### Changed
- Recorded owner-reported manual acceptance for simultaneous two-account Claude Desktop operation, profile activation, persistence across restarts, embedded Claude Code behavior where supported by subscription, and independent usage monitoring (while preserving **Experimental** labels).
- Completed pre-publication working-tree privacy cleanup, third-party attribution verification, and full security/independence audit (`docs/AS-014_REPORT.md`).

---

## [2.7.2] — 2026-12-06 (Build 18)

### Fixed
- Improved Claude Desktop multi-account **Sign-in Guide** with live conflict status, in-window email verification code guidance, and sequential Google/SSO sign-in steps.
- Refined desktop process attribution to filter out Electron helper/renderer child processes and verify live instances accurately.

---

## [2.7.1] — 2026-12-06 (Build 17)

### Fixed
- Decoupled web usage authentication and plan detection from numeric quota availability so authenticated Free accounts (such as `claude.ai` Free accounts returning empty/null quota windows) stay connected and display honest status without fabricating 0% or 100%, automatically picking up paid windows upon subscription upgrade.

---

## [2.7.0] — 2026-12-06 (Build 16)

### Added
- Multi-account web usage connections: independent per-account `WKWebsiteDataStore(forIdentifier:)` sessions for multiple `claude.ai` and `cursor.com` accounts, stored in owner-only `Usage/web/connections.json` with seamless v1 migration.
- Popover scrolling refinements and Claude Desktop isolation hardening.

---

## [2.6.1] — 2026-12-06 (Build 15)

### Fixed
- Added support for Cursor's unified weekly subscription schema (`get-sand-usage-status` / `v2/usage-status`) with separate additional monthly spend and prepaid credit balance lines alongside legacy monthly plans.
- Improved Claude web sign-in guidance when Google OAuth blocks embedded WebKit views.

---

## [2.6.0] — 2026-12-06 (Build 14)

### Added
- Experimental read-only web dashboard usage monitoring for **Cursor** (`cursor.com`) and **Claude** (`claude.ai`) inside dedicated WebKit sessions (`WKWebsiteDataStore`) with conservative refresh cadences, deduplication, and backoff.

---

## [2.5.0] — 2026-12-06 (Build 13)

### Added
- Configurable **menu bar usage indicator** modes (icon only, low-usage badge, selected window %, lowest of selected windows %).
- Opt-in **macOS usage notifications** (warning, critical, exhausted, and confirmed recovery thresholds with wake-burst coalescing and hysteresis).
- Shared process-table pass for lower idle overhead, quiet adaptive Antigravity polling cadence (5 min → 10 min when unchanged), and fast test script (`scripts/check-fast.sh`).

---

## [2.4.0] — 2026-12-06 (Build 12)

### Added
- Experimental **Antigravity** usage monitoring via read-only `agy usage --json` with runtime capability probing, strict zero-turn/zero-token verification, multi-group quota display, and explicit **agy CLI** attribution label.

---

## [2.3.0] — 2026-12-06 (Build 11)

### Added
- Native **Antigravity** (single default account) and **Cursor** (default account + Experimental isolated profiles) providers with automatic one-time default-account adoption.
- Compact popover layout with collapsible provider sections and EN / RU / UZ-Latn localization.

---

## [2.2.0 – 2.2.1] — 2026-12-06 (Builds 9–10)

### Added
- Read-only per-profile usage monitoring architecture for **Codex** (`codex app-server` pinned non-inference JSON-RPC) and **Claude Code CLI** (optional consent-based `statusLine` helper with chaining, backup, and rollback).
- Compact 464 pt popover with aligned cross-provider usage columns.

---

## [2.1.0 – 2.1.2] — 2026-12-05 – 2026-12-06 (Builds 6–8)

### Added & Fixed
- **Version-independent operation (2.1.1):** Removed all vendor version comparison gates permanently, enforced by `VersionIndependenceTests`.
- Improved Claude Desktop/CLI launch reliability, shell environment override audit, single-instance manager guard, and fixed hidden dialog blocking menu clicks (2.1.2).

---

## [2.0.0] — 2026-12-04 – 2026-12-05 (Build 5)

### Added
- Renamed **CodexSwoop** to **AgentSwoop** with the modular `AgentSwoopCore` multi-provider architecture, adding **Claude Desktop** and **Claude Code CLI** alongside safe in-place migration of existing CodexSwoop profiles.

---

## [1.0.0-rc.1] — 2026-10-13 – 2026-10-14 (Build 4)

- Initial CodexSwoop macOS menu bar profile manager baseline for Codex (`CodexSwoopCore`, isolated `CODEX_HOME` environments, confirmed ownership-checked Close Others & Open, EN/RU/UZ-Latn localization).
