# Add Account and status-item popover

## Behavior

Add Account presents two compact, full-width native buttons before the profile name:

- **Use Existing Codex** checks only the current user's standard `.codex` and `Library/Application Support/Codex` directory metadata. It never chooses a running Desktop instance. Existing links, unavailable directories, missing installations and unavailable Swoop storage block submission with localized guidance.
- **Sign In to Another Account** uses the existing setup transaction: a new profile UUID, separate empty Managed roots, coherent metadata backup and existing recovery behavior. After preparation, the menu explains how to use Open Separately and official Sign In. Preparation never starts Codex or authenticates the user.

Both cards have neutral borders, a soft coral selected state, hover feedback, visible keyboard focus, Tab navigation, explicit Space activation, and VoiceOver labels/hints/selected traits. Profile names remain local to Swoop; blank, whitespace-only and oversized names cannot be submitted. Changing the selected card preserves the entered name. Cancel dismisses the form without a setup request. Submission disables the form until the existing transaction completes. Profile rename retains its existing storage behavior.

New text uses the existing generated EN/RU/Uzbek Latin catalog. No authorization, usage, process-ownership, opening or switching policy changed.

## Positioning defect and fix

The original delegate already called `NSPopover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)` on each opening. It stored no screen coordinates. However, it had no handling for movement of the **status button's containing window** while the button's local frame and bounds stayed unchanged.

A real Menu Bar baseline reproduced that distinction: removing this QA process's own neighboring status item moved the anchor by 8 pt while the originally shown popover moved by 0 pt. This is a native status-window tracking gap observed on the current macOS, rather than an assumption about all NSPopover views.

`StatusPopoverAnchor` retains the standard AppKit positioning API. While shown, it observes only the actual anchor view/window and screen-parameter notifications. Layout bursts coalesce to one next-turn refresh. Every refresh obtains the current status button, checks that it has a visible window, and reasserts the button's current bounds and `.minY` anchor. Calling `show` on an already shown popover updates its anchor; it does not close/reopen it or replace its hosting controller. AppKit retains responsibility for arrow placement and display-edge constraints.

Closing removes the observers and cancels pending work. A missing/hidden anchor closes safely; the next explicit opening uses the restored current anchor. There is no polling timer, mouse-coordinate anchor, private positioning API, manually set popover frame, or Accessibility control of other applications.

Apple references: [show(relativeTo:of:preferredEdge:)](https://developer.apple.com/documentation/appkit/nspopover/show(relativeto:of:preferrededge:)) and [positioningRect](https://developer.apple.com/documentation/appkit/nspopover/positioningrect).

## Validation

Evidence lives under ignored `build/` directories and does not constitute a public release.

- `scripts/check.sh --safe-process-checks`: existing Python suite (91 tests), core scenarios, lint/localization checks and Debug/Release packaging. The two legacy crash-worker scenarios are deliberately skipped in safe mode. Full Xcode/XCTest and native Xcode builds are unavailable in the selected Command Line Tools environment and are explicitly skipped.
- Final standalone core run: **454 passed, 0 failed**, including incomplete names and refusal to substitute another environment when standard roots disappear. Existing setup checks cover fresh empty Managed roots, duplicate defaults, removal/re-addition, cancellation, transactional faults and recovery.
- `scripts/check-account-setup-ui.sh`: **102 offscreen renders**, EN/RU/UZ-Latn × Light/Dark; cards, valid/oversized names, missing installation, unavailable defaults, existing default link, profile counts, settings, reset and interrupted recovery. Fixture roots are temporary; the Desktop adapter is disabled.
- `scripts/check-usage-ui.sh`: **132 offscreen renders** covering existing Usage states and layouts.
- `scripts/check-icons.swift`: decoded icons and both packaged bundle payloads verified. Local ad hoc signatures pass strict verification; the app is not Developer ID signed or notarized.
- Native `PopoverAnchorChecks`: real AppKit window/button movement, bounds change, popover resize/reopen, missing/hidden anchor, restoration and preservation of the hosting controller/text. Real disposable Menu Bar neighbor removal: icon delta **106 pt**, popover delta **106 pt**. A newly visible neighboring item left both positions unchanged in this system layout. Only this test process's status items were changed.
- Isolated Debug GUI: selection/switching with name preservation, blank-name disabling, Cancel/reopen, both fictional setup modes, duplicate-default guidance, RU/UZ text, Settings and return to the popover. Final keyboard pass confirmed Tab/Shift+Tab focus, Space selection of both cards, transition to the name field and Escape cancellation. No official Codex lifecycle or real account operation occurred.

Run the live anchor checks only in a logged-in macOS desktop session with WindowServer access:

```sh
./scripts/check-account-setup-ui.sh --with-menu-bar
```

Sandbox-blocked WindowServer execution is not valid native positioning evidence. The completed live runs used the authorized desktop context; no screen-recording or Accessibility permissions were added.

## Manual acceptance

Use an isolated Debug fixture for actions that create or remove profiles. In the installed app, inspecting the form and Cancel require no account changes.

1. Open Add Account. Switch both cards with the pointer; check coral selection, hover, and name preservation. Use Tab/Shift+Tab and Space. Check the focus outline and VoiceOver selection/hints.
2. Check empty/whitespace/81-character names, a valid 80-character name and Unicode names. Cancel, reopen and confirm that no profile was added.
3. In fixture storage, connect standard roots, retry to see the already-linked message, remove the profile and reconnect. Create another Managed profile and confirm that its roots are new and empty. Do not sign in for UI QA.
4. Check EN/RU/UZ-Latn in both Light and Dark appearances; inspect all headings, descriptions, errors and buttons for clipping.
5. Open/close/reopen the menu, resize it by changing fixture profile count, open Settings, close Settings and return through the status icon.
6. With the popover shown, add/remove a disposable neighboring status item and Command-drag Swoop's icon if macOS supports it. Check the arrow, position, unsaved form text and lack of flicker.
7. Repeat near both display edges, on multiple monitors, after changing the active display, with Menu Bar auto-hide, and after changing display scaling. Relaunch only Swoop and check the current icon anchor again.

Command-drag, multiple monitors, active-display changes, auto-hide, display scaling and the full real VoiceOver interaction remain manual acceptance gates. The automated AppKit geometry tests do not establish these scenarios.

## Installed local handoff

The final Release bundle replaced only `/Applications/CodexSwoop.app` through an atomic swap and was launched from that installed path. Strict signature verification and bundle hashes matched the final build. The original installed bundle and all allowlisted Swoop metadata, including six SetupBackups snapshots, are preserved under `build/research/add-account-anchor-update/`. A second verified checkpoint for the final keyboard correction is under `build/research/add-account-anchor-keyboard-update/`.

Before the update, the active catalogs already contained **0 profiles and 0 associations**, with **3 retained environments**. Post-launch verification found exactly the same file hashes and counts. No existing active profile was removed by this update. Official Codex main-process launch generations remained unchanged within each installation's before/after checks. The generation changed between the first work segment and the later user continuation; its cause is not established. No agent action launched or closed official Codex. The update did not inspect credentials, Keychain or environment contents, and did not perform OAuth/login, real profile operations, commit, push or publication.
