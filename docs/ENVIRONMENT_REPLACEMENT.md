# Stage 2.9 — safe environment association replacement

Scope: implementation, synthetic tests and a read-only real metadata preview only. No real reference replacement, official Codex lifecycle/activation, account API, credential access, Keychain action, installation update, commit or publication is authorized by this stage. Stage 2.8's successful permanent-session restart and human confirmation are historical acceptance, not a reusable lifecycle ticket or machine identity proof.

## Stage 2.9.1 completed checkpoint

After separate explicit approval, the existing ProfileStore mechanism applied one Work Temporary Research → Managed replacement, revision 2 → 3. Read-back through a fresh read-only ProfileStore confirmed the expected association, preserved Primary/profile properties and unchanged managed registry; the backup retained exact revision-2 bytes. Original A and its roots remained in place. Verification required and disabled production switching were retained. Private evidence is under ignored build/research/stage291. No automatic restoration or second transaction occurred.

[Stage 3.0](ACCOUNT_OPENING.md) implements product opening modes without additional real metadata writes. The dry-run and later-operation sections below describe the historical Stage 2.9 approval boundary, not a pending or reusable replacement authorization.

## Existing storage transaction

`ProfileStore.previewEnvironmentReplacement(profileID:expectedProfile:expectedRevision:expectedCurrent:target:validator:)` constructs an immutable typed in-memory preview. `replaceEnvironmentAssociation(profileID:preview:validator:)` consumes that preview under the existing actor and exclusive nonblocking `metadata.lock` flock. There is no second store/coordinator, disconnect/link sequence, migration or schema change.

The preview uses a shared existing lock and never mkdirs, chmods, creates a lock, or writes user metadata. The commit also requires existing safe storage without permission repair. The UUID, full expected profile, catalog revision, full source reference and managed registry must match. Supported transitions are original Temporary Research to that profile's prepared Managed environment, and separately approved reverse metadata restoration to retained Temporary Research. Standard External references cannot be replacement targets/sources.

All six existing Swoop catalog/backup files plus metadata.lock are checked for regular type, current owner, 0600, one link and a 1 MiB bound. Optional backups may be absent; primary catalogs and lock must exist. Existing backups must decode with a supported schema. Descriptor reads use O_NOFOLLOW and before/after descriptor/path identity checks. Snapshot comparison includes exact bytes, device/inode and nanosecond modification/change times; even an identical-byte file replacement conflicts. All profile/registry/reference changes invalidate the preview.

Canonical managed UUID paths, ancestors, UID/private modes, source/target identities and managed registration are revalidated. Every current reference and prepared entry is validated; the candidate must be separate from retained A, other associations and other prepared profiles by paths and device/inode. Missing or changed directories are never recreated. Only directory metadata and Swoop's own bounded non-secret lab marker are inspected; Codex directory contents, credentials and account APIs are excluded.

The target's truthful directory-check date is refreshed at preview time. Only known fields of the selected association and catalog revision are patched in the existing JSON object. Other associations and unknown schema-1 fields are preserved semantically; JSON formatting may change. profiles.json, its backup, managed-environments.json and its backup remain byte-identical. All user profile UUIDs and profile properties remain unchanged. The environment UUID deliberately changes from the A environment UUID to the existing profile's managed UUID.

## Commit, errors and crash boundary

1. Acquire the existing exclusive lock; compare the complete preview snapshot and revalidate directories.
2. Write exact previous environments.json bytes to environments.backup.json using the existing synced temporary-file/atomic-rename writer. Check the snapshot again at the writer's final pre-rename barrier.
3. Retain the resulting backup identity. Recheck all protected files and directories; atomically replace environments.json with the proposed bytes, with another final pre-rename check.
4. Read back the committed bytes and unchanged protected files. Return `committed(revision:)` only for the expected result; otherwise return `reviewRequired`. Never retry or restore automatically.

A backup failure prevents active replacement. An active-write failure reports `writeFailedPreviousRetained` only after read-back confirms the exact previous active state and expected backup. Unknown changes/read-back failures report `outcomeUncertain`. Cancellation before commit prevents replacement; cancellation racing after atomic rename cannot undo it. A crash between the two writes leaves the old active catalog and full old backup; after active rename, the new catalog and full old backup are retained. Temporary files contain only Swoop metadata.

