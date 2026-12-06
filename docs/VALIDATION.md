# Stage 4.0 — native validation preparation (2026-10-13)

Current evidence and explicit incomplete gates are recorded in [NATIVE_VALIDATION.md](NATIVE_VALIDATION.md). Full-Xcode setup and repeatable checks are in [BUILDING.md](BUILDING.md). Historical entries below do not replace the Stage 4.0 platform/toolchain results or authorize real account operations.

Current release preparation: [2026-10-13 repository audit and baseline checks](RELEASE_PREPARATION.md). Earlier entries below are historical evidence, not current release approval.

Current UI/launch quality validation and installed-app evidence: [UI_QUALITY_HANDOFF.md](UI_QUALITY_HANDOFF.md). Earlier stage results below are historical.

# Validation

## Stage 3.4 — installed Release and first-activation preflight

- [Full results and exact next step](FIRST_ACTIVATION_PREFLIGHT.md). Current Release installed with verified bundle/metadata backups and exact artifact comparison. Both profiles/UUIDs and revision 3 retained; all three official main process generations and current/reserve directory identities match the initial snapshot. No official Codex lifecycle action occurred.
- Actual installed popover and both opening menus inspected: Open Separately and Close Others & Open disabled, Usage verification required with refresh disabled and no fake quota values. The human confirmed Dual Spark in the physical Menu Bar; installed AppIcon/Menu Bar payload checks passed.
- 344 CoreChecks and 91 Python tests passed; final Release/signature/installed-payload, formatting/project and candidate-only secret scan passed. No full Xcode/XCTest or real activation pass is claimed.
- Existing native ownership checks confirm Work's environment, reviewed installation/signature, process/native generation and both-root ownership. Installed-bundle read-only diagnostic reports AXIsProcessTrusted false, stopping on missingPermissions before a concrete window is established. No permission request or system setting change occurred.
- **NO-GO for activation now.** The next action is human-granted AX permission for Swoop, followed by a fresh read-only preflight. All effect/Usage gates remain false; no one-shot activation permit is armed or requested while window ownership is unconfirmed.


## Stage 3.3 — environment-scoped activation preparation

- [Architecture, guarantees, results and first-trial plan](ENVIRONMENT_SCOPED_OPENING.md) distinguish environment/process/window ownership, manual account observation and technical account identity. The existing coordinator retains serialization and recovery; native environment activation has its own closed gate.
- **344 executable checks passed, zero failures**, including **37 new environment-opening scenarios**. Two legacy forced-worker crash scenarios were skipped in safe process mode. **91 Python tests passed**; formatting/project checks passed. All Stage 3.3 process/window/account inputs are synthetic.
- Debug and Release local SwiftPM app bundles built; strict ad hoc signature validation passed. `swift test` could not resolve XCTest under the selected Command Line Tools. `xcodebuild -version` confirms full Xcode is not selected; native project/XCTest, UI appearance/accessibility, actual AX permissions/ownership/foreground, Spaces/minimized windows, Intel/macOS 14 remain unaccepted.
- No real catalog, binding or Codex data inspection/write was performed in this stage. No real window activation, official launch/quit, permission request, account API, auth/Keychain operation, installed-app update, staging, commit or push occurred. Source comparison confirms account usage/coordinator and App Server session code are unchanged.
- **CONDITIONAL GO** for prepared code and a later separately authorized activation-only trial. Current native execution remains **NO-GO**. Manual confirmation grants no technical identity, Usage or Close Others authority.

The following Stage 3.0 and older evidence is historical; it does not replace Stage 3.3's separate environment policy or authorize real execution.

Current Stage 3.0 evidence: [dual account opening](ACCOUNT_OPENING.md). Stage 2.9.1 previously accepted the metadata-only Work replacement at revision 3; earlier temporary-reference and pending-replacement statements below are historical.

## Stage 3.0 — prepared opening modes

- Safe checks: **91 Python tests and 228 Swift executable scenarios passed, zero failures**, including 36 new opening scenarios. Two legacy forced-worker crash checks were skipped. New opening checks use synthetic lifecycle, window, identity and activity adapters only.
- Covered existing/absent target activation/launch, repeat selection without duplicates, wrong/unavailable identity, missing permissions, unusable/changed window, changed PID, unlinked/foreign profiles, full inventory with unbound A, scoped Unknown/Busy, mandatory consent/Cancel, normal termination failure/timeout, failed launch after closure, partial multi-close, changed activity/catalogs, independent primary consent/gates, shared busy guard, overlapping children and exact synthetic revision-3/profile/data continuity.
- Debug/Release SwiftPM app bundles built locally and strict local ad hoc signatures verified. Nothing was installed or launched. Full Xcode/XCTest/native Xcode build were explicitly skipped because the selected Developer Directory contains Command Line Tools. Native macOS 14/Intel, Light/Dark menu subtitle rendering, keyboard/VoiceOver traversal, confirmation appearance and actual AX/foreground/lifecycle/auth/activity isolation remain NOT RUN.
- Live Swoop metadata before/after matched exact bytes, inode and nanosecond mtime, including profiles/backups, references/backups, managed registry and lock. Two original UUID/name records, revision 3, Standard External Primary and Managed Work retained. Original A and all six referenced old/current directory device/inode/UID/mode tuples match retained metadata; no Codex directory contents were inspected. This is metadata continuity, not account-content or running-process acceptance.
- Candidate-only heuristic audit: zero findings; no staging/commit/push/publication. Private logs, fingerprints and report are ignored under build/research/stage30. Both production gates remain false and linked UI state remains Verification required. No official process/window/account operation, permission request, credential/Keychain access, environment write, A cleanup or installed Swoop update occurred.
- Verdict: CONDITIONAL GO for prepared implementation, NO-GO for a native trial until supported scoped identity and native ownership prerequisites are established and the precise real operation is separately authorized. The next minimal proposed trial is one activation-only Open Separately on the already running Managed account, preserving Primary and A.


Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Executed on 2026-10-11, macOS 27.0.1 (26A434), arm64, Apple Swift 6.4, deployment target macOS 14. The active Developer Directory remains `/Library/Developer/CommandLineTools`; full Xcode was not installed or selected. Local evidence is distinct from remote CI, release acceptance and real authentication integration.

