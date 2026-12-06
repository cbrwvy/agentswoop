# AS-013 report: Claude Desktop Multi-Account Authentication

Starting point: `main` at `d551f8a`, installed AgentSwoop **2.7.1 (build 17)**.
Result: AgentSwoop **2.7.2 (build 18)**, commits `47209aa`, `94ab634`, and the commit adding this report (not pushed or published).
Evidence labels: **live** (observed on this Mac against the installed `Claude.app` and running instances without disturbing any session), **static** (read-only inspection of `Claude.app` `Info.plist`, Launch Services registry, and main-process JavaScript inside `app.asar`), **simulated** (XCTest with synthetic fixtures).

## Overall verdict

**Root cause confirmed from `Claude.app` main-process code and macOS Launch Services; `otherInstances` Electron helper bug fixed; live-status Sign-in Guide window and EN/RU/UZ-Latn guidance for both official in-window email code and sequential Google/SSO authentication implemented; AgentSwoop 2.7.2 (18) built, verified, and installed with 2.7.1 (17) preserved for rollback.**

Independent authentication of the second Claude Desktop account has **not** been marked verified yet, because the owner must personally complete sign-in inside the isolated window.

## 1. Root cause and supporting evidence

Read-only inspection of `/Applications/Claude.app` (version `18.35363.2`, bundle `com.anthropic.claudefordesktop`), `lsregister -dump`, and `Resources/app.asar` (`.vite/build/index.chunk-BPW3kp6O.js`) established the exact mechanism behind the defect:

1. **Single bundle-wide `claude://` registration (`Info.plist` + Launch Services, static):**
   - `Claude.app` registers `claude:` and `msauth.com.anthropic.claudefordesktop:` once for the entire bundle (`CFBundleURLTypes`).
   - `ElectronAsarIntegrity` enforces SHA-256 verification of `app.asar` (confirming official bundles must never be modified).
   - When multiple `Claude.app` instances run simultaneously (observed live: primary default instance and isolated `--user-data-dir` instance running side by side), macOS Launch Services delivers `open-url` for `claude://` to the already-running primary instance.
2. **Exact Google OAuth failure inside `Claude.app` (static):**
   - In `.vite/build/index.chunk-BPW3kp6O.js` (`WUa` / `LUa`), when an instance starts Google sign-in (`/login/app-google-auth`) and `Claude.app` is registered as the default `claude://` handler (`isDefaultProtocolClient("claude")`), Claude Desktop bypasses `ASWebAuthenticationSession`, stores an in-memory per-instance `hop_nonce` (`nG`), and opens the system browser (`shell.openExternal`).
   - After Google OAuth completes in Chrome, Chrome opens `claude://login/google-auth?code=…&hop_nonce=…`.
   - macOS delivers `open-url` to the primary running instance instead of the isolated instance.
   - Inside `case td.Login: case w_t.GoogleAuth`, `BUa(hop_nonce)` compares the incoming nonce against the primary instance's in-memory `nG`, sees no match, logs `"Google sign-in code does not answer a sign-in this app started; ignoring"`, and **drops the callback**.
   - Consequence: the primary account stays protected from being overwritten, while the isolated second instance stays on its sign-in screen.
3. **Important safety finding for Email Magic Links vs Email Verification Codes (static):**
   - Unlike Google OAuth, `case td.ClaudeAI: case nd.MagicLink` (`claude://claude.ai/magic-link`) has **no `hop_nonce` check**: opening a `claude://` magic link while both instances run delivers the link to the primary instance and could sign the **wrong** window into the second account.
   - By contrast, entering an **email verification code** directly inside the isolated Claude Desktop window (**Continue with email** -> type the verification code inside the window without clicking any "Open Claude" / `claude://` button) authenticates directly over HTTPS inside that instance's own Electron session without invoking `claude://`.
4. **Why sequential authentication works for Google Sign-In / SSO (static + live storage evidence):**
   - Live inspection of the running isolated instance confirmed it writes its own Chromium/Electron profile (`Cookies`, `config.json`, `claude_desktop_config.json`, `Local Storage`, etc.) inside its own private `--user-data-dir` folder (`0700`) and receives `CLAUDE_CONFIG_DIR` pointing to its isolated `claude-code` folder.
   - When the owner saves their work and temporarily quits all other Claude Desktop windows so the isolated profile is the **only** running `com.anthropic.claudefordesktop` process, Launch Services delivers `claude://login/google-auth?code=…&hop_nonce=…` to that sole isolated instance, where `hop_nonce` matches and completes sign-in into `<profile>/user-data`.
   - Reopening the primary profile afterward runs both instances simultaneously against separate `--user-data-dir` folders.

