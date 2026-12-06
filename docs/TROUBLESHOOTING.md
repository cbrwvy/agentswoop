# Troubleshooting

## AgentSwoop

**Open does nothing visible.** Read the message under the application sections. "Open requested"
means Launch Services accepted the request but the app had not appeared within 20 seconds; it
may still be starting. Click Open again: a repeated click activates the instance as soon as it
exists and never starts a duplicate on the same data folder.

**"Running without an open window."** The profile's instance is running but shows no window.
Use its Dock icon or the app's Window menu. AgentSwoop does not quit or restart it.

**"Its own Claude window did not appear… macOS may have shown another Claude window."** The
launch request for an isolated Claude Desktop profile was accepted, but the profile's own
instance was not seen within 20 seconds while another Claude window was running. Click Open
again. If it keeps happening, quit the other Claude windows yourself and retry. AgentSwoop never
closes Claude for you.

**Claude Desktop profile signed in as the wrong account.** Sign-in links from a browser or email
can reach another Claude window. Use the in-window verification code when the sign-in screen
offers one. ⋯ › Sign-in Guide shows the steps; see also [CLAUDE_ISOLATION.md](CLAUDE_ISOLATION.md).

**Claude Code session uses the wrong account.** Open Settings › Applications › Claude Code CLI ›
Shell configuration. It lists shell files that set an API key, token, endpoint or
`CLAUDE_CONFIG_DIR` (names only, never values). API keys and tokens apply to every profile.
Console sign-ins without an API key are shared by all profiles (Anthropic limitation).

**"Claude Code was not found at the path AgentSwoop detected."** The CLI was removed or moved
after the launcher was written. Reinstall Claude Code, then choose New Session again.

**Show Running Session brings the terminal forward but not the right tab.** macOS does not let
AgentSwoop select a specific terminal tab. The session for the profile is in one of that app's
windows (its title is "Claude Code — <profile>").

**macOS Gatekeeper warning on first launch.** Public release archives are ad hoc signed and not notarized. After verifying `SHA256SUMS.txt`, open **System Settings › Privacy & Security**, click **Open Anyway** next to AgentSwoop, and confirm—or build directly from source with `./scripts/build-app.sh release`. Never disable Gatekeeper globally.

**Codex version note.** Installed application versions shown in tooltips, Settings, and diagnostics are informational only. Open and Close Others & Open never gate on vendor version numbers; they check only bundle identity, runnable executable, directory identity, exact process ownership, and confirmation.

**Two menu bar icons.** CodexSwoop is also running. Use the note in the AgentSwoop menu
(**Quit CodexSwoop…**) or quit CodexSwoop from its own menu. A second copy of AgentSwoop exits
by itself and shows the menu of the copy that is already running.

**"Profiles could not be loaded."** The AgentSwoop registry is unreadable or from a newer version;
it is never overwritten. `registry.backup.json` next to it is the previous version.

**Migration failed.** Codex profiles keep working from the CodexSwoop folder. The next launch
retries; see [MIGRATION.md](MIGRATION.md).

**Diagnostics.** Settings › Diagnostics › Copy Diagnostics copies a report without profile
names, paths or secrets.

## CodexSwoop-era notes (Codex engine)

Applies to experimental **1.0.0 (4)** / `v1.0.0-rc.1`: Apple Silicon arm64 only, deployment target macOS 14.0 (Sonoma runtime acceptance not performed). Automated checks run on macOS 27.0.1 (26A434); final installer/first-launch acceptance is untested. Only Codex **26.1007.21159 (20052)** at `/Applications/ChatGPT.app` is supported; other builds/locations are unsupported. The app is ad hoc signed and not notarized. Technical ChatGPT identity verification is absent, full authentication isolation is not guaranteed, and Live Usage is disabled (identity/Usage deferred to 1.1). See [Release Notes](RELEASE_NOTES_v1.0.0-rc.1.md) for installation and Gatekeeper guidance.

## Codex installation not detected

Open Settings and select **Refresh**, or **Choose…** to point AgentSwoop at the Codex app. Any
Codex version is accepted (since AgentSwoop 2.1.1); only the app's identity (`com.openai.codex`)
and a runnable main executable are required.

## The AgentSwoop menu stops responding to clicks

