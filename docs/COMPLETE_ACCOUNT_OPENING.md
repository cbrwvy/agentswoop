Release preparation update, 2026-10-13: the user reports that the manual account/opening/repeated-switching checklist now passes in the local environment. The installed handoff observations below are historical. This does not verify technical identity, live Usage, isolation, platform coverage or distribution readiness. See [the current release backlog](TASKS.md).

# Complete environment opening — manual test handoff

Profile removal, reset and fresh account creation are now described in [ACCOUNT_SETUP.md](ACCOUNT_SETUP.md). Removing a profile can leave its running instance unmanaged; an unidentifiable old Work or A correctly blocks Close Others.

Current opening contract, 2026-10-12. This supersedes the historical one-shot trial and account-identity-dependent opening runbooks. The successful Work PID trial is retained as evidence in [PID_SCOPED_OPENING.md](PID_SCOPED_OPENING.md). New native launch/close and repeated switching acceptance belongs to the user's manual tests; automatic validation does not establish that acceptance.

Every linked permanent Managed or Standard External profile exposes **Open Separately** and **Close Others & Open** through its ordinary account menu. No startup flags or persisted permissions are required. The old `--pid-opening-trial` startup now exits with an explanation. Unlinked, temporary or unsupported targets remain blocked.

## Opening and operation authority

Both actions reuse AccountSwitchingCoordinator, DesktopSwitchingDriver, NativeDesktopSystem, ProfileStore and the existing ownership resolver. The environment-scoped branch is explicit and cannot produce technical identity or authorize Usage. Legacy global lifecycle, primary lifecycle, AX activation and live Usage gates remain false.

A running target receives one PID-addressed NSRunningApplication activation request, followed by bounded actual foreground observation and ownership verification. AX is not required; selecting a specific window is not claimed. An absent target receives one launch request for the pinned official application, with the linked CODEX_HOME, CODEX_ELECTRON_USER_DATA_PATH and user-data-dir, using the existing LaunchServices specification and an allowlisted launcher environment. Positive ownership of both roots, generation and signature must appear before activation and success. There is no duplicate-launch fallback when a running target is ambiguous, no automatic retry and no account/authentication operation.

Explicit GUI confirmation creates a runtime scope for one operation: exact target, mode, profiles, revision/full associations, managed registry, retained research references, captured PID/UID/start/native launchDate groups and exact other instances. The scope is short-lived and each effect is consumed before dispatch. The native adapter checks its retained scope, metadata/directory identities, pinned official bundle/resources/signature and current ownership again, including immediately before effect dispatch. Completing or abandoning an operation revokes its authority. Confirming one operation does not unlock another.

## Closing other instances

Read-only inventory compares fixed-field process metadata with native application instances, includes other copies sharing the official bundle ID, resolves both roots and validates live signature against the pinned installation. Unknown, overlapping, detached or changed ownership blocks the entire close operation before any quit. Known Standard External instances require an additional unchecked consent checkbox.

The native Cancel-default dialog names every affected instance, its PID and scoped Idle/Busy/Unknown activity, and warns about unfinished tasks, local/cloud background work and unsaved data. Native activity remains Unknown; it is never presented as Idle. The user explicitly accepts that uncertainty. Scoped activity and the entire remaining inventory are checked after confirmation and before each quit; changed activity needs fresh consent. Cancel Operation is available while an operation is running. Cancellation stops further requests; an already delivered request may still take effect.

Only NSRunningApplication.terminate() on the verified receiver is used. Every captured process group and root must disappear within ten seconds, with no replacement, before the next action. No force quit, mass signals or automatic recovery. A present target stays running and is activated last; an absent target launches after confirmed exits. Closing several instances is not atomic: a later failure may leave some closed and the target unopened.

The [close-confirmation consent correction](REPEATED_SWITCHING_CONSENT.md) disables the action until additional standard-instance consent is checked. Each dialog starts unchecked and names the affected profile. A missing checkbox can no longer silently dismiss an enabled close action as cancellation.

## Retained reserve A

The existing, private, schema-validated `environments.backup.json` can supply a retained Temporary Research reference. It does not restore or change revision 3. The reference is only a candidate: current guarded lab marker, directory identities/ownership/permissions, unique live process group, both roots and signature must all pass. Its directories must be separate from current associations. A matching instance appears as **Reserve A · retained research environment**, separately from Work, with its actual PID/activity. It can be closed normally only as part of the explicitly confirmed list. It can never become the opening target or be deleted by these actions.

If the backup is missing or cannot identify A safely, A remains unknown and blocks Close Others. A stale historical PID is never used as current authority. Open Separately does not require other instances to be identifiable.

## Errors and repeat use

