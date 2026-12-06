# AgentSwoop Features

AgentSwoop is a native macOS SwiftUI/AppKit menu bar manager for organizing AI coding applications, keeping independent profiles side by side, and monitoring per-account usage limits locally.

## Multi-Provider Menu Bar Workspace

- **Five integrated AI coding applications:**
  - **Codex** (OpenAI)
  - **Claude Desktop** (Anthropic)
  - **Claude Code CLI** (Anthropic)
  - **Cursor** (Anysphere)
  - **Antigravity** (Google)
- **Collapsible provider sections:** Organize profiles by provider inside a compact, fixed-width (`464 pt`) menu bar popover with automatic scrollbar gutter clearance for both overlay ("When scrolling") and always-visible ("Always") macOS scrollbar styles.
- **Automatic default-account adoption:** Cursor and Antigravity automatically adopt your existing default installation in place (read-only, once per provider) without moving or modifying your existing data. If you remove any default profile intentionally, AgentSwoop remembers your choice and never auto-restores it (you can manually restore it any time via **Restore default account**).
- **Safe CodexSwoop migration:** Existing CodexSwoop profiles and environments are backed up and adopted in place without touching sign-in data.

## Always-Available Launching & Process Ownership

- **Open and New Session are never disabled:** Every click is a real attempt that re-detects installations and running processes on demand. Previous failures, stale state, or usage monitoring errors never block launching.
- **Version-independent operation:** Managed application versions are displayed as informational metadata only and never gate or refuse valid operations when Codex, Claude, Cursor, or Antigravity update.
- **Exact process ownership:** Running desktop instances are matched strictly by bundle main executable plus `--user-data-dir` (excluding Electron helper/renderer child processes). Claude Code CLI sessions are matched by standalone CLI path plus `CLAUDE_CONFIG_DIR`.
- **Safe process handling:** Opening a profile activates its existing instance or launches a new one via `/usr/bin/open` (never a shell). Only Codex supports **Close Others & Open**, which requires explicit confirmation, verified process ownership, and journaled recovery; AgentSwoop never terminates Claude, Cursor, or Antigravity.

## Independent Profile Isolation

- **Per-profile isolated data directories:**
  - **Codex (Supported):** `CODEX_HOME` + Electron `--user-data-dir` (account identity verification remains Experimental).
  - **Claude Code CLI (Supported):** Officially documented `CLAUDE_CONFIG_DIR` with owner-only zsh launcher scripts, one-click terminal command copy, and shell startup override audits (names only, never values).
  - **Claude Desktop (Experimental):** Electron `--user-data-dir` + `CLAUDE_CONFIG_DIR` for embedded Claude Code, plus a built-in live-status **Sign-in Guide** explaining macOS `claude://` callback routing, in-window email verification codes, and sequential Google/SSO sign-in.
  - **Cursor (Experimental extra profiles):** Compact `--user-data-dir` and `--extensions-dir` paths respecting macOS Unix socket length limits (`~/.cursor` remains shared).
  - **Antigravity (Single account only):** Default account supported in place; additional profiles are explicitly unsupported because Antigravity stores core state globally in `~/.gemini`.
- **Non-destructive profile management:** Add, rename, add account notes, or remove profiles without ever deleting their underlying data folders or sign-in sessions.

## Read-Only Usage Monitoring (Experimental)

- **Completely decoupled from launching:** Usage reads run on an independent background coordinator and can never disable or delay **Open** or **New Session**.
- **Zero inference requests & zero quota consumption:**
  - **Codex:** Bounded, short-lived `codex app-server` subprocess pinned strictly to read-only JSON-RPC methods (`initialize`, `initialized`, `account/read` with `refreshToken: false`, `account/rateLimits/read`) with per-profile `CODEX_HOME` attribution and cross-profile collision withholding.
  - **Claude Code CLI:** Optional, explicit-consent `statusLine` local cache helper (byte-preserving `~/.claude/settings.json` edit with backup, rollback, and chaining of existing `statusLine` commands) plus optional linked `claude.ai` web connection.
  - **Claude Desktop:** Independent per-account `claude.ai` web usage connections inside isolated `WKWebsiteDataStore(forIdentifier:)` containers, supporting both paid plans (Pro/Max) and Free accounts without fabricating percentages.
  - **Cursor:** Independent per-account `cursor.com` web usage connections supporting both current unified weekly billing schemas (weekly included usage + additional monthly spend + credit balance) and legacy monthly schemas.
  - **Antigravity:** Read-only `agy usage --json` subprocess with runtime capability probing, strict zero-turn/zero-token enforcement, quiet adaptive cadence (5 min → 10 min when unchanged), and explicit **agy CLI** attribution label.
- **Unified visual layout:** Aligned progress bars, remaining percentages, reset countdowns, freshness indicators, plan badges, expandable model-specific limits, and honest state labels (`Stale`, `Reset passed`, `Unverified`, `Unavailable`, `Rate limited`).

## Menu Bar Indicators & Notifications

- **Configurable menu bar indicator (opt-in):**
  - Icon only (default)
  - Icon with low-usage color badge (amber warning / red critical on fresh readings)
  - Icon with a chosen window's remaining percentage (e.g. `72%`)
  - Icon with the lowest remaining percentage across selected windows
  - Honest stale (`~42%`), partial (`42%*`), and unavailable (`—`) formatting.
- **Opt-in macOS usage notifications:**
  - Permission is requested only when enabled by the user.
  - Configurable categories: **Warning** (default 30%), **Critical** (default 10%), **Exhausted** (0%), and **Recovered** (confirmed fresh healthy reading after critical/exhausted).
  - Deduplication, hysteresis margin, wake-burst coalescing, and zero sensitive data in notification text.

## Privacy, Localization & Accessibility

- **Local-first, zero telemetry, zero external dependencies:** Built purely with Swift 6 and Apple system frameworks.
- **Owner-only storage (`0700` / `0600`):** Symlink rejection, file locking, atomic writes, and redacted diagnostics (**Settings › Diagnostics › Copy Diagnostics**).
- **Full localization:** English (`en`), Russian (`ru`), and Uzbek Latin (`uz-Latn`) across all UI strings, tooltips, dialogs, and accessibility labels.
- **Native macOS design:** Adapts seamlessly to Light Mode, Dark Mode, High Contrast, and keyboard navigation.
