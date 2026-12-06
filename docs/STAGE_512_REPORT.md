# Stage 5.1.2 — zombie process preflight investigation

Scope: read-only installation diagnosis and synthetic tests. No installed Swoop
shutdown/restart, official Codex lifecycle action, Check Result action, legacy
bootstrap, live metadata write, installation, commit or push is authorized here.
The Stage 5.0/5.1 working changes are retained.

## Cause and observed evidence

The failed Stage 5.1 preflight expanded every official-bundle process to its full
descendant tree, then called `DesktopProcessMetadata.preciseGeneration()` for every
member. A direct, non-bundle descendant of the second official GUI main was a
terminal zombie. The refusal occurred at `PROC_PIDTBSDINFO`, before descriptor
ownership, association resolution, native application identity or live signature
checks. It was not a result from recovery reconciliation.

Repeated real-Mac observations found the same terminal PID, parent, owner and
microsecond start time. `ps` reported state `Z` and `comm` as `<defunct>`; it retained
PID, parent, UID and second-resolution `lstart`, but did not identify the original
executable. No claim about that executable or the historical operation is made.
Both `proc_pidinfo(PROC_PIDTBSDINFO)` and `proc_pidpath` returned zero with `ESRCH`.
A full-size `sysctl(CTL_KERN, KERN_PROC, KERN_PROC_PID, pid)` record independently
confirmed `kp_proc.p_stat == SZOMB`, PID, `kp_eproc.e_ppid`, effective UID and
`kp_proc.p_starttime` seconds/microseconds. No process was signaled or reaped.
The precise identifiers stay in ignored local evidence; this document includes no
private process arguments, environment, paths, account identifiers or authorization.

Apple's XNU [process-info implementation](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/proc_info.c)
uses live-process lookup for the selected BSD/path flavors. Its
[kernel sysctl implementation](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/kern/kern_sysctl.c)
iterates live and zombie lists for `KERN_PROC_PID` and copies kernel status and
start time into `kinfo_proc`. The local SDK supplies the ABI and `SZOMB` constant;
there are no hard-coded structure offsets. Apple's [ps implementation](https://github.com/apple-oss-distributions/adv_cmds/blob/main/ps/ps.c)
also reads kernel process metadata through sysctl, so it is corroboration, not a
second independent kernel authority.

This was a correct fail-closed refusal of an incomplete live generation, exposing
an installation-classification limitation: an exited terminal descendant was being
subjected to the active-executable proof. It was not an active managed GUI instance,
and it does not change the active process generations. Unique association
ownership remains unproven for the separate reason below. A zombie cannot prove
that a prior quit/launch/activation succeeded.

## Minimal change and boundaries

`NativeDesktopSystem.inspectInstallationProcesses(associations:)` reuses the existing
inventory, descriptor, ownership, association, native identity and signature checks.
There is no background observer or parallel process manager. A private session
separately retains terminal witnesses across every sample of the same preflight.
A witness requires all of the following:

- `ps` state begins with `Z`; `<defunct>` text alone is insufficient.
- Two full-size, successful `KERN_PROC_PID` reads agree exactly on terminal status,
  PID, parent, effective UID and valid microsecond start time.
- UID matches the current user, PID/parent match `ps`, and kernel start time matches
  UTC `ps lstart` at its available precision.
- The process is a leaf in the complete `ps` snapshot, including other users' rows.
- Its parent is in the selected official process tree, is not a zombie, passes the
  original libproc/executable generation proof, predates the terminal child, and
  matches the parent's final active generation in that snapshot.
- Every later sample retains exactly the same terminal and parent generations.
  Disappearance, reparenting, PID reuse, status change, a missing/short/denied kernel
  record or incomplete parent evidence causes refusal.

Only then is that terminal leaf omitted from installation's active ownership set.
All active selected processes still use the original complete generation proof.
Unknown GUI instances still block inventory validation. The result is a distinct
opaque `InstallationProcessPreflightReport`; equality compares complete private
active-instance and terminal evidence, not just counts. It grants no lifecycle or
recovery authority.

`observe`, `environmentInstanceInventory`, normal-exit waiting, Open Separately,
Close Others & Open, and persisted/in-memory recovery continue to use the original
strict path. No zombie omission is available to these callers. Historical quit
proof still requires every submitted PID to be absent; a zombie is not absence.
No journal, watermark, operation lease or legacy initialization is written by the
new helper. Legacy-uninitialized remains a migration state, not proof of a clean
historical operation.

## Synthetic coverage

