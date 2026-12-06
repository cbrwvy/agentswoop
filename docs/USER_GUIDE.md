# User Guide

## AgentSwoop at a glance

The menu has one section per application: **Codex**, **Claude Desktop** and **Claude Code CLI**.
Each section shows whether the application is installed and its version; **+** adds a profile.

- **Open** (Codex, Claude Desktop) brings the profile's running window forward, or starts the
  application with that profile's data folder. It is always available; a green dot means the
  profile is running. The result appears under the sections.
- **New Session** (Claude Code) opens a terminal window running `claude` with the profile's
  `CLAUDE_CONFIG_DIR`. Sign in there with `/login`.
- **⋯** offers Edit Profile (name and an optional account note), Show Data Folder, Show
  Running Session and Copy Terminal Command (Claude Code), Sign-in Guide (isolated Claude
  Desktop profiles) and Remove Profile. Removing a profile keeps its folder and sign-in on disk.
- The **account note** is a label you type (for example "work email") and is shown under the
  profile name, so you can tell which profile belongs to which account. AgentSwoop never checks
  it against the application.
- The first Open of a new Claude Desktop profile shows a short sign-in guide; it is not shown
  again for that profile.
- Any installed version of each application can be used. Application updates never need
  approval in AgentSwoop; Settings shows the installed version for reference only.
- While the old CodexSwoop app is also running, a note offers **Quit CodexSwoop…**. Only
  CodexSwoop quits, after you confirm; it stays installed.
- Clicking a Codex profile name still offers **Open Separately** and **Close Others & Open**.
- "Main account" profiles for Claude use the application's normal data. Added profiles get their
  own folder and start signed out. Claude Desktop profiles are **Experimental**; read
  [Claude isolation](CLAUDE_ISOLATION.md) before using them.

The rest of this guide describes the Codex profiles inherited from CodexSwoop.

## Codex profiles (from CodexSwoop)

Applies to experimental **1.0.0 (4)** / `v1.0.0-rc.1`: Apple Silicon arm64 only, deployment target macOS 14.0 (Sonoma runtime acceptance not performed). Automated checks run on macOS 27.0.1 (26A434); final installer/first-launch acceptance is untested. Only Codex **26.1007.21159 (20052)** at `/Applications/ChatGPT.app` is supported; other builds/locations are unsupported. The app is ad hoc signed and not notarized. Technical ChatGPT identity verification is absent, full authentication isolation is not guaranteed, and Live Usage is disabled (identity/Usage deferred to 1.1). See [Release Notes](RELEASE_NOTES_v1.0.0-rc.1.md) for installation and Gatekeeper guidance.

## Local profiles and ChatGPT accounts

A profile is a local CodexSwoop record: a name you choose and, when linked, a reference to a Codex environment. It is not an authenticated account record. CodexSwoop does not guarantee that the ChatGPT account you expect is signed in to that environment. Confirm identity in the official Codex app.

## Standard External and Managed environments

| Type | What it refers to | What it does not mean |
| --- | --- | --- |
| **Standard External** | The standard Codex environment already on this Mac. | CodexSwoop has not copied its credentials or verified its ChatGPT identity. |
| **Managed** | A separate set of local Codex environment directories prepared for a profile. | Separate directories do not prove complete authentication isolation across macOS, browser, or Codex services. |

Sign in only through the official Codex app. CodexSwoop does not import tokens or cookies into its profile metadata.

## Profile actions

- **Open Separately** asks for confirmation and attempts to activate or launch Codex using the selected environment. Identity is not verified by the profile label or by successful opening.
- **Close Others & Open** requests normal closure of other identified Codex instances one at a time, then opens the selected environment. The action can stop when an instance is unknown or checks change. It is not atomic; some instances may already have closed if a later step fails.
- **Recheck** validates the saved environment reference.
- **Confirm account manually** records your own visual check as a local note. It does not prove account identity or unlock account verification.
- **Disconnect** removes the active link from the profile while retaining the environment data.
- **Rename** changes the local display label only.
- **Remove** deletes the profile record and active link. It does not delete the underlying Codex authorization directories, projects, or a running Codex instance. A removed Managed environment can remain in Settings for restoration. Metadata backups may retain an earlier profile name.

## Opening behavior and confirmation

Each opening attempt uses the supported-build and environment-ownership checks available in the current build. Confirmation is required before opening, and closing other instances has its own confirmation. Cancel when you cannot review the affected instances or their state.

Activity status may be **Unknown** because CodexSwoop cannot establish complete activity information. Unknown is not idle. A user confirmation is per attempt and does not change the status. An instance with unknown ownership can block **Close Others & Open** altogether.

## Warnings and recovery

If CodexSwoop says a previous operation needs review, stop and check Codex and any unsaved work. Select **Check Again** only after reviewing the situation. It checks current process and environment evidence without launching or closing Codex or replaying the previous operation.

If the warning remains, new actions may stay blocked. Follow the on-screen details and contact the project maintainers with a redacted description if needed. Do not retry repeatedly, edit recovery metadata, or bypass the review.

## Settings

Settings includes:

- App language: System, English, Russian, or Uzbek (Latin).
- **Launch at Login**, which is optional and may require approval under macOS Login Items.
- Codex detection, **Refresh**, and an application picker.
- Read-only Accessibility status. The current account-opening path does not require Accessibility; window-specific features may need it.
- Saved Managed environments that can be restored, plus sanitized diagnostics when available.

Usage limits are shown in each profile row; see [Usage monitoring](USAGE_MONITORING.md). Claude limits need the optional per-profile setup.

### Menu bar and notifications (2.5)

- The menu's title row has a **Refresh All** button (arrow) that re-reads every monitored profile now; it respects each provider's cooldown and rate limit.
- Each provider header has a chevron: click it to **collapse** that provider's rows. The choice is remembered. A collapsed provider still shows a running dot; expand it to use Open.
- Settings › **Menu bar and notifications**: choose what appears next to the menu bar icon (nothing by default; a low-usage dot; one window's remaining %; or the lowest of windows you tick). Last-known values are marked `~`, missing ones `—`.
- **Usage notifications** are off until you switch them on; macOS then asks for permission. Pick which events notify (warning, critical, exhausted, recovered after reset) and the warning and critical levels. **Send test notification** confirms delivery. Notifications never switch accounts or change anything.


## Limitations

- Profile names and environment references do not establish ChatGPT account identity.
- A supported Codex build is required. A newly updated or different build can be detected but remain unsupported until reviewed.
- Unknown process ownership or an uncertain operation can block more actions and require review.
- Closing multiple Codex instances is a series of normal-quit requests, not one atomic or reversible action.
- Managed directories do not guarantee complete authentication separation because services may be shared outside those directories.
- The planned public release targets Apple Silicon M1 or newer and macOS 14 Sonoma or later, pending runtime confirmation. Intel Macs are outside that target.

For implementation and security details, see [BUILDING.md](BUILDING.md) and [SECURITY.md](SECURITY.md).
