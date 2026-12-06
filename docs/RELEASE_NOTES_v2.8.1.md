# AgentSwoop 2.8.1 Release Notes

- **Version:** 2.8.1 (build 20) — First public open-source release
- **Platform:** macOS 14.0+ (Apple Silicon `arm64`)
- **Signing:** Local ad hoc signature (`codesign --sign -`; not Developer ID signed, not notarized)
- **License:** MIT

## Summary

AgentSwoop **2.8.1 (build 20)** is the inaugural public open-source release of AgentSwoop on GitHub (`cbrwvy/agentswoop`). It carries forward the verified stability and full five-provider architecture of 2.8.0 (Codex, Claude Desktop, Claude Code CLI, Cursor, and Antigravity), adds sanitized public documentation and Retina UI screenshots, configures public open-source community workflows, and ships a verified Apple Silicon installation archive with SHA-256 checksums.

## What's New in 2.8.1

- **Public open-source release & privacy-audited repository:**
  - Published sanitized public source history using GitHub noreply commit metadata while preserving the full private development history separately.
  - Verified zero credentials, tokens, cookies, private keys, personal email addresses, or private local user paths across all published files and reachable Git history.
- **Complete public documentation & contributor acknowledgments:**
  - Rewrote `README.md` with clear feature overview, provider capability matrix, authentication & Claude Desktop multi-account sign-in instructions, privacy guarantees, known limitations, and troubleshooting.
  - Added `FEATURES.md`, `CONTRIBUTING.md`, `CONTRIBUTORS.md` (explicitly distinguishing human contributors from AI-assisted development tools including Claude Code), `SECURITY.md`, `CHANGELOG.md`, `docs/INSTALLATION.md`, and `docs/ARCHITECTURE.md`.
  - Added GitHub issue templates and pull request template under `.github/`.
- **Sanitized AgentSwoop Retina screenshots:**
  - Replaced legacy CodexSwoop screenshots with crisp 2× Retina screenshots of current AgentSwoop (Light & Dark overview, multi-account management, multi-provider usage monitoring, and Settings) rendered strictly from fictional fixture data and pinned in `scripts/audit-baseline.py`.
- **Direct GitHub Release installation archive:**
  - `AgentSwoop-v2.8.1-macos-arm64.zip` — complete ad hoc signed `AgentSwoop.app` for Apple Silicon macOS 14+.
  - `SHA256SUMS.txt` — SHA-256 verification checksum.

## Core Capabilities (2.8.x)

- **Five integrated AI coding providers:** Codex, Claude Desktop, Claude Code CLI, Cursor, and Antigravity.
- **Always-available Open & New Session:** Launching and activation are completely decoupled from usage monitoring and never disabled by stale state or prior failures.
- **Version-independent operation:** Managed app versions are informational only and never gate valid operations.
- **Multi-account & isolated profiles:** Supported for Codex and Claude Code CLI; Experimental for Claude Desktop (`--user-data-dir` + `CLAUDE_CONFIG_DIR`, with built-in Sign-in Guide and owner-reported manual acceptance) and extra Cursor profiles; single default account for Antigravity.
- **Read-only multi-account usage monitoring (Experimental):** Codex (`codex app-server`), Claude Code CLI (`statusLine` cache + optional `claude.ai`), Claude Desktop (independent per-account `claude.ai` web sessions including Free accounts), Cursor (independent `cursor.com` web sessions supporting unified weekly & legacy monthly schemas), and Antigravity (`agy usage --json`, labeled **agy CLI**). Zero inference requests.
- **Menu bar indicators, opt-in notifications, scrollbar-safe popover layout, and full EN / RU / UZ-Latn localization.**

## Installation & Gatekeeper Notice

1. Download `AgentSwoop-v2.8.1-macos-arm64.zip` and `SHA256SUMS.txt` from the GitHub Release.
2. Verify checksum: `shasum -a 256 -c SHA256SUMS.txt`.
3. Extract and copy `AgentSwoop.app` to `/Applications/`.
4. **Signing notice:** This build is **ad hoc signed** (`codesign --sign -`) and **not notarized**. On first launch after downloading, macOS Gatekeeper may display an unverified-developer warning; approve it via **System Settings › Privacy & Security › Open Anyway** after verifying the checksum, or build directly from source (`./scripts/build-app.sh release`). Do **not** disable Gatekeeper globally.

See [docs/INSTALLATION.md](INSTALLATION.md) for full installation, upgrade, and rollback instructions.

## Known Limitations

- Multi-account Claude Desktop (`--user-data-dir`), extra Cursor profiles, and all usage monitoring integrations remain labeled **Experimental** because they rely on undocumented vendor interfaces or unverified isolation boundaries.
- macOS delivers `claude://` callbacks to one running `Claude.app` instance; use the built-in **Sign-in Guide** (in-window email verification code or sequential Google/SSO sign-in).
- Antigravity supports a single account only (`~/.gemini` is global); its usage is labeled **agy CLI** because desktop account attribution is not verified.
- Apple Silicon (`arm64`) and macOS 14.0+ only; release archives are ad hoc signed and unnotarized.
