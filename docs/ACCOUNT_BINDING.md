# Stage 2.5 — account environment integration

Stage 2.9 update: [safe association replacement](ENVIRONMENT_REPLACEMENT.md) is implemented for synthetic acceptance and read-only preview. Real replacement is separately gated; historical pending implementation steps below are superseded. No production switching or machine identity proof follows from this update.

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Date: 2026-10-12. Verdict: **CONDITIONAL GO for separately approved reference binding; NO-GO for production switching.**

Follow-up: separately approved stage 2.5.1 saved both existing real references after a ps-parser repair and successful native read-only preflight. Basic real GUI/reload acceptance passed; identity remains unverified and lifecycle remains off. This outcome supersedes pending-binding items below: [ACCOUNT_BINDING_TRIAL.md](ACCOUNT_BINDING_TRIAL.md).

This is an implementation and fixture-validation result. No new official Codex launch, quit, login, logout, OAuth, account/read request, credential access or Keychain operation occurred in stage 2.5. The one-start and persistence authorizations from stages 2.3/2.4 are consumed and must never be reset or reused. Their results remain in [DESKTOP_LAUNCH_RESULT.md](DESKTOP_LAUNCH_RESULT.md) and [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md).

Only two existing human accounts are needed: the primary Plus account and the free account already signed into research A. Earlier proposals for a third/disposable B account or another macOS user are historical alternatives, not requirements of this plan. B remains unused.

## Architecture and release boundary

Existing `AccountProfile`, `ProfileStore`, `ProfileManager`, SwiftUI menu, `AccountSwitchingCoordinator`, activity model and native warning presenter are reused. Four core components were added:

- `EnvironmentAssociation` / `EnvironmentValidator`: immutable references, kinds, directory identity and validation.
- `DesktopOwnership`: pure matching of normalized directory/process evidence, exercised with synthetic snapshots.
- `DesktopSwitchingDriver`: the existing coordinator's adapter, with profile-store retention checks and runtime identity proof.
- `NativeDesktopSystem`: build-specific signature validation, metadata observation, structured launch request and targeted normal quit. Its lifecycle entry points independently fail closed.

`DesktopIntegrationPolicy.lifecycleEnabled` is a compiled **false** constant. There is no preference, launch flag or metadata field to unlock it. UI availability requires that gate, healthy association storage and a fresh Connected state. The shipped verifier always returns unavailable without I/O. A stored association or human visual report cannot mint Connected/Active. Removing the single constant is insufficient to establish readiness; the verifier, standard-account lifecycle and full acceptance remain missing.

The minimum future lifecycle scope is **sequential management of one positively identified additional instance**. The primary is an external reference and must not be closed automatically. Standard-external associations are rejected by the launch/quit driver. Existing primary plus additional instances may coexist, but a unique matching instance is required per managed environment. Foreground switching to an already running standard instance and a full round trip between the two real accounts are not implemented or claimed ready.

## Profile identity, environment reference and runtime state

| Layer | Data | Persistence |
| --- | --- | --- |
| Local profile | Existing UUID, name, dates | Existing `profiles.json` v1 |
| Environment association | Profile UUID, environment UUID, kind, immutable canonical roots, device/inode/UID/mode, provenance and directory-check date | New `environments.json` v1 |
| Observed instance | PID, UID, process start generation, related generations, native launchDate | Memory only |
| Account proof | Correct profile/environment/generation, fresh checkedAt and expiry, or unavailable/signedOut | Memory only; production bridge unavailable |

Neither sidecar contains credentials, email, subscription, account ID, transcript data, a token, or an authoritative active/connected flag. Profiles named `Primary` and `Additional` are not special identifiers; the UI always operates on their existing UUIDs. No duplicate entries or automatic renames are created.

| State | Meaning and current UI behavior |
| --- | --- |
| Not connected | No association; Connect Account opens a metadata-only form. |
| Environment linked | Reference-layer result; not an authentication assertion. |
| Verification required | A reference exists but current account identity is unproven. This is the current linked-profile UI state. |
| Connected | Fresh matching runtime identity proof required; unavailable in native production now. |
| Active | Fresh matching proof and selected instance required; never restored from disk. |
| Reauthentication required | Reserved for a supported verifier's confirmed signed-out result, not inferred from a missing auth file. |
| Error | Unsafe/changed/missing directory or failed metadata check; controlled message. |

## Storage compatibility and durability

