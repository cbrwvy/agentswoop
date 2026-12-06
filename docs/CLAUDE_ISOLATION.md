# Claude Desktop and Claude Code Isolation

This page records what was researched for AS-001, how AgentSwoop uses it, and what is not
verified. Sources: Anthropic's Claude Code documentation (authentication page, "Log in with
multiple accounts"), and read-only static inspection of the installed Claude Desktop bundle
(version 18.35363.0) and Claude Code CLI (version 2.1.318) on the development Mac. No application
bundle was modified and no credential was read.

## Claude Desktop vs Claude Code CLI

| | Claude Desktop (`Claude.app`) | Claude Code CLI (`claude`) |
| --- | --- | --- |
| Type | Electron desktop app, bundle `com.anthropic.claudefordesktop` | Command-line tool |
| Official multi-account support | None documented | Yes: one `CLAUDE_CONFIG_DIR` per account |
| AgentSwoop mechanism | `--user-data-dir=<profile>/user-data` (Electron switch) | `CLAUDE_CONFIG_DIR=<profile>/config` |
| Embedded Claude Code | Code tab; follows `CLAUDE_CONFIG_DIR` from Claude's environment (static evidence) | Not applicable |
| AgentSwoop status | **Experimental** | **Supported** |

## Claude Code CLI

Anthropic documents `CLAUDE_CONFIG_DIR` for signing in to several accounts: settings, history,
plugins and credentials follow the directory. On macOS the credential is stored in the Keychain
under an entry keyed to the configuration directory (or in `.credentials.json` inside it), so
each AgentSwoop profile has its own sign-in.

- **New Session** writes an owner-only launcher (`Providers/claude-code/launchers/<id>.command`)
  that exports `CLAUDE_CONFIG_DIR` (or unsets it for the default profile) and `exec`s the
  detected `claude` binary, then opens it in the default terminal app. Paths are single-quoted;
  profile names never become paths or shell code.
- **Copy Terminal Command** puts the equivalent one-line command on the clipboard.
- Running sessions are attributed by reading only `CLAUDE_CONFIG_DIR` from processes of the
  current user whose executable is the standalone CLI (the copy embedded in Claude Desktop is
  excluded).
- Sign in with `/login` inside the new session. AgentSwoop never asks for passwords, tokens or
  recovery codes.
- **Executable selection:** the first executable of `~/.local/bin/claude`, `/opt/homebrew/bin/claude`,
  `/usr/local/bin/claude`, `~/.claude/local/claude`, detected again on every New Session. The
  binary is never run by AgentSwoop (running it could start its auto-updater). The launcher calls
  the detected path, which is normally the updater's symlink, so CLI updates apply automatically.
  Since 2.1 the launcher checks the path before `exec` and prints a clear message (exit 127) if
  the CLI was removed after the script was written.
- **Order of environment setup:** the launcher is a zsh login script. zsh reads `.zshenv`,
  `.zprofile` and `.zlogin` first; the script then exports (or, for the default profile, unsets)
  `CLAUDE_CONFIG_DIR`, so a value set in those files cannot redirect a profile.
- **Show Running Session (2.1):** when a profile has a running session, its ⋯ menu offers
  **Show Running Session**. AgentSwoop finds that session by `CLAUDE_CONFIG_DIR` (never another
  profile's) and brings forward the terminal app that hosts it, found by walking the session's
  parent processes. macOS gives no reliable way to pick the exact window or tab, so the capability
  is Experimental. **New Session** stays available at all times.

### Shell configuration checks (2.1)

Anthropic's authentication documentation says API keys and tokens in the environment take
precedence over a configuration directory's own sign-in. AgentSwoop scans `~/.zshenv`,
`~/.zprofile`, `~/.zlogin`, `~/.zshrc`, `~/.bash_profile`, `~/.bashrc`, `~/.profile` and
`~/.config/fish/config.fish` for assignments of:

| Variable | Effect |
| --- | --- |
| `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN`, `CLAUDE_CODE_OAUTH_TOKEN` | One credential for every profile (shared sign-in) |
| `ANTHROPIC_BASE_URL`, `CLAUDE_CODE_USE_BEDROCK`, `CLAUDE_CODE_USE_VERTEX` | Every profile uses the same provider or endpoint |
| `CLAUDE_CONFIG_DIR` | Redirects `claude` started from your own terminal; New Session overrides it |

It also checks whether AgentSwoop's own environment contains these variables, for example from
`launchctl setenv`, which every app of the login session receives. AgentSwoop itself never passes
its environment on: it starts applications through `/usr/bin/open` with only `PATH` and `LANG`.
Note that `open` passes the caller's environment to the app it starts, so AgentSwoop launched from
a terminal reports that terminal's variables (AS-002 observed this when AgentSwoop was started
from a Claude Code session; it was relaunched with a clean environment). Only the file name and variable name are reported: values are discarded
line by line and never stored, shown or logged. Symbolic links, files owned by someone else and
files over 1 MB are skipped. Findings appear in Settings › Applications › Claude Code CLI, as a
short warning in the menu when a credential or endpoint is shared, and as names in Copy
Diagnostics. On this Mac, during AS-002, no such assignment was found.

