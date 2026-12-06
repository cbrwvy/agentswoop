<p align="center">
  <img src="Resources/Branding/DualSpark-AppIcon-Master.svg" alt="AgentSwoop Dual Spark icon" width="92">
</p>

<h1 align="center">AgentSwoop</h1>

<p align="center"><strong>A native macOS menu bar manager for AI coding applications, independent profiles, multiple accounts, and read-only usage monitoring.</strong></p>

<p align="center">
  <a href="https://github.com/cbrwvy/agentswoop/releases/tag/v2.8.1"><img src="https://img.shields.io/badge/version-2.8.1%20(build%2020)-blue" alt="Version 2.8.1"></a>
  <a href="https://github.com/cbrwvy/agentswoop/releases"><img src="https://img.shields.io/github/v/release/cbrwvy/agentswoop?display_name=tag" alt="GitHub Release"></a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B%20(Apple%20Silicon)-black?logo=apple" alt="macOS 14.0+ Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6%20%7C%20SwiftUI%20%2B%20AppKit-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT License"></a>
</p>

AgentSwoop organizes **Codex**, **Claude Desktop**, **Claude Code CLI**, **Cursor**, and **Antigravity** into one compact macOS menu bar popover. Keep personal and work profiles separated in their own data directories, launch or activate any profile reliably on demand, and track per-account rate limits and reset timers locally—without credential extraction, automatic account switching, or third-party dependencies.

---

## Screenshots

*All screenshots below are rendered from AgentSwoop using sanitized fictional fixture data only.*

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/overview-light.png" alt="AgentSwoop main popover in Light Mode" width="420"><br>
      <sub><b>Main popover (Light Mode)</b> — Multi-provider workspace with isolated profiles, live running indicators, and aligned usage bars.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/overview-dark.png" alt="AgentSwoop main popover in Dark Mode" width="420"><br>
      <sub><b>Main popover (Dark Mode)</b> — Native adaptive appearance with collapsible sections and scrollbar-safe trailing gutter.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/screenshots/multi-account.png" alt="Multi-account management across Codex, Claude Desktop, and Claude Code CLI" width="420"><br>
      <sub><b>Multi-account profiles</b> — Side-by-side Codex, Claude Desktop (including Free &amp; Experimental profiles), and Claude Code CLI sessions.</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/screenshots/usage-monitoring.png" alt="Read-only usage monitoring across all five providers" width="420"><br>
      <sub><b>Usage monitoring &amp; reset timers</b> — Remaining quota bars, plans, credits, warning/critical colors, and explicit source labels across all five providers.</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/screenshots/settings.png" alt="AgentSwoop Settings window" width="480"><br>
  <sub><b>Settings</b> — Per-provider read-only usage switches, configurable menu bar indicator modes, and opt-in usage notifications.</sub>
</p>

---

## Main Features

- **Always-available Open & New Session:** Every **Open** and **New Session** click re-detects installations and running processes on demand. Previous failures, stale state, or usage monitoring errors never disable launching.
- **Version-independent operation:** Managed application versions are displayed as informational metadata only and never gate valid operations. When Codex, Claude, Cursor, or Antigravity update, AgentSwoop continues working without requiring an update of its own.
- **Independent multi-account profiles:** Organize separate personal, work, client, or sandbox profiles with isolated data directories and non-destructive profile management (removing a profile never deletes its data folder or sign-in state).
- **Exact process ownership:** Running desktop instances are matched strictly by bundle main executable plus `--user-data-dir` (excluding Electron helper/renderer child processes), and Claude Code CLI sessions by standalone CLI path plus `CLAUDE_CONFIG_DIR`.
- **Read-only usage monitoring & reset timers:** Aligned quota bars, remaining percentages, reset countdowns, freshness indicators, plan badges, and balances across all five providers—with zero inference requests and zero quota consumption.
- **Menu bar indicators & opt-in notifications:** Optionally display a low-usage badge or remaining percentage directly in the macOS menu bar and receive threshold alerts (warning, critical, exhausted, recovered).
- **Local-first & zero external dependencies:** Pure Swift 6 + SwiftUI/AppKit linking only against Apple system frameworks. No telemetry, no backend servers, no credential extraction.
- **Three languages built in:** Full localization in **English**, **Russian**, and **Uzbek (Latin)**, plus Light/Dark mode and macOS scrollbar preference support.