Legacy schema remains **1**. Linking/disconnecting does not rewrite `profiles.json`, names, UUIDs, dates or reserved directories. No migration or reset is required. Existing unbound profiles remain Not connected. All migration/compatibility tests use generated fixtures.

```text
Application Support/CodexSwoop/
  profiles.json / profiles.backup.json          # unchanged legacy schema
  environments.json / environments.backup.json # independent schema 1
  environments-damaged-UUID.json               # explicit recovery only
  metadata.lock                                # shared lock for both catalogs
  Profiles/{existing-profile-UUID}/             # retained on disconnect/removal
    codex-home/                                # future managed enrollment
    electron-user-data/
```

The existing actor, nonblocking flock and checked atomic writer are reused. New sidecar files are 0600, bounded to 1 MiB, and validated before writes. A missing primary with an existing backup cannot silently reset. Explicit recovery preserves damaged reference metadata and restores a valid previous snapshot. Unknown schemas cannot be edited or recovered over, including when they contain unknown future fields. References to deleted profiles, duplicate profile/environment IDs, repeated directory identities and overlapping paths are rejected. A linked profile cannot be removed until disconnected. Recovery and disconnect never open/copy/remove Codex data.

Directory validation uses lstat on the specified directories and their ancestors, rejects symlinks and noncanonical paths, checks current UID and modes, and captures device/inode/UID/mode. Separate roots must not overlap. Managed/isolated/research roots require 0700; standard external roots must not be group/world writable and are never chmod'ed. Revalidation detects replacement at the same path and fails rather than creating missing data. Temporary references additionally require the original bounded 0600 `lab.json` marker and guarded UUID layout; this is our own non-secret marker, not a Codex state file.

| Kind | Policy |
| --- | --- |
| Standard External | References default `~/.codex` and `~/Library/Application Support/Codex`. Does not prove the running primary's effective configuration or account. No automatic primary lifecycle. |
| Isolated External | Existing paired UUID directories under the OS user's home, outside managed storage. Retain all data on disconnect. |
| Managed | Future enrollment directly under `~/Library/Application Support/CodexSwoop/Profiles/{profile-UUID}/`. Paths remain fixed after official sign-in. This stage does not enroll. |
| Temporary Research | Original guarded `/private/tmp/codexswoop-lab-{run-UUID}/Profiles/{environment-UUID}` only. Explicit temporary label; no relocation or cleanup. |

**A's durability is not solved by linking.** Its original `/private/tmp` paths remain in place and may be removed by macOS. Matching-backend research indicates canonical CODEX_HOME can affect credential-store namespacing; moving/copying an authorized home is not a migration strategy. A later separately approved enrollment can sign into the **same free account** in fresh persistent paired directories, leaving A intact. That needs official browser interaction and acceptance of possible shared Keychain/callback effects; no third account is needed and no such operation occurred here.

## Versioned process ownership and lifecycle preparation

The native adapter is pinned to the reviewed official `/Applications/ChatGPT.app`, identifier `com.openai.codex`, version `26.1007.21159`, build `20052`, OpenAI team `2DC432GLL2` and reviewed app.asar SHA-256. It verifies a strict deep code signature and archive hash; discovery in the menu alone is not trust. An update or alternate installation is unsupported until reviewed. The app picker is discovery-only; it does not redirect this driver to an unreviewed executable.

Observation uses fixed metadata commands `ps` (PID/parent/UID/start/executable only) and `lsof` (descriptor names reduced in RAM to allowed-root counts). It does not request argv, process environment, content, transcripts or account APIs. Raw descriptor names and OS errors are not logged. Failure, denial, overflow or timeout is uncertainty, never an empty safe inventory.

A candidate needs stable samples before/after observation, positive **both-root** use by its official main executable, a direct official backend child using the intended CODEX_HOME, matching ancestry/UID/generations, native bundle/executable/launchDate and no sampled default-root mixing for an isolated environment. External descendants are tracked by stable ancestry. Multiple matching mains, wrong UID/parent, PID reuse, unexplained root use or mixed defaults reject the observation. An unrelated primary is not a quit target. New PID/window, lack of an app or number of processes is not evidence of account identity or Idle activity.

Native quit would use one `NSRunningApplication.terminate()` on the freshly revalidated selected native handle; it does not broadcast by bundle identifier. Source identity and both source/target references are rechecked before dispatch. Related PID disappearance and replacement root use are checked within the supplied exit budget, capped at 10 seconds; there is no force escalation. Observation subcommands share deadlines instead of each extending the wait. OS scheduling/syscalls are not hard real-time guarantees. Timeout/cancellation stops further operations without killing even diagnostic children.

