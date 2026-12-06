# Repeated close-and-open confirmation

The user reported that Close Others & Open stopped responding after the second or third transition. Native Swoop diagnostics showed `Operation cancelled`, with no pending recovery latch. The user confirmed that the close dialog appeared and its action was selected without checking the additional Standard External consent box.

The dialog previously left the close button enabled while that required checkbox was off. It dismissed on confirmation, then returned Cancel because consent was missing. This looked like a completed confirmation followed by no action. It recurred when returning to a direction that needed to close the standard instance; the other direction did not require the extra checkbox.

## Correction

Close confirmation now reuses the existing native consent-button controller from account setup. When the standard instance is in the affected list, the action starts disabled and becomes enabled only while consent is checked. The checkbox names the affected profile instead of the implementation term Standard External. Without a standard instance in the list, no extra checkbox is shown and the action is enabled. Each dialog starts fresh and unchecked. Cancel remains the default and Escape action; the final consent check is retained.

The shared confirmation component gained only an optional consent title. Existing account cleanup/reset defaults and behavior remain covered by their previous checks. No lifecycle, process ownership, recovery, authentication or account-storage policy changed.

## Validation

`build/repeated-switching-validation.log`: 490 executable Swift checks and 91 Python checks. Two new scenarios alternate thirty Close Others & Open operations, beginning with either one or both profiles running. The fixture now uses a distinct process generation for every launch. All sixty transitions require fresh operation UUIDs, revoke the prior scope, preserve metadata, leave exactly the intended target running, and submit exactly one quit/wait/activation per transition with no duplicate launches. The tests did not reproduce a one-use driver/coordinator state defect. Their process effects are synthetic.

`build/repeated-switching-ui.log`: existing 120 offscreen renders plus eighteen fresh primary/non-primary dialog pairs across EN/RU/UZ. Checks cover unchecked/disabled initial state, checkbox on/off action gating, actual profile name, fresh state on each dialog, and Cancel default/keyboard behavior. Existing cleanup/reset checks still pass. Full Xcode/XCTest remains unavailable; safe process mode skips two legacy worker-crash checks.

This corrects the confirmed silent cancellation path. It does not establish that all live process changes reported in earlier tests are fixed or that sixty real official Codex transitions passed. The agent performs no official Codex launch, quit, activation, authentication or account API action.

## Installation and native inspection limits

Debug/Release bundles passed. The final Release replaced only `/Applications/CodexSwoop.app` using a verified backup and atomic swap. Evidence is under `build/research/repeated-switching-update/`. Post-launch checks verified the exact bundle/signature, unchanged profile metadata and unchanged official Codex PID/launchDate generations.

The GUI tool timed out attaching to the standalone modal-only QA harness; its three-dialog visual trial did not pass. The harness subsequently exited after a normal termination request. A later SIGTERM cleanup helper rejected its stale snapshot before sending a signal; a fresh inventory found no QA process. The native AppKit control assertions above did pass. An installed close-confirmation preview was cancelled without authorizing closure, and Swoop alone was restarted to remove that preview's cancellation message. Final read-only checks confirmed unchanged metadata/official generations, one installed Swoop and no QA process. No commit, push or publication was performed.
