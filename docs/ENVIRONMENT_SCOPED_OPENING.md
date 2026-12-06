Current implementation and manual handoff: [Complete Account Opening](COMPLETE_ACCOUNT_OPENING.md). The stage-specific restrictions and trial instructions below are historical.

# Stage 3.3: Environment-scoped Open Separately

Stage 3.4: [installed Release and real read-only preflight](FIRST_ACTIVATION_PREFLIGHT.md) confirm environment/process ownership but stop on missing Accessibility permission. No window ownership or real activation is accepted; native gates remain closed.

Status: prepared activation-only code. **CONDITIONAL GO for a separately authorized first trial; NO-GO for native execution in this build.** Native environment activation, global lifecycle, primary lifecycle and live Usage gates remain false. No installed application was updated or launched. Test/build results are recorded below.

## Scope and existing state

The supplied operator baseline has Primary (Standard External / Plus) and Work (Managed / Free), association revision 3, confirmed directories and prior visual account observations. Work's session persistence was previously accepted by the human. Retained temporary A is a reserve, not another selectable account. This stage does not inspect live catalogs, Codex data or credentials and does not change any real binding. Historical observations are not new technical identity evidence.

## Independent guarantees

| Claim | Evidence and scope | Grants |
| --- | --- | --- |
| Environment ownership verified | Existing exact association; safe canonical paths; retained device/inode/UID/mode; directory-only revalidation; unchanged profile and association catalogs | Candidate for environment operations |
| Process ownership verified | Reviewed installation/signature; positive descriptors for both roots; direct backend ancestry; stable related processes/UID/start metadata; unique instance; exact native launchDate | Candidate for window matching |
| Window ownership verified | Exact NSRunningApplication PID/executable/bundle/launchDate; AX application PID; sole AX window with correct PID and role; retained AX handle/token; sole CG layer-zero owner-PID ID; freshness and continuity | Address one existing window |
| Account identity user-confirmed | Optional session-only ManualAccountConfirmation bound to the full association, with non-future timestamp | Informational observation only |
| Account identity technically verified | Supported independent stable account anchor and fresh Desktop-scoped proof | Account-scoped operations, subject to their additional gates |

EnvironmentOpeningGuarantees records the first three claims separately. Its technical account claim is always false; purpose consent does not set its manual account claim either. Only a matching pre-existing manual account observation can set the latter. No environment result can be converted by this path into AccountVerification, authenticatedProfileID, UsageContext or a persisted Account Verified/Active status. No subscription label or profile name proves identity.

Environment ownership here describes accepted filesystem/process attribution, not exclusive authentication, IPC, credential-store or complete session isolation.

## Architecture and admission

The existing AccountSwitchingCoordinator remains the single serialization point. Its new openEnvironment action uses the narrower EnvironmentOpeningDriver capability implemented by DesktopSwitchingDriver. The capability contains plan, recheck, activate and finish only. It contains no launch, quit, identity or Usage methods. Existing account opening/restart paths retain their technical identity and lifecycle gates.

1. Require the independent environment activation policy, an existing catalog profile and a non-temporary, directory-verified association. Refuse pending/consumed operations.
2. Revalidate directories and reviewed installation. Observe a unique running instance; absence returns targetNotRunning immediately. No launch-readiness query or speculative launch occurs.
3. Capture fresh exact owned-window evidence. Snapshot both complete catalogs and retain a runtime-only plan ID, generation, native launchDate, AX token and CG set.
4. Present a compact native informational confirmation for this exact profile/environment. Cancel is the default/Escape action. This confirms the environment's intended purpose, not account identity.
5. After confirmation and immediately before dispatch, require the identical retained plan, unchanged catalogs/directories/build/process/window. Reacquire fresh evidence so time spent reading the dialog does not turn old evidence into current evidence.
6. Consume the one-shot activation flag before dispatch. Use the exact retained AX window and NSRunningApplication. Verify focused AX handle, native isActive and generation/ownership continuity, then recheck the plan.
7. Return environmentOpened with an environment-only result. Do not call authenticatedProfileID or change profile selection/bindings. Failures after possible dispatch require manual review across all coordinator entry points, without retry or foreground restoration. Pre-effect cancellation permits a fresh explicit attempt.

DesktopSystem exposes separate environmentActivationAllowed, environmentActivationEvidence and activateEnvironment methods. Default implementations refuse. NativeDesktopSystem checks EnvironmentOpeningPolicy.nativeActivationEnabled independently before native window queries and activation. The constant remains false. No CLI, preference, confirmation or profile metadata unlocks it. Lifecycle constants were not changed.

The old account-scoped openAccount API remains available to synthetic tests and requires its original technical identity checks. The UI routes Open Separately exclusively through openEnvironment. A missing target cannot reach the old launch branch. Launch Environment is a separate disabled action pending its own implementation/acceptance; Close Others & Open remains the separate account-scoped action.

## Window mapping and fail-closed behavior

The prepared AX adapter establishes the chain association → observed process generation → exact NSRunningApplication → AX application PID → retained concrete AX window with matching PID/role. It now requires exactly one AX window and one layer-zero CG owner window. Multiple windows, invalid candidates, missing permission, missing native handle or changed token/set block the operation, including a multi-window app with a focused candidate.

CG window IDs contribute continuity of the owner/set. They are not claimed to be a public CG-ID-to-AX-handle mapping; the retained AX handle is the address used for activation. The adapter never reads titles, projects, conversation text, screenshots or coordinate matches. AXIsProcessTrusted is queried without requesting permissions. AX calls use a one-second messaging timeout.

