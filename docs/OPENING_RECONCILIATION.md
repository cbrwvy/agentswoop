# Read-only opening reconciliation

The pre-dispatch correction in [SWITCHING_LATENCY.md](SWITCHING_LATENCY.md) did not address a submitted request whose later ownership/foreground check failed. The user reported that First → Second visibly worked, but Second → First remained unavailable while the second window stayed open. Live Swoop diagnostics retained an ambiguous-ownership error after possible submission. A separate read-only probe subsequently passed both current close plans/rechecks. This does not reconstruct the original transient process change or establish visual account identity.

## Current behavior

An unconfirmed earlier operation no longer disables the account menu entries. After an opening failure, ProfileManager attempts one read-only settlement check. If it remains unresolved, the next manual account selection can perform a new read-only check before planning. A failed check sends no OS action and preserves recovery; it is not retried twice in the same selection. Successful settlement clears old consumed flags and the recovery latch, but never reports the previous opening as successful. The new operation still requires a new exact plan and explicit native confirmation.

The operation ledger now records the types and receivers of submitted requests immediately before dispatch. Automatic settlement requires:

- unchanged profile, association and managed catalogs, no pending setup journal, and fresh directory/build/live signature/root checks;
- two equal complete strict inventories with zero unknown instances; retained research candidates are freshly validated for inventory even when the earlier operation was Open Separately;
- for activation, the same target main generation and native launchDate, using freshly resolved ownership of its complete current group;
- for launch, a finished launcher and a uniquely identified running target; an absent target or still-running launcher cannot permit another launch;
- for normal quit, disappearance of the associated instance and every captured PID, including children; a surviving group or replacement cannot be treated as a completed quit;
- no unknown dispatch evidence and no cancellation.

No launch, activation, quit, rollback, account API or authentication operation occurs during reconciliation. Changed process samples are rejected. The explicit Check Result dialog remains available for exceptional unresolved states; its manual review contract is unchanged. Fresh settlement is process/environment evidence and never creates AccountVerification, UsageContext or a manual account confirmation.

## Verification

`build/recovery-reconciliation-validation.log`: 488 executable Swift checks and 91 Python checks passed. New cases cover settled activation without replay or success claims; automatic reconciliation followed by Second → closed First under fresh consent; pending/absent launch; still-running quit and surviving child; absent/replaced target; unknown inventory/adapters; metadata changes before/during proof; and a known retained Reserve A remaining open during separate activation reconciliation. All lifecycle effects are fixtures.

`build/recovery-reconciliation-ui.log`: 120 offscreen EN/RU/UZ Light/Dark renders. The recovery UI assertion now requires linked supported profiles to expose selectable commands while retaining the localized cause and check button. UI rendering does not exercise a real opening command. Full Xcode/XCTest is unavailable and two legacy worker-crash checks are skipped in safe process mode.

The exact user's native reverse switching trial remains a manual acceptance boundary. The agent performs no official Codex lifecycle or authentication action.

## Native UI and installation

A separate `SETUP_UI_CHECKS` app displayed two disposable fixture profiles with an active unconfirmed-result warning. Native accessibility inspection confirmed both opening commands enabled in both menus. Menus were cancelled without selection; the QA app exited normally and only its temporary fixture storage was removed. This verifies the warning/menu regression, not native lifecycle behavior.

Final read-only preflight initially rejected `close-recheck-1` with `processChanged`. A separate fresh diagnostic run subsequently passed every stage and both close rechecks. The changed process group was not reproduced or accepted as stable ownership proof. Private reports are under `build/research/opening-reconciliation-update/`.

The verified Release replaced only `/Applications/CodexSwoop.app` through the existing backup/atomic-swap procedure. Post-launch checks confirmed exact bundle/signature, unchanged Swoop metadata and unchanged official Codex native PID/launchDate generations. The prior in-memory warning ended when Swoop restarted; that restart does not prove the previous action's result. Installed native UI showed both commands enabled for both profiles, with neither command selected. No official Codex lifecycle, real profile mutation, commit, push or publication occurred.