## Audit and fixes

Reviewed all Swift sources, existing tests, scripts, package/project configuration, documentation and Git before editing. The repository already contained the stage-one foundation, all untracked, on unborn `main`; no commits or remote existed. A temporary source snapshot was used to distinguish this stage's changes without staging or committing anything.

- Storage remains an actor with synchronous lock-protected critical sections; no await occurs while holding flock. Tests detect no accumulating descriptors across 200 loads. MainActor owns AppKit/SwiftUI state. No identified production retain cycle, force unwrap or external dependency required a rewrite.
- Replaced write-then-chmod with a private mkstemp file, checked partial-write/EINTR handling, fsync and atomic rename. Ordinary failures clean up; a killed writer's private temporary file is ignored. Version-1 schema, UUIDs, dates and retained profile directories remain compatible.
- Fixed compound emoji rejection caused by treating Unicode joiners as forbidden controls. Length/byte limits and rejection of other controls/bidi overrides remain enforced.
- Fresh bounded bundle inspection avoids cached plist/version results, rejects other bundle IDs, invalid executable paths/directories and oversized metadata. Missing/stale candidates fall through safely.
- Added process-inspection/wait/cancellation states, per-stage errors, pre-quit preparation and uncancelled rollback to the mock-only coordinator. No production driver exists.
- Fixed form submission snapshot/error lifetime, misleading Add-form Continue wording, clipped Settings text, picker errors cleared by reopen, stale login registration display, and missing storage diagnostics.
- Fresh allowlist bundle assembly prevents stale files entering a package; Release debug information is stripped before local signing.

## Executed build and test evidence

| Check | Result |
| --- | --- |
| `./scripts/check.sh` | PASS: formatting floor, shell/plist syntax, 36 executable scenarios with zero failures, Debug and Release app bundles, strict signature verification. |
| `swift test` with writable module/cache paths | BLOCKED: compiler reports `unable to resolve module dependency: 'XCTest'`. Seven XCTest methods are authored; none is claimed as run. |
| Native Xcode build | SKIP: `xcodebuild -version` requires full Xcode. No installation or system Developer Directory change. |
| `./scripts/check.sh --require-xctest` | CI configuration requires missing Xcode checks to fail; this strict mode was not executed locally. |
| App diagnostics | PASS: app 0.1.0, OS version, real installed Codex 26.1007.21159, count 20 on valid test storage, unavailable count/controlled error on corrupt storage. Read-only core tests confirm no initialization or metadata rewrite. |
| DMG packaging and mounted app | PASS as detailed below. |
| Git/source/artifact checks | PASS: credential-pattern scan found no matches in source candidates; no baseline file was removed. Generated build/DMG/runtime fixtures are ignored/outside source. Branch main, zero indexed files/commits, no remote, commit, push or publication. Final scope list below is relative to the pre-stage snapshot. |

The formatting check is deliberately a whitespace/conflict/shell/plist floor, not a full Swift style formatter. Command Line Tools emit optional-cache/search-path warnings; these did not prevent executed checks or builds. An initial raw `swift test` attempt also failed on the managed module cache; the corrected writable-cache attempt reached the actual missing XCTest dependency. Managed Launch Services and disk-image operations required authorized execution outside the filesystem sandbox; no Gatekeeper or quarantine setting was changed.

36 executable scenarios include:

- Initial empty storage; CRUD/reopen, 15 profiles, stable UUID paths, Unicode/emoji/special names, duplicate names, name length and UTF-8 limits.
- Empty/corrupt/missing primary, malformed/duplicate UUIDs, unknown schema, corrupt/missing backup, explicit recovery, preserved damaged bytes, oversized metadata and revision exhaustion.
- Owner-only permissions, symbolic links, non-directory root, actual write-permission denial, flock contention, disk reload across store instances, repeated descriptor/lock release.
- Injected failure before primary commit preserves the exact old file/revision and cleans temporary files. A separately spawned disposable worker is killed at the pre-rename barrier: the old catalog survives, its private uncommitted temp is ignored, and the OS releases the lock.
- Four real worker processes create 40 unique records with revision 40; lock conflicts are retried only in the test workers. No lost updates.
- Default switching unavailable; consent, ordered mock success, missing/wrong identity, all operation failures, exit-timeout contract, pre-start/in-flight cancellation, concurrency rejection, rollback failure/original cause and retry. Cleanup checks its own cancellation flag. A stopped mock process skips quit/wait.
- Read-only diagnostic inspection and bundle discovery with arbitrary names, fresh version reads, stale/missing paths, other IDs, unsafe/missing/directory executables and standard installation candidate roots.

These are executable checks, not XCTest results. Child-process termination targets only exact Process instances created by the test runner in `/private/tmp/codexswoop-checks-*`. No mock success is connected to the app UI; no test driver can manage Codex.

## Native GUI checks

CUA operated the compiled Debug application with dedicated temporary roots. All GUI fixtures contain invented local metadata, no accounts or credentials. Debug appearance overrides affected only this app; system appearance and login settings were untouched.

- Empty list, disabled empty form, Cmd+N focus, Return submit and Escape cancellation.
- Created `Additional 👩🏽‍💻`; duplicate rejected with a controlled message; cancelled form clears its obsolete validation message. Full quit/relaunch with the same root showed the created profile again.
- Native profile action menu exposes a disabled Switch Account. Remove Profile confirmation describes retention; Escape leaves the record intact. Rows show Not connected, with no fake active profile.
- Light and Dark screenshots of the 20-profile fixture; long names truncate visually while their full accessibility action names remain available. Scroll to Test Account 20 with Add Account and footer accessible. Settings text wraps fully.
- System app picker selected the local CodexSwoop.app as a wrong-ID fixture; controlled rejection remained visible after panel close/reopen. Core tests separately cover custom app names/locations and stale paths. No selected app is launched by discovery.
- Launch at Login observed unchecked. Status refresh/approval handling is implemented; registration, approval/denial and relogin behavior remain manual gates. No toggle was changed.
- Corrupt fixture blocks Add Account, shows unknown count and preserved-metadata explanation. Explicit recovery confirmation restored 19 backup profiles. On-disk inspection confirmed the original damaged bytes and backup were retained.

