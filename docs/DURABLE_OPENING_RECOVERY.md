# Stage 5.1 — durable opening recovery

## Root cause and previous reset points

Before Stage 5.1, `AccountSwitchingCoordinator.environmentRecoveryRequired`, its state,
`openingProgress`, `DesktopSwitchingDriver.recoveryScope`, consumed driver flags, and
`EnvironmentDispatchLedger` were process-local memory. The ledger uses `NSLock` and
arrays; it never writes a file. `ProfileManager.needsOpeningReview` and the retained
localized error provider were also memory-only, and `reload()` loaded account setup
metadata without checking opening recovery.

The coordinator raises recovery after potentially dispatched activation, launch or
quit failures, cancellation after dispatch, partial closure, or failed rollback.
`finishOpening(success: false)` revokes the capability while retaining uncertain
flags and the recovery scope. Previously, reconciliation or manual acknowledgement
cleared these flags; normal verified postflight cleared successful operations.
Process exit discarded every latch and all ledger evidence. The new code requires
the same read-only proof even through the old manual acknowledgement API.

## Journal and serialization

`OpeningOperationJournal` owns `opening-journal.json`, format version 2, and
`opening-journal-watermark.json`, format version 1. Both bind a store UUID,
monotonic revision and SHA-256 of the exact journal bytes. The watermark is atomically
written and directory-synced **first**, then the journal is atomically written and
synced. A crash between these steps leaves a detectable mismatch and blocks startup;
there is no automatic fallback to an earlier record or silent repair of a torn pair.

Only an empty new store, before any account/setup metadata exists, bootstraps
automatically under metadata.lock. An existing older store with neither file is
`legacyUninitialized`, not clean. One missing file, a rollback of one file, mismatched
store/revision/hash, a corrupt record or a future schema is review-required. A
versioned idle envelope is the terminal state; it retains the last settled record
so another Swoop that observed that exact operation can explicitly recheck it after
the owner finishes. Pending records are never deleted by startup, timeout, failure,
or UI dismissal. An empty journal cannot dismiss an existing live latch.

The separate `initializeAfterLegacyRecoveryReview(expectedCatalogDigest:)` API is
not called by startup or any Reset/Check Again UI. It creates only the missing pair,
requires matching current metadata under both locks, and is available for a future
separately authorized migration after the older app's live recovery is resolved.
It does not itself establish that resolution. No legacy migration was performed.

Persisted fields are an operation UUID and mode, boot-session identifier, target
environment UUID, exact captured process generations/launch dates, other environment
UUIDs and generations, a SHA-256 digest of the reviewed metadata catalogs, and an
ordered list of possible effects. Pending and last-settled evidence also bind the
reviewed build policy, official Codex version/build, signing requirement, CDHash,
app.asar SHA-256 and a hash of the exact bundle's inode/nanosecond metadata snapshot.
The fingerprint is checked before effects and again during reconciliation. Any change
to the proof meaning or build policy must bump policyRevision (and schema when needed). A future
Swoop supporting another Codex build cannot reinterpret the old operation.
Names, catalog contents, environment paths,
credentials, cookies, authorization, project contents, launch arguments and account
identity assertions are not stored in the journal. Process observations are historical
evidence, never persisted claims that a process is currently running.

The driver persists intent before receiver authorization and effects before calling
the system adapter, for scoped opening, PID/environment activation, and the older
release-gated switching paths. A recorded effect means it **may** have occurred;
it does not prove dispatch or success. The native in-memory ledger remains useful
only to prove a receiver rejected an effect before dispatch in the originating
process. That definite rejection can settle the intent without another OS action.
After a crash, that volatile exemption is unavailable.

An exclusive nonblocking `opening-operation.lock` lease spans intent, dispatch and
postflight. A second Swoop cannot acquire it, dispatch another operation, or reconcile
a live owner's record. OS process exit releases the lease. Each journal read/write
also takes the existing `metadata.lock`. ProfileStore checks the journal under that
same lock and blocks metadata mutations while pending or invalid; inspections and
startup catalog loading remain available. Intent publication synchronously reads and
compares the current catalog digest **inside that lock**, after acquiring the operation
lease, including standalone window and PID paths. There is no actor hop between
comparison and publication. Normal lock contention blocks the attempted action but
alone does not invent a permanent unfinished-operation latch.

The captured main/helper/child process generations include libproc start-time
microseconds, cross-checked against ps start time, UID, ancestry and executable path.
Second-resolution `ps lstart` alone is insufficient for PID reuse. Native recovery
rejects evidence missing this precision; fresh native samples compare complete child
generations as well as the GUI launch date.

Files must be single-link, owner-only regular files; directories and path ancestors
must pass the existing symlink/ownership checks. Writes reuse `AtomicMetadataWriter`
(private same-directory temporary file, file `fsync`, atomic rename), then `fsync`
the parent directory. Failures prevent dispatch or retain review. Unexpected states,
unsupported versions, invalid effect ordering, duplicate receivers and conflicting
metadata are rejected without repairing or overwriting the record.

## Startup and Check Again

Startup and every coordinator entry check the durable record. A pending/invalid
record restores Needs Review and blocks new actions. Existing live latches cannot
be cleared by discovering an empty file. There is no replay, automatic retry,
automatic reconciliation, timeout-based dismissal or force quit.

Check Again acquires a fresh exclusive lease, checks the same Mac boot session,
compares metadata digests, reconstructs an **expired** observation-only scope,
and uses strict read-only supported-build, directory, signature, association and
process inventory checks. The recovered scope is never registered as native
dispatch authority. Native proof samples ownership/inventory twice, including
the live PID set, then rechecks catalogs before committing the idle envelope.