flock serializes cooperating writers. Snapshot/final-barrier checks also detect observed uncoordinated changes; there is no OS compare-and-swap against a malicious same-UID writer racing the last check/rename, nor an OS sandbox or complete power-loss guarantee. This transaction never claims atomicity over Codex processes, account state or files in their environments.

## Dry-run and future approval boundary

The executable-checks tool exposes only a read-only real mode:

```sh
CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang" \
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/build/cache/clang" \
swift run --cache-path "$PWD/build/cache/swiftpm" --disable-sandbox \
  codexswoop-checks --preview-environment-replacement EXISTING_PROFILE_UUID
```

It reports profile, old/new kind, revision, managed roots, exact changed field names, retained fields, backup location and restoration procedure. Invalid UUIDs, uncertainty and conflicts produce NO-GO. It has no real commit flag and performs no process observation or lifecycle operation. Any future process evidence must use freshly rediscovered identities, never saved PIDs.

Private real output and continuity fingerprints are retained under ignored `build/research/stage29/`. Public documentation intentionally omits real profile/environment identifiers. A clean directory preview proves environment metadata only. It cannot verify the current authenticated subject.

## Exact metadata-only restoration

Before an approved forward write, retain the reviewed full source A reference and private before-catalog snapshot. The transaction's environments.backup.json will contain that complete source catalog, not the older primary-only backup. Preserve this recovery source before any subsequent metadata operation can rotate the backup.

For a valid post-replacement catalog, do **not** copy an entire old catalog over current data or use disconnect/link:

1. Obtain separate approval for metadata restoration. Read the current profile, exact Managed association and revision; they must match the accepted post-write result.
2. Retrieve the retained full A reference; validate A's original roots, UUID, owner/modes, marker and identities. Retain all account directories and processes.
3. Call the same preview with the current expected profile/revision/Managed reference and the old A reference as target. Review it; any intervening file/profile/registry change blocks commit.
4. After approval, call the same replacement method once. Only that entry is restored, with a new truthful directory-check time and monotonically incremented revision. The backup now retains the pre-restoration Managed catalog. Verify primary/profiles/pending continuity and stop.

For damaged active metadata after a crash, the existing explicit `recoverAssociationsBackup()` preserves the damaged file and restores a valid supported previous catalog. It is a separate whole-catalog recovery, requires separate approval and review of possible later changes, and is never an automatic fallback. Unsupported schemas are never recovered over. Neither form of restoration launches A, quits the managed process, performs logout/login, changes Keychain, restores credentials or cleans up files.

## Historical Stage 2.9 proposal — executed separately in Stage 2.9.1

1. Obtain explicit permission for one Work EnvironmentAssociation replacement, including its backup and active metadata writes. All lifecycle/authentication/installation/Git restrictions remain.
2. Refresh the read-only preview and compare actual source revision/reference and protected bytes with the accepted private baseline. Revalidate managed registration, roots and retained A. If separately needed, refresh process evidence without activation/lifecycle/account access; unknown evidence means stop.
3. Preserve only allowlisted Swoop recovery metadata in private storage. Review the exact proposal, including unchanged primary entry/profile UUIDs. Reject any drift instead of adapting the approved operation silently.
4. Invoke the existing store's replacement method once. Reopen via a fresh read-only store; check new revision/reference, exact previous backup, unchanged profiles/registry/primary and retained root identities. Report ambiguous outcomes without retry/rollback.
5. Stop. No GUI redesign or installed-app update is needed for metadata acceptance. Actual post-replacement GUI/reload acceptance is separately pending.

A minimal managed-association caption uses the existing row and typography; there is no layout/action redesign. The existing presentation retains “Work” (the existing local profile name), Managed Environment, Environment linked and Verification required. No runtime proof is persisted. The compiled production gate remains false, and replacement alone cannot enable Switch Account. New real post-replacement UI evidence is not claimed.