Accessibility labels, focus and basic shortcuts were inspected. Full VoiceOver and keyboard-only traversal of every row/action remain open; no system accessibility preference was changed.

## Local DMG

Artifact: `build/dmg/CodexSwoop-0.1.0-arm64-local.dmg`.

SHA-256: `980a6e65df2ceaa0243d96a07ad4e23654f9be517708267f9fa75c2d28cf4fa0`.

`hdiutil verify` passed. Mounted read-only with no automatic Finder opening, inspected, then ejected. Visible payload is CodexSwoop.app plus `Applications -> /Applications`. App files are exactly Info.plist, the executable, AppIcon.icns and signature CodeResources. Identifier, version, LSUIElement and macOS-14 minimum were verified. `codesign --verify --strict` passed; arm64 binary hash equals the source Release binary; no DWARF compile units or external build-path runtime dependencies were found. The mounted executable successfully ran allowlisted diagnostics without starting a UI or Codex.

This is an ad hoc signed, unnotarized local test artifact. Developer ID signing, notarization/stapling, Gatekeeper assessment, clean-machine drag installation and first launch are unverified. No certificate, Gatekeeper or quarantine configuration was changed. Nothing was published.

## CI and remaining gates

Workflow is configured for push, pull_request and manual dispatch on macOS 15 with per-job Xcode 16.4, read-only repository permissions, real core checks, required XCTest and SwiftPM/native app builds. It needs no secrets and performs no release upload. Configuration follows the [official runner image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-Readme.md); remote execution has not occurred. After separately authorized publication, verify the Actions run against the exact commit; a local build is not CI evidence.

Full Xcode/XCTest, macOS 14 runtime, Intel/universal runtime, full accessibility, installed login-item behavior and public signing/distribution remain open. Real sign-in/import/switching, graceful quit/timeout/rollback, credential isolation, token refresh/expiry and update compatibility remain unavailable and unattempted. Coordinator timeout tests verify a mock driver contract, not a production scheduler or live-process timeout.

The existing Codex process was observed read-only with PID <private-PID> before stage-1.5 GUI testing; final process inspection observed the same PID <private-PID>, with no test CodexSwoop left running. No Codex launch, quit, logout, CODEX_HOME change, credential read, Keychain access or session mutation was performed.

## Files changed in stage 1.5

All source files remain untracked because this repository has no initial commit. This list compares with the pre-stage snapshot; it does not imply anything was staged.

- `.github/workflows/ci.yml` (modified).
- `README.md` (modified).
- `Sources/CodexSwoop/CodexDetector.swift` (modified).
- `Sources/CodexSwoop/CodexSwoopApp.swift` (modified).
- `Sources/CodexSwoop/MenuBarView.swift` (modified).
- `Sources/CodexSwoop/ProfileManager.swift` (modified).
- `Sources/CodexSwoopCore/AccountProfile.swift` (modified).
- `Sources/CodexSwoopCore/AccountSwitchingCoordinator.swift` (modified).
- `Sources/CodexSwoopCore/CodexInstallation.swift` (new).
- `Sources/CodexSwoopCore/ProfileStore.swift` (modified).
- `Tests/CodexSwoopCoreTests/ProfileStoreTests.swift` (modified).
- `Tests/CoreChecks/AdditionalChecks.swift` (new).
- `Tests/CoreChecks/CoreChecks.swift` (modified).
- `docs/DECISIONS.md` (modified).
- `docs/SECURITY.md` (modified).
- `docs/TASKS.md` (modified).
- `docs/TECHNICAL.md` (modified).
- `docs/VALIDATION.md` (modified).
- `scripts/build-app.sh` (modified).
- `scripts/check.sh` (modified).
- `scripts/lint.sh` (new).
- `scripts/package-dmg.sh` (new).

## Pixel branding and Safe Account Switching — 2026-10-11

This is a separate update after stage 1.5; earlier artifact hashes and 36-check results above describe the earlier build.

- `scripts/check.sh`: **52 executable scenarios passed, zero failed**, including all 16 new safety scenarios. XCTest and native Xcode builds explicitly **SKIP** because full Xcode is unavailable. Command Line Tools emit pre-existing user-cache/framework-search warnings; no source compilation warnings remained in the final Debug/Release builds.
- Final Debug and Release bundles built after the last source/asset change; `codesign --verify --strict` passed for both local ad hoc signatures. Their ICNS and 18/36-pixel menu PNGs exactly matched final source assets. No credentials, runtime profiles or additional resources entered the allowlisted bundles.
- All ten AppIcon catalog entries matched their declared dimensions (16 through 1024 pixels). ICNS decoded with a 1024-pixel representation. Menu PNGs decoded at 18/36 pixels, with transparent padding, only black opaque mask pixels, binary alpha and proportional 74/296-pixel masks. The bundled menu image loaded at 18 points. App diagnostics confirmed `Menu bar icon: available (template)` using the same loader as NSStatusItem.
- Visually inspected the master and the generated small-size review sheet. After inspection, the 32-pixel export received optical correction. Both final template mask previews were readable on light/dark backgrounds.
- Native isolated GUI: Light and Dark popovers opened with test storage. The real conservative Unknown `NSAlert` showed the required Cancel / Switch Anyway buttons and the new bundle icon. Enter dismissed it through the default Cancel action; a separate Switch Anyway preview also returned to the popover without switching. Preview mode cannot operate Codex. Finder displayed the final new icon on the built `.app`.
- The CUA window screenshot surface captures popovers/dialogs, not the physical system Menu Bar. Template loading and mask readability were verified; tint on an actual system-wide Light/Dark menu bar was not visually captured. Global OS appearance was not changed. Busy's exact text/counts and all coordinator decisions were tested in the executable suite; no live Busy Desktop snapshot was claimed.
- Diagnostics against a fresh isolated path created no storage. Inspection of installed application code was limited to public bundle code/Info.plist. No live App Server connection, history/credentials read, authentication change or official Codex launch/quit occurred. The existing official Codex process retained PID `<private-PID>` throughout GUI checks. All test CodexSwoop processes were closed normally.
- Baseline comparison found no removed pre-existing source file. Git remains unborn `main`, with an empty index and no commit/push/publication. The earlier stage 1.5 DMG was not regenerated and does not represent this update.

