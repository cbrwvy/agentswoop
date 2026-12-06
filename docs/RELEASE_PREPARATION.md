# Release 1.0 preparation: local repository baseline

Stage 4.0 follow-up: the baseline commit remains available on `main`. See [native validation evidence and open gates](NATIVE_VALIDATION.md) and [build/Xcode/signing instructions](BUILDING.md). The baseline audit below is historical; Stage 4.0 native validation did not commit or publish changes. Its separately authorized local Git closeout is recorded in NATIVE_VALIDATION.md; publication remains separate.

Audit date: 2026-10-13. This checkpoint prepares the first local Git commit; it is not public release approval. No official Codex lifecycle/account operation, installed CodexSwoop update, push, repository publication or GitHub Release is part of this work.

## Privacy corrections

- Replaced a real Managed environment UUID and foreground PID in ACCOUNT_IDENTITY.md and PID_SCOPED_OPENING.md with descriptive placeholders.
- Redacted real OS user IDs, exact process/metadata times and a temporary snapshot suffix in ACCOUNT_BINDING.md, ACCOUNT_BINDING_TRIAL.md, DESKTOP_LAUNCH_PREFLIGHT.md, DESKTOP_LAUNCH_RESULT.md, SESSION_PERSISTENCE.md and VALIDATION.md.
- Replaced a personal username in the localization test with `Fictional User`, preserving braces/path substitution coverage.
- Made the two synthetic API-key rejection canaries visibly constructed fictional values; they were test inputs, not real credentials. Synthetic PID/UID fixtures, generated UUIDs and the explicit negative-test paths for fictional users remain test data.
- No real profile, environment association, authorization, account directory or backup was changed or removed.

## Repository and security review

The branch was unborn `main`, with zero tracked files, zero staged files, zero commits reachable from all refs and no configured remote. There was no commit ancestry to audit. Seven pre-existing Codex service refs point to trees, not commits. Their 293 unique path/blob pairs were inspected separately within the source/resource allowlist. They retain historical document identifiers, a personal fixture label and two synthetic canary assignments; no real secret was identified. Those local tool snapshots were preserved, are outside the new root commit's ancestry and are not part of its file manifest. The baseline sanitizes the current files; it does not erase historical objects from the local `.git` directory.

Reviewed source, tests, build/project configuration, scripts, documentation and generated assets. The only binary candidates are the required ICNS and twelve PNG assets. Generated PNG metadata contains pixel dimensions, with no textual/user/GPS fields. Regeneration reproduces every resource byte for byte. Public source revisions, product bundle identifiers, OpenAI signing-team requirements and reviewed official-build fingerprints remain technical compatibility data.

The audit script now checks actual staged blobs separately from working-tree files, rejects private/runtime filenames before opening them, detects additional credential formats, and rejects concrete UUID/PID/UID values in public Markdown. Tests cover secret non-disclosure, JSON credentials, force-added credential filename refusal, symlink refusal and a secret staged blob hidden by a clean worktree replacement. Explicit fictional home paths are permitted only in negative tests.

`.gitignore` excludes build trees, local app/DMG/archive outputs, credentials, authorization files, cookies, token JSON, Keychain exports, profile/environment metadata and backups, private reports, databases, logs and diagnostic/editor leftovers. Twenty-seven representative ignore checks pass. Ignored runtime storage, real credentials and Keychain are not opened. A heuristic scan plus manual review found no real secrets in the baseline candidates; this is scoped evidence, not a guarantee about arbitrary encoded secrets or ignored user data.

## Validation

| Check | Result |
| --- | --- |
| Swift standalone CoreChecks | 492 passed, zero failed, including own-worker crash scenarios |
| Python unittest suite | 95 passed |
| Physical-main-thread startup regression | Passed asynchronous success and failure |
| Lint, shell syntax, application/project plists | Passed |
| Localization | 344 EN/RU/UZ-Latn keys, 1,037 translation forms, 294 literal references and generated source verified |
| Account setup UI | 120 offscreen renders and confirmation/consent assertions passed |
| Usage UI | 132 fictional offscreen renders passed; no live Usage integration implied |
| Native popover | Own AppKit window/button movement, reopen, hidden/missing anchors and disposable Menu Bar item insertion/removal passed outside sandbox |
| Icons/resources | Ten app PNG slots, two Menu Bar masks, four SVG masters, ICNS, Debug/Release payloads and byte-identical regeneration passed |
| SwiftPM Debug and Release | Passed on arm64 with Swift 6.4 |
| Code signature | Both bundles passed deep/strict verification; local ad hoc signatures, no Developer ID/notarization |
| XCTest and native Xcode build | SKIP: selected developer directory has Command Line Tools, not full Xcode |
| Working-tree and staged security audit | 152 candidates in each scope; zero findings |