See [FEATURES.md](FEATURES.md) for the complete feature list.

---

## Supported AI Providers & Capability Matrix

AgentSwoop labels every capability honestly. Capabilities relying on undocumented vendor behavior or unverified isolation boundaries remain explicitly marked **Experimental**, even where manual acceptance succeeded on the maintainer's Mac.

**Status legend:**
- **Verified** — Verified by automated tests and/or live read-only observation.
- **Owner-accepted** — Manually verified by the project maintainer on their Mac (not automated verification).
- **Experimental** — Uses undocumented or vendor-unsupported mechanisms (for example `--user-data-dir` on desktop apps without official multi-account docs, or undocumented dashboard endpoints).
- **Unsupported** — No safe mechanism exists; AgentSwoop explicitly does not attempt it.

| Capability | Codex (OpenAI) | Claude Code CLI (Anthropic) | Claude Desktop (Anthropic) | Cursor (Anysphere) | Antigravity (Google) |
| --- | --- | --- | --- | --- | --- |
| **Installation detection** | Verified | Verified | Verified | Verified | Verified |
| **Open / New Session (always enabled)** | Verified | Verified | Verified *(activation also owner-accepted)* | Verified | Verified |
| **Default account adoption** | Adopted CodexSwoop profiles | Optional *(respects user removal)* | Seeded / optional | Verified *(auto-adopted once)* | Verified *(auto-adopted once)* |
| **Multiple separate profiles** | **Supported** (Verified) | **Supported** *(documented `CLAUDE_CONFIG_DIR`)* | **Experimental** *(`--user-data-dir` + `CLAUDE_CONFIG_DIR`; owner-accepted)* | **Experimental** *(`--user-data-dir` + `--extensions-dir`)* | **Unsupported** *(state lives in `~/.gemini`)* |
| **Simultaneous instances** | **Supported** (Verified) | **Supported** (Verified) | **Experimental** *(verified live + owner-accepted for 2 accounts)* | **Experimental** | **Unsupported** *(single-instance lock)* |
| **Independent auth & persistence** | **Experimental** *(identity not technically verified)* | **Supported** *(`CLAUDE_CONFIG_DIR`)* | **Experimental** *(owner-accepted across restarts; undocumented)* | **Experimental** *(not verified live)* | **Unsupported** |
| **Embedded Claude Code** | n/a | n/a | **Experimental** *(`CLAUDE_CONFIG_DIR` verified on process; owner-accepted where subscription supports it)* | n/a | n/a |
| **Close Others & Open** | **Supported** *(confirmed, ownership-checked)* | Unsupported | Unsupported | Unsupported | Unsupported |
| **Usage monitoring** | **Experimental** *(`codex app-server`, verified live)* | **Experimental** *(optional `statusLine` + optional `claude.ai`)* | **Experimental** *(per-account `claude.ai`, Pro & Free, verified live + owner-accepted)* | **Experimental** *(per-account `cursor.com`, unified weekly & legacy, verified live)* | **Experimental** *(`agy usage --json`, labelled **agy CLI**, verified live)* |

> AgentSwoop is an independent open-source project and is **not** affiliated with, endorsed by, or officially supported by OpenAI, Anthropic, Anysphere (Cursor), or Google.

See [docs/PROVIDERS.md](docs/PROVIDERS.md) for the detailed technical matrix and isolation boundaries.

---

## Multiple-Account Management & Profile Isolation

Each provider uses the cleanest isolation mechanism available without modifying official application bundles:

- **Codex:** Uses per-profile `CODEX_HOME` and Electron `--user-data-dir`. Supports confirmed, journaled, ownership-checked **Close Others & Open** (for Codex only). Existing CodexSwoop profiles are backed up and adopted in place.
- **Claude Code CLI:** Uses Anthropic's officially documented `CLAUDE_CONFIG_DIR` with owner-only zsh launcher scripts (`0700`), one-click **Copy Terminal Command**, and a read-only shell startup file audit that warns about exported credential/endpoint override variables by **name only** (never values).
- **Claude Desktop (Experimental):** Launches isolated profiles with `--user-data-dir=<profile>/user-data` and `CLAUDE_CONFIG_DIR=<profile>/claude-code`. Includes a live-status **Sign-in Guide** for multi-account authentication.
- **Cursor (Experimental extra profiles):** Adopts your existing default Cursor setup automatically in place; optional extra profiles use compact `--user-data-dir` and `--extensions-dir` folders inside macOS Unix socket path limits (`~/.cursor` stays shared).
- **Antigravity (Single account):** Adopts your default installation automatically in place. Additional profiles are disabled because Antigravity stores core state globally in `~/.gemini`.