Remaining gates: [Safe Account Switching](SAFE_SWITCHING.md) requires verified production driver/presenter integration and disposable-account acceptance before switching is enabled. Until complete Desktop status coverage is established, every attempt must retain the conservative Unknown warning. Full Xcode/XCTest, macOS 14/Intel/universal testing and public signing/notarization remain unverified.

## Stage 2.0 account-isolation research — 2026-10-11

- Reviewed official OpenAI/Electron/Apple documentation, installed public application code/metadata, the public tag matching the bundled backend manifest (including experimental workspace identity and account-read side effects), and three pinned public switchers. [ACCOUNT_ISOLATION.md](ACCOUNT_ISOLATION.md) records source scopes, installed-code locations, facts, hypotheses, threats, three architectures, the future-driver design and permission-gated acceptance plan.
- `scripts/check.sh`: **67 executable checks passed, zero failed** (all previous 52 plus 15 isolation-fixture scenarios). Debug/Release SwiftPM bundles built successfully. Full XCTest/native Xcode checks explicitly **SKIP**: only Command Line Tools are installed; no tools were installed or system selection changed. Existing toolchain cache/framework-search warnings remain environmental limitations.
- New own-child tests ran the check executable with paired environment overrides and synthetic history/settings, restarted A/B/A, and rejected a missing environment without fallback/writes. Other fixtures cover ownership/symlinks, synthetic auth/callback isolation, cancel, missing app/version/path, unmanaged process, unknown identity, launch failure, timeout, recovery and explicit retry. These are **mock/fixture results**, not real Desktop account-isolation evidence.
- `codesign --verify --strict` passed for both rebuilt local ad hoc bundles. Isolated Debug diagnostics reported the installed Codex version, switching unavailable, activity Unknown and menu template available; the nonexistent diagnostics fixture path stayed nonexistent. Production/UI/core sources and image assets are byte-identical to the stage-2.0 baseline. UI compatibility was checked through compilation, source comparison and diagnostics; native GUI interactions were not repeated in this documentation/test-only stage.
- No real Codex launch/quit/login/logout, private App Server connection, Keychain operation, token/cookie/auth-file access or default Codex data-directory mutation was performed. Both profiles' own-fixture history/settings and the unrelated sentinel remained byte-identical after all fault/recovery scenarios; no real-user file checksum claim is made. Own child processes exited, and the runner removed its unique fixture root.
- Production remains disabled with no driver; conservative activity remains Unknown. No mock type or check executable is included in either application bundle. Real refresh/logout/callback/account-identity/update gates remain open. No production readiness or public release acceptance is claimed.
- Git is still unborn `main`, with zero staged files; ordinary `git diff` omits the pre-existing untracked repository. The pre-stage 51-file snapshot provides the meaningful comparison: eight modified files, three added files, no removed file; no production source/asset/package/script change. No commit, push, release or DMG regeneration was performed. The previous DMG remains an older artifact.

Stage-2.0 changes: `README.md`; `Tests/CoreChecks/CoreChecks.swift`; new `Tests/CoreChecks/IsolationFixtures.swift` and `IsolationChecks.swift`; new `docs/ACCOUNT_ISOLATION.md`; cross-references/decisions in `docs/TECHNICAL.md`, `DECISIONS.md`, `SECURITY.md`, `SAFE_SWITCHING.md`, `TASKS.md`; this validation entry. Ignored research/download/build logs are local working evidence, not packaged source.

## Stage 2.1 preparation — 2026-10-11

- **32 new safe Python tests passed**, zero failures, through `scripts/check-isolation-lab.sh`. They exercise real owned temporary-filesystem behavior and synthetic state only: UUID/environment separation, A/B/A restart modelling, logout/reauth, consent cancellation, launch/identity failure and recovery, timeout, rollback failure, file/UID/alias protections, atomic writes, locking, journal ordering/redaction and guarded cleanup.
- A separate CLI rehearsal completed prepare → synthetic A/B/A/logout/errors → handoff → plan → cleanup. Actual primary-UID manual preparation was refused, a wrong cleanup UUID was refused, and the owned fixture root was removed. A non-secret generated handoff and sanitized synthetic report remain in ignored `build/research/stage21/` for review.
- Debug and Release SwiftPM app bundles rebuilt successfully; both passed `codesign --verify --strict` with local ad hoc signatures. Existing SwiftPM user-cache warnings remain environmental. No tools were installed. Full Xcode is still unavailable; native Xcode/XCTest was not run.
- The earlier 67-check Swift suite was deliberately **not rerun** in this stage: its existing interrupted-writer tests send SIGSTOP/SIGKILL to their own workers, and the new user instruction requires separate permission for process termination. The 67/0 result in stage 2.0 is historical, not a new stage-2.1 run. `scripts/check.sh` includes the new tests for future full checks; the dedicated lab command is the authorized safe path now.
- No actual system user/VM was created. No official Codex application/backend launch, quit, restart, login/logout, Keychain operation, private runtime request or user credential/data inspection occurred. New lab code has no process/network/Keychain actuators. Current-user home/credentials are outside fixture tests; the manual guard was checked before home lookup. No claim of real-user directory checksum equality is made.
- No production Swift source, asset, package or Xcode project changed relative to the 54-file pre-stage snapshot. UI availability and the no-driver/Unknown production policy are unchanged. Both app bundles retain their existing explicit resource allowlist, without lab code/tests/handoff data. Native GUI interactions were not repeated for these tooling/docs-only changes.
- Added `scripts/isolation-lab.py`, `scripts/check-isolation-lab.sh`, `Tests/IsolationLab/test_isolation_lab.py`, `docs/ISOLATION_LAB.md`. Updated `scripts/check.sh`, README, ACCOUNT_ISOLATION, DECISIONS, SECURITY, TASKS, TECHNICAL and this validation log. Local manual kit contains only allowlisted code, two research/runbook documents and non-secret IDs; it is not a release or installer.
- Git remains unborn `main` with an empty index. Ordinary diff omits untracked source; comparison against the pre-stage snapshot found eight modified files, four added files and no removed files. No commit, push, publication or DMG regeneration occurred.

