# Stage 5.0 — first-run onboarding and accessibility

## Scope and behavior

The existing Menu Bar, ProfileEditor, Settings, detector, store and switching coordinator remain the application architecture. Healthy empty active storage shows Welcome and Add Account. Existing profiles always retain their account list. Saved inactive Managed accounts remain discoverable in Settings; an empty active list does not imply empty retained storage. Unavailable or interrupted metadata shows recovery guidance instead of Welcome.

Add Account retains its two existing methods. Discovery now distinguishes missing, checking, verified and unverified installations. Missing Codex offers the existing application picker and an official download landing page. No installer is downloaded or launched. The [official OpenAI desktop documentation](https://learn.chatgpt.com/docs/app), checked on 2026-10-13, contains the macOS download. OpenAI currently presents this desktop app under the ChatGPT name. A newly downloaded build is not automatically a supported CodexSwoop build.

Discovery checks bundle identifier and executable metadata. Compatibility also requires the existing pinned path/version/build, complete signature and archive proof. A selected nonstandard location remains unverified for native operations under the existing supported-build policy. Changes to the installed build trigger revalidation on refresh, application activation and popover reopening. Profiles are preserved while setup/opening is blocked. Every native effect still performs its own fresh validation; the UI status cannot grant authority.

## Permissions and login

PID-scoped opening uses NSRunningApplication and does not require Accessibility. The separate confirmed-window adapter checks AX trust before inspecting or raising a window and retains process-generation and ownership checks. Permission cannot prove account identity.

Settings observes AXIsProcessTrusted without prompting, provides Check Status, refreshes on becoming key, and explains the optional window-specific permission behind a disclosure. Opening System Settings requires an explicit button action. No Full Disk Access, Screen Recording or Automation permission is requested.

Launch at Login uses the existing SMAppService.mainApp. Only `.enabled` displays an enabled toggle. Requires approval, not registered, unavailable and unknown statuses have distinct explanations. Registration errors refresh actual OS state and show a friendly message with system domain/code in diagnostics. First run never registers the app. QA storage disables registration; fixture presentation tests cover all four known OS states without altering Login Items. Actual enable/approval and logout/login acceptance remain manual.

## Keyboard and accessibility

The name field receives initial focus; failed submission returns focus to it. Selected account-method cards have a checkmark, selected trait and localized value, plus a visible focus border. Space selects the focused full-card control. The account list exposes account names, connection values, two opening modes and a separate named actions menu. Retained account labels omit technical identifiers from the ordinary presentation.

Account menus use a small AppKit NSPopUpButton adapter in MenuBarView. SwiftUI participates in Tab focus; Space, Return and Down open the native menu. Menu items retain their exact handler and disabled status. Native menu tracking handles subsequent selection and dismissal. This adapter changes presentation only and calls the existing manager methods. Standard AppKit Settings, Close Window and Quit commands work outside the popover too. Settings reconstructs localized Form content on language change to avoid stale LabeledContent values.

Check Again invokes read-only coordinator reconciliation. It cannot launch or close Codex or rewrite environment metadata. Partial/uncertain results retain a visible warning and technical Details. Confirmation remains Cancel by default; consent controls remain unchecked and guarded.

## Validation evidence

Build outputs, fixture stores, screenshots and result bundles stay ignored. The final command table follows the GUI matrix below. No official Codex lifecycle action, real account operation, Keychain access, installed CodexSwoop update, commit or publication is part of this stage.

The UI component accessibility test explicitly enables enhanced accessibility only in its own QA process. Its public AppKit/legacy bridge getters inspect role, name, hint, selected value and disabled Continue in EN/RU/UZ and Light/Dark. This does not grant a macOS permission and is not VoiceOver speech acceptance.

### Live fixture GUI coverage (2026-10-13)

The QA bundle has a distinct identifier, a pinned private `/private/tmp/codexswoop-*` store and a no-effect desktop adapter. Installed Codex state is simulated in this GUI matrix; it is not evidence of real account or Desktop integration.

| Scenario | Observed result |
| --- | --- |
| Healthy empty storage | Compact Welcome, existing two-card Add Account form; no automatic permission or login registration prompt. |
| One and multiple profiles | Account list replaces Welcome; two fictional accounts survive QA app restart. |
| Standard already linked | Localized explanation and disabled Continue. |
| Managed profile removed | Saved record remains in Settings, with a named Restore action; Welcome can coexist with saved records. |
| Codex missing | Existing accounts preserved; picker and official download link visible; Continue stays disabled after entering a name. |
| Codex unverified | Existing accounts preserved; fixture version and Check Again visible; Continue stays disabled after entering a name. |
| Permission denied | Settings reports Not allowed and explains the optional window-specific permission; ordinary fixture setup remains available. |
| Corrupt metadata | Profiles unavailable, disabled Add Account and Details; no misleading Welcome. Initial focus is Settings, and Space opens diagnostics. The fixture bytes were restored afterwards. |
| Cancellation | Return defaults to Cancel in Remove; Escape cancels the same native modal and retains the fictional profile. |
| Interrupted setup | A fault-injected clear-saved transaction opens Profiles unavailable and Review Interrupted Setup in Settings. Escape cancels its three-button recovery dialog and leaves review required. No recovery decision was submitted. |
| Keyboard | Tab/Shift+Tab, Space, Return and Escape exercised across list/actions, both cards, name entry, rename, removal and Settings. Native menu arrows/selection/dismissal and restored row focus observed. Settings skips the disabled login toggle; disclosure and read-only status actions work without a focus trap. |
| Languages | RU, uz-Latn and EN changed live; permission/error labels update without restart. Persisted QA language survives restart. |
| Login status after restart | QA copy remains unavailable/off; no registration or approval request attempted. |

Normal macOS **Keyboard Navigation** was temporarily enabled for the native Settings Form traversal and restored to its original **off** state; both System Settings and AppKit confirmed restoration. This was not a grant of Accessibility/Full Keyboard Access permission. The default Menu Bar focus, system Menu Bar activation route and every target-macOS focus transition still deserve operator acceptance.

VoiceOver was temporarily enabled through System Settings, and a VoiceOver navigation chord was attempted in the QA Settings window. Automation did not expose a verifiable VoiceOver cursor transition or speech output. VoiceOver was restored to its original **off** state. Spoken order, pronunciation, announcements and rotor usability remain **MANUAL / NOT ACCEPTED**; AX labels do not close this gate.

Light/Dark, Russian/Uzbek wrapping, long names, compact/narrow Settings, selected-card checkmarks and focus borders were inspected in synthetic screenshots and live QA. High-contrast Aqua/Dark Aqua appearances and an accessibility text-size environment are included in renders. Actual system Increase Contrast/Reduce Motion behavior, different physical displays and the full text-size matrix remain manual. The popover already disables animation; this stage adds no animation.

Interrupted metadata transactions and uncertain opening warnings are covered by fixture render/state checks; interrupted-setup navigation and Escape cancellation were also exercised live. Full keyboard-only recovery execution and live read-only Check Again acceptance remain manual. The coordinator's existing reconciliation tests cover the no-lifecycle/read-only contract.

### Final automated verification

Toolchain: Xcode 27.1 (27A9275), macOS SDK 27.0; host macOS 27.0.1 (26A434), arm64. Commands use project-scoped `DEVELOPER_DIR`; no global selector change. The original 39 XCTest remain, with four additional methods.

| Check | Result | Evidence under ignored `build/` |
| --- | --- | --- |
| `check.sh --require-xctest` | PASS: 43 SwiftPM + 43 native XCTest, 492 CoreChecks, 95 Python tests, Debug/Release/Archive | `stage50-accepted-required-check.log` |
| `check-xcode.sh` (separate repeat) | PASS: 43 native XCTest, Universal Debug/Release and unsigned Archive; plist/icons/resources/SDK/signature QA | `stage50-accepted-native-check.log` |
| SwiftPM Universal Release | PASS: arm64 + x86_64; SDK 27.0 and minimum OS 14.0 in both slices; deep/strict ad hoc signature | `stage50-accepted-universal-release.log` |
| Account setup UI with accessibility | PASS: 192 renders, 12 AppKit AX checks, three localized Escape modals; original safety assertions retained | `stage50-ui-final.log` |
| Usage UI regression | PASS: 132 renders | `stage50-usage-ui.log` |
| Popover anchor checks | PASS: own-window geometry/reopen/restoration/content; real disposable status-item opening, neighbor insertion/removal | `stage50-anchor-final.log` |
| Localization | PASS: 377 complete keys, 1136 translation forms, EN/RU/uz-Latn and generated source consistency | required-check log |
| Working-copy / actual unchanged index security audit | PASS: 161 / 160 candidates, 27 ignore checks each, zero findings | `stage50-security-final.log` |

The index remains unchanged at the Stage 4.0 commit; the working-copy scan includes the untracked onboarding report. No build, result bundle, fixture metadata or local log is staged/tracked. The final pipeline manifest is `build/stage50-final-validation.json`.

### Local Release artifact

`build/release-universal/CodexSwoop.app` — development version 0.1.0 (build 3), arm64/x86_64, verified resources/Info.plist and local ad hoc signature. No QA Info.plist keys are packaged. This copy was not installed or launched against user storage. It has no Developer ID signature/team or notarization and is not a public release.

Executable SHA-256: `6201dea6af42f319b9bad9e26af7046ded4dd43de6d087ab5afdb2ab3489b488`. Per-slice Mach-O stamps are minimum OS 14.0 / SDK 27.0. The SDK-stamp mismatch from Stage 4.0 has not recurred. The final pipeline's source/test/resource/script/project fingerprint was unchanged across all three successful commands; docs were updated afterwards. The artifact metadata is retained in `build/stage50-release-evidence.json`.

Both original commits remain unchanged; HEAD is `1abc811a8dc513b67ec2e811919cd892ee94ec4a`, directly following baseline `b926b071593693f07d538bdb83d360d5d2507d82`. All 16 Stage 5.0 paths are unstaged/uncommitted. No push, tag or publication occurred. All fixture applications exited, and temporary VoiceOver/Keyboard Navigation settings were restored.

## Manual acceptance checklist

- With Keyboard Navigation enabled as preferred, traverse every main-menu action, both Add Account cards, Settings, Rename, Remove, cancellation, confirmations and recovery using Tab/Shift+Tab, Space, Return and Escape. Verify initial/restored focus and all disabled items; repeat on the target supported macOS version.
- With VoiceOver, check spoken names, hints, selected states, opening modes, menu items, warning changes, dialogs, permission/login statuses and read-only Check Again. Labels and AX-tree checks alone are not acceptance. Verify that technical identifiers are not read in ordinary navigation.
- Enable Launch at Login manually on an authorized installed/signed copy, inspect macOS approval, restart Swoop, and then perform a user-controlled logout/login checkpoint. QA copies never change Login Items.
- Repeat with actual Increase Contrast, Reduce Motion, larger supported text settings and small/multiple displays. Offscreen high-contrast appearances and size checks do not prove all system configurations.
- Validate actual macOS 14 and Intel runtime, Developer ID signing/notarization, and any newer/nonstandard Codex build separately. Universal compilation is not runtime acceptance.

## Corrections found during QA

- A plain full-card focus surface needed Space dispatch; selected trait/value and a non-color checkmark remain visible.
- SwiftUI Menu focus did not reliably dispatch opening from the extra focus surface. The AppKit adapter uses the popup control's standard target/action and retains an exact handler per menu item; tests cover selected routing, disabled invocation and handler identity after refresh.
- Native popup intrinsic width could expand a long-name row beyond the popover. Its proposed width is now bounded by the hosting layout, and every rendered native popup must remain inside its host's horizontal bounds. Long names truncate in the middle while their accessible name stays complete.
- AppKit replaces a Cancel button's Escape key equivalent with Return when making it the default. The shared modal presenter now consumes Escape only while that exact application-owned alert is the current modal window, returns Cancel, and removes its local event monitor on exit. It cannot dismiss another application's dialog or authorize an action. Return-default and unchecked consent assertions remain unchanged. Three fixture modal tests exercise Escape in EN/RU/UZ.
- Settings could retain old-language LabeledContent values after language selection. Reconstructing the existing form updates them live; Launch at Login failures also regenerate their friendly message on language changes.
- Corrupt metadata initially put focus on disabled Add Account. Initial/restored focus now uses Settings while storage is unavailable or busy, then returns to an available account/Add action after loading. The Space handler also checks readiness before opening the form.
- The additional UI-test flag originally used an empty Bash array under nounset. Explicit conditional invocation preserves compatibility with macOS Bash 3.2 and the original offscreen command.


## Changed paths

```text
Resources/Localization/catalog.json
Sources/CodexSwoop/CodexSwoopApp.swift
Sources/CodexSwoop/MenuBarView.swift
Sources/CodexSwoop/ProfileManager.swift
Sources/CodexSwoop/SettingsView.swift
Sources/CodexSwoopCore/CodexInstallation.swift
Sources/CodexSwoopCore/LocalizationCatalog.swift
Sources/CodexSwoopCore/NativeDesktopSystem.swift
Tests/CodexSwoopCoreTests/ReadinessTests.swift
Tests/GUI/prepare_fixture.py
Tests/UI/AccountSetupRenderingChecks.swift
scripts/check-account-setup-ui.sh
docs/BUILDING.md
docs/NATIVE_VALIDATION.md
docs/ONBOARDING_ACCESSIBILITY.md
docs/TASKS.md
```


## Manual acceptance installation preparation — blocked before shutdown (2026-10-13)

The operator authorized replacing only `/Applications/CodexSwoop.app`, subject to a safe preflight. The Universal candidate still matches the accepted source fingerprint and executable checksum, and both existing/candidate ad hoc signatures verify. A verified installed-app backup, allowlisted Swoop metadata/SetupBackups and Swoop preferences backup were created in ignored owner-only `build/research/stage50-install-20261013T173309Z/`. No Codex environment contents, credentials or Keychain were read.

Read-only ProfileStore inspection confirmed valid metadata: two active profiles, two associations, one prepared Managed record, three retained records, explicit Russian preference and no pending account-setup journal. Account identifiers and names are omitted from this report; full snapshots remain private in the backup directory.

**Installation stopped before quitting or swapping the app.** The currently running installed Swoop displays an unresolved opening result and its review action. This differs from a persisted account-setup journal. `ProfileManager.needsOpeningReview` starts false and `AccountSwitchingCoordinator` starts idle; the new app does not reload this opening recovery context at startup. Restarting during that unresolved condition could remove its warning without reconciliation. No Check Result/Check Again confirmation or recovery decision was submitted.

The old Swoop remains running with the same process generation. Final preflight comparison verified unchanged installed payload, exact metadata bytes/file identities, preferences, environment directory identities and official Codex main generations. No permissions were changed, and no install/rollback was attempted. A local sanitized checksum/status report is `build/research/stage50-install-20261013T173309Z/sanitized-preparation-status.json`.

Before retrying, the live opening recovery must be safely resolved or its state preserved and reconstructed across restart. This newly observed blocker does not invalidate the recorded build/tests, but prevents this live installation under the operator's safety condition. Discovery and supported-build compatibility remain separate; no gate or Verified status was changed to bypass the stop.
