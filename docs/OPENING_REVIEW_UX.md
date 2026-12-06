# Opening recovery visibility

The initial recovery UI disabled both account-opening actions while the coordinator required review. This historical presentation is superseded by [read-only opening reconciliation](OPENING_RECONCILIATION.md): commands remain selectable to request a fresh check, while the coordinator still prevents effects until settlement or explicit review succeeds. Adding/renaming a profile or clearing a message never acknowledges the operation.

The later [pre-dispatch correction](SWITCHING_LATENCY.md) limits this latch to submitted/unknown effects or confirmed partial closures. A known rejection before any native request no longer requires manual result review.

A live user report exposed a presentation bug: the menu still said the result was unconfirmed, but Settings said there were no operation errors. `errorMessage` is shared by forms and connection checks, which can clear it independently of `needsOpeningReview`.

The UI now retains a separate localized provider for the uncertain opening failure until successful read-only reconciliation. Settings uses the latest displayed error, then the retained opening cause, then an explicit review-required explanation. It never claims there are no errors while review is pending. Current reconciliation errors remain visible. The popover explains why opening is paused and exposes **Check Result…** directly, reusing the existing Cancel-default dialog and coordinator checks. Successful review clears the retained detail and the obsolete sign-in hint.

No ownership, launch, termination, consent, authentication or recovery policy changed. Test-only review fixtures are compiled exclusively with `SETUP_UI_CHECKS`; production Debug/Release binaries contain no fixture method.

## Evidence

- Live installed UI: read-only inspection found `Result unconfirmed` and disabled opening actions while Settings displayed `No operation errors`.
- The existing review dialog was opened for the user. After user review, it closed, the recovery action disappeared, and both opening actions for `palarie` were visibly enabled. The agent inspected the menu without selecting an opening action.
- UI regression checks clear the ordinary error while a fixture opening failure remains pending, verify retained localized detail in EN/RU/UZ, confirm opening remains blocked, and render the warning/direct review button and Settings detail in Light/Dark.
- 114 offscreen fixture renders passed, including the previous setup scenarios and 12 new recovery-state renders. Lint and 344-key localization verification passed. Debug and Release packaging are checked separately in the build logs.

The original uncertain operation's cause was already erased from the installed presentation; this run does not claim to reconstruct it. Actual launch-from-closed behavior and account authentication are not exercised by these UI checks.

## Installed result

Debug and Release builds passed. The final Release replaced only `/Applications/CodexSwoop.app`; strict signature and exact bundle-file verification passed. Fresh app/metadata backups are under `build/research/opening-review-ux-update/`. Both current profiles and their associations were preserved byte-for-byte. Post-update GUI inspection confirmed both opening actions enabled for `palarie`; no action was selected. Official Codex was neither launched nor closed.