The new XCTest scenarios cover a correct live generation; failed or imprecise live
generation; confirmed terminal zombie; ambiguous state/defunct text; unavailable
zombie libproc with independent kernel proof; unavailable kernel proof; disappearance;
PID reuse within/across samples; parent change/reuse; unknown child/unconfirmed
parent; non-leaf/wrong-owner zombie; clean legacy observation without bootstrap;
and a zombie PID in a historical pending quit group. That last scenario retains
the journal unchanged and verifies refusal of recovery resolution. No test starts
or closes a real user instance of Codex.

## Validation and operational decision

Final verification on 2026-10-14 (Asia/Tashkent):

| Gate | Result | Ignored local evidence under build/stage512/ |
| --- | --- | --- |
| ./scripts/check.sh --require-xctest | PASS, exit 0 | final-check-required.log |
| ./scripts/check-xcode.sh, separate invocation | PASS, exit 0 | final-check-xcode.log |
| CoreChecks | 532 passed, zero failed | final-check-required.log |
| SwiftPM and native hostless XCTest | 69 each, zero failures; 14 new focused regressions | final-check-required.log / focused-final.log |
| Python | 95 tests, zero failures | final-check-required.log |
| Universal | Native arm64/x86_64 Debug, Release and Archive passed | final-check-xcode.log |
| Localization | 380 complete EN/RU/UZ-Latn keys, 1145 forms | final-check-required.log |
| Signatures | SwiftPM local bundles and disposable native ad hoc hardened-runtime copies passed deep/strict verification | final-check-required.log / final-check-xcode.log |
| Security | Zero findings in 169 worktree candidates and 160 index candidates; 30 ignore checks | final-security.log |
| Live continuity | All 25 allowlisted metadata files, preferences, environment directory identities, installed bundle, official GUI generations, and installed Swoop generation/signature unchanged | final-continuity.json |
| Real-Mac installation preflight | BLOCKED: duplicate association attribution, described below | final-live-preflight.log / final-guard-diagnostic.log |

The earlier full run on 68 XCTest and the preliminary preflight during compilation
are retained but are not substituted for final-source results. The transient build
preflight correctly rejected a changing live descendant while separately confirming
the terminal zombie. No test was disabled. Local signatures are not Developer ID
signing or notarization; Universal compilation is not Intel runtime acceptance.

### Remaining safe refusal

After all builds stopped, the uninstrumented production helper still refused with
`processChanged`. A disposable copy of the same core, instrumented only to print
guard line numbers and booleans, localized the remaining refusal to the final
`collectInstanceInventory` uniqueness guard. Its live observations were:

- two main generations, unchanged across snapshots;
- two native applications, unchanged across snapshots, containing both main PIDs;
- five matching association entries, each matching a known main generation;
- `entriesUnique == false`; all other final guards, including the deadline, passed.

The confirmed terminal witness passed and was excluded only from this installation
observation. Five association matches for two mains cannot establish unique
ownership. This ambiguity was previously hidden behind the earlier zombie failure.
It must not be repaired by deduplicating entries, dropping historical references,
ignoring descriptors or treating the operator's earlier Check Result as technical
ownership evidence. No such relaxation or live metadata change was made.

The default strict inventory still returns `processChanged` at the zombie's failed
libproc generation, as required for lifecycle/recovery safety. The installation-only
path gets past that terminal process but correctly stops at association ambiguity.
No pending recovery record was reconciled, settled or removed. The legacy journal
pair remains absent, and no bootstrap/operation lock was created.

### Decision and safe follow-up

**Installation remains blocked.** The terminal classification fix is tested, but
the real-Mac preflight has not passed. Reconsideration requires resolving the
separate association ambiguity with sufficient read-only evidence and then obtaining
fresh installation authority. This stage does not authorize installation, migration
or native lifecycle effects.

The next investigation can reuse the same NativeDesktopSystem snapshot/descriptor
path: assign opaque labels to the existing references, compare exact canonical root
identities and pairwise root overlap in RAM, and record only per-reference role/count
and main-generation equality. Distinguish aliases/overlapping roots from genuinely
simultaneous descriptor use across environments. Repeat stable snapshots without
compilation or other requested operations. Keep refusal if unique ownership cannot
be proved. Do not delete/rebind profiles, edit retained metadata, reap the zombie,
quit/restart applications, press Check Result, or create a parallel observer to make
this evidence pass. Any needed live repair requires a separately reviewed procedure.

All prior Stage 5.0/5.1 files outside the three intended source/test extensions retain
their original hashes. The final checked source manifest remained unchanged through
validation. Both prior commits and the index are preserved; no commit or push occurred.