The prepared launch uses one structured `/usr/bin/open -n -g` request, explicit paired overrides, PATH/LANG, the reviewed official bundle and `--user-data-dir`. The launcher does not inherit credentials or parent environment and has no shell interpolation. Launch Services and Codex shell startup can still affect the application's final environment. Successful `open` delivery is not isolation: subsequent metadata and runtime identity proof must match the retained association. Launch is consumed before dispatch, with no automatic retry. The default native gate blocks **before any lifecycle operation**; these paths were not exercised against real Codex in stage 2.5.

Descriptor observation cannot prove complete security isolation, detect every detached/shared process or rule out later changes, shared Keychain, callbacks, token refresh, updater and remote state. There is no atomic activity/quit handshake. These remain release gates, not supported guarantees.

## Existing coordinator, safety and recovery

The manager constructs the new driver and passes the existing native activity-confirmation presenter to the existing coordinator. No second safety manager exists. `ConservativeActivityChecker` remains the production default: **Unknown on every attempt, no I/O**. Busy/Unknown require their distinct native warning, Cancel is default, and Switch Anyway is explicit. Consent is followed by a fresh check; preparation and changed activity trigger further checks/consent before quitting. Approval/input waits, child/background work and local/cloud distinctions remain part of the existing evidence model, not fabricated runtime inventory.

Source/target data is not staged, copied or changed during switching. Before lifecycle effects, rollback clears in-memory preparation with unchanged metadata. After any quit or launch dispatch, rollback reports recoveryRequired; it cannot truthfully promise restoration of an external process or auth state. No automatic relaunch, credential restoration or fallback to the primary is attempted. Cancel cannot undo an already delivered OS termination request. A future supported identity verifier must also have explicit bounded cancellation/deadline behavior.

## Available UI

Connect Account operates on an existing selected profile. The form distinguishes a default-location reference from an existing UUID environment, describes what is unverified, checks directories and saves **only CodexSwoop metadata** after Link Environment. Cancel writes nothing. It does not initiate sign-in or create environment directories. “Import Current Account” is explanatory wording for the default-directory reference, not a claim of reading/importing authenticated identity.

Linked rows show Verification required and a temporary warning where applicable. Check Connection revalidates directories and reports that identity is still unverified. Disconnect asks for confirmation and removes only the reference; all Codex files/processes remain. Corrupt association storage keeps legacy profile rows visible but disables binding until explicit valid recovery. Switch Account remains disabled with the safety reason visible. Settings/layout, localization, branding and README redesign are deferred.

## Safe tests and build evidence

`./scripts/check.sh --safe-process-checks` passed **88 Python tests + 110 Swift executable scenarios** on macOS arm64/Swift 6.4. This includes **45 new Swift scenarios** for binding/storage/identity/ownership/native gate and coordinator integration. Two older worker-force-termination scenarios were deliberately skipped. All new lifecycle/account proofs are synthetic types under Tests; production ships no fixture system or fake account data. Existing own-worker process tests operate only on generated disposable data.

Coverage includes standard/isolated/managed/temporary references; duplicates/overlaps; missing/invalid/symlink/replaced/unsafe paths; multiple instances/wrong owner/PID reuse; fresh/expired/unavailable/wrong identity; success/failure/timeout; Busy/Unknown cancel/consent/rechecks; Idle→Busy change; target loss before quit; atomic-write rollback; corrupt/unsupported schema and recovery; orphan backup refusal; Unicode profiles and UUID persistence across relaunch; unavailable app restoration and incompatible build. Synthetic success is **not official Desktop integration proof**.

Debug and Release SwiftPM app bundles were built and locally ad hoc signed under `build/debug` and `build/release`; neither installed copy nor DMG was replaced/published. Full Xcode is absent: package XCTest (including four new test methods), native Xcode build/archive, macOS 14 and Intel validation remain unrun.

`Tests/GUI/prepare_fixture.py` prepares a separately signed QA-copy bundle with a unique identifier and a pinned generated fixture root. The Debug-only `CodexSwoopTestStorageRoot` plist key prevents UI-tool relaunches without argv from selecting user storage. Ordinary shipped bundles contain no such key; Release ignores it. Explicit malformed/missing Debug test-root arguments exit rather than falling back to real storage.

### GUI validation and initial incident