Removing a profile from AgentSwoop removes only its registry record—its data folder and sign-in files remain untouched on disk. If you intentionally remove a default profile (for example, hiding Claude Code CLI from the menu bar), AgentSwoop respects your preference and never auto-restores it; you can manually restore it at any time via **Restore default account**.

---

## Usage Monitoring, Menu Bar Indicators & Notifications

### Per-Provider Usage Sources (Read-Only, Zero Inference)

Usage monitoring is completely decoupled from launching and never sends model inference requests:

- **Codex:** Spawns a bounded, short-lived `codex app-server` subprocess restricted strictly to `initialize`, `initialized`, `account/read` (`refreshToken: false`), and `account/rateLimits/read`. Verifies `CODEX_HOME` attribution and withholds numbers if two profiles share the same account.
- **Claude Code CLI:** Optionally configures a byte-preserving, reversible `statusLine` cache helper (requiring explicit plan-bound consent, chaining any existing `statusLine` command, and never running Claude). Can also link an optional `claude.ai` web connection.
- **Claude Desktop & Cursor (Web Usage):** Connects per-account `claude.ai` and `cursor.com` dashboards inside isolated per-account `WKWebsiteDataStore(forIdentifier:)` containers. Supports multiple accounts simultaneously, paid and Free Claude plans (without fabricating percentages), and Cursor's unified weekly and legacy monthly billing schemas.
- **Antigravity:** Runs read-only `agy usage --json` after runtime `--help` capability probing, rejects any reply with non-zero turns or tokens, labels readings **agy CLI** (because desktop account attribution is not verified), and adapts its polling cadence from 5 min to 10 min when values repeat.

> **Monitoring side effects to be aware of:** Starting `codex app-server` may touch Codex's own state files inside that profile's `CODEX_HOME` (and may refresh a stale token, the same as running a second Codex CLI). Each `agy usage --json` call writes `agy`'s own ~13 KB log file in `~/.gemini/antigravity-cli/log`; AgentSwoop mitigates this with a 10-minute quiet cadence and never deletes `agy`'s files (you can disable Antigravity usage monitoring in Settings at any time).

See [docs/USAGE_MONITORING.md](docs/USAGE_MONITORING.md) for protocol details, refresh intervals, and privacy guarantees.

### Menu Bar Indicators & Notifications

- **Menu bar indicator** (**Settings › Menu bar and notifications**, defaults to **Icon only**):
  - **Icon only**
  - **Low-usage badge** (amber warning dot / red critical dot on fresh readings)
  - **Selected window %** (e.g. `72%`)
  - **Lowest of selected windows %**
  - Stale readings are explicitly prefixed with `~` (e.g. `~42%`), partial sets with `*`, and missing/past-reset readings show `—`.
- **Usage notifications** (off by default; macOS notification permission is requested only if you turn it on):
  - Configurable **Warning** (default 30%), **Critical** (default 10%), **Exhausted** (0%), and **Recovered** categories with hysteresis and wake-burst coalescing. Notification text never includes emails, paths, or tokens.

---

## Privacy & Local-First Architecture

- **Zero credential extraction:** AgentSwoop never reads `auth.json`, Claude `.credentials`, Cursor `state.vscdb`, browser profiles, or macOS Keychain items, and never copies credentials between profiles.
- **Isolated WebKit storage:** Optional web usage connections keep cookies exclusively inside per-account `WKWebsiteDataStore` containers; AgentSwoop never reads cookies or builds authorization headers.
- **No bundle modification:** Official vendor apps and CLIs are never patched, injected into, or re-signed.
- **No automatic switching or quota circumvention:** Monitoring is read-only and never switches accounts automatically.
- **Owner-only storage (`0700` / `0600`):** Metadata, backups, and caches live in `~/Library/Application Support/AgentSwoop` with symlink rejection, file locking, and atomic replacement.
- **Redacted diagnostics:** **Settings › Diagnostics › Copy Diagnostics** strips profile names, notes, user paths, and token-shaped strings.
- **Zero third-party dependencies & no telemetry:** Links exclusively to Apple system frameworks.