Readiness: **preparation ready; real isolation unverified**. The [manual runbook](ISOLATION_LAB.md) separates environment creation, official auth/lifecycle actions, runtime observation and updater/disposal permissions. Real identity, refresh/logout, callback, helper, default-path and update gates remain open. Stop after preparation; production switching remains disabled.

## Stage 2.2 guarded same-user preparation — 2026-10-11

- `scripts/check.sh --safe-process-checks` completed successfully after the final code changes: **64 Python checks passed** (32 original strict/fixture checks plus 32 guarded-mode checks), **65 Swift executable checks passed**, zero failures. The two legacy own-worker crash scenarios were explicitly skipped to avoid force-termination signals. This is not a claim that all 67 Swift checks ran this stage.
- Real filesystem/process evidence includes UUID layout separation, 0700/0600 ownership, canonical-root/alias/link/hardlink boundaries, Unicode fixture content, corrupt metadata, atomic write faults, reload/restart, strict protected-UID refusal, invocation-scoped consent, fixed own-child A/B/A environment delivery, fresh-CLI probe repetition, real interprocess lock contention, two simultaneous CLI rehearsal requests, failed-launch/timeout leases and guarded cleanup. Timeout/launch faults are injected where appropriate; no live Desktop behavior is simulated as production evidence.
- Actual CLI prepare → rehearse → own-process probe → dry-run plan → no-flag refusal → wrong-UUID cleanup refusal → correct cleanup passed. Its temporary root was removed; the non-secret result is in ignored `build/research/stage22/cli-rehearsal.json`. Final full safe check log: `build/research/stage22/check-safe-final.log`.
- The first own-probe test rejected macOS's injected __CF_USER_TEXT_ENCODING key. The child now permits that key name (and Python LC_CTYPE) without reading/logging their values. Final tests passed. Two initial failed-test roots were removed only after their exact own children had already returned through wait(); no signals or force-clear CLI were used. No unresolved probe is presented as successful.
- Debug and Release SwiftPM bundles built successfully and each passed strict verification of its local ad hoc signature. Full Xcode remains unavailable in the selected Command Line Tools directory; XCTest and native Xcode build explicitly **SKIP**. Standalone checks are not a replacement for XCTest. Existing SwiftPM user-cache warnings remain environmental; no tools/settings were installed/changed.
- Read-only official bundle revalidation: `/Applications/ChatGPT.app`, com.openai.codex, 26.1007.21159/build 20052, team 2DC432GLL2. Deep/strict code-sign verification passed; app.asar SHA256 matched the stage-2.0 research hash. No official executable/backend was run. Static startup sequencing and current Apple/Electron/OpenAI docs were reviewed; same-user forwarding, helpers, effective runtime roots, identity, Keychain/logout/refresh and callback behavior remain unverified.
- Production Swift sources, resources, Package.swift, Xcode project and real local-profile storage were not changed. Conservative activity remains Unknown; no real driver is provided, and Switch Account stays disabled. “Primary” and “Additional” remain user-reported Not connected local records; real storage was not opened to recheck them. Native GUI/persistence interactions were not repeated; compatibility evidence is unchanged production source plus builds/storage checks.
- No current Codex launch/quit/restart, actual login/logout, token/cookie/credential read, Keychain operation, real app-server connection, user-directory mutation or system-user/VM operation occurred. Reports contain only controlled fixture/diagnostic data and public installation metadata. Same-user preparation does not establish an OS security boundary or race-proof protection against malicious same-UID processes.
- No DMG was regenerated or installed; the user's installed DMG is an older artifact. No commit, staging, push or publication. Repository remains unborn main with an empty index; a pre-stage 58-file source snapshot is retained outside the repository for meaningful comparison of untracked work.

Verdict: **CONDITIONAL GO**. Preparation is ready; first obtain separate permission for the unauthenticated second-instance routing/root/ownership experiment described in [SAME_USER_LAB.md](SAME_USER_LAB.md). Two disposable-account login tests require a later, separate consent and a passing routing gate. No real-isolation or public-release acceptance is claimed.

## Stage 2.3 preflight only — 2026-10-11