The UI tool's first `getApp` unexpectedly launched Debug CodexSwoop without `--test-storage-root`; its initial inspection timed out. A later selection exposed the real two local profile rows, both Not connected. No CRUD, reference linking, disconnect, recovery or switching action was invoked. Ordinary ProfileStore load can read existing profile metadata and normalize its own directory permissions; this was **not** a fixture-only GUI run and must not be reported as one.

The accidental Debug instances were closed normally: the visible Quit CodexSwoop action, followed by one narrowly identified normal-quit helper for the remaining new Debug process. The helper checked PID, executable URL, bundle identifier, native launchDate and object equality and sent no signal. The installed CodexSwoop was not a target. A subsequent metadata-only check found legacy `profiles.json` mtime still `2026-10-11 <example-time>` and no `environments.json`. No before/after byte comparison was made. Real Codex account directories, credentials and Keychain were not involved.

The fixture GUI run then used the uniquely identified QA bundle with its pinned generated root. “Test storage” and two distinct fixture names were verified before interaction. Native form Cancel left sidecar absent; Check Directories enabled Link Environment; Link saved only one sidecar reference and showed Verification required; Check Connection retained that status and displayed the identity limitation; Switch and linked-profile removal were disabled; Disconnect Cancel retained the reference; confirmed Disconnect returned Not connected while preserving both profile UUIDs/names/revision and every generated directory. File assertions checked the **fixture** side effects after the visible actions. QA was quit normally and its process absence confirmed; the installed copy remained running. This accepts the basic new metadata UI, not real binding, actual account identity, all accessibility/appearance/error cases or official Desktop integration. A clipped top-level safety caption found during inspection was changed to wrap fully.

## Exact next manual plan — separate approval required

This is a proposed checklist, **not permission or an instruction to run it immediately**. Stop before metadata binding of real environments or any lifecycle/auth trial. The installed app is unchanged; opening a development bundle without test arguments uses normal profile storage, so treat that as an explicit user choice.

1. User separately approves **reference-only binding** of the two existing rows in a reviewed new build. Scope: own `environments.json`, backup and lock; no official Codex launches, quits, login/logout or Keychain operations. Keep the existing installed copy, original catalogs and both Codex windows intact. To avoid launching the old app or running two writers, the user can quit **CodexSwoop only** through its menu and open the reviewed `build/release/CodexSwoop.app` directly; do not replace the Applications copy or quit either official Codex. Verify the new “Link existing environments” wording before binding. flock rejects contention rather than guessing.
2. If repeating GUI preparation, run `./scripts/build-app.sh debug` followed by `python3 Tests/GUI/prepare_fixture.py` from the repository. Use only the printed QA bundle, whose own plist pins its printed fixture root; confirm “Test storage” visibly before any action. Generated names and folders contain no auth. Cancel/link/check/disconnect have passed once on fixtures. This does not prove real auth isolation. Do not open the ordinary Debug bundle without explicit isolated test arguments for a fixture run.
3. Revalidate official version/signature and freshly identify primary and A by non-secret metadata. Historical PIDs in earlier reports are not current authorization targets. If either mapping is ambiguous, paths are missing or an unexpected build is installed, stop. No liveness query is an activity or account proof.
4. In the existing `Primary` row, Connect Account → Current default environment → Check Directories. If these are not demonstrably the intended primary roots, Cancel; no configuration is read to guess them. Link only after reviewing the metadata-only scope. Expect **Verification required**, never Connected from this action.
5. In the existing `Additional` row, Connect Account → Existing isolated environment → choose the **original A UUID folder** already recorded in the stage-2.4 plan, containing `codex-home` and `electron-user-data`. Check Directories must recognize the original guarded marker. Do not select a copy, move A, create a replacement or point at B. Link only after reviewing the temporary warning; expect Verification required.

   Historical A folder (must be revalidated, never recreated if missing): `/private/tmp/codexswoop-lab-<private-UUID>/Profiles/<private-UUID>`.
