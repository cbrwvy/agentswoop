Current implementation and manual handoff: [Complete Account Opening](COMPLETE_ACCOUNT_OPENING.md). The stage-specific restrictions and trial instructions below are historical.

# PID-scoped Open Separately MVP

NSRunningApplication represents one app instance. Its PID initializer selects the instance; bundle identifier is only a validation attribute. `activate(options: [])` sends one activation request to that receiver. It does not guarantee activation, a selected window, restoration of minimized windows, or ChatGPT identity. The operation succeeds only after the actual foreground application's PID, executable and launchDate match the verified target.

## Protected branch

Open Separately routes through `AccountSwitchingCoordinator.openPIDEnvironment`, sharing the existing busy guard and recovery latch. The older AX/window path remains separate and is never a fallback. A PID plan requires a permanent Managed Environment with verified directory metadata, exact profile and association catalogs/revision, managed registry snapshot, unique process ownership, both roots in use, UID, PID/start generation, executable/live signature and native launchDate. Every relevant check repeats after the native confirmation and before dispatch. The native layer also rereads the association/revision and directory identities immediately before dispatch.

`PIDActivationScope` pins the full association, revision and complete instance. It expires after 60 seconds by default (never more than five minutes). Normal app construction supplies no scope, so native PID activation is closed. No preference enables it. The explicit `--pid-opening-trial` startup validates the pinned existing target read-only, then creates that one scope for the GUI. Merely preparing the trial never activates anything. The user must select Work → Open Separately and accept the compact native confirmation, with Cancel as default.

Driver and native adapter consume their one-shot dispatch state before the request. A consumed trial cannot be reused. Native activation selects by PID, checks the native receiver again, and calls `activate(options: [])` once. Foreground is observed for at most one second, with no activation retry. The coordinator then rechecks environment/process ownership and foreground. Refusal, wrong foreground, timeout, cancellation or changed identity reports failure; any possibly dispatched request requires review. There is no AX, launch, quit, account API or automatic recovery path.

A successful PID result explicitly has `windowOwnershipVerified=false` and `accountIdentityTechnicallyVerified=false`. User-confirmed identity remains a separate statement. Close Others, Usage and all existing global lifecycle/environment activation constants remain unchanged and closed.

## Validation

Twenty targeted mock checks cover success without AX, independent guarantees, unchanged metadata/other instance, Usage/Close Others denial, missing/expired/wrong-revision capability, cancellation/default refusal, foreign profile, absent/ambiguous process, PID/generation/UID/launchDate changes, changed association/revision/directories, activation refusal, wrong foreground, no retry, wrong confirmation, overlapping operations and native default denial. All process effects are fixture events, with fixture directories only.

The Release app bundle builds locally and passes signature verification. The first authorized installed trial failed before any activation: AppKit rejected `NSApplication.run()` off the original main thread after `dispatchMain()`. Trial preparation now keeps the original main thread's run loop alive and returns to that thread before GUI startup. A standalone regression check verifies asynchronous success and failure without launching any app. Build/mock results are not real multiple-instance acceptance.

On 2026-10-12, a separately authorized trial of the corrected installed Release passed: the user confirmed exactly one Work action and the intended instance in front without error. Passive foreground observation matched Work PID <example-PID>, executable and launchDate; fresh postflight retained Work, Primary and reserve A ownership. Metadata and association revision 3 were unchanged. Private local evidence is in `build/research/pid-trial-2/RESULT.md`. This proves the observed environment-scoped trial only; it does not verify a particular window or ChatGPT account identity.

## Exactly one future real trial — separate authorization required

1. Obtain explicit authorization to update **only Swoop** with the reviewed Release and perform exactly one activation-only attempt on the already running Work instance. Updating is not authorized by this implementation task. Keep official Primary and reserve A running; no official app launch/quit or permission change is required.
2. Read-only: refresh the real Work UUID/full association, revision 3, main PID/start generation/native launchDate, both directory identities/use, UID, executable/signature. Record all three official main generations before the trial. Any drift or ambiguity blocks; do not reuse old proof as current evidence.
3. Start the installed Swoop once through LaunchServices with the following **template**, filled exclusively from that fresh evidence:

   ```sh
   open -n -g -a /Applications/CodexSwoop.app --args --pid-opening-trial '<existing Work UUID>' 3 '<fresh PID>' '<fresh ps start generation>' '<fresh native launchDate Unix seconds>'
   ```

   Trial startup aborts if any pinned value differs. Within the 60-second scope, choose Work → Open Separately and confirm the native dialog. All checks repeat; exactly one activation request may be sent. Normal Swoop starts without this scope and remains closed.
4. Require the expected foreground PID and unchanged Work ownership; compare Primary/A process generations to the before snapshot. Obtain a private human pass/fail that the intended Work instance came forward. This is environment acceptance, not technical account verification. Stop after this attempt, including any cancellation/failure; no retry, AX fallback, return activation, launch, quit, login/logout or account API.

**Verdict: PASS for the completed single trial, with matching foreground PID and human visual confirmation. Production remains closed; any further real trial requires separate authorization.**

API references: [NSRunningApplication PID initializer](https://developer.apple.com/documentation/appkit/nsrunningapplication/init(processidentifier:)), [activate(options:)](https://developer.apple.com/documentation/appkit/nsrunningapplication/activate(options:)). The installed AppKit SDK header explicitly describes activation as a request and requires observing the outcome.
