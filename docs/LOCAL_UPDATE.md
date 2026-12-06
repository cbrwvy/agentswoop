Current implementation and manual handoff: [Complete Account Opening](COMPLETE_ACCOUNT_OPENING.md). The stage-specific restrictions and trial instructions below are historical.

# Controlled local installed-app update

Current installed state: [Stage 3.4 update and first-activation preflight](FIRST_ACTIVATION_PREFLIGHT.md). The following installed-build report is historical. Stage 3.4 installed the current verified Release, retained both profiles/revision 3 and reserve A, and stopped on missing Accessibility permission before confirming an AX window.

This describes the earlier installed build. Stage 2.6 changes only workspace builds and does not replace this installed artifact; see [current readiness](SWITCHING_READINESS.md).

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Date: 2026-10-12. Result: **PASS for local update and installed-menu acceptance**. Production switching remains disabled.

The user explicitly authorized preparing and replacing the installed CodexSwoop with the latest verified Release, backing up its application and profile metadata, closing only Swoop copies normally, and checking the updated installed GUI. No official Codex lifecycle/authentication operation was authorized or performed.

## Release and backup verification

Rebuilt Release with the existing build script. SwiftPM reported the existing production build current; the resulting executable SHA-256 still matched the stage-2.5.1 verified artifact:

`0055d23d775505168c87dcc14f9a4382fcfcfccd1eacf3b2446cbace9eff40d6`

The repaired native parser and regression source hashes also matched that validated state. The prior validation was 88 Python tests and 114 Swift executable checks; these suites were not rerun for the unchanged installation artifact. Strict deep code-signature verification passed. This is a local ad hoc signature, not Developer ID signing/notarization. Display version/build remain 0.1.0/1, so hashes and observed behavior distinguish this update from the old installed binary.

Private backup/evidence directory:

`build/research/local-update-<private-run>/`

- `CodexSwoop-before.app`: complete copied installed application, file hashes/modes checked against the original, signature valid.
- `metadata-before/`: bounded own `profiles.json`, `profiles.backup.json`, `environments.json` and `environments.backup.json`. Snapshot taken under the existing shared metadata lock, copied bytes/hashes verified; private directory 0700 and files 0600.
- `backup-manifest.json`: expected old/new bundle file inventories and metadata hashes. No credential/session directories were included.
- `CodexSwoop-displaced.app`: the actual previous installed bundle retained after replacement, independently checked against the same old-app manifest and signature.

Backups were verified before quitting or replacing anything. Applications was writable through the current user's existing group membership. No sudo, owner/group change, permission adjustment or OS setting change was required.

## Shutdown and replacement

The existing trial Swoop PID <private-PID> quit through its own visible Quit action. The old installed Swoop had no window available through the GUI tool, so a narrowly scoped native helper used one normal `NSRunningApplication.terminate()` on PID <private-PID> after matching UID, bundle identifier, exact executable path, native launchDate and a fresh equal handle. Exit was confirmed within the ten-second bound, without force escalation. A fresh inventory then required no remaining Swoop processes and unchanged official Codex main generations before replacement.

The installer copied the verified bundle to a unique staging name in Applications and rechecked all file hashes/modes and its signature. macOS `renamex_np(RENAME_SWAP)` was verified on disposable own directories before atomically exchanging the staging and installed bundles. The displaced original was moved into the private evidence directory; the separately verified copy also remains. The installer includes a swap-back branch on immediate post-swap bundle validation failure; no rollback was needed or exercised against the installed app.

All installed file hashes/modes now match verified Release. Four metadata files remained byte-identical before/after replacement and GUI checks. Applications directory mode, owner and group remained unchanged. No profile, environment directory or official Codex data was removed, copied, migrated or modified.

## Installed GUI acceptance

Opening the updated accessory app initially produced a GUI-tool timeout without a window. Read-only metadata confirmed one new installed Swoop PID <private-PID> before reopening its menu. The timeout was not mistaken for a failed launch or product absence. The visible menu belonged to `/Applications/CodexSwoop.app`, not the trial/build copy.

| Profile | Loaded reference | Visible state |
| --- | --- | --- |
| Primary | Existing Standard External | Verification required |
| Additional | Original A, Temporary Research | Verification required; Temporary research environment |

Both existing UUID/name/date records and both references were retained. Each profile's menu showed Switch Account disabled; linked-record removal was also disabled. Each Check Connection action revalidated only directory metadata and showed matching directories with identity unverified and switching blocked. No product error was visible in this exercised menu/form scope. This does not certify every appearance/accessibility/error path or future startup.

Final process inventory showed only the updated installed Swoop running. Official primary PID <private-PID> and A PID <private-PID> retained UID, start generation and executable path throughout. Those metadata checks do not establish current authenticated identity, activity or unchanged account contents; chats/projects/authentication were not opened or read.

Evidence: `installation-result.json`, `launch-result.json`, `processes-after.json`, `result-summary.json` and the backup manifest in the private stage directory. The rebuild log is `build/release-update-build.log`. No raw process arguments/environment or file-descriptor names were logged.

## Stop boundary and rollback

The updated installed app is left running. Both official Codex instances remain running. No real switching, login/logout, OAuth, account/read, Keychain operation, forced termination, commit, push or GitHub/DMG release occurred.

If a later rollback is explicitly requested, quit only Swoop, verify the retained old bundle/manifest/signature and restore that bundle through a reviewed replacement. Preserve current metadata first. Restoring the older UI does not safely add reference guards; it should not be used to edit/remove linked records. Metadata restoration was not needed or tested here. Never restore or alter official Codex credentials/data during an app rollback.

Environment references are linked; account identity remains unverified. Original A is still temporary under `/private/tmp`. Supported identity verification, permanent free-account enrollment and separately authorized real switching/safety acceptance remain open gates. Stop after this local update; no next experiment is initiated.