This is a prepared mapping with synthetic evidence, not accepted behavior of the installed Electron application. Process/window changes cannot be sampled atomically across all macOS interfaces. A post-dispatch failure may follow an actual foreground change and requires review.

## Account API and Usage boundary

The environment path has no dependency on account/read, account/rateLimits/read, AppServerProtocolSession, DesktopAccountVerifying.verify or validateLaunchReadiness. It uses only filesystem metadata, process/install ownership and native window APIs behind the separate gate. ManualAccountConfirmation is informational and never enters the verifier's expected-anchor list.

AccountUsage, UsageCoordinator, AppServerProtocolSession and usage transport policies are unchanged. Usage still needs an independently anchored technical identity and source/account-scope proof. Live Usage remains disabled. The strict Close Others path still requires technical identity for every relevant account, explicit interruption/primary consent and the independent lifecycle policies.

## UI semantics

- Open Environment is the menu section and purpose-confirmation title.
- Open Separately addresses an already running environment's existing window, with independent native readiness gating.
- Launch Environment is visibly separate and disabled pending its own checks/acceptance.
- Verify Account is a distinct unavailable technical verification action; Confirm Account Visually records only the separate user observation.
- Close Others & Open retains strict account identity, lifecycle and interruption requirements.

The environment explanation is: “Opens the environment associated with this profile. ChatGPT account identity has not been independently verified.” It appears in contextual help and the compact NSAlert, without a destructive-task warning stack. No Account Verified status is produced by environment activation. Native visual/keyboard/VoiceOver acceptance remains pending.

## Validation

All new scenarios use synthetic catalogs (revision 3), fictional PIDs/generations and injected window evidence. No native activation, official launch/quit, Accessibility prompt, account request, auth/Keychain change or real binding write is part of the checks. Native gate checks fail before inspection or effects. A fixture reserve A and catalog bytes are retained exactly.

Coverage includes the five guarantees; matching/foreign manual observations; no verifier/readiness calls; process/window ambiguity; missing AX permission/token; foreign window owner/association; stale evidence; changed PID/reused PID/generation/window; changed directories/binding/profile catalog; absent/exited target; wrong profile/consent; default/user/task cancellation; shared busy state; post-effect recovery; Usage and Close Others denial; independent policy gates; repeat explicit activation; unchanged revision/data.

Results on 2026-10-12 (arm64, Apple Swift 6.4, macOS deployment target 14):

| Check | Result |
| --- | --- |
| `swift run ... codexswoop-checks --safe-process-checks` | 344 passed, 0 failed; 37 new environment-opening scenarios; two legacy forced-worker crash checks skipped |
| `scripts/check-isolation-lab.sh` | 91 Python tests passed |
| `scripts/lint.sh` | Passed formatting, shell syntax and project/plist validation |
| `scripts/build-app.sh debug` | Built local Debug bundle; strict ad hoc signature verified |
| `scripts/build-app.sh release` | Built local Release bundle; strict ad hoc signature verified |
| `swift test ... --disable-sandbox` | Unavailable: cannot resolve XCTest with selected Command Line Tools; no XCTest pass claimed |
| Native Xcode project build | Not run: xcodebuild requires full Xcode; active Developer Directory is Command Line Tools |
| Real activation / native UI acceptance | Not run |

SwiftPM uses project-local cache paths. The initial invocation without the module-cache override was denied by the filesystem sandbox; an explicitly approved retry compiled the synthetic checks. Final runs used the existing local cache configuration. Non-fatal linker warnings report missing optional Developer Frameworks paths in the selected Command Line Tools. These warnings do not substitute for full Xcode validation.

Build products and detailed logs stay under ignored build/research/stage33 and build/debug or build/release. Nothing was installed or launched. Source comparison confirms AccountUsage.swift, UsageCoordinator.swift and AppServerProtocolSession.swift are unchanged.

## Minimum first real activation-only trial — DO NOT RUN

1. Obtain separate explicit authorization for one Work-only activation and read-only process/window preflight. Authorize an Accessibility permission request separately if needed; absent permission otherwise stops the trial.
2. Review a purpose-scoped trial build enabling only environment activation, with Work's existing association/profile/revision pinned and one-shot trial scope. Keep lifecycle, primary lifecycle, live Usage and account transports disabled. Do not update the installed app. The current constant alone is not a trial authorization mechanism.
3. With the human present, revalidate exact existing catalogs/directories, reviewed build/signature, unique stable Work process/native generation, sole owned AX window and CG continuity. Preserve Primary and reserve A. Any ambiguity or absent target stops, without launch or broader collection.
4. User explicitly confirms Work's intended environment in the native dialog. Recheck, dispatch exactly one addressed activation, verify focused AX/native active/process continuity and obtain private human pass/fail that the intended environment is foreground. Account identity remains only user-confirmed.
5. Stop. Do not return-activate Primary, retry, launch, terminate, logout, query account APIs, change credentials/Keychain or repair bindings. Any partial/post-dispatch failure requires manual review; a later action needs separate approval.

## Limitations and verdict

No real AX ownership/foreground acceptance, permissions behavior, same-bundle isolation, Spaces, minimized-window behavior, Intel/macOS 14 or native UI acceptance is claimed. Multiple-window instances deliberately block. A missing environment cannot be launched by this action. Technical identity and real Usage remain unavailable; previously supplied human observations do not close those gates. Full Xcode/XCTest availability is reported with build results.

**CONDITIONAL GO** for the prepared environment-scoped architecture and a later separately approved activation-only trial after its prerequisites. **NO-GO** for native execution with the current closed gate, account identity switching, Usage or Close Others based on manual confirmation. Stage 3.3 grants no permission for the trial itself.