- **No official test-instance launch was performed.** The explicit user stop-before-launch instruction remains active. No login/logout, account/read, OAuth, credential copy, Keychain operation, primary quit/restart or existing CodexSwoop-profile modification occurred.
- `scripts/check-isolation-lab.sh`: **72 Python checks passed, zero failures**, including eight new observer privacy/scope/error checks. `scripts/lint.sh` passed. The own-process guarded A/B/A probe passed in the fresh candidate run, leaving its A backend/Electron directories empty. No app/production Swift source change; app builds and the Swift suite were not repeated for this tooling-only preflight. Earlier build/core-check evidence remains dated stage 2.2.
- Deep/strict official bundle verification with explicit expected OpenAI code requirement passed. Path `/Applications/ChatGPT.app`, com.openai.codex, version 26.1007.21159/build 20052 and archive hash matched the pinned research. Local `open -h` and installed static single-instance/shell-startup code were inspected without executing the official app/backend.
- A successful read-only OS metadata sample recorded primary PID <private-PID>, UID <example-UID>, start <private-start-time> and 34 in-bundle processes. Partial descriptor observation reported zero candidate-root matches before launch. No raw argv/environment/file names/contents or window screenshots were stored; all auth and activity assessments remain uninspected/Unknown. Process continuity is not proof of unchanged account/session contents.
- `desktop-observer.py` accepts a guarded owned UUID root only, reads its own marker and directory metadata, and runs fixed ps/lsof commands. Descriptor paths are classified without opening/resolving them and emitted only as counts. Allowing observation after Desktop-created files does not enable their cleanup or relax mutation allowlists. Its scope/error/privacy checks use synthetic metadata; actual preflight snapshots use real OS process metadata.
- The sandbox initially denied ps; a read-only elevated metadata request succeeded. No sudo or system permission/configuration changes were used. No fallback empty inventory/Idle was claimed. The initial inline codesign-requirement syntax was corrected and the final verification succeeded.
- Ignored evidence: `build/research/stage23/launch-plan.json`, `preflight-runtime.json`, `lab-tests.log`. A reviewed source snapshot exists at `/private/tmp/codexswoop-stage23-baseline-<example-suffix>`; the repository remains unborn main, index empty, with no commit/push/publication. Synthetic candidate root is retained for the approval boundary, not treated as an authenticated account.
- Verdict at this boundary: preflight ready, **real routing/isolation NOT TESTED**. If guaranteed absence of autonomous auth/Keychain/session writes is mandatory, launch is **NO-GO**. Otherwise obtain explicit informed confirmation for one proposed background launch and metadata-only observation. No two-account or production GO can be inferred. See [concrete launch preflight](DESKTOP_LAUNCH_PREFLIGHT.md).


## Stage 2.3 one approved startup — 2026-10-11

- Exactly one approved Launch Services request for the original empty A profile completed with exit code 0 after fresh signature, primary-process and private-directory revalidation. No retry or B launch occurred; the exclusive consumed ticket remains retained.
- Three bounded metadata snapshots showed a separate Desktop PID <private-PID> and its direct backend child <private-PID> positively using the prepared A roots. Primary PID <private-PID> retained its original identity. No known default-root use by new in-bundle processes, primary/baseline use of A, or B use was observed in those partial snapshots. Counts are descriptor-name records, not complete access traces.
- [DESKTOP_LAUNCH_RESULT.md](DESKTOP_LAUNCH_RESULT.md) records actual routing, root-use evidence, limits and the required human check of both windows. Verdict: **CONDITIONAL GO for observed startup only; visual checkpoint passed (operator-reported)**. Auth isolation, autonomous Keychain effects, secondary IPC and real A/B behavior remain unverified.
- No agent-initiated auth operation, credential/Keychain inspection or mutation, process termination, cleanup, next experiment, build/test rerun, commit, push or publication occurred. Both instances were left running; production switching remains disabled. Historical preflight evidence is preserved separately.

Operator follow-up: the human confirmed that A shows sign-in and the primary is unchanged. This closes the requested visual checkpoint only; no additional runtime check or experiment was performed, and authentication/Keychain isolation remains unverified.


## Stage 2.4 session-persistence preflight — 2026-10-11

- Reviewed the required launch/isolation/safety records and the human's report of independent official sign-in to test A. Fresh metadata reidentified primary PID <private-PID> and A PID <private-PID>/backend <private-PID> by UID/start, native launchDate/path, direct parentage and positive actual A-root use. Signature/archive/marker and original UUID paths passed revalidation. Observed A in-bundle lineage has 15 processes; ownership and coverage remain partial. No real quit/restart occurred.
- Added research-only metadata gates, a separately gated native targeted normal-quit helper and [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md). Native helper compiled; only read-only inspect mode was called for the real instances. No authorization file exists; its saved template is false. Proposed restart argv is byte-for-byte equal as a structured array to the stage-2.3 route, reusing original A without clearing or copying data.
- Lint passed. **88 Python checks passed**, zero failures (72 existing plus 16 persistence checks). **65 Swift executable checks passed**, zero failures with safe-process mode; the two legacy force-terminated crash checks were explicitly skipped. Swift initially failed to access the default module cache; repeating only the source checks with repository-local CLANG_MODULE_CACHE_PATH/SWIFTPM_MODULECACHE_OVERRIDE succeeded. Logs are separate in ignored build/research/stage24/. No official app request was retried.
- Full Xcode remains unavailable in Command Line Tools. XCTest/native Xcode validation was not run; standalone checks are not a substitute. No production code changed, so app Debug/Release builds were not repeated. Production driver remains absent, activity Unknown and switching disabled; real CodexSwoop profile records and README were untouched.
- Stop point: **CONDITIONAL GO to ask permission for one bounded normal A quit and same-directory restart, NOT TESTED for session persistence**. Human post-restart identity, primary history/projects, Keychain independence, refresh/logout/callback/update gates remain open. No auth request, credential or Keychain content access, primary lifecycle action, cleanup, B launch, commit, push or publication occurred.


## Stage 2.4 one approved session-persistence trial — 2026-10-11