The native popover test initially failed in the restricted sandbox with GUI-service connection errors; the same compiled test passed outside sandbox. `iconutil` similarly rejected the iconset in sandbox and succeeded outside it, reproducing the existing ICNS exactly. These failures were retained in local evidence; no product switching mechanics were changed to hide them. SwiftPM warned that user-level caches were unavailable; repository-local caches allowed both builds to complete.

Representative fictional UI and branding renders were visually inspected. Full keyboard/VoiceOver and final UI polish remain release work. The user's successful local manual account/opening tests are operator-reported acceptance and were not repeated against real accounts during this audit.

CI now includes repository/index audits and fixture UI/icon checks in addition to its mandatory XCTest/native Xcode build. It has not been executed remotely. Logs, rendered previews, temporary test binaries and build outputs remain ignored under `build/`.

## Baseline boundary and next gates

The root commit uses the current configured Git author and the message `feat: establish CodexSwoop application baseline`. README includes `Built with the assistance of OpenAI Codex.` and an independent-project/no-affiliation notice. No unverified co-author email is used. MIT LICENSE is retained.

See [the prioritized release backlog](TASKS.md). Open gates include final Dual Spark approval, identity/transport and real account limits, full Xcode/XCTest, the confirmed macOS/architecture matrix, first-run permissions/onboarding, final UI/accessibility, Drag to Applications DMG, distribution signing/notarization policy, redacted screenshots/GIF, separate clean-install/upgrade testing, official Codex update recovery and final artifact/security review. Real Account Usage Monitoring remains unfinished and unavailable.

## Exact baseline file manifest

152 files. Build outputs, user data and private snapshots are excluded.

| Group | Files |
| --- | ---: |
| .github | 1 |
| CodexSwoop.xcodeproj | 2 |
| Resources | 22 |
| Root files | 4 |
| Sources | 37 |
| Tests | 32 |
| docs | 36 |
| scripts | 18 |