## 2. Supported authentication mechanisms investigated

| Mechanism | Supported while primary Claude is open? | Verdict |
| --- | --- | --- |
| In-window **Continue with email** + verification code | **Yes** (never uses `claude://`) | **Recommended Option 1** — keeps the primary Claude Desktop session open |
| Instance-specific official callback / CLI flag in `Claude.app` | **No** (none exists in `18.35363.2`; `ASWebAuthenticationSession` is skipped when `claude://` is registered) | Unavailable without unsupported bundle patching or callback interception (both rejected) |
| Sequential sign-in (**Continue with Google** / SSO while other Claude windows are closed by the owner) | Requires temporarily quitting other Claude windows yourself | **Recommended Option 2** for Google/SSO — Launch Services routes `claude://` directly to the sole running isolated instance |
| Clicking `claude://claude.ai/magic-link` while both instances run | **Unsafe** (no `hop_nonce` check) | Explicitly warned against in AgentSwoop's Sign-in Guide |

## 3. Implemented solution

1. **Fixed `ClaudeDesktopProvider.otherInstances(than:layout:installation:)` (`Sources/AgentSwoopCore/ClaudeProviders.swift`):**
   - Previously omitted `!$0.hasSwitch("type")`, causing Electron helper/renderer child processes (`--type=renderer`, `--type=gpu-process`, etc.) of the same or other instance to be miscounted as other running Claude Desktop windows.
   - Now excludes `--type=` helpers consistently with `owners(...)`, giving accurate read-only main-instance counts.
2. **Added `ClaudeDesktopSignInState` & `ClaudeDesktopSignInAdvisor` (`Sources/AgentSwoopCore/ClaudeProviders.swift`):**
   - Pure, read-only, unit-tested helper that inspects running main `Claude.app` instances and reports whether `claude://` browser callbacks are currently blocked by another running Claude Desktop window (`otherInstanceCount > 0`) or ready for this isolated profile (`otherInstanceCount == 0`).
3. **Added live-status Sign-in Guide window (`ClaudeDesktopSignInGuideView` in `Sources/AgentSwoop/ProviderViews.swift` & `AgentWorkspace.swift`):**
   - Opened on demand via the profile's `⋯` menu › **Sign-in Guide…** (or Settings › Applications › Claude Desktop), while keeping normal **Open** clicks completely unobstructed and always enabled (the one-time first-open dialog still runs only once per newly created isolated profile, now prefixed with the live conflict banner).
   - Displays a live status banner (auto-refreshing on window activation plus a manual **Refresh Status** button) showing whether another Claude Desktop window is running.
   - Concisely explains: (a) why Google sign-in activates another window, (b) Option 1 (in-window email verification code while keeping Main open), (c) Option 2 (sequential sign-in for Google/SSO after quitting other Claude windows yourself), (d) how to verify both accounts in Settings › Account, and (e) what to do if a callback reaches the wrong window.
   - Includes a direct **Open "<profile>"** button that is always enabled and never quits or modifies any running Claude Desktop process.
4. **Updated localization and docs:**
   - Updated `Resources/Localization/catalog.json` (680 keys, 2,049 EN/RU/UZ-Latn forms) and regenerated `Sources/CodexSwoopCore/LocalizationCatalog.swift`.
   - Updated `ClaudeDesktopProvider` capability notes (honestly keeping `isolatedAuthentication` and `embeddedCodeConfiguration` as Experimental / not verified live) and `docs/CLAUDE_ISOLATION.md`.

## 4. Live verification results (2026-12-06)

