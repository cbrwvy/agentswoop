# Installation Guide

AgentSwoop is a native macOS menu bar application built for **Apple Silicon (`arm64`)** Macs running **macOS 14.0 (Sonoma) or later**.

## Option 1: Install from GitHub Releases (Recommended)

1. Download the latest release archive and checksum file from the [GitHub Releases](https://github.com/cbrwvy/agentswoop/releases/latest) page:
   - `AgentSwoop-v2.8.1-macos-arm64.zip`
   - `SHA256SUMS.txt`

2. **(Recommended) Verify the SHA-256 checksum** before extracting:
   ```bash
   shasum -a 256 -c SHA256SUMS.txt
   ```
   Confirm the output reports `AgentSwoop-v2.8.1-macos-arm64.zip: OK`.

3. **Extract the archive** (in Finder by double-clicking, or via `ditto` to preserve signatures and permissions):
   ```bash
   ditto -x -k AgentSwoop-v2.8.1-macos-arm64.zip ./AgentSwoop-extracted
   ```

4. **Move `AgentSwoop.app` to `/Applications`**:
   - If upgrading an existing AgentSwoop installation, quit AgentSwoop from its menu bar popover first and optionally keep a backup copy of your previous `AgentSwoop.app`.
   - Drag `AgentSwoop.app` into `/Applications` (or copy it with `ditto ./AgentSwoop-extracted/AgentSwoop.app /Applications/AgentSwoop.app`).

5. **Launch AgentSwoop** from `/Applications` or Spotlight. AgentSwoop runs as a menu bar accessory app (no Dock icon); look for the Dual Spark icon in the top-right macOS menu bar.

---

## Code Signing & macOS Gatekeeper Notice

> [!IMPORTANT]
> AgentSwoop release archives are **locally ad hoc signed** (`codesign --sign -`). They are **not** signed with an Apple Developer ID certificate and are **not notarized** by Apple.

Because the app is not notarized, macOS Gatekeeper will likely display a security warning the first time you open a downloaded copy (for example, *"AgentSwoop" cannot be opened because the developer cannot be verified* or *"Apple could not verify AgentSwoop"*).

- **Do not** disable macOS Gatekeeper globally (`spctl --master-disable`).
- **Standard macOS approval:** If you have verified the SHA-256 checksum and trust the release, open **System Settings › Privacy & Security**, scroll to the **Security** section, and click **Open Anyway** next to the AgentSwoop notice, then confirm.
- **Alternative (zero Gatekeeper warning):** Build AgentSwoop directly from source on your own Mac (Option 2 below).

---

## Option 2: Build from Source

Building from source requires **no account credentials**, **no third-party Swift packages**, and **no external network downloads** once cloned.

### Requirements

- Apple Silicon Mac (`arm64`)
- macOS 14.0 (Sonoma) or later
- Xcode / Swift 6 toolchain (`xcode-select --install` or full Xcode from the Mac App Store)

### Build & Install Steps

```bash
git clone https://github.com/cbrwvy/agentswoop.git
cd agentswoop

# Build a release app bundle (ad hoc signed) -> build/release/AgentSwoop.app
./scripts/build-app.sh release

# Verify bundle signature
codesign --verify --deep --strict build/release/AgentSwoop.app

# Install to /Applications (preserving signature)
ditto build/release/AgentSwoop.app /Applications/AgentSwoop.app
```

### Launching with a Clean Environment

Launch AgentSwoop from Finder, Spotlight, or **Login Items**. Avoid launching directly with bare `open` from a terminal session that exports AI API keys (such as `ANTHROPIC_API_KEY` or `CODEX_HOME`), because `open` forwards the terminal's environment variables to the app. If launching from a terminal, use a clean environment:

```bash
env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin open /Applications/AgentSwoop.app
```

---

## Upgrading & Rollback

- **Your data is preserved across upgrades:** Profiles, settings, and usage connections live under `~/Library/Application Support/AgentSwoop/` (and `~/Library/Application Support/CodexSwoop/` for adopted Codex profiles). Replacing `/Applications/AgentSwoop.app` never modifies your profile directories or AI app sign-in sessions.
- **Safe rollback:** Keep a copy of your previous `AgentSwoop.app` before upgrading. To roll back, quit AgentSwoop, restore the previous `.app` bundle into `/Applications/`, and launch it.

---

## Uninstalling

1. Quit **AgentSwoop** from its menu bar popover (power icon).
2. Move `/Applications/AgentSwoop.app` to the Trash.
3. **(Optional)** Remove AgentSwoop's local metadata folder at `~/Library/Application Support/AgentSwoop/` if you no longer need isolated profile directories or web usage sessions.
   - Note: Deleting `~/Library/Application Support/AgentSwoop/Providers/` will remove any isolated profile folders created inside it; your default provider installations (`~/.codex`, `~/.claude`, `~/.cursor`, `~/.gemini`, `~/Library/Application Support/Claude`) remain untouched.