```text
.github/workflows/ci.yml
.gitignore
CodexSwoop.xcodeproj/project.pbxproj
CodexSwoop.xcodeproj/xcshareddata/xcschemes/CodexSwoop.xcscheme
LICENSE
Package.swift
README.md
Resources/AppIcon.icns
Resources/Assets.xcassets/AppIcon.appiconset/Contents.json
Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_16x16.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_16x16@2x.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_32x32.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_32x32@2x.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512.png
Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png
Resources/Assets.xcassets/Contents.json
Resources/Assets.xcassets/MenuBarIcon.imageset/Contents.json
Resources/Assets.xcassets/MenuBarIcon.imageset/MenuBarIcon.png
Resources/Assets.xcassets/MenuBarIcon.imageset/MenuBarIcon@2x.png
Resources/Branding/DualSpark-AppIcon-Master.svg
Resources/Branding/DualSpark-MenuBar-24.svg
Resources/Branding/DualSpark-MenuBar.svg
Resources/Branding/DualSpark.svg
Resources/Info.plist
Resources/Localization/catalog.json
Sources/CodexSwoop/AccountUsageView.swift
Sources/CodexSwoop/CodexDetector.swift
Sources/CodexSwoop/CodexSwoopApp.swift
Sources/CodexSwoop/MainThreadPreparation.swift
Sources/CodexSwoop/MenuBarView.swift
Sources/CodexSwoop/ProfileManager.swift
Sources/CodexSwoop/SettingsView.swift
Sources/CodexSwoopCore/AccountIdentityVerifier.swift
Sources/CodexSwoopCore/AccountOpening.swift
Sources/CodexSwoopCore/AccountProfile.swift
Sources/CodexSwoopCore/AccountSetup.swift
Sources/CodexSwoopCore/AccountSwitchingCoordinator.swift
Sources/CodexSwoopCore/AccountUsage.swift
Sources/CodexSwoopCore/AppServerContract.swift
Sources/CodexSwoopCore/AppServerProtocolSession.swift
Sources/CodexSwoopCore/AssociationReplacement.swift
Sources/CodexSwoopCore/CodexActivity.swift
Sources/CodexSwoopCore/CodexInstallation.swift
Sources/CodexSwoopCore/DesktopActivation.swift
Sources/CodexSwoopCore/DesktopOwnership.swift
Sources/CodexSwoopCore/DesktopReadiness.swift
Sources/CodexSwoopCore/DesktopSwitchingDriver.swift
Sources/CodexSwoopCore/EnvironmentAssociation.swift
Sources/CodexSwoopCore/EnvironmentDispatchLedger.swift
Sources/CodexSwoopCore/EnvironmentOpening.swift
Sources/CodexSwoopCore/EnvironmentRecoveryProof.swift
Sources/CodexSwoopCore/EnvironmentWindowPreflight.swift
Sources/CodexSwoopCore/InstallationValidationSnapshot.swift
Sources/CodexSwoopCore/Localization.swift
Sources/CodexSwoopCore/LocalizationCatalog.swift
Sources/CodexSwoopCore/ManagedEnvironment.swift
Sources/CodexSwoopCore/NativeDesktopSystem.swift
Sources/CodexSwoopCore/NativeWindowIdentity.swift
Sources/CodexSwoopCore/PIDEnvironmentOpening.swift
Sources/CodexSwoopCore/ProfileStore.swift
Sources/CodexSwoopCore/ScopedEnvironmentOperation.swift
Sources/CodexSwoopCore/UsageCoordinator.swift
Tests/CodexSwoopCoreTests/AccountUsageTests.swift
Tests/CodexSwoopCoreTests/EnvironmentAssociationTests.swift
Tests/CodexSwoopCoreTests/ProfileStoreTests.swift
Tests/CodexSwoopCoreTests/ReadinessTests.swift
Tests/CoreChecks/AccountSetupChecks.swift
Tests/CoreChecks/AdditionalChecks.swift
Tests/CoreChecks/AssociationChecks.swift
Tests/CoreChecks/CoreChecks.swift
Tests/CoreChecks/EnvironmentOpeningChecks.swift
Tests/CoreChecks/InstallationValidationChecks.swift
Tests/CoreChecks/IsolationChecks.swift
Tests/CoreChecks/IsolationFixtures.swift
Tests/CoreChecks/LaunchReadinessChecks.swift
Tests/CoreChecks/LocalizationChecks.swift
Tests/CoreChecks/OpeningChecks.swift
Tests/CoreChecks/PIDOpeningChecks.swift
Tests/CoreChecks/ReadinessChecks.swift
Tests/CoreChecks/ReplacementChecks.swift
Tests/CoreChecks/SafetyChecks.swift
Tests/CoreChecks/ScopedOpeningChecks.swift
Tests/CoreChecks/TransportChecks.swift
Tests/CoreChecks/UsageChecks.swift
Tests/GUI/prepare_fixture.py
Tests/IsolationLab/test_baseline_audit.py
Tests/IsolationLab/test_desktop_observer.py
Tests/IsolationLab/test_isolation_lab.py
Tests/IsolationLab/test_same_user_lab.py
Tests/IsolationLab/test_session_persistence.py
Tests/TrialStartupChecks.swift
Tests/UI/AccountSetupRenderingChecks.swift
Tests/UI/PopoverAnchorChecks.swift
Tests/UI/UsageRenderingChecks.swift
docs/ACCOUNT_BINDING.md
docs/ACCOUNT_BINDING_TRIAL.md
docs/ACCOUNT_IDENTITY.md
docs/ACCOUNT_ISOLATION.md
docs/ACCOUNT_OPENING.md
docs/ACCOUNT_SETUP.md
docs/ACCOUNT_USAGE.md
docs/ADD_ACCOUNT_POPOVER.md
docs/BRANDING.md
docs/COMPLETE_ACCOUNT_OPENING.md
docs/DECISIONS.md
docs/DESKTOP_LAUNCH_PREFLIGHT.md
docs/DESKTOP_LAUNCH_RESULT.md
docs/ENVIRONMENT_REPLACEMENT.md
docs/ENVIRONMENT_SCOPED_OPENING.md
docs/FIRST_ACTIVATION_PREFLIGHT.md
docs/ICON_REFERENCE_HANDOFF.md
docs/ISOLATION_LAB.md
docs/LOCAL_UPDATE.md
docs/OPENING_RECONCILIATION.md
docs/OPENING_REVIEW_UX.md
docs/PERSISTENT_ENVIRONMENTS.md
docs/PID_SCOPED_OPENING.md
docs/PRD.md
docs/RELEASE_PREPARATION.md
docs/REPEATED_SWITCHING_CONSENT.md
docs/SAFE_SWITCHING.md
docs/SAME_USER_LAB.md
docs/SECURITY.md
docs/SESSION_PERSISTENCE.md
docs/SWITCHING_LATENCY.md
docs/SWITCHING_READINESS.md
docs/TASKS.md
docs/TECHNICAL.md
docs/UI_QUALITY_HANDOFF.md
docs/VALIDATION.md
scripts/audit-baseline.py
scripts/build-app.sh
scripts/check-account-setup-ui.sh
scripts/check-icons.swift
scripts/check-isolation-lab.sh
scripts/check-localization.py
scripts/check-usage-ui.sh
scripts/check.sh
scripts/desktop-observer.py
scripts/generate-icon.swift
scripts/generate-icons.sh
scripts/generate-localization.py
scripts/isolation-lab.py
scripts/lint.sh
scripts/package-dmg.sh
scripts/session-persistence.py
scripts/targeted-desktop-quit.swift
scripts/window-ownership-preflight.swift
```