- After explicit human approval, performed exactly one PID/launchDate/executable-bound NSRunningApplication normal-quit request to A. Fresh pre-dispatch signature/archive, marker, ownership, directory identity, process/root association and native identities passed. Normal request delivery and native exit were confirmed in **2.13 seconds**, within the ten-second bound.
- All **16 observed A-related processes** (15 in-bundle and one external descendant) were absent before restart; primary PID <private-PID> retained original UID/start/native identity. The old A UUID and both directories retained device/inode/UID/mode. Credential/data contents were neither inspected nor compared. Detached/reparented/shared coverage remains partial.
- Performed exactly one restart with the unchanged stage-2.3 structured Launch Services argv. Exit code 0; new A PID **<private-PID>**, direct backend **<private-PID>**. Three bracketed metadata samples confirmed positive use of the retained A roots without observed default-root use by its lineage, A-root use outside its lineage or B use. Last main counts: 204 Electron / 4 backend; backend: 25 backend name records. These are partial descriptor observations, not complete tracing.
- The human explicitly confirmed **A remained signed into the intended free test account without browser re-login, while primary authorization, projects and history were unchanged**. This is operator-reported UI/account evidence. No account/read, private App Server request, auth-file/token/cookie/Keychain contents or screenshot was used.
- No retry, escalation/signal, automatic recovery, B/login/logout/OAuth, agent Keychain operation, credential mutation/copy, cleanup, production-profile change, commit, push or publication occurred. Both instances were left running. Autonomous official-app auth/Keychain effects were not monitored or certified absent.
- Preparation's 88 Python / 65 Swift safe checks and native helper compilation remain recorded separately; no test/build rerun occurred during this actual trial because source/test code did not change. Documentation lint and source/saved-evidence audit passed. Production sources/assets/package/project/README remain unchanged, switching stays disabled, and full Xcode/XCTest remains unavailable.
- Actual evidence and consumed one-shot tickets are ignored under build/research/stage24/. [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md) records the complete scope, actual lifecycle/path results, operator confirmation and limits. Verdict: **CONDITIONAL GO to propose a separately authorized A → B → A test; production NO-GO**. No further experiment is authorized by the completed trial.


## Stage 2.5 — safe reference/driver integration (2026-10-12)

Current architecture, manual proposal and remaining gates: [ACCOUNT_BINDING.md](ACCOUNT_BINDING.md).

- Existing metadata catalog/schema preserved; new environment sidecar uses the same actor/lock/atomic writer. Tests compare original Unicode-profile/UUID/dates/catalog bytes, sidecar restart persistence, atomic fault rollback, corrupt/future-schema/orphan recovery refusal, duplicate and unsafe/replaced/missing roots.
- Production ownership policy is shared with synthetic snapshot tests: both-root/direct-backend requirements, multiple instances, UID, parentage, default-root mixing, unexplained descriptors, stale observations and PID reuse. Native lifecycle methods fail closed before touching official processes.
- New driver tested through existing coordinator for one synthetic launch, missing/expired/wrong identity, unsupported build, launch failure, one targeted synthetic quit, timeout preventing launch, target loss before quit, cancellation, Busy/Unknown confirmations/rechecks and Idle→Busy changes. Synthetic lifecycle effects cannot prove official account isolation; recovery after dispatch is manual rather than fake restoration.
- `./scripts/check.sh --safe-process-checks`: **88 Python tests and 110 Swift executable scenarios passed; 0 failures**. Of the Swift scenarios, 45 are new binding/driver checks. Two existing worker-crash checks were skipped to avoid force-termination signals. Four additional package XCTest methods were added but not run: full Xcode remains absent. Native Xcode build/archive, Intel and macOS 14 checks also remain open.
- Debug and Release SwiftPM bundles built under build, ad hoc signature verification passed. No installed copy, DMG, Git index/history or remote publication was changed. Existing user profile records were not linked, migrated, renamed, deleted or rewritten by a CRUD action.
- GUI is **PARTIAL**: selecting the Debug application through the UI tool unexpectedly launched it without test-storage arguments. It displayed the two real legacy rows as Not connected; no form/link/disconnect/recovery/switch action was performed. Normal load may read profile metadata/normalize its own directory permissions. The accidental Debug instances were closed normally, preserving the installed running CodexSwoop. A metadata-only check found profiles.json mtime predating the incident and environments.json absent; no byte-for-byte real-catalog comparison is claimed. See the incident detail and safe future fixture launch rule in ACCOUNT_BINDING.md.
- Subsequent **basic fixture GUI acceptance passed** using Tests/GUI/prepare_fixture.py and a uniquely identified QA-copy bundle whose Debug plist pins generated storage, including automatic relaunch without argv. Visible Test storage was verified before action. Form Cancel preserved absent sidecar; check/link saved only a fixture association with Verification required; Check Connection retained unknown identity; Switch and linked-record deletion stayed disabled; Disconnect Cancel retained the link; confirmed Disconnect removed only the link and preserved fixture profile UUID/name/revision and all directories. Fixture file assertions confirmed visible effects. The wrapped safety caption was inspected in the final rebuild. QA copies exited normally; only the installed Swoop remained. All appearance/accessibility/error cases and real binding remain open.
- Separate CLI guard checks passed: missing/unsafe explicit Debug test-root arguments exit 2 before real storage access; valid isolated diagnostics do not create storage; the pinned-QA-storage plist key is absent from the Release binary. These checks supplement the 110-scenario Swift suite rather than changing its count.
- No official Codex launch/quit/login/logout, OAuth/account/read, credential access/copy/move or Keychain change was initiated. No A cleanup or B operation occurred. Earlier real-account results are historical stage-2.3/2.4 evidence and user-reported identity, not a new stage-2.5 real integration run.
- Verdict: **CONDITIONAL GO only for separately approved reference binding; production switching NO-GO**. Supported runtime identity, durable free-account storage, actual process adapter acceptance, complete consent/cancel/recovery/foreground behavior and shared-store/update testing remain open.

## Stage 2.5.1 — real metadata references and approved parser repair (2026-10-12)