**Limitation (documented by Anthropic):** Anthropic Console sign-ins that use no API key are
stored outside `CLAUDE_CONFIG_DIR` and are therefore shared. Environment variables such as
`ANTHROPIC_API_KEY` in your shell profile also apply to every session.

## Claude Desktop

Findings from the installed bundle's main-process code:

- Signed builds delete and ignore `CLAUDE_USER_DATA_DIR`.
- Electron's `--user-data-dir` switch is honored. The app detects a relocated data folder and
  disables local device pairing for that instance. The switch is not on the app's blocked-switch
  list (which blocks debugging, proxy and certificate switches).
- The single-instance lock is requested **after** the data folder is chosen, so an instance with
  a different folder runs separately, while a duplicate launch on the same folder is forwarded to
  the running instance, which reopens its window.
- The `claude://` URL scheme is registered once per bundle (`CFBundleURLTypes` -> `claude`). With several
  instances running, macOS Launch Services delivers `open-url` to the already-running primary instance.
  Static inspection of `Claude.app` `18.35363.2` (`index.chunk-BPW3kp6O.js`, AS-013) shows:
  - **Google Sign-In (`/login/app-google-auth`):** each instance generates an in-memory `hop_nonce` and
    opens the system browser (`shell.openExternal`) when `Claude.app` is the default `claude://` handler.
    When Chrome returns `claude://login/google-auth?code=…&hop_nonce=…` while the primary instance is
    running, Launch Services delivers it to the primary instance, whose `hop_nonce` check rejects and drops
    the callback (protecting the primary account, while leaving the isolated window signed out).
  - **Email magic links (`claude://claude.ai/magic-link`):** unlike Google Sign-In, the `magic-link`
    handler has no `hop_nonce` check — clicking a `claude://` magic link while both instances run can load
    the link into the wrong (primary) window.
  - **Supported workarounds:** (1) use **Continue with email** and enter the **verification code** directly
    inside the isolated Claude Desktop window (never invokes `claude://`, works with the primary window
    open), or (2) **sequential sign-in** — save work and temporarily quit all other Claude Desktop windows
    yourself so the isolated instance is the sole running `Claude.app` process receiving `claude://`, finish
    Google/SSO sign-in, then reopen Main account from AgentSwoop.
- **Simultaneous instances & `CLAUDE_CONFIG_DIR` (verified live, AS-013; owner-reported manual acceptance, AS-014):** both the default instance
  (standard `~/Library/Application Support/Claude`, `CLAUDE_CONFIG_DIR` unset) and an isolated instance
  (`--user-data-dir=<profile>/user-data`, `CLAUDE_CONFIG_DIR=<profile>/claude-code`) were observed running
  simultaneously with independent Chromium/Electron storage folders. On the owner's Mac, manual acceptance
  confirmed two independent Claude Desktop accounts running simultaneously, correct profile activation,
  authentication persistence across restarts, account-specific embedded Claude Code behavior where supported
  by the subscription, and independent usage monitoring (**owner-reported manual acceptance, not automated
  verification**). Because Anthropic does not document or support multi-account Claude Desktop, these
  capabilities remain labeled **Experimental**.
- The Electron safe-storage encryption key in the Keychain is per application, not per data
  folder.
- The app's Code tab uses `~/.claude` (shared with the CLI). AgentSwoop gives isolated Desktop
  profiles their own `CLAUDE_CONFIG_DIR` (`<profile>/claude-code`).

### Embedded Claude Code (AS-002 audit)

Whether the Code tab of an isolated Claude Desktop instance actually uses `<profile>/claude-code`
is reported **separately** from Desktop storage isolation, as the capability "Embedded Claude
Code configuration".

| Evidence | Source | Strength |
| --- | --- | --- |
| The main process resolves Claude Code's configuration folder as `process.env.CLAUDE_CONFIG_DIR`, otherwise `~/.claude` | Static reading of `app.asar` (Claude 18.35363.0) | Static |
| Embedded sessions are spawned with `{...process.env, ...overrides}`; the overrides seen do not set `CLAUDE_CONFIG_DIR` | Static reading of `app.asar` | Static |
| A `CLAUDE_CONFIG_DIR` configured in Claude's own Code settings would take precedence (`settings ?? process.env`) | Static reading of `app.asar` | Static |
| The embedded CLI binary is downloaded into the data folder (`<user-data>/claude-code/<version>/…`) | Running default instance (process paths) | Runtime, default instance |
| The default instance's embedded Claude Code processes run with **no** `CLAUDE_CONFIG_DIR` (they use `~/.claude`) and `CLAUDE_CODE_ENTRYPOINT=claude-desktop` | Reading only those two variables from the running processes | Runtime, default instance |
| `open --env CLAUDE_CONFIG_DIR=…` reaches the launched app's environment | Verified for Codex variables in AS-001 (same Launch Services mechanism) | Runtime, other app |

