# Account setup — manual test handoff

Current contract, 2026-10-13. Profile removal, saved-list clearing and fresh setup supplement [environment opening](COMPLETE_ACCOUNT_OPENING.md). All real remove/reset/sign-in/open/close acceptance is reserved for the user. The installed build is a local test Release, not a notarized public 1.0 distribution.

## Ordinary UI

- Profile → Manage (ellipsis) → **Remove Profile…** works for linked Standard External, Managed, unlinked and last profiles. Native confirmation defaults to Cancel and warns that an existing Codex instance remains open and becomes unmanaged. Only the selected UUID's Swoop profile, active association and preparation registry are removed. Its environment reference is retained separately.
- **Settings → Accounts & Storage → Clear Saved Accounts…** clears only the inactive Managed account records displayed in this section. Active profiles, associations, Managed preparation registry, their revisions and their six current/previous metadata files remain unchanged. The list heading and confirmation explicitly distinguish saved records from active profiles. A verified metadata snapshot is created first; Cancel is default and consent starts unchecked. The action is disabled when no saved Managed records remain. Application preferences and Launch at Login remain unchanged. This replaces the old destructive active-profile reset; it does not restore profiles previously removed by the old action.
- **Add Account → Use Existing Codex** binds the standard `.codex` and `Library/Application Support/Codex` directory pair to a new profile UUID. It does not sign in, move files, or claim technical account identity. A pair already owned by an active profile is refused.
- **Add Account → Sign In to Another Account** creates a new UUID and two empty owner-only directories: `Profiles/<uuid>/codex-home/` and `electron-user-data/`. It never reuses old storage or copies authentication. After success choose the new profile → **Open Separately**, then use official Codex **Sign In** yourself.
- **Settings → Saved Accounts → Restore <name> · <UUID>…** restores the original profile UUID/name, association and preparation registry after explicit confirmation. It rechecks the original directory identities, ownership, permissions, supported pair layout and UUID; reused UUID/name or changed directories are refused. Nothing is launched or moved. Saved entries say **Retained · not linked**. Clearing the saved list forgets these restoration entries but does not delete their directories or authorization.

Profile removal and saved-list clearing never access environment contents, Keychain or credentials, perform logout, or dispatch any Codex lifecycle request. Old Managed environments and reserve A remain on disk. An old unmanaged running instance can block Close Others & Open. In that case save work and close that instance yourself through official Codex. Open Separately remains independent of unrelated unknown instances. Usage retains its strict technical identity gate.

## Consistent storage and recovery

The existing schema/revision formats remain compatible; no startup migration rewrites current metadata. A new owner-only `retained-environments.json` sidecar stores inactive references. Every setup preview captures all eight active/previous metadata files, exact bytes and filesystem generation plus full catalogs. Commit obtains the existing exclusive process lock and compares the snapshot, UUID, revisions and complete associations. New/restored environment directories are rechecked after confirmation.

Saved-list clearing uses a distinct `clearSavedManaged` journal operation. Its before/after sets are additionally checked to forbid changes to any active-family current/backup file. Only `retained-environments.json` and its previous-version backup may change. Non-Managed retained references (including research bookkeeping outside the displayed list) are preserved. Legacy `reset` journals remain explicitly recoverable from their original verified before/after bytes; they are never reinterpreted as the new action. No startup migration or live cleanup is performed.

Each operation first writes and rereads a complete bounded metadata snapshot in `SetupBackups/<operation UUID>/snapshot.json`, then writes a durable `setup-journal.json`. All writes use existing atomic JSON replacement. Existing environment contents are outside the transaction's file allowlist. Single-file legacy recovery refuses dangling active references.

A partial write leaves the journal and blocks ordinary reads/mutations. **Review Interrupted Setup…** offers Cancel (default), Finish Setup Change, or Restore Previous Setup. Recovery requires the exact journal UUID, verified backup and current file bytes matching the recorded before/after sets; foreign edits or malformed journal/backup block recovery without overwriting them. Recovery reconciles the entire set and verifies it before removing intent. No blind retry or automatic rollback. If sync after verified intent removal fails, current success is still established; after a crash a reappearing intent requires the same explicit review.

Managed preparation can leave an empty unlinked UUID folder if interrupted before metadata commit. It is never deleted or reused automatically. A very large snapshot exceeding the bounded metadata limit is refused safely. Recovery of externally tampered metadata requires investigation; there is no unsafe overwrite button.

## Automated evidence