- Initial preflight stopped without writing. After separate approval, repaired ps executable padding and Darwin signed UID parsing; added four regression scenarios and fail-closed handling of malformed/empty inventory and duplicate current-user PIDs.
- `./scripts/check.sh --safe-process-checks` passed **88 Python tests + 114 Swift scenarios**; Debug/Release built, two legacy force-termination checks skipped, full Xcode/XCTest unavailable. The corrected native adapter passed live read-only primary/A mapping, reviewed installation and original-directory checks before and after binding/reload.
- Backed up own real metadata privately before writing. GUI saved two exact references through the existing atomic store: Primary → Standard External; Additional → original A, Temporary Research. Existing profiles.json and its legacy backup stayed byte-identical. New sidecar revision 2 has two unique references; its revision-1 backup has the first reference. No Codex auth/data was copied or moved.
- A separately identified Release QA copy showed Verification required for both rows and the temporary A caption. After one normal test-Swoop quit/restart, the same references/statuses reloaded and switching stayed disabled. Official Codex instances and the installed old Swoop were not restarted or closed. The trial copy remains running; Applications replacement requires a separate manual decision.
- Reference binding/reload is accepted; account identity, durability and real switching remain unverified. See [ACCOUNT_BINDING_TRIAL.md](ACCOUNT_BINDING_TRIAL.md) for evidence, recovery/update instructions and limits. No official lifecycle/auth request, credential/Keychain operation, commit/push or publication occurred.

## Authorized local installed-app update — 2026-10-12

- Rebuilt Release; executable hash matches the stage-2.5.1 validated artifact and strict deep ad hoc signature passes. No production source changed for this update; prior 88 Python/114 Swift results remain artifact provenance, not newly rerun tests.
- Verified complete installed-app and four own-metadata backups before normal Swoop-only shutdown. Updated Applications via verified staging and atomic bundle swap, retaining the displaced original. No sudo or system permission/settings changes; metadata stayed byte-identical.
- Updated installed Swoop PID <private-PID> opens its menu with both original profiles/references, Verification required, temporary A caption, disabled switching for both and successful directory-only checks. No product error visible in this exercised scope. Trial copy is closed. Official Codex main generations retained; no auth/content/state proof is inferred.
- No official lifecycle/auth/Keychain action, real switch, commit/push or publication. Updated installed copy is left running; stop here. Details and retained recovery evidence: [LOCAL_UPDATE.md](LOCAL_UPDATE.md).

## Stage 2.6 — safe implementation and readiness (2026-10-12)

- Added AccountIdentityVerifier with six states, sanitized runtime-only subject keys, independent anchors, exact association/generation/freshness validation, controlled failures and cancellation. Production reader has no I/O. Manual UI confirmation is informational and cannot enable switching.
- Added empty managed storage preparation and pending schema-1 registry to the existing ProfileStore/lock/writer, plus explicit metadata recovery and retention guards. Two persistent synthetic environments were created under ignored workspace build/research/stage26 and reloaded; original temporary A and all real bindings remain in place. No credential/data migration occurred.
- Extended the same coordinator/driver with activation, launch and restart selection. Synthetic A → B → A activation calls no lifecycle/activity path; the protected standard reference can take only a verified running-instance activation path. Typed environment failures remain specific. Native activation code is prepared behind the unchanged compiled-false gate; no real activation was run.
- `./scripts/check.sh --safe-process-checks`: **91 Python tests and 156 Swift executable scenarios passed, zero failures**. This adds 3 candidate-audit tests and 42 Swift readiness scenarios to the prior 88/114 baseline. Two older forced-worker crash scenarios were explicitly skipped. Tests cover six identity states/cross-profile and changed generation, persistent creation/recreation/UUIDs/missing paths/corrupt metadata/unsafe modes/symlinks/concurrency/cancellation/filesystem and atomic-commit faults/recovery, activation ownership/absence/ambiguity/PID changes/cancellation/no-restart fallback, reverse restart and legacy coordinator safety/error/recovery cases. All fake identities and lifecycle systems are test-only.
- Added **three XCTest methods** for persistent compatibility, independent identity anchors/default unavailability and window generation mismatch. Full Xcode is unavailable: XCTest, native Xcode build/archive and Intel/macOS 14 remain **NOT RUN**. Standalone checks are not a replacement for XCTest.
- Debug and Release SwiftPM bundles built and passed strict deep local ad hoc signature checks. After the final GUI help-text correction, lint and both builds passed again. No installed artifact or DMG was replaced. The ordinary bundles contain no QA storage key or test fixture data.
- Fresh public installed metadata/signature/archive still match official 26.1007.21159 / 20052. Static protocol research accessed no official executable/auth API; current documentation and matching-tag handler establish refresh/routing uncertainty. One real read-only process/window observer stopped on ambiguous ownership and was not retried; no usable window result or real foreground behavior is accepted. No real activation, launch, quit or account query was performed.
- A uniquely signed Debug QA copy pinned to generated test storage displayed the new compact popover, two synthetic rows, honest linked/unbound states and Test storage. Native action-menu automation failed to yield reliable inspection (transient popover/menu timeouts), so **new prepare/manual-confirm GUI actions are PARTIAL/NOT ACCEPTED**, not a pass. No fixture preparation/link change occurred. The QA copy was closed normally through an exact bundle/executable/launchDate-bound native handle, without signals or force escalation. A misleading help string on the unbound row was corrected; that help-text fix compiled but was not visually reaccepted. User manual UI acceptance remains required.
- Final fixed-field metadata comparison retained both official main generations, installed Swoop generation, both referenced directory identity tuples, all four own real metadata hashes and installed Swoop executable hash. This establishes metadata continuity only, not current auth/history/activity or complete process isolation. No real profile, reference, Keychain, credential or Codex contents were changed/read to claim an identity result.
- Preserved original local report bytes privately in ignored build/research/stage26/private-docs-before and redacted public process/run/profile identifiers. Candidate-only Git heuristic scan reports zero findings and 12 ignore-rule checks passed; bytecode exclusions repaired. No staging, commit, push or publication. The exact candidate manifest is private; manual byte/license/privacy review is still required before a baseline commit.
- Current verdict and the unexecuted first E2E plan: [SWITCHING_READINESS.md](SWITCHING_READINESS.md). The minimal real persistent-candidate preparation proposal is recorded privately, executed=false and approval_received=false. Stop; no new real operation is authorized by these safe checks.
