# Stage 2.5.1 — controlled binding of existing environments

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Date: 2026-10-12. Result: **GO for metadata references and GUI reload; NO-GO for real account switching.** Production lifecycle remains compiled off; account identity remains unverified.

Follow-up: the user separately authorized the local installed-app update, which is now completed with backups and installed GUI acceptance. The trial copy was closed; updated Applications copy is running. The update proposal below is historical. See [LOCAL_UPDATE.md](LOCAL_UPDATE.md).

## Saved references and honest UI

| Existing profile | Environment kind | Existing roots | UI after reload |
| --- | --- | --- | --- |
| Primary | Standard External | Default `.codex` and `Library/Application Support/Codex` under the OS user's home | Verification required |
| Additional | Temporary Research | Original A UUID `<private-UUID>`, original paired roots under the guarded `/private/tmp` lab | Verification required; Temporary research environment |

Both existing profile UUIDs, names, dates, schema 1 and catalog revision 2 were retained. `profiles.json` and `profiles.backup.json` remained byte-identical to the prewrite snapshots. No profile/account/environment was created or renamed. No authorization was moved to Application Support.

Environment linked means the references were saved and directory metadata checked. It does not establish authenticated identity. Connected/Active were not displayed or persisted. Historical stage-2.4 human confirmation is not supported runtime identity proof.

## Initial stop, approved repair and successful checks

The initial preflight stopped before writing because the native adapter returned no primary match. After the user's separate approval, fixed ps executable-column padding in `NativeDesktopSystem.swift` and added `DesktopProcessMetadata.parse`. It removes only leading column delimiters, preserving internal/trailing executable-name characters.

Stricter parsing exposed a real system UID spelling of `-2`. The parser now normalizes the Darwin 32-bit signed/unsigned uid_t representation before current-user filtering. Four regression scenarios in `AssociationChecks.swift` cover padding/tabs and exact official path/generation, paths containing spaces, signed UID equivalence and malformed observations. Empty inventories, malformed rows and duplicate current-user PIDs fail with uncertainty; UID/ownership/lifecycle checks were not relaxed.

Successful preflight and final postflight verified:

- Exactly the two expected existing profile records; no initial sidecar and two exact references after binding.
- Canonical roots, ancestor symlink/directory checks, UID/modes and pairwise non-overlap through the production validator. Primary roots are UID <example-UID>, mode 0755/0700. A lab/Profiles/UUID/paired directories are UID <example-UID>, mode 0700.
- Every original A device/inode/UID/mode tuple matches the stage-2.4 plan; bounded own 0600 marker and original UUID layout pass validation. No recursive Codex data walk or content inspection. The native folder picker displayed the selected UUID folder's two child directories; neither child was opened.
- Reviewed official version/build, strict deep signature and app.asar hash match.
- The corrected native adapter uniquely matches primary PID <private-PID> and A PID <private-PID> with their original UID/start/native launchDate, positive paired-root use and direct backend. Preflight related counts: primary 40, A 15. Postflight: primary 36, A 15. Main generations retained; complete background-process continuity is not claimed.
- Auxiliary metadata samples showed no root users outside the respective ancestry or main-root crossover. These are partial point-in-time descriptor observations, not access tracing, authentication, Idle evidence or complete isolation proof.

Ignored evidence: `build/research/stage251/{preflight-result.txt,postflight-result.txt,diagnostic-result.json}`. Raw descriptor names, argv/environment, credentials and account/chat contents were not logged.

## Metadata writes, backups and recovery

Before writing, bounded regular singly linked owner-only own catalog files were snapshotted under the existing shared metadata lock. Snapshot directory is 0700, files are 0600; copied bytes/hashes were verified. Manifest records both sidecars initially absent. Only own profile JSON/backup and a manifest were copied; no Codex data or credentials.

GUI writes used the existing `ProfileStore.linkEnvironment`, shared lock and atomic writer:

- New `environments.json`: schema 1, revision 2, two exact references with distinct profile/environment UUIDs, original paths, current device/inode/UID/mode, provenance and check dates; 0600.
- New `environments.backup.json`: schema 1, revision 1, the first primary reference; 0600. This is the writer's previous-revision backup, not a snapshot of both links.
- Existing metadata lock reused. Normal Swoop load may normalize its own storage-directory permissions; Codex directories were not chmod'ed.