The exact original target generation must survive when one was captured. Every
submitted quit group must be absent, with no reused captured PID or surviving child;
unsubmitted receivers must retain their original generations. Unknown/unbound
instances block settlement. A partial close also requires a living owned target;
missing processes alone are insufficient. Launch recovery after restart requires
a captured owned result generation (recorded by the following activation intent).
A launch with no result and no surviving originating launcher handle remains
unresolved. A boot-session change, or failure to read that session, remains blocked
even if every old process disappeared. No account identity or Usage verification
is created by these checks. Recovery reports the typed `safeForNewOperation`
resolution, leaves `openingResult` empty and never claims historical window activation
success. The UI says “Ready for a new operation.” Details explicitly distinguish
current safety from earlier activation/account identity. Normal verified postflight
still has its separate opening result; insufficient proof remains Needs Review.

Some intentionally conservative states cannot be resolved through Check Again:
intent-only crashes, unreadable/invalid/future journals, boot changes, unobserved
launches, and contradictory metadata/processes. They require a separately agreed
safe investigation; there is no generic “dismiss” or delete-journal button.

## UI and compatibility

The compact menu shows `Previous operation needs review.` and `Check Again`.
Technical explanations remain in Details; the existing diagnostic section is shown
first when Details is requested, without relying on native Form scrolling.
EN/RU/UZ-Latn are complete. Opening
buttons are blocked during review; the store independently protects setup changes.
The old `Check Result` behavior now routes through explicit read-only review rather
than silently reconciling before a new opening attempt.

The installed older app never wrote this journal. Its current unknown operation
cannot be reconstructed from an empty new journal. Stage 5.1 does not resolve that
live operation and must not be installed by closing/replacing the old running app.

## Safe future update sequence — separate authorization required

1. Keep the installed Swoop running. Use its own Check Result to resolve its live
   recovery and review the result. If sufficient proof is unavailable, stop and
   separately agree a safe preservation/investigation procedure. Do not fabricate
   a historical journal or clear the warning by restarting.
2. After documented resolution, separately authorize the app update. Recheck the
   exact installed/build identities and clean recovery state, and back up only the
   allowlisted app and Swoop metadata/preferences without accessing authorization.
3. With the older resolved app quiescent and a separately approved metadata write,
   review the exact legacy catalog digest and initialize the journal pair using the
   narrow bootstrap API. Recheck both files/revisions and unchanged account metadata.
   Never use this step as a substitute for the old live result or to repair a torn pair.
4. Replace only the authorized Swoop bundle with a verified candidate. Keep official
   Codex processes and account/environment data untouched. Preserve rollback copies.
5. Verify the replacement signature/resources and startup UI/journal behavior. Any
   future real lifecycle acceptance is an independently authorized gate. Do not
   infer account identity, distribution acceptance, or old-operation success from
   a successful build or an empty journal.

## Validation

All automated lifecycle effects use synthetic adapters and temporary stores. The
CoreChecks worker exercises actual separate QA process exit before postflight,
intent-only and partial records, and interprocess lease contention. XCTest covers
restart restoration, failed completion writes, partial closure, corrupt/future
records, generation changes, unknown processes, boot changes, failed/successful
Check Again, and protected metadata. UI fixtures load a real pending journal in
a fresh manager and render the compact warning and Details in all three languages.
Final command results and environment limitations are recorded with the Stage 5.1
handoff; they do not constitute real Codex lifecycle or account acceptance.


## Safe investigation of unresolved evidence

For intent-only crashes, unobserved launches, boot changes, unknown processes, build
drift, missing/corrupt/future records or torn watermark pairs:

1. Keep the warning. Do not delete/reset the journal, replay effects, reconnect
   environments, force quit, or treat disappearance after reboot as success.
2. Preserve the allowlisted journal/watermark and Swoop metadata bytes, file identities,
   permissions and revisions in a separately approved evidence location. Do not
   collect authorization, Keychain, cookies or project contents. This documentation
   does not authorize a real backup/write by itself.
3. Inspect format/store ID/revision/hash and supported-build compatibility read-only.
   Take fresh process/association/ownership samples; label unknown facts explicitly.
   If a live owner holds the lease, let the operator finish or investigate that owner;
   another Swoop cannot steal it.
4. If normal Check Again can prove current safety, use only that path. A future schema
   needs a compatible reviewed reader. Corruption, rollback and a torn pair need an
   individually reviewed forensic/migration plan with exact evidence and explicit
   approval; none is automatically repaired. Intent-only or new-boot records cannot
   be promoted to historical success from absent processes.
5. Stop if evidence remains insufficient. Any real lifecycle, metadata repair or
   legacy bootstrap is a separate operation-specific authorization, not a consequence
   of reading this plan. This stage adds no generic reset button or repair command.

## Guarantee boundaries

The tests exercise atomic-write barrier faults, file/directory fsync on the local
filesystem, abrupt QA-process
exit before/after intent, effect and postflight writes, and torn bootstrap/transition
pairs on the local macOS filesystem. They do not emulate physical power loss,
controller caches, failing storage, every APFS recovery scenario, or all supported
OS/hardware versions. `fsync` plus atomic rename is not claimed as universal hardware
power-loss durability; a detectable inconsistent pair fails closed.

0600, owner checks and SHA-256 detect inconsistencies, not hostile writes by the same
UID. A coherent rollback/replacement of **both** files and all related metadata by
that UID (or a full-volume snapshot restore) cannot be detected without an external
trusted monotonic anchor. This implementation intentionally adds no Keychain/server
counter and makes no absolute tamper-resistance guarantee. A real finding of such a
restore belongs to the separately approved investigation above.
