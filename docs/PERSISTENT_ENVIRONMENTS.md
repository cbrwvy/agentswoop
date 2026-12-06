# Persistent managed environments

Current update: Stage 2.9.1 applied the separately authorized Work association replacement once, revision 3, retaining Primary and original A. [Stage 3.0 opening modes](ACCOUNT_OPENING.md) are prepared and production-gated. Earlier preparation/replacement proposals below are historical; no native identity proof follows from permanent storage.

Stage 2.6 adds preparation to the existing ProfileStore actor, metadata lock and atomic writer. There is no second environment store or coordinator. Real external/research associations and legacy profiles remain schema 1 and are not migrated.

```text
~/Library/Application Support/CodexSwoop/
  profiles.json / profiles.backup.json
  environments.json / environments.backup.json
  managed-environments.json / managed-environments.backup.json
  metadata.lock
  Profiles/{immutable-lowercase-profile-UUID}/
    codex-home/
    electron-user-data/
```

`prepareManagedEnvironment(profileID:)` creates only empty storage and records a pending prepared association in an independent schema-1 catalog. It does not link the account, launch Codex, start sign-in, import credentials, or rewrite profiles.json. Pending entries never imply Connected or Active. Managed environment UUID equals the original profile UUID; renames do not change paths. Existing external/managed links are not overwritten; a temporary-research profile can have a separately prepared candidate without replacing its current link. The current UI exposes preparation only for unbound profiles.

Preparation requires an existing safe private store and profile reservation. It checks canonical paths, every ancestor for symlinks, current UID and 0700 modes. It uses an O_DIRECTORY/O_NOFOLLOW retained directory descriptor, exclusive mkdirat and fstatat checks; any pre-existing child, including a dangling symlink or file, blocks creation. It rechecks root/base device and inode before committing. New directories are 0700; JSON is regular, singly linked, current-owner, 0600 and bounded to 1 MiB. Neither existing data nor unsafe permissions are repaired. flock serializes cooperating processes; the actor serializes local requests.

Metadata commits use the existing synced temporary-file/atomic-rename writer and retain the previous snapshot. Cancellation before the commit leaves no new metadata; cancellation racing with atomic commit cannot undo a completed commit. Failure can leave empty retained directories. Repeated preparation refuses existing storage rather than overwriting or recursively cleaning it. Missing prepared directories fail revalidation and are never recreated automatically. Removing a profile with pending or retained environment directories is blocked; disconnect and recovery never delete Codex data.

`recoverManagedEnvironmentBackup()` is explicit and accepts only a valid prior schema with existing profile UUIDs and exact managed paths. It preserves damaged metadata and restores metadata only. Unsupported future schema, corrupt/missing backup and orphan references fail closed. Restoring an older registry may leave newer directories unlisted; those directories remain protected by presence checks. Recovery is not authentication rollback. The metadata transaction cannot atomically undo filesystem creation or external Desktop behavior.

These checks protect accidental misuse and cooperating writers. Same-UID adversarial parent replacement, power-loss durability and shared Keychain/browser/updater behavior are not proven security isolation. Do not promise an OS sandbox.

## Actual safe fixture

Two new empty managed fixtures were prepared and reopened under ignored `build/research/stage26/persistent-fixture-{UUID}`. They are persistent workspace test directories rather than /private/tmp. The test runner's `--prepare-managed-fixture` mode creates synthetic local names and uses this exact production storage code; no official application, credential or live binding is involved. The actual root is recorded privately in persistent-fixture-result.txt. Repeated normal regression fixtures remain disposable and separate.

Safe cleanup of this retained fixture is manual and separately scoped: require the exact generated root and fixture catalog, verify current UID/modes/no symlink and both homes still empty, no process using it, and no unexpected files. If any condition is unknown, retain it. No cleanup command or automatic deletion API is provided. Never point this test mode at a real account.

## Transition of existing temporary A — not executed

1. Separately approve preparation of a candidate for the existing additional-profile UUID in real persistent managed storage. Preserve both current association and A in place. This stage created only test storage.
2. Validate candidate roots, owner/modes/identities and the reviewed official build. Back up only Swoop metadata; never inspect/copy auth.json, credentials, cookies or Keychain.
3. Separately approve one official empty-candidate launch, including residual autonomous shared-auth risk. Verify actual routing/roots/process ownership; stop on unexpected authorization or primary changes. No automatic retry/quit.
4. Only after another explicit agreement, the human signs into the same existing free account through the official UI/browser. No third account, automated OAuth, callback interception or primary re-login is required by this plan.
5. Establish supported identity proof or keep manual/unverified status; verify independent primary continuity and one separately approved normal restart/session-persistence checkpoint.
6. Only after acceptance, separately approve replacement of the existing additional reference, preserving its original profile UUID. A reviewed metadata replacement transaction with a previous-reference snapshot is still required; the current link API intentionally rejects duplicate profile bindings. Do not disconnect the working reference to fake an atomic migration.
7. Retain original A and its association snapshot until the user explicitly decides on disposal. No move, copy, auth restoration, Keychain edit or automatic cleanup is authorized.

Canonical CODEX_HOME may affect credential-store namespacing. Moving A into Library is therefore not a session-preserving migration. New persistent enrollment is a deliberate one-time official sign-in; future repeated-login-free switching remains unproven until real acceptance. Temporary A is never automatically production-ready.