Conclusion: static inspection and live process environment inspection show `CLAUDE_CONFIG_DIR`
is passed to isolated instances. In AS-014, the owner reported account-specific Claude Code
behavior where supported by the subscription (**owner-reported manual acceptance, not automated
verification**). Because Anthropic does not document or guarantee this behavior, the capability
remains **Experimental** and its note continues to state that it is not verified automatically.

### Launch diagnostics (2.1)

- `-n` is always passed: without it, Launch Services would activate whichever Claude instance is
  already running, which may belong to another profile. Ownership checks then make sure an
  isolated profile never activates the default instance and vice versa (unit-tested).
- If an owned instance has no window, AgentSwoop sends the same launch again; Claude's
  single-instance lock forwards it to that instance, which reopens its window (no second process).
- If the request was accepted but the profile's own instance did not appear within 20 seconds,
  the menu now says so explicitly and whether another Claude window is running (macOS may have
  shown that one instead). Nothing is closed and the next click is a new attempt.

### Sign-in guide and account notes (2.1; live conflict status in 2.7.2)

- The first Open of each isolated Claude Desktop profile shows a short, localized guide (English,
  Russian, Uzbek) including live status on whether another Claude Desktop instance is running: why Google
  sign-in activates another window, Option 1 (in-window email verification code while Main stays open),
  Option 2 (sequential sign-in for Google/SSO after quitting other Claude windows yourself), how to confirm
  both accounts (Settings › Account), and what to do if a callback reaches the wrong window. It is not shown
  again on normal Open clicks for that profile. Reopen it any time from the profile's ⋯ menu (**Sign-in
  Guide…**) or Settings › Applications › Claude Desktop — the live-status window refreshes automatically
  and offers a direct **Open** button without ever quitting Claude Desktop.
- **Edit Profile…** accepts an optional **Account** note (for example "work email"). It is a
  label you type to tell profiles apart; it is shown under the profile name, stored only in
  `registry.json`, never checked against Claude, and never included in diagnostics.

Consequences in AgentSwoop:

- The default profile ("Main account") opens the normal app; nothing about it changes.
- An isolated profile is labeled **Experimental**; the first Open shows a one-time explanation.
- Authentication isolation is **never** reported as verified. Separate folders alone do not
  prove separate sign-in.
- AgentSwoop never quits, restarts or signs out of Claude Desktop.

### Manual verification for a second Claude Desktop account

The complete owner checklist (Codex, Claude Desktop and Claude Code CLI, with stop conditions)
is in [AS-002_REPORT.md](AS-002_REPORT.md#manual-acceptance-checklist).

#### Owner-reported manual acceptance (AS-014, 2026-12-06)

The owner completed the manual acceptance checklist on their Mac and reported that all scenarios work:

- Two independent Claude Desktop accounts running simultaneously.
- Correct profile activation for each Claude Desktop profile.
- Account-specific Claude Code behavior where supported by the subscription.
- Authentication persistence across restarts.
- Independent usage monitoring across accounts.

> **Important distinction:** This is recorded as **owner-reported manual acceptance**, not automated
> verification. Anthropic does not officially support or document multi-account Claude Desktop, so
> isolated Claude Desktop profiles remain **Experimental** and can change in future Claude Desktop
> updates.

#### Reproducing manual verification yourself

1. Save your work in Claude Desktop. Optionally quit it yourself.
2. In AgentSwoop, add a Claude Desktop profile (for example "Second account") and Open it.
3. A new, signed-out Claude window appears. Sign in **with the email verification code** inside that window
   (or temporarily quit other Claude Desktop windows yourself if using **Continue with Google** / SSO).
4. Check the signed-in account in both windows (Settings › Account inside Claude).
5. Quit and reopen both from AgentSwoop; confirm each keeps its own account.

If the second window shows your main account or the main window was signed out, stop using the
isolated profile and report it; remove the profile in AgentSwoop and delete its folder
(Show Data Folder) yourself.

## What AgentSwoop never does

- Modify, re-sign or patch `Claude.app` or the `claude` binary.
- Read, copy, export or log credentials, cookies or Keychain items.
- Quit, kill or restart a Claude process, or change the default `~/Library/Application Support/Claude`
  or `~/.claude` folders.
- Work around usage limits or account restrictions.