| Check | Status | Evidence |
| --- | --- | --- |
| Both Claude Desktop instances launch and run simultaneously | **Verified live** | Primary default instance and isolated Second account instance observed running concurrently with distinct main PIDs |
| Independent `--user-data-dir` storage populated | **Verified live** | Isolated `<profile>/user-data` (`0700`) holds its own Chromium/Electron profile (`Cookies`, `config.json`, `claude_desktop_config.json`, etc.) |
| `CLAUDE_CONFIG_DIR` passed to isolated instance only | **Verified live** | Present on the isolated instance process pointing to `<profile>/claude-code`; unset on the primary instance |
| Both web usage connections preserved & linked | **Verified live** | `Usage/web/connections.json` (`0600`) intact with 3 connections: Cursor (Account B), Claude Pro (Account A), Claude Free (Account B) |
| Independent Claude Desktop sign-in & persistence across restarts | **Awaiting owner sign-in** | AgentSwoop never enters credentials or closes the owner's running Claude Desktop session |
| Embedded Claude Code tab using isolated account | **Awaiting owner sign-in** | `CLAUDE_CONFIG_DIR` observed in isolated process environment; runtime Code tab sign-in verification requires owner authentication first |

## 5. Remaining owner actions

Choose **either** supported method to authenticate **Claude Desktop · Second account**:

- **Option 1 (no need to close your Main Claude Desktop):**
  1. In the **Second account** Claude Desktop window, click **Continue with email** and enter your second account's email address.
  2. Open the verification email in your browser to view the **verification code** — **do not click "Open Claude"** while your Main Claude window is running.
  3. Enter the verification code directly inside the **Second account** Claude Desktop window.
- **Option 2 (to use Continue with Google):**
  1. Save your work in your **Main account** Claude Desktop window and quit it yourself (`Cmd+Q` in that window).
  2. Optionally open **Sign-in Guide…** from the `⋯` menu on **Second account** in AgentSwoop to confirm the green banner (**No other Claude Desktop windows are running**).
  3. Complete **Continue with Google** in the **Second account** window — Chrome's `claude://` callback will now deliver directly to **Second account**.
  4. Reopen **Main account** from AgentSwoop; both windows will run simultaneously.
- **Confirm isolation:** Open **Settings › Account** in both Claude Desktop windows to verify **Main account** still shows your Pro account and **Second account** shows your Free account, then test restarting both via AgentSwoop to confirm persistence.

## 6. Authentication isolation limitations

- Claude Desktop has no Anthropic-documented multi-account support; `claude://` is registered once per bundle on macOS.
- Simultaneous browser-based OAuth (`claude://`) sign-in while another Claude Desktop instance is running is blocked by macOS Launch Services routing and Claude's per-instance `hop_nonce`.
- Electron `safeStorage` uses one per-application Keychain encryption key shared across data directories (though each profile's encrypted cookie/storage files live in its own `--user-data-dir`).
- AgentSwoop intentionally keeps `closeOthers` `.unsupported` for Claude Desktop and never terminates the owner's Claude windows automatically.

## 7. Test results

| Suite | Result | Details |
| --- | --- | --- |
| Focused fast checks (`ClaudeDesktopReliabilityTests` + `GuidanceAndPersistenceTests`) | PASS | All 11 tests passed (including new `testClaudeDesktopSignInAdvisorDetectsOtherMainInstancesAndExcludesElectronHelpers` and full EN/RU/UZ-Latn guidance checks), 680 localization keys (2,049 forms), 0 security findings |
| Full release verification (`./scripts/check.sh --require-xctest`) | PASS | `CodexSwoopCoreTests` + 350 `AgentSwoopCoreTests` (SwiftPM + native Xcode), Python test suites, CoreChecks, branding/icons, universal Debug/Release, unsigned Archive, local ad hoc signatures, 0 security findings |

## 8. Build, installation, and preservation

- **Commits on `main` (not pushed):**
  - `47209aa` — `fix: Claude Desktop multi-account sign-in guidance, live instance check, and helper filtering`
  - `94ab634` — `chore: version 2.7.2 (build 18)`
  - This commit — `docs: AS-013 report`
- **Rollback preserved:** `~/Library/Application Support/AgentSwoop/Backups/app-2.7.1-build17/AgentSwoop.app` (**2.7.1, build 17**, code signature verified).
- **Installed and running:** `/Applications/AgentSwoop.app` (**2.7.2, build 18**, `codesign --verify --deep --strict` passed, `--diagnostics` clean).
- **Preservation confirmed:** Both running Claude Desktop instances remained untouched throughout; all 3 dedicated WebKit data stores and `Usage/web/connections.json` (`0600`, Cursor Premium + Claude Pro + Claude Free), Claude `statusLine` setup (`Usage/claude/default/setup.json`), Codex profiles, Antigravity monitoring, and existing settings were preserved intact.