Fresh selection after success or cancellation creates a new plan and scope. A possible dispatched effect followed by failure/cancellation clears success and reports recovery required; confirmed closed names remain visible. No process is restored automatically. **Review Previous Operation…** asks the user to inspect Codex, defaults to Cancel, then performs read-only metadata, directory, build and process checks before clearing the latch. The next operation still requires fresh checks and confirmation.

The native adapter now distinguishes consumed authority from an actual submitted request. A final receiver/preflight rejection with no submitted request and no confirmed closures returns an ordinary error; it does not require manual result review. A new manual selection receives fresh authority. Submitted or unknown effects and partial closures still require review. See [SWITCHING_LATENCY.md](SWITCHING_LATENCY.md) for the validation and remaining live acceptance boundary.

Known submitted requests can now settle through [strict read-only reconciliation](OPENING_RECONCILIATION.md). The menu stays selectable for a new check; no new effect can occur until the old requests are settled or explicitly reviewed. The new operation then needs a fresh plan and consent. Reconciliation never retries a request or claims prior success.

Profiles, UUIDs, association revision 3, permanent account directories and reserve A are not written by opening operations. Tests use synthetic user-data sentinels to verify preservation. Actual official application behavior after a user-requested launch/normal quit still requires manual acceptance.

## Validation

`build/full-opening-validation-final.log`: 401 executable Swift checks and 91 Python tests passed. Coverage includes both profiles, absent launch/present activation/return/repeat, several instances, cancellation, busy serialization, scoped Busy/Unknown, unknown instances, reserve A with fresh marker/backup checks, changed PID/UID/start/launchDate/roots, launch/quit/timeout/wrong foreground, partial multi-quit/post-close launch failure, operation authority and recovery, unchanged metadata/data and strict Usage separation. All lifecycle effects in these checks are fixtures. Main-thread startup checks, formatting/shell/plist checks and Debug/Release bundles passed. XCTest and native Xcode project builds are unavailable with the selected Command Line Tools and reported SKIP.

Private read-only live preflight and installation evidence are retained in `build/research/complete-opening/`; they contain no credential or account-data snapshots. Installed bundle, backups, metadata hashes and official generations are checked independently. Local ad hoc signing is not Developer ID signing or notarization.

## Manual checklist

1. Open installed CodexSwoop normally. Both existing profiles must offer both actions.
2. Open Work Separately; cancel once, then confirm. Confirm Work comes forward and other instances remain open.
3. Open Primary Separately, then Work again. Repeat; verify no duplicates and correct visible account yourself.
4. Close a test target normally yourself, then Open Separately. Verify correct existing chats/projects and authorization, and exactly one new instance.
5. Choose Close Others & Open. Inspect all names/PIDs/activity, including separate Reserve A if running. Cancel; no instance should exit.
6. Repeat with explicit consent only when work is saved. For Standard External closing, tick its additional checkbox. Verify only listed others exit and the target comes forward.
7. Open the closed profile again, then test Close Others in the opposite direction. A remains on disk.
8. If an error/timeout occurs, inspect surviving instances and use Review Previous Operation before starting fresh. No automatic retry or force quit should occur.
9. Verify Usage still says verification required. Check chats/projects/data remain intact. Report profile, action and visible error without credentials.

## Installed handoff result

The final Release is installed at `/Applications/CodexSwoop.app` and one installed Swoop process is running. Strict deep signature verification, exact Release file hashes/modes and the resource allowlist passed. Both `CodexSwoop-before.app` and the displaced original in `build/research/complete-opening/` match the verified old bundle. The allowlisted metadata backup and current metadata remain byte-identical, including file identities/modes/mtime; revision 3 and all recorded current/reserve directory identities remain unchanged. The only normal quit performed during installation addressed the verified installed Swoop receiver. All three official Codex main PID/UID/start generations are retained in final postflight.

Read-only native preflight recognized Standard External, Managed Work and reserve A, with zero unknown instances. Both action plans for both profiles passed fresh checks; each close plan lists its two others including a separate reserve A. The observer ran through LaunchServices so its own temporary inspection children were outside Codex's captured process groups. An earlier standalone observer failed safely; a stale local archive caused an initial helper crash. Neither altered metadata or official generations. The successful helper compiled directly from current sources; product and tests were independently built through SwiftPM.

Visual installed-menu acceptance is **not verified**: the GUI tool timed out while attaching to Swoop. The process and installed bundle were then verified independently. No official Codex activation, launch, quit, login, account API or Keychain operation was performed. New launch/close/round-trip behavior now belongs to the user's manual tests. XCTest/native Xcode build and external signing/notarization remain unverified; no commit, push or publication was performed.