`Tests/CoreChecks/AccountSetupChecks.swift` exercises linked/unlinked/last/one-of-two removal, reset, cancel, concurrency/replaced inode, repeated removal, backup/journal/partial-write failures, restart recovery in both directions, tampering, original Managed restoration, duplicate binding, fresh UUID/empty directories, changed-directory rejection, synthetic authorization sentinels and complete remove/re-add with both mock opening strategies. No fixture invokes official Codex.

Run `scripts/check.sh` for Swift CoreChecks, Python checks, Debug/Release build/signatures, formatting/plists and available Xcode checks. Run `scripts/check-account-setup-ui.sh` for offscreen fixture rendering of empty/two-profile states, both Add Account choices, retained Settings and interrupted setup, Light/Dark, plus native Cancel-default and reset consent assertions. This compiles current source into a disposable helper; no modal is shown. Its temporary storage is deleted afterwards. Debug fixture mode disables the native lifecycle adapter. Release ignores test storage flags.

Historical account-setup checks passed: 422 executable Swift checks, 91 Python tests, Debug and Release builds/signatures, formatting/plists, and 14 offscreen setup renders with native confirmation assertions. Full Xcode/XCTest is unavailable in the selected developer directory, so those checks are explicitly SKIP. Logs are `build/account-setup-final-checks.log`, `build/account-setup-ui-checks.log` and `build/account-setup-build-final.log`.

The original installed app and allowlisted metadata backups are private under `build/research/account-setup-handoff/`; the final package installation evidence and additional verified backup are in `build/research/account-setup-final-handoff/`. Backups contain Swoop metadata only, never environment contents. The installer compares official process generations, root directory identities and metadata bytes before/after replacing only `/Applications/CodexSwoop.app`. XCTest/native Xcode builds require full Xcode and are reported SKIP when unavailable.

## Manual checklist

1. Open `/Applications/CodexSwoop.app`. Cancel Remove Profile once; profiles and processes should remain unchanged.
2. Remove Work, then Primary. Verify their official Codex windows, projects and sign-in remain unchanged; inspect No accounts yet.
3. Add Primary through Link Existing Account. Add Work through Add Another Account; choose Open Separately and sign in officially in that new environment yourself.
4. Open each profile repeatedly and return to the previous one. Check the visible account and that no duplicate appears. Close a target yourself, then test its launch.
5. If old Work or A is unmanaged, Close Others must block with a reason. Save work and close those unknown instances yourself before testing confirmed closing.
6. Choose Close Others & Open, inspect its process list and Unknown warning, cancel, then confirm only with work saved. Verify only the listed instances close normally.
7. Restart Swoop and check profiles, links and Codex sign-in. Optionally remove the newly added Work and explicitly restore the old Work from Saved Managed Environments; avoid a conflicting active name.
8. Test Clear Saved Accounts on fixture storage with active profiles and saved inactive rows: Cancel, unchecked consent, then conscious confirmation. Verify the saved rows disappear, the action becomes disabled, and active profiles/links, preferences, processes and Codex data remain unchanged. Repeat with an empty saved list; it must not reset active profiles.

Automatic tests establish fixture behavior and safe installation, not live authentication, official application launch/quit acceptance or public release readiness. The user performs these real actions.

## Saved-list correction validation

The current regression suite verifies clearing one/multiple saved rows, two active profiles, no-op/repeat behavior, exact active bytes/inodes/modification dates and revisions, concurrent active changes, verified backup failure, interrupted write recovery in both directions, legacy reset-journal recovery and preserved environment sentinels. UI checks render the corrected Settings, disabled empty-list action and active profile after clearing in EN/RU/UZ-Latn and Light/Dark. The confirmation now counts saved records and states that active profiles are preserved.

Current logs: `build/saved-reset-validation.log` and `build/saved-reset-ui.log`. Real user account records are not cleared during validation or installation.

Final saved-list correction evidence: **462 executable Swift checks, 91 Python tests, 120 offscreen setup renders**, Debug/Release bundles and strict local signatures passed. Full Xcode/XCTest remains unavailable; safe mode skips the two legacy crash-worker tests. A real disposable QA GUI run confirmed Cancel, unchecked consent, clearing the saved row, disabling the empty-list action and retaining both active profiles/links. SHA-256, inode and nanosecond modification times of the three active current files matched before/after; unit scenarios also cover their three previous-version files. Evidence is in `build/saved-clear-gui-result.json` and the before/after fixture files.

The corrected Release is installed at `/Applications/CodexSwoop.app` and running. Verified app/metadata backups and installation evidence are under `build/research/saved-account-clear-update/`. Installation preserves the actual user's metadata byte-for-byte and does not clear saved records, restore previously removed profiles or operate official Codex.