Fixed in 2.1.2. Before that, the menu could close while one of its dialogs (a profile editor sheet
or a confirmation) was still open; the dialog disappeared with it but kept blocking the menu, so
the next time the menu opened it ignored every click. Since 2.1.2 the menu stays open while a
dialog is open, dialogs are shown above the menu, and clicking the menu bar icon brings an open
dialog to the front. On an older version, quit AgentSwoop from Activity Monitor and open it again.

## "The Codex app's files changed or could not be read"

This appears when Codex is in the middle of updating, or its files cannot be read. It is a
file-integrity check, not a version check. Wait for the update to finish and try again; nothing
was closed.

## Opening is blocked

Read the message beside the profile and in Settings. Recheck that the profile is linked and the Codex installation is verified. A profile label or manual confirmation does not verify the signed-in ChatGPT account. Some account-switching and window-specific features remain unavailable in this pre-release build.

If CodexSwoop reports unknown ownership, a changed environment, an unsupported build, or a previous operation needing review, stop and follow that message. Do not repeat the action to force it through.

## Previous operation needs review

Review the visible Codex instances and any unsaved work. Then select **Check Again** and confirm the read-only review. Check Again does not launch or close Codex and does not retry the operation. If the warning remains, keep the state unchanged and contact the maintainers with a short, redacted description. Do not remove or edit recovery files, bypass recovery, or delete account data.

## Unknown running instances

**Close Others & Open** may stop if a running Codex instance cannot be tied to a linked environment. Review the open Codex windows and the profiles you have linked. If you cannot identify an instance or confirm that it is safe to interrupt, cancel and leave it as it is. The app cannot promise automatic switching while an instance is unknown.

## Accessibility permission

Account opening through the verified process does not require Accessibility. Settings only reads and displays the current permission status. A window-specific feature may require permission; use its **Open Accessibility Settings** control only if you intend to use that feature, then return to Settings and select **Check Status**.

## Launch at Login

Launch at Login is optional. If Settings says approval is required, open **System Settings → General → Login Items**, approve AgentSwoop, then return to the app and select **Check Status**. If the setting is unavailable or reports an error, AgentSwoop can still be opened manually.

## Usage unavailable

Since 2.2.0 usage appears in the profile rows. A state other than numbers says why: **Unverified** (the numbers could not be tied to this profile's account, or two profiles share an account), **Unavailable** (Codex could not be started or answered), **Not set up** / **Waiting** (Claude: run Set Up Usage Monitoring from the profile menu, then use Claude Code once). Settings › Usage monitoring has Copy Usage Diagnostics. Refresh for Claude only re-reads the local cache. See [Usage monitoring](USAGE_MONITORING.md).

## Menu bar indicator shows `~42%`, `—` or `42%*`

`~` means the number is last-known (older than its freshness window or the latest read failed); `—` means no usable reading (the window's reset passed, or nothing was read yet); `*` means some chosen windows have no current reading. Refresh All, or check Settings › Usage monitoring. Antigravity numbers are from the `agy` command-line tool, not verified as the Desktop app's account.

## Notifications do not appear

Turn **Usage notifications** on in Settings (macOS asks once). If you declined, allow AgentSwoop in System Settings › Notifications and switch it on again. **Send test notification** checks delivery. Notifications fire only on a new, fresh reading that crosses a threshold; starting the app, a stale value or a passed reset time never produces one. If macOS suppresses banners for the ad-hoc signed development build, that is a platform limit of the development signature.

## Many files in `~/.gemini/antigravity-cli/log`

Each `agy` start writes its own log. AgentSwoop starts it about every 5 minutes (10 minutes while the numbers do not change) and never deletes the tool's files; turn off Settings › Usage monitoring › Antigravity if you do not want these reads. You may delete old logs yourself.

## Claude Free accounts show "Usage details unavailable"

Authenticated `claude.ai` Free accounts can be connected and linked normally; because Anthropic's Free dashboard returns no numeric quota windows, AgentSwoop displays **Free · Usage details unavailable** rather than fabricating 0% or 100%. If the account is later upgraded to a paid plan, numeric quota windows appear automatically on the next refresh.

## Still stuck?

Include your macOS version, AgentSwoop version and build number, affected provider, the exact on-screen message, and steps to reproduce. Use fictional profile names and redact paths or other personal details. Never share tokens, cookies, authorization files, or account data. Use **Settings › Diagnostics › Copy Diagnostics** for a redacted summary. See [SECURITY.md](../SECURITY.md) for private security reporting guidance.