Prewrite snapshot: `build/research/stage251/metadata-before/`. Full post-link sidecar snapshots: `after-link-environments.json` and `after-link-environments.backup.json` in that ignored stage directory. Legacy catalog/backup bytes, saved identities and UUID uniqueness were independently checked. Sidecar bytes remained identical across restart and Check Connection.

No restore was performed. A later explicit restore must quit only Swoop copies, verify snapshot hashes, preserve current sidecars and use metadata-only disconnect or reviewed atomic metadata restoration. Initial state had no sidecar; the built-in revision-1 backup contains only the primary link. Never restore, move, copy or delete Codex auth/data as part of metadata recovery.

## Real GUI and test-Swoop restart

A unique QA-copy bundle was assembled from the reviewed Release allowlist and locally ad hoc signed. All 38 file-backed Mach-O sections match Release, including executable code. Bundle identifier/display name and embedded signature differ, so full executable hashes differ. Release uses the normal own metadata root; no fixture override, mock account or fake production status was used. Installed Applications copy was untouched.

The accessory-app UI tool timed out on the initial background launch. Read-only metadata confirmed exactly one test Swoop PID <private-PID> before reopening its existing menu. This was not treated as launch failure or process absence. Visible GUI acceptance then passed:

1. Primary default form → Check Directories → Link Environment: Verification required.
2. Work existing-isolated form → original A UUID folder → Check Directories: temporary-storage warning → Link Environment: Verification required and Temporary research environment.
3. Check Connection: matching directories, identity unverified, switching blocked. Switch Account and linked-profile removal disabled.
4. Test-copy Quit CodexSwoop exited PID <private-PID> normally. Absence verified before restart. Installed Swoop PID <private-PID> and both official Codex main generations retained.
5. One test-Swoop restart produced PID <private-PID>. After an accessory UI timeout, its single running process was confirmed before reopening the menu. Both references/statuses/caption reloaded; Work Check Connection retained unverified identity and disabled switching. Byte assertions confirmed persistence.

Restarted trial Swoop remains running for review. Neither official Codex was closed/restarted. This accepts basic real-reference GUI/reload, not all appearance/accessibility/error cases or two-account lifecycle behavior.

## Validation, authorization boundary and remaining risks

`./scripts/check.sh --safe-process-checks` passed **88 Python tests + 114 Swift executable scenarios**, zero failures. Two legacy force-termination checks deliberately skipped. Debug/Release built and ad hoc signatures verified. Full Xcode absent: XCTest, native Xcode build/archive, Intel and macOS 14 unrun. Log: `build/research/stage251/checks.log`.

No official Codex launch/quit/restart, login/logout, OAuth, account/read, credential access/copy/move, Keychain operation, system setting change, B operation or A cleanup was initiated. Direct writes targeted own reference metadata only. Metadata continuity cannot certify unchanged account contents; current authorization/projects/history were not opened or machine-read. No commit, push, DMG publication or release.

A remains temporary under `/private/tmp`; linking cannot make it durable. Fresh supported account identity, durable free-account enrollment, real activity coverage and consent/cancel/recovery acceptance, primary foreground behavior and shared Keychain/callback/refresh/logout/update tests remain prerequisites for switching. No further experiment starts automatically.

## Installed app: manual update awaits a separate decision

Installed `/Applications/CodexSwoop.app` has an older executable despite the same display version and lacks the new binding UI/guards. Updating is needed to use them from Applications. No installation replacement was required for this test or performed. Until update, avoid editing/removing linked records in the older copy.

Proposed manual steps, pending the user's confirmation:

1. Quit **CodexSwoop only**, installed and trial copies, through their own menus. Leave both official Codex instances running.
2. Preserve metadata snapshots and the old installed Swoop bundle for rollback. Replace only `/Applications/CodexSwoop.app` with checked `build/release/CodexSwoop.app`.
3. Open updated Swoop; verify both original rows, Verification required, temporary A caption and disabled switching. Do not change OS/login-at-startup settings. Stop on a security prompt; do not bypass it automatically.

The agent has not executed these update steps and stops here awaiting the next instruction.