See [SECURITY.md](SECURITY.md) and [docs/SECURITY.md](docs/SECURITY.md) for the full threat model.

---

## Installation

### macOS Compatibility

- **Hardware:** Apple Silicon (`arm64`)
- **macOS:** macOS 14.0 (Sonoma) or later

### Option 1: Install from GitHub Releases

1. Download `AgentSwoop-v2.8.1-macos-arm64.zip` and `SHA256SUMS.txt` from the [GitHub Releases](https://github.com/cbrwvy/agentswoop/releases/latest) page.
2. Verify the archive checksum:
   ```bash
   shasum -a 256 -c SHA256SUMS.txt
   ```
3. Extract `AgentSwoop.app` and move it into `/Applications/`.
4. Launch **AgentSwoop** from `/Applications/` or Spotlight.

> **macOS Gatekeeper & Ad Hoc Signing Notice:**
> Release archives are **locally ad hoc signed** (`codesign --sign -`) and are **not** Developer ID signed or Apple notarized. On first launch after downloading, macOS Gatekeeper may display an unverified-developer warning. **Do not disable Gatekeeper globally.** After verifying `SHA256SUMS.txt`, approve launch via **System Settings › Privacy & Security › Open Anyway**, or build directly from source below.

### Option 2: Build from Source

No credentials or external Swift packages are required:

```bash
git clone https://github.com/cbrwvy/agentswoop.git
cd agentswoop
./scripts/build-app.sh release
ditto build/release/AgentSwoop.app /Applications/AgentSwoop.app
```

See [docs/INSTALLATION.md](docs/INSTALLATION.md) and [docs/BUILDING.md](docs/BUILDING.md) for full build, clean-environment launch, and rollback instructions.

---

## Authentication Setup & Claude Desktop Multi-Account Sign-In

AgentSwoop never asks for passwords, API keys, or tokens—you always sign in directly inside each official application or inside AgentSwoop's isolated WebKit sign-in window for optional dashboard usage.

### Claude Desktop Multi-Account Sign-In (Important)

macOS registers the `claude://` URL scheme once per application bundle. When more than one Claude Desktop window is running, macOS routes browser `claude://` sign-in callbacks (such as **Continue with Google** or email magic links) to the primary running instance rather than the new isolated window.

AgentSwoop includes a built-in live-status **Sign-in Guide** (**⋯ › Sign-in Guide…** or **Settings › Applications › Claude Desktop**) with two clean ways to sign in to an isolated Claude Desktop profile:

1. **In-window email verification code (recommended, keeps your primary window open):** Choose **Continue with email** inside the isolated Claude Desktop window and type the emailed verification code directly into that window (do not click the `claude://` magic link).
2. **Sequential Google / SSO sign-in:** Save your work and temporarily quit other Claude Desktop windows yourself so the isolated profile is the only running `Claude.app` instance receiving the `claude://` callback, complete Google/SSO sign-in, and then reopen your main profile from AgentSwoop.

AgentSwoop never closes Claude Desktop windows automatically. See [docs/CLAUDE_ISOLATION.md](docs/CLAUDE_ISOLATION.md) for full details.

### Connecting Optional Web Usage (`claude.ai` / `cursor.com`)

1. Open a profile's **⋯** menu (or click **Connect** in an unlinked row) and select **Connect New Account…**.
2. Sign in on the official `claude.ai` or `cursor.com` page inside AgentSwoop's isolated WebKit session.
   - *Note:* Google blocks OAuth inside embedded WebKit views (`disallowed_useragent`); use **Continue with email** in the Connect window.
3. Link additional profiles of the same account to that existing connection, or connect separate accounts independently—each account receives its own isolated `WKWebsiteDataStore`.

---

## Known Limitations

- **Experimental boundaries:** Multi-account Claude Desktop (`--user-data-dir`), extra Cursor profiles, and all usage monitoring integrations rely on undocumented vendor interfaces or unverified isolation assumptions and remain labeled **Experimental**.
- **Claude Desktop `claude://` routing:** macOS delivers `claude://` callbacks to one running `Claude.app` instance (see instructions above).
- **Claude Code CLI shared auth (Anthropic limitation):** Anthropic Console sign-ins without an API key, and API keys/tokens exported in your shell environment, apply across all CLI profiles. AgentSwoop warns about shell override variable names in Settings.
- **Claude Desktop embedded Code tab `statusLine`:** Claude Desktop runs its embedded CLI headless and does not invoke `statusLine` hooks; Desktop usage therefore uses an optional `claude.ai` web connection.
- **Antigravity single-account limit:** Only one default account is supported (`~/.gemini` is global), and CLI usage is labeled **agy CLI** because desktop account attribution is not verified.
- **Account identity & Keychain boundaries:** Separate data folders do not guarantee complete vendor isolation; Codex account identity is not technically verified, and Electron `safeStorage` uses one per-app Keychain key across data folders.
- **Platform & signing:** Apple Silicon (`arm64`) and macOS 14.0+ only; public releases are locally ad hoc signed and not notarized.

---

## Troubleshooting

- **Gatekeeper blocks first launch:** Verify `SHA256SUMS.txt` and approve via **System Settings › Privacy & Security › Open Anyway**, or build from source.
- **Claude Desktop sign-in opens the wrong window:** Use the in-window email verification code or quit other Claude Desktop windows temporarily for Google/SSO sign-in (**⋯ › Sign-in Guide…**).
- **Claude Free account shows "Usage details unavailable":** Normal behavior—Anthropic's Free dashboard exposes no numeric quota windows; paid windows appear automatically if upgraded.
- **Menu bar shows `~42%`, `—`, or `42%*`:** `~` = last-known stale value, `—` = no current reading or reset passed, `*` = some selected windows have no current reading.
- **Many files in `~/.gemini/antigravity-cli/log`:** Created by `agy` itself on each invocation; disable Antigravity monitoring in Settings if undesired.

See [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) for the full troubleshooting guide.

---

## Documentation

| Document | Description |
| --- | --- |
| [FEATURES.md](FEATURES.md) | Complete overview of AgentSwoop capabilities |
| [docs/INSTALLATION.md](docs/INSTALLATION.md) | GitHub Releases install, Gatekeeper notes, source build & rollback |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module layout and core design invariants |
| [docs/PROVIDERS.md](docs/PROVIDERS.md) | Detailed provider capability matrix, launch policy & adding providers |
| [docs/USAGE_MONITORING.md](docs/USAGE_MONITORING.md) | Usage protocols, scheduling, side effects, indicators & notifications |
| [docs/CLAUDE_ISOLATION.md](docs/CLAUDE_ISOLATION.md) | Claude Desktop vs. CLI isolation research & multi-account sign-in |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | Common issues and diagnostic steps |
| [docs/BUILDING.md](docs/BUILDING.md) | Developer build scripts, SwiftPM/Xcode setup & test tiers |
| [docs/MIGRATION.md](docs/MIGRATION.md) | CodexSwoop in-place migration and rollback |
| [CHANGELOG.md](CHANGELOG.md) | Version history through 2.8.1 |
| [docs/RELEASE_NOTES_v2.8.1.md](docs/RELEASE_NOTES_v2.8.1.md) | Release notes for v2.8.1 |

---

## Contributing & Security

- **Contributing:** Pull requests and bug reports are welcome! Read [CONTRIBUTING.md](CONTRIBUTING.md) before submitting changes. Use **Settings › Diagnostics › Copy Diagnostics** for redacted bug reports—never share credentials, tokens, cookies, or private paths.
- **Security reporting:** Report security vulnerabilities privately via [GitHub Private Vulnerability Reporting](https://github.com/cbrwvy/agentswoop/security/advisories/new). See [SECURITY.md](SECURITY.md) for details.

---

## License & Acknowledgments

AgentSwoop is released under the [MIT License](LICENSE).

- See [CONTRIBUTORS.md](CONTRIBUTORS.md) for human contributors and transparent AI-assisted development acknowledgments (including Claude Code).
- See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for open-source design inspirations (including [lmonitor](https://github.com/mrxzotic/lmonitor) by Alex Kornev, MIT License) and vendor trademark notices.
