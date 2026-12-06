# Stage 4.0 — native validation and release quality

Checkpoint: 2026-10-13. Scope: existing repository/build/test infrastructure, synthetic QA fixtures and local artifacts. No real account, authorization, Keychain, user association, official Codex directory, reserve environment or installed application was changed. During implementation and native validation, no official Codex Desktop lifecycle operation, commit, push, publication or GitHub Actions dispatch was performed. The separately authorized local Git closeout is described below.

## Toolchain and deployment

| Item | Observed result |
| --- | --- |
| Host | macOS 27.0.1, build 26A434, arm64 |
| Developer directory | Command-scoped `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; the global selection already matched at entry and was not changed |
| Compiler | Apple Swift 6.4, swiftlang-6.4.0.34.1 |
| Xcode SDK | macOS 27.0; MacOSX27.0.sdk and MacOSX27.sdk alias MacOSX.sdk |
| SDK used by builds | macOS 27.0 |
| Full Xcode | `/Applications/Xcode.app`, version 27.1, build 27A9275; `xcodebuild -version` and `-showsdks` succeed |
| Deployment target | macOS 14.0 in SwiftPM, both Xcode configurations and Info.plist |
| Architectures | Native Debug, Release and Archive compile arm64 + x86_64; runtime acceptance remains separate |

[BUILDING.md](BUILDING.md) contains command-scoped toolchain selection instructions. The user installed Xcode before this continuation. No Xcode installation, sudo, global developer-directory change or system setting change was performed by the agent. The earlier CLT-only result is historical.

## XCTest preparation and coverage

There were 18 XCTest methods in four files. The suite now contains **39 methods in seven test classes**, plus one test-only fixture file. It shares the production core library with CoreChecks; it does not mechanically wrap or duplicate all 492 executable scenarios.

| Area | XCTest coverage |
| --- | --- |
| ProfileStore | Unicode/UUID paths, persistence, metadata-only removal, corruption/backup recovery, failed commit, duplicate IDs, read-only diagnostics |
| EnvironmentAssociation and managed storage | Legacy catalog continuity, link/disconnect, unsupported schema, managed preparation/reopen without implicit binding, independent identity anchor and window-generation rejection |
| Account setup | Fresh empty independent managed roots; explicit synthetic Standard External roots without login or lifecycle calls |
| Remove Profile / Reset Account Setup | Retained environment/sentinel preservation, restore with original UUID, saved-list clearing with unchanged active catalogs/files/directories |
| Partial metadata operations | Stale preview conflict, backup failure before journal, partial write blocking mutations, reopen plus explicit finish or restore-previous recovery |
| Ownership / PID opening | Both-root/direct-backend evidence, reused generation/default-root leak rejection, one-shot capability, independent process/window/account guarantees |
| Open Separately / Close Others | Repeat activation without duplicates, absent-target launch once, Unknown activity consent, unknown inventory refusal, changed generation during confirmation |
| Partial lifecycle recovery | Submitted activation cannot retry until read-only reconciliation; quit followed by failed launch retains review state without rollback or duplicate effect |
| Safe Switching | Default coordinator and native legacy lifecycle gates remain closed; addressed environment consent and ownership checks are exercised with synthetic adapters |
| Localization | EN fallback, RU plural forms, Uzbek Latin, brace-safe substitution, isolated preference persistence |
| Usage | Fractional precision, sparse rolling updates, invalid numbers/booleans, unavailable live provider, cache isolation by profile/generation/identity/transport and invalidation |

The existing fractional-usage assertion now explicitly selects English for its localized expected text and restores the prior language. Its exact decimal value remains unchanged. New fixtures use unique `/private/tmp/codexswoop-xctest-*` roots, synthetic high-number PIDs and in-memory effects; no native process/authentication adapter is invoked.

**XCTest execution: PASS, 39 tests, zero failures**, through both SwiftPM and the native shared scheme. Hostless tests use only temporary fixtures and synthetic adapters. The initial full-Xcode run exposed two test defects: an unscoped rolling fixture lacked required `limitId`, and an opening assertion confused an activation result with verified account identity. The repaired tests retain the same 39-method suite and explicitly reject the malformed patch and check `environmentOpened`, Verification required and unavailable Usage rather than removing those safety assertions.

The Xcode project resolves the local core package, discovers all test methods and builds/links the hostless test bundle. Native test result bundles remain under ignored `build/XCTest-*.xcresult`. Restricted sandbox execution initially failed on Xcode's user-cache writes and XCTest/service access; the same project checks then ran outside that restriction. This did not change product permissions or test conditions.

## Executed checks

| Check | Stage 4.0 result |
| --- | --- |
| `scripts/check.sh --require-xctest` | PASS, exit 0; all required native checks ran |
| Standalone `scripts/check-xcode.sh` | PASS, exit 0; 39 XCTest, universal Debug/Release/Archive, resources, stamps and QA signatures |
| Standalone Swift CoreChecks | 492 passed, zero failed; includes only own-worker crash tests |
| Python unittest | 95 passed |
| Physical main-thread startup regression | PASS asynchronous success and failure |
| Localization | PASS 344 keys, 1,037 forms, EN/RU/UZ-Latn, 294 literal references and generated Swift source |
| Lint/project structure | PASS shell syntax, plists, source/test registration, resource phases, bundle/version/deployment consistency |
| Account setup UI | Earlier Stage 4.0 checkpoint: PASS 120 offscreen renders and fixture consent/add/remove/reset/recovery assertions; not rerun in this native continuation |
| Usage UI | Earlier Stage 4.0 checkpoint: PASS 132 fictional offscreen renders; live Usage remains unavailable |
| Live AppKit anchor test | Earlier Stage 4.0 checkpoint: same binary passed outside sandbox after a restricted GUI-service failure; not rerun in this native continuation |
| Visual sampling | Earlier rendered Russian narrow Settings/Dark and Uzbek Add Account/Light samples; not full interactive accessibility acceptance |
| SwiftPM Debug and Release | PASS arm64 builds with macOS 14 deployment target |
| SwiftPM universal Release | PASS fresh full-Xcode arm64 + x86_64 bundle; individual lipo checks, resources/plist, SDK 27.0/minimum 14.0 and deep/strict ad hoc signature passed |
| Icons and payloads | Debug/Release PASS all ten PNG slots, two Menu Bar masks, ICNS, source-byte payload checks and absence of QA plist flags |
| Signatures | SwiftPM bundles: deep/strict local ad hoc verification. Native products stay unsigned; disposable Debug/Release/Archive copies are ad hoc hardened-runtime signed and verified, with nested Debug dylibs signed first. Developer ID/notarization NOT RUN |
| Security | 160 working-tree candidates and 160 prepared-index blobs: zero findings; 27 ignore checks pass. The earlier baseline-only index scan covered 152 blobs |
| Native Xcode Debug/Release/Archive | PASS actual universal builds and archive, including generated icons, plist, resources and Mach-O minimum/SDK checks |
| Remote CI | NOT RUN; workflow was edited locally, never dispatched/published |

The native resource path retains actool's AppIcon ownership instead of copying a second AppIcon.icns into its output. Raw Menu Bar masks are explicit resources. Native builds originally combined these PNGs into TIFF; `COMBINE_HIDPI_IMAGES=NO` now preserves both source-byte PNG payloads. Actool generates ICNS legacy fallback sizes 16/32/128/256; the validator separately requires all ten named/scale/dimension AppIcon renditions in Assets.car plus both template Menu Bar renditions. It does not assume container byte equality across compilers. No permissions or entitlements were added. AppKit/SwiftUI sources compile for the configured macOS 14 target, but actual macOS 14 runtime behavior remains untested.

## Architecture and OS evidence

Source compilation checks SDK availability for the deployment target. An x86_64 slice compiled on Apple Silicon is cross-compilation evidence, not an Intel hardware test. Each required universal slice is checked individually with lipo.

### SDK stamp investigation and fix

The old SwiftPM artifact stamped minimum OS 14.0 and SDK 14.0 despite compilation against SDK 27.0. This was reproduced by replaying the exact link job on unchanged object inputs. SwiftPM's swiftbuild engine filters the link environment to PATH, dropping SDKROOT; its Swift driver passes Clang `--sysroot`, which does not supply Darwin SDK metadata the way `-isysroot` or an absolute SDKROOT does. The resulting linker tuple was `macos 14.0 14.0`. A direct probe with `-isysroot`, or replay with absolute SDKROOT, produced `macos 14.0 27.0`. Both CLT and full-Xcode SDKSettings identify version 27.0; the minimum deployment target was not the problem.

Exporting SDKROOT alone was insufficient because swiftbuild filters it out. Project scripts now pin the compiler SDK explicitly and pass the modern linker `-platform_version macos <minimum> <selected-sdk>` tuple. Both values come from authoritative local inputs (Info.plist and xcrun); no SDK number is hardcoded, and no binary stamp is patched after linking. The obsolete `-sdk_version` option was investigated, found ineffective and not retained.

`check-project.py --bundle` now requires every Mach-O build-version command to match minimum OS 14.0 and the selected SDK. It rejected the preserved old SDK-14 bundle as a negative regression check. All accepted SwiftPM Debug/Release/Universal and native Debug/Release/Archive products stamp minimum OS 14.0 / SDK 27.0. The native universal products and SwiftPM Universal carry both required slices. Compile-only probes, link traces and old binaries are retained privately in ignored `build/sdk-stamp-probe/`.

Automated executable and rendering suites ran only on the listed macOS 27.0.1 Apple Silicon host. No Intel hardware, Rosetta application launch, macOS 14 device/VM, clean installation, login-item approval or real account switching was tested in this stage. The configured intended support is macOS 14+; advertised runtime support remains gated on the actual matrix.

## Final command and artifact evidence

Both requested commands completed with exit 0 under command-scoped Xcode 27.1. The final complete run reports 492 CoreChecks, 95 Python tests and 39 XCTest through each frontend, with no failed or skipped XCTest cases. The native xcresult summary reports Passed, total 39, passed 39, failed 0, skipped 0. UI rendering evidence above remains explicitly historical.

Local evidence is retained only under ignored build outputs:

- `build/stage40-native-acceptance.log`: final `check.sh --require-xctest` success, including native tests/builds/archive and all three QA signature checks.
- `build/stage40-native-standalone-final.log`: independent final `check-xcode.sh` success.
- `build/stage40-full-xcode-universal.log`: fresh SwiftPM Universal Release success.
- `build/stage40-native-xctest-summary.json` and `build/XCTest-*.xcresult`: native test report and underlying results.
- `build/stage40-product-evidence.json`: architectures and minimum/SDK tuples for accepted products.
- `build/sdk-stamp-probe/`: compile/link isolation evidence and the negative old-SDK-stamp validation.
- `build/native-signatures/`: separate ad hoc runtime-signed QA copies; original native products/archives remain unsigned.

No accepted artifact is Developer ID signed, notarized or installed. The observed OS is macOS 27.0.1 on Apple Silicon; macOS 14 and Intel runtime acceptance remain open.

## CI and remaining release gates

The existing macOS 15/Xcode 16.4 workflow now verifies its toolchain, requires SwiftPM XCTest and native shared-scheme XCTest, universal native Debug/Release/Archive, universal SwiftPM packaging, localization, UI rendering, resources and working-tree/index security audits. Required commands use fail-fast execution; missing native tooling fails CI. It does not upload/publish release artifacts. No real GitHub workflow run is claimed.

Next priority: validate the actual macOS 14 and intended newer-system runtime matrix, including Intel hardware if Intel is advertised. Full-Xcode availability is no longer a release blocker. Developer ID/hardened-runtime signing, notarization/stapling, final artifact/Gatekeeper/clean-machine acceptance, exact-commit remote CI, permission/onboarding/accessibility review, supported Codex-version behavior and the honest unavailable Usage boundary remain release gates. The application remains development version 0.1.0/build 3 and is not declared publicly ready.

## Change inventory and Git boundary

- XCTest: AccountSetupTests, OpeningSafetyTests, LocalizationTests, ReleaseFixtures; deterministic language selection and cache/rolling-update coverage in AccountUsageTests.
- Xcode: existing project and shared scheme register tests and raw Menu Bar resources; raw PNGs are retained with HiDPI combination disabled. Debug explicitly uses standard architectures/testability, Release retains standard architecture selection and optimization.
- Scripts: new `check-project.py` and `check-xcode.sh`; `check.sh` requires resource/security validation; `build-app.sh` accepts native/arm64/x86_64/universal and verifies deep signatures/slices; `check-icons.swift` verifies all actool catalog renditions and legacy fallbacks; native QA signature checks sign nested Debug dylibs before the containing bundle.
- CI: existing `.github/workflows/ci.yml` adds toolchain verification and universal SwiftPM acceptance; required native validation is reached through `check.sh`.
- Documentation: README, BUILDING, NATIVE_VALIDATION, TASKS, RELEASE_PREPARATION and VALIDATION.

Before local closeout, the branch was `main`, HEAD was the original baseline commit beginning `b926b07`, and changes were left unstaged for review. The baseline and existing service refs/objects were preserved. No history rewrite, service-ref deletion or Git publication command was used. The 19 changed/new Stage 4.0 files present at entry were preserved in an ignored source snapshot before this continuation; only reviewed source/configuration/documentation edits and ignored QA build outputs accompany them.

### Paths updated in the full-Xcode continuation

All 19 entry files remain present. This continuation updates these 12 paths:

```text
CodexSwoop.xcodeproj/project.pbxproj
README.md
Tests/CodexSwoopCoreTests/AccountUsageTests.swift
Tests/CodexSwoopCoreTests/OpeningSafetyTests.swift
scripts/build-app.sh
scripts/check.sh
scripts/check-xcode.sh
scripts/check-icons.swift
scripts/check-project.py
docs/BUILDING.md
docs/NATIVE_VALIDATION.md
docs/TASKS.md
```

### Authorized local Git closeout

The Stage 4.0 commit scope is the 19 reviewed source, test, project, workflow and documentation files. The commit subject is `test: validate native Xcode builds and XCTest`. Required native checks, SwiftPM Universal packaging and synthetic UI rendering are repeated before committing; working-tree and actual prepared-index security scans must both pass. Build bundles, native result archives, QA storage, private logs and user data are excluded. The baseline remains the direct parent. No push, tag, publication or Stage 5.0 implementation is included.

## Stage 5.0 continuation — onboarding and accessibility

The application baseline `b926b071593693f07d538bdb83d360d5d2507d82` and native-validation commit `1abc811a8dc513b67ec2e811919cd892ee94ec4a` remain unchanged, with the latter still HEAD. Stage 5.0 is an uncommitted working-copy change. Its scope, fixture GUI coverage, corrections and remaining manual acceptance gates are recorded in [ONBOARDING_ACCESSIBILITY.md](ONBOARDING_ACCESSIBILITY.md).

The original 39 XCTest are retained; four first-run/permission/localization methods bring the suite to 43. The existing 492 CoreChecks and 95 Python tests remain mandatory. Validation uses command-scoped `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`; global `xcode-select` is unchanged. Native signing remains disabled for build/archive, with separate disposable ad hoc signature copies. No signing identity or Keychain is used.

The selected SDK remains macOS 27.0. SwiftPM packaging still supplies the selected SDK and explicit linker platform/minimum version, preserving the Stage 4.0 SDK-stamp correction. Universal compilation is not macOS 14 or Intel runtime acceptance.

Final Stage 5.0 results: both mandatory commands passed (exit 0), with 43 XCTest through SwiftPM and the native scheme, 492 CoreChecks, 95 Python tests, Universal native Debug/Release/Archive, and a separate SwiftPM Universal Release. All product plist/icon/resource/SDK checks and local signature verification passed. UI acceptance includes 192 setup renders, 12 AppKit AX checks, three localized Escape modals, 132 Usage renders and disposable live popover anchor checks. The working-copy/current-index audits found zero issues. The final source fingerprint was unchanged across the successful pipeline.

The uninstalled local artifact is `build/release-universal/CodexSwoop.app` (0.1.0/build 3), with arm64 and x86_64 slices, SDK 27.0 and minimum OS 14.0 in each. Its executable SHA-256 is `6201dea6af42f319b9bad9e26af7046ded4dd43de6d087ab5afdb2ab3489b488`. The ad hoc signature is not Developer ID/notarization. Exact logs, GUI coverage and open manual checkpoints are listed in the onboarding report. Official Codex lifecycle, real accounts, Login Items registration and installed CodexSwoop replacement are outside this validation.