6. User visually confirms that the primary still shows the intended Plus account/projects/history and A still shows the intended free account. Report only yes/no; do not send emails, transcripts, screenshots of private data or tokens. This is operator evidence, **not an implemented identity bridge**, and does not enable Switch Account.
7. Check Connection verifies only directory metadata. Cancel the form at any stage before Link to write nothing. After linking, Disconnect Profile is the reversible reference-only action; it never logs out, closes or erases either environment. If anything unexpected changes, stop and retain all data; do not retry or attempt auth recovery automatically.
8. Review the identity gate separately. Identify an authoritative non-secret supported binding mechanism, scoped to the actual Desktop instance, with side effects/cancellation reviewed. Do not call account/read merely because it looks read-only: matching handler research found possible network/unauthorized recovery. An unavailable bridge means switching remains disabled; visual confirmation alone is insufficient for automatic production identity.
9. For durable use, separately decide whether to retain temporary A for research or authorize a fresh persistent managed environment for the **same free account**. Official browser sign-in and possible shared-store effects require a new explicit approval. Do not move/copy A or erase it, and do not demand another account. If this is declined, document temporary-storage risk and stop.
10. Only after the identity/storage gates are resolved, propose a precise separately authorized lifecycle trial on the additional instance: preflight, Unknown/Busy Cancel test, explicit confirmation, fresh checks, one normal targeted quit, observed exit ≤10 seconds, one same-directory launch and visual confirmation of both existing accounts. Do not close the primary automatically. The native gate must remain closed until the reviewed integration change and acceptance evidence justify enabling it.

For each proposed real reference operation, only CodexSwoop's own sidecar/backup/lock may change; paths and account identity remain unverified until the respective checks pass. A future official launch/sign-in can autonomously change its own auth/cache/Keychain state and shared callbacks; source code cannot promise zero effects. Account refresh/logout/update independence, real cancellation/recovery, foreground routing and final A→primary→A behavior remain untested release gates.

## Remaining release gates

| Gate | Status |
| --- | --- |
| Legacy storage compatibility and reference atomicity | Fixture-proven; real catalog not migrated |
| Isolated UUID metadata binding and refusal paths | Implemented, fixture-proven; real sidecar binding pending |
| Two distinct accounts + A same-path restart | Historical stage-2.4 metadata evidence + user visual confirmation |
| Native process/descriptor matcher | Shared production policy fixture-tested; new adapter not exercised live |
| Supported fresh account identity proof | Unavailable — critical blocker |
| Permanent free-account environment | Not enrolled — critical durability blocker |
| Native lifecycle, consent, cancellation and recovery in actual two-account flow | Prepared, blocked, not accepted |
| Standard-primary foreground/lifecycle behavior | Reference only; never auto-quit; full product behavior missing |
| Keychain, callbacks, expiry/refresh/logout, detached work and updates | Unproven |
| Basic metadata GUI | Fixture run passed; real binding/all appearance/accessibility/errors remain open |
| XCTest/full Xcode, Intel/macOS 14, distribution signing | Open |

Next stage should seek approval for reference-only binding; it must not begin another real Codex/auth experiment automatically. No commit, push, release or publication occurred.

## Source change inventory

Added:

- `Sources/CodexSwoopCore/EnvironmentAssociation.swift`
- `Sources/CodexSwoopCore/DesktopOwnership.swift`
- `Sources/CodexSwoopCore/DesktopSwitchingDriver.swift`
- `Sources/CodexSwoopCore/NativeDesktopSystem.swift`
- `Tests/CoreChecks/AssociationChecks.swift`
- `Tests/CodexSwoopCoreTests/EnvironmentAssociationTests.swift`
- `Tests/GUI/prepare_fixture.py`
- `docs/ACCOUNT_BINDING.md`

Modified:

- `Sources/CodexSwoopCore/ProfileStore.swift` (reference sidecar and linked-record deletion guard)
- `Sources/CodexSwoop/ProfileManager.swift` (binding services, closed driver integration and isolated Debug QA configuration)
- `Sources/CodexSwoop/MenuBarView.swift` (reference UI and honest states)
- `Sources/CodexSwoop/CodexSwoopApp.swift` and `Sources/CodexSwoopCore/AccountSwitchingCoordinator.swift` (comments reflecting the integrated, gated adapter; existing safety behavior retained)
- `Tests/CoreChecks/CoreChecks.swift` (register new checks)
- `.gitignore` (ignore private sidecar/backup/damaged metadata)
- `docs/TECHNICAL.md`, `docs/DECISIONS.md`, `docs/SECURITY.md`, `docs/SAFE_SWITCHING.md`, `docs/TASKS.md`, `docs/VALIDATION.md`

No source files were removed. README, assets/branding, package/project configuration, existing research scripts and workflows were retained. All repository content remains untracked on unborn main with an empty index; `git diff` alone cannot review these changes. A task-start hash baseline and source-change manifest under ignored `build/research/stage25` distinguish this stage's edits. Source-only credential-pattern review found no candidate secrets, and regular Debug/Release bundles contain only the known executable/icons/plist/signature inputs, without fixture/lab files or test-system markers. Locally generated QA bundles/fixtures are separate review artifacts, never distribution builds.
