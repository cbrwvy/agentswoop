# Release 1.0 backlog

## Experimental RC decision — 2026-10-14

The owner approved preparation of **1.0.0 (4)** / planned tag **`v1.0.0-rc.1`**, Apple Silicon arm64 only, deployment target macOS 14.0. Developer ID/notarization, Sonoma runtime acceptance, VM and clean-machine testing are excluded from this experimental Pre-release; their absence must be disclosed. Technical account identity verification and Live Usage are deferred to 1.1. These exclusions supersede the stable-release prerequisites below only for this experimental artifact. Strict production and `public-release` safety gates remain unchanged. Candidate evidence and remaining acceptance limits are recorded in [RC_1_VALIDATION.md](RC_1_VALIDATION.md); packaging and user-facing limitations are in [DISTRIBUTION.md](DISTRIBUTION.md) and [Release Notes](RELEASE_NOTES_v1.0.0-rc.1.md).

The old CodexSwoop was removed by the owner under the agreed procedure. Earlier installed-app recovery/update notes below are historical and do not apply to RC preparation. No install, official Codex lifecycle action, credential/profile change, restoration, commit, push, tag or publication is authorized by this decision.

## Historical stable-release backlog — superseded for the experimental RC

Release preparation snapshot, 2026-10-13. The user reports successful local manual acceptance of Add Account, Use Existing Codex, Sign In to Another Account, Remove Profile, Open Separately, Close Others & Open, repeated switching, authorization persistence, Settings/localization and popover positioning. This does not establish technical account identity, complete isolation or a supported platform matrix. Earlier stage entries below are historical; this release backlog takes precedence for planning.

## Release blockers

1. Confirm the supported macOS versions and Apple Silicon/Intel requirements; validate the resulting matrix and universal packaging where required. The configured minimum is macOS 14. Universal arm64/x86_64 compilation is verified; Intel and macOS 14 runtime compatibility remain unverified.
2. Confirm CI against the exact candidate commit after separately authorized publication. Local Xcode 27.1 native Debug/Release/Archive and all 39 XCTest methods now pass; the macOS 15/Xcode 16.4 CI lane remains unexecuted and local success cannot establish remote CI acceptance.
3. Review real account identity and transport limitations. Real Account Usage Monitoring is unfinished: either complete and independently validate a supported integration or explicitly ship 1.0 with monitoring unavailable and accurate UI/documentation. Do not imply environment ownership verifies an account.
4. Finish first-run onboarding, including official Codex discovery, clear Accessibility/Login Items guidance, Unknown-activity consent and recovery after partial operations.
5. Obtain final approval of the Dual Spark logo and all small-size/exported variants, including permission to distribute the reference-derived artwork.
6. Finish and verify the DMG Drag to Applications flow. Choose Developer ID signing, hardened runtime, notarization and stapling, or explicitly approve and document the limits of an unsigned/unnotarized distribution without bypassing Gatekeeper.
7. Verify clean installation, first launch, permissions, upgrade and recovery in a separate test environment. Do not use existing authenticated user environments as disposable fixtures.
8. Verify recovery after official Codex updates; preserve account directories and authorization. Versions are never authorization gates (see [PROVIDERS.md](PROVIDERS.md), "Version independence").
9. Complete the final security audit of repository, release payload and diagnostics, and establish a private disclosure channel. Current heuristic scans do not cover ignored user storage.

## Stage 4.0 checkpoint

The existing project now registers the same XCTest sources in SwiftPM and a hostless native test target. Critical account setup/removal/reset, partial transaction recovery, PID ownership/opening, consent/Close Others, localization and cache isolation tests supplement the existing suites. Required CI commands now include native XCTest, universal Debug/Release/Archive, resource checks and security scans. Local execution status, architecture evidence and remaining gates: [NATIVE_VALIDATION.md](NATIVE_VALIDATION.md). Full-Xcode installation and distribution requirements: [BUILDING.md](BUILDING.md).

Native continuation: Xcode 27.1 is installed. SwiftPM and hostless native XCTest now execute all 39 methods; universal native Debug/Release/Archive, actool resources and minimum/SDK stamps are checked. The SDK-stamp defect is fixed through explicit linker platform metadata, with a mandatory validator and a preserved negative case. Native products stay unsigned; separate QA copies receive verified local ad hoc runtime signatures. No Developer ID or notarization was performed.

Next priority: exercise the intended runtime matrix and clean separate-machine installation/permission/recovery gates before Developer ID signing/distribution work. No remote CI success, public readiness or Intel/macOS 14 runtime acceptance is inferred from local source compilation.

## Important improvements

- Finish keyboard/VoiceOver and UI polish, long names, narrow layouts, both appearances, cancellation and error/review states.
- Add redacted screenshots and a real GIF demonstration from approved test accounts. Keep README features, limitations and installation guidance aligned with the release candidate; no invented download links.
- Validate Launch at Login across approval/denial and a real OS login.
- Document reproducible release artifacts and checksums once a distribution candidate exists.

## Optional capabilities

- Real Account Usage Monitoring after its identity/transport acceptance gates pass; it is not complete and must remain unavailable until then.
- Automatic update delivery after signing, recovery and compatibility policies are settled.
- Additional visual customization and profile convenience features after the 1.0 scope is approved.

The local Git baseline is a development checkpoint, not release approval. No publication, installed-app update, account/lifecycle operation or next release stage is authorized by this backlog.

---

Current icon handoff: [ICON_REFERENCE_HANDOFF.md](ICON_REFERENCE_HANDOFF.md). Current local UI/launch quality work: [UI_QUALITY_HANDOFF.md](UI_QUALITY_HANDOFF.md). EN/RU/UZ, separate Settings and the user-selected Dual Spark 02 icon are implemented locally; live identity/Usage transport, real lifecycle acceptance and public distribution remain separate. Earlier stage entries below are historical.

# Completed stages and next tasks

Current source of truth: [Stage 3.3 environment-scoped activation](ENVIRONMENT_SCOPED_OPENING.md), [Stage 3.0 account opening modes](ACCOUNT_OPENING.md), [switching readiness](SWITCHING_READINESS.md) and [completed Stage 2.9.1 replacement](ENVIRONMENT_REPLACEMENT.md). Earlier pending steps are historical; they do not grant execution permission.

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Historical scope (stage 2.5, 2026-10-12): use only the two existing primary/free accounts and existing `Primary` / `Additional` profile UUIDs. Older disposable-user/B proposals below are historical and superseded for this integration. No third account, B launch or new OS user is required. See [current reference-binding plan and gates](ACCOUNT_BINDING.md).

## Completed locally in stage 1.5

- Reviewed concurrency, storage, descriptors, errors, UX, detection and packaging; retained the architecture and schema.
- Hardened atomic writes, Unicode names, diagnostic reads, detector validation, error lifetime and login-status refresh.
- Passed 36 real executable scenarios, including interrupted/concurrent child processes and mock-only switching faults/cancellation.
- Built Debug/Release; checked native Light/Dark UI, 20 profiles, form keyboard shortcuts, error handling and explicit backup recovery.
- Prepared push/PR CI and produced/inspected a local versioned DMG. No commit, push or publication.

## Branding and safety policy completed locally

- Original pixel AppIcon and template MenuBarIcon integrated through both bundle paths.
- Safe Account Switching tri-state policy, conservative production checker, native warnings and 16 new executable safety scenarios implemented.
- Mandatory public-switching release gate: bind and exercise the native presenter with a verified production driver; retain Unknown warnings until complete Desktop observation is proven. See [safety evidence](SAFE_SWITCHING.md).

## Stage 2.0 research completed locally

- Rechecked installed Desktop/backend versions; inspected official docs, pinned public backend source and three public switchers without running foreign code.
- Documented paired overrides, home-dependent keyring namespaces, login-port cancellation risk, three architectures and a future-driver/recovery design in [ACCOUNT_ISOLATION.md](ACCOUNT_ISOLATION.md).
- Added 15 test-only isolation scenarios; the full executable suite now has 67 checks. No production integration or UI availability change.
- Verdict: CONDITIONAL GO only for the proposed disposable-user/VM experiment after explicit permission. Real independent auth, stable identity, refresh/logout, callbacks and updates remain open gates.

## Stage 2.1 preparation completed locally

- Added a standalone file-only lab, protected-UID manual preparation guard, paired UUID environments, synthetic A/B/A/logout/failure rehearsal, controlled operator journal, and guarded allowlist cleanup.
- Added a dedicated safe check command; the full check command also includes these tests but still contains older process-crash scenarios that require separate permission in this stage.
- Prepared a [manual runbook](ISOLATION_LAB.md) and non-secret handoff kit. No real test user/VM, official launch/login/logout, Keychain mutation or process termination was performed.
- Await separate approval for creating/using the isolated GUI environment and for official account/lifecycle operations; runtime observation and updates remain separate gates. Production switching stays disabled.

## Finish environment acceptance

- Run the native Xcode project in full Xcode, including Debug/Release and archive configuration; run the package XCTest suite. Static project validation is not an Xcode build.
- Validate on actual macOS 14 and Intel hardware; build and inspect a universal app.
- Exercise installed-app Launch at Login, including approval, denial and persistence after OS login.
- Complete a full VoiceOver review and keyboard-only traversal of every profile action; basic shortcuts/accessibility and both appearances were checked.
- After separately authorized publication, verify the CI run for the exact commit; do not infer remote success from local checks.

## Prove account isolation before implementing switching

1. Obtain explicit authorization for experiments involving official Codex launches. Keep the current working account out of all experiments; use disposable OS/test accounts and fresh directories.
2. Build a versioned evidence matrix for CODEX_HOME, CODEX_ELECTRON_USER_DATA_PATH, shell-environment loading, userData, backend state/history, GUI sessions, Keychain services, browser cookies and callback routing. Use non-secret identity results; never print tokens.
3. Compare NSWorkspace, Launch Services and direct Process startup using empty fixtures. Verify actual path ownership and process exit, not only launch success. Check deep links, helper lifetimes and single-instance behavior.
4. Test official sign-in to two disposable accounts with credential storage protection preserved. Demonstrate independent authentication, refresh, expiry, logout and restart; prove that logging out from one does not affect the other. Verify no fallback to the default home under failure.
5. Identify a supported, non-secret account-identity verification mechanism. Stop if authenticated target identity cannot be established reliably.
6. Define update compatibility, active-work warnings, user confirmation, graceful-quit timeout, cancellation, rollback and interrupted-switch recovery. Do not default to force termination.
7. Only after the proof, implement a production switching driver and authentication coordinator. Enable UI actions only for supported versions and verified identities. Store no credentials in CodexSwoop metadata.
8. Design opt-in existing-account adoption without moving or copying its credentials. If this cannot be safe, explain that the user must sign in again into a new independent environment; retain the original untouched.

## Prepare distribution

- Establish a private security-report channel.
- Validate Developer ID and hardened-runtime signing, notarization and stapling using authorized signing credentials.
- Use the local DMG script as the packaging foundation; validate authorized distribution signing/notarization and first launch on a clean machine without a Gatekeeper workaround.
- Add an explicitly authorized release workflow only after release gates pass. The current workflow does not upload artifacts or publish releases.

Do not begin these integration experiments without separate permission. Stage 2.0 is limited to static research and own fixtures; it does not authorize login, logout, launch, termination, updates or publishing.

## Stage 2.2 preparation completed locally

- Added explicit per-invocation Guarded Same-User Mode to the existing CLI; retained strict protected-UID preparation.
- Added owned-process environment/restart proof, interprocess contention checks, conservative pending-probe cleanup refusal, and additional path/write/corruption cases.
- Added [same-user runbook](SAME_USER_LAB.md) covering launch routes/forwarding, graceful quit, identity, design-only import, two-account acceptance, cleanup and stop criteria. No real Desktop launch/auth/lifecycle operation occurred; production switching stays disabled.
- Next gate: separately approved unauthenticated second-instance routing/root/ownership experiment in the current session. Then separately approved disposable A/B logins, test Keychain/callback writes, normal test-instance quits and logout B. Never assume two test accounts exist or use the primary as a test account.

## Future product work — recorded only, do not begin in stage 2.2

- **Localization:** English, Russian and O‘zbekcha (uz-Latn); initial system language with English fallback; explicit language selection in Settings. Use native Swift localization resources for menus, warnings, settings, errors and dialogs.
- **Compact Settings:** move the currently expanded Menu Bar settings into a small separate window or compact panel; keep the primary menu short and preserve profile actions.
- **Automated DMG presentation:** dark pixel-style CodexSwoop background, app icon, Applications shortcut, connecting arrow and English-only “Drag to Applications”; generate layout automatically during packaging. Do not rebuild/publish an installer as part of this task.
- **Public GitHub README:** logo, clear description, real test-profile screenshots in Light/Dark, a real account-switching demonstration and optional GIF only after switching is proven, Download for macOS, system/install requirements, Security/Privacy, open-source license and no-affiliation-with-OpenAI notice. Never fabricate a functioning-switch demo or publish secrets/personal account data.

## Stage 2.3 preflight prepared — official launch pending

- Revalidated installed bundle/signature/archive, static single-instance/shell startup, local Launch Services options, primary process metadata and an empty owned candidate environment. Own A/B/A diagnostic processes passed without launching Desktop.
- Added a guarded read-only process/descriptor observer and eight privacy/scope tests. Descriptor names are reduced to category counts; process argv/environment, user-data contents, auth APIs and Keychain remain outside observation.
- [DESKTOP_LAUNCH_PREFLIGHT.md](DESKTOP_LAUNCH_PREFLIGHT.md) records the exact one-launch proposal, observations/limitations, human UI checks, hard stop criteria and unresolved autonomous auth/Keychain risk. Stop for explicit approval before official launch; strict zero-change guarantees are not established.
- Pending: actual routing/effective-root experiment after confirmation. Real A/B logins, automatic quit/cleanup and production switching remain separately gated. Do not mark stage 2.3 runtime acceptance complete from preflight results.


## Stage 2.3 one approved startup completed — visual checkpoint passed

- Exactly one separately approved startup of the original empty A profile was performed. See [actual results](DESKTOP_LAUNCH_RESULT.md); do not reuse the historical preflight proposal or reset the consumed launch ticket.
- Positive use of both A roots and direct backend parentage support separate startup. Primary process identity persisted in three samples; complete auth/Keychain/IPC isolation remains unknown.
- The human confirmed that A shows sign-in and the primary is unchanged (operator-reported). The requested visual checkpoint passed; account/Keychain isolation remains unverified. Any future unexpected authorization, primary changes or ambiguity require NO-GO and no further actions.
- No next launch, B/login/logout, automatic quit or cleanup is authorized. Production switching remains disabled.


## Stage 2.4 preparation — historical approval gate

- Freshly identified current A and primary, retained original authenticated A directories, prepared instance-specific normal quit, actual-exit/helper checks and exact same-directory restart specification. See [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md).
- Safe research tests/lint and native helper compilation/read-only inspection passed; real graceful quit, restart and session persistence remain untested. Production stays disabled and local profiles remain unchanged.
- Await separate consent for one normal A quit plus one restart only after all exit/resource/primary gates pass. Cancel retains the current state. No retries, B, logout, credential/Keychain inspection, cleanup or next experiment are authorized.


## Stage 2.4 one approved persistence trial completed

- Exactly one normal A quit and one same-directory restart passed all agreed metadata gates. All 16 observed related PIDs exited before restart; primary PID <private-PID> retained identity. Restarted A <private-PID>/backend <private-PID> used original A roots.
- Human confirmed intended free test account persisted without browser login and primary authorization/projects/history stayed unchanged. See [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md). This is operator-reported identity, not a Keychain/refresh/logout/update isolation guarantee.
- Stop with both instances running. Authorization is consumed; no retry, B, logout, cleanup or new lifecycle action is permitted. Production remains disabled. Next proposal is a separately reviewed/approved second-test-account A → B → A experiment; resolve temporary-storage durability before any new persistent enrollment, without moving or copying A credentials.


## Stage 2.5 safe integration completed; real binding pending

- Added immutable typed environment associations and the versioned metadata-only sidecar with original-directory validation, atomic backups, explicit recovery, duplicate/overlap/orphan rejection and future-schema protection. Legacy profiles remain schema 1 and retain their UUIDs/names in fixture acceptance.
- Added the reviewed-build native adapter, shared tested ownership matcher and coordinator driver. The existing native warning handler is wired; production activity stays Unknown. Native lifecycle is compiled off and real identity remains unavailable.
- Added Connect Account reference form, directory check, status/error/temporary labels and confirmed metadata-only disconnect/recovery. No real reference was saved. Basic fixture GUI Cancel/link/check/disconnect acceptance passed using a unique QA bundle with pinned isolated storage. The initial accidental Debug opening and safe closure are documented in [ACCOUNT_BINDING.md](ACCOUNT_BINDING.md); real binding and full appearance/accessibility/error acceptance remain open.
- Passed 88 Python tests and 110 Swift executable checks, including 45 new binding/driver scenarios. Skipped two legacy force-termination checks. Built Debug/Release locally. Added four XCTest methods; full Xcode/XCTest, Intel/macOS 14 and native integration remain unavailable/unrun.
- Next: seek separate consent for reference-only binding of the existing primary and A to the two existing rows. No official lifecycle/auth operation is part of that permission. Implement a supported fresh identity verifier before proposing native enablement.
- Resolve A's temporary storage through a separately approved persistent environment and official reauthorization to the same free account; never copy/move its credentials or erase A. Then separately review actual two-account routing, consent, cancellation, normal quit/restart, refresh/logout/callbacks, recovery and update compatibility. Standard-primary lifecycle remains protected.
- The earlier stage-2.4 proposal to enroll a second test account is superseded by the user's two-existing-account scope. Do not start B, demand a third account, or reset consumed research tickets. Production switching, installation replacement, commit/push and publication remain disabled/unperformed.
- Deferred requirements remain: Settings language selection/persistence and full English/Russian/uz-Latn translation; separate compact Settings panel; automated English-only dark pixel DMG layout; truthful public README with real test UI screenshots and a switching GIF only after real acceptance.

## Stage 2.5.1 real reference binding completed

- After the approved ps-parser repair and successful read-only native preflight, linked the two existing profile UUIDs to the standard external environment and original temporary A. Own metadata was backed up first; legacy catalog/backup bytes, names and UUIDs retained.
- Real GUI linking, honest Verification required states, temporary caption, disabled switching and reload through one normal test-Swoop restart passed. 88 Python tests and 114 Swift scenarios passed. Full Xcode/native distribution gates remain open.
- Trial Release QA copy remains running for review. Installed Swoop was not replaced; manual update instructions await a separate user decision. See [ACCOUNT_BINDING_TRIAL.md](ACCOUNT_BINDING_TRIAL.md).
- Stop here. Fresh supported account identity, durable free-account enrollment and actual safety/lifecycle acceptance remain prerequisites. Production switching is compiled off; no further real switching/auth experiment, commit/push or publication is authorized by this completed binding trial.

## Authorized local installation update completed

- Verified current Release hash/signature, backed up installed app and all four own metadata files, normally closed only Swoop copies, atomically updated Applications and retained the original bundle.
- Updated installed menu accepted both original profiles/references, Verification required, temporary A caption, disabled Switch Account and directory-only checks without visible product errors. Metadata byte-identical; official primary/A main generations retained. No sudo/permission change, auth/Keychain action, real switch, commit/push or publication.
- Updated installed Swoop remains running, trial copy is closed. [LOCAL_UPDATE.md](LOCAL_UPDATE.md) records evidence and rollback limits. Stop; identity, durability and real switching acceptance gates remain open.

## Stage 2.6 current plan — supersedes historical pending gates above

- Completed safe implementation: six-state identity verifier with blocked native reader, informational manual check, pending persistent managed storage, atomic metadata recovery, activation/launch/restart strategy in the existing coordinator and typed failures. See [identity](ACCOUNT_IDENTITY.md), [persistent environments](PERSISTENT_ENVIRONMENTS.md) and [readiness](SWITCHING_READINESS.md).
- Synthetic acceptance: 156 Swift scenarios and 91 Python tests pass; two legacy forced-worker tests skipped. Debug/Release build locally. Three new XCTest methods are included but unrun without full Xcode.
- Real read-only installation/signature checks passed; a single process/window-mapping attempt stopped on ambiguous ownership and was not retried. No real activation, switching, auth query or permanent enrollment. Installed app is not updated by this stage.
- Existing primary/additional references and UUIDs stay in place. Primary remains protected from automatic lifecycle; original temporary A is retained. Only the two existing accounts are needed. All older third-account/OS-user requirements and consumed trial proposals are historical, not current instructions.
- Next separately scoped candidate: prepare empty permanent storage for the existing additional UUID, retaining its current link and A. Then review one official empty-profile launch and human official login to the same existing free account as distinct gates. Stable identity/routing, process/window acceptance, session persistence and atomic reference replacement remain required; no migration or logout occurs automatically.
- Complete native UI interaction/appearance/accessibility checks for new actions on pinned test storage. Real foreground and interruption/recovery acceptance remains blocked. Run full Xcode/XCTest, native builds, macOS 14/Intel and distribution acceptance separately.
- Baseline candidate audit/redaction is prepared. Perform final manual exact-file review before any separately authorized first local commit. No commit/push/publication now.

## Required future product backlog — recorded only

- **Dual Spark 02:** completed locally in Stage 3.1; original two-spark pixel geometry, coral/charcoal AppIcon and independent template Menu Bar mask. See [branding](BRANDING.md). Installed-app replacement and distribution remain separate.
- **Account usage:** safe models/provider/coordinator/memory cache/UI and synthetic acceptance completed in Stage 3.2. Live identity and owner-bound rate-limit transport remain NO-GO. See [ACCOUNT_USAGE.md](ACCOUNT_USAGE.md).
- **Localization:** English, Russian and O‘zbekcha (uz-Latn), persisted explicit language choice, all menus/warnings/errors; English fallback.
- **Compact Settings:** separate small native panel/window, retaining the compact main menu. No Settings redesign in stage 2.6.
- **DMG presentation:** automatically generated dark background, icon/arrow and English-only “Drag to Applications.” Signing/notarization and clean-machine acceptance remain separate; no new installer/release now.
- **Public README:** logo, real synthetic-data UI screenshots in Light/Dark, real switching GIF only after accepted E2E, Download for macOS only when a real release exists, installation/safety, MIT and no-affiliation disclaimer. Do not publish local account reports or pretend switching works.

## Historical Stage 2.9 — safe replacement and agreed account actions

Safe metadata replacement and restoration reuse ProfileStore and its existing lock/writer. See [the transaction, read-only preview and restoration contract](ENVIRONMENT_REPLACEMENT.md). Stage 2.8's human-confirmed persistent-session checkpoint permits this preparation only. Work's real association remains Temporary Research until a separately approved single transaction. A must be retained in place; production switching and native identity remain blocked.

The following product mechanics are agreed requirements for future implementation and supersede earlier single-action/default-restart proposals. They are backlog only in stage 2.9; no UI action is added now.

- **Open Separately:** if a positively identified instance of the selected account is already running, activate its confirmed window. Otherwise launch a separate instance in that account's associated environment. Keep every other account open. Ambiguous process/window/identity evidence blocks the action, with no speculative duplicate launch.
- **Close Others & Open:** warn that active tasks may be interrupted and require explicit confirmation. Normally quit only other uniquely identified instances, with fresh safety/activity/ownership checks and confirmed exit. If every required instance cannot be closed safely, stop and do not open the selected account as if the operation had succeeded. Never use mass kill, force termination or automatic escalation.
- Both actions must use the same existing AccountSwitchingCoordinator and shared association, supported-build, identity, ownership, activity, cancellation, deadline and recovery guards. Selection does not grant identity proof or consent. The current Standard External lifecycle prohibition remains in effect until a separately reviewed implementation explicitly supports the agreed Close Others behavior; do not silently ignore an unclosable instance and report success. No second switching manager or shortcut around the production gate is permitted.

## Stage 3.0 — dual account opening prepared

- Stage 2.9.1 already applied the one separately approved Work Managed reference replacement at revision 3. A is retained unbound; the two existing profile UUIDs/names and Primary remain unchanged. No repeated transaction in Stage 3.0.
- Added Open Separately and Close Others & Open to each account menu while retaining management actions. Both use the existing coordinator, store, driver, identity/activity policies and native system; no production mock adapter or runtime gate bypass.
- Prepared exact-window activation, guarded one-shot launch, full known/unknown inventory, instance-scoped warnings, Cancel-default confirmation, explicit primary consent, pre-action rechecks, normal addressed termination, bounded exit wait and partial/recovery outcomes without automatic rollback.
- Unknown unbound A blocks Close Others. No real native operation, account/limits API, permission prompt, environment mutation, installation update, Git mutation or publication occurred. Production and primary lifecycle remain compiled off.
- See [ACCOUNT_OPENING.md](ACCOUNT_OPENING.md) for limitations, validation and the minimum supported identity transport followed by a separately approved activation-only trial. Full Xcode/platform/native UI/AX/foreground and real interruption/recovery acceptance remain open.
- The six future product items above remain deferred: Dual Spark concept 02; Account Usage Monitoring with actual available 5-hour/weekly windows; EN/RU/UZ; compact Settings; presented DMG; GitHub README and Release. No branding, usage integration, localization, Settings redesign, installer or release work is included.

## Stage 3.1 — Dual Spark branding

Replaced the previous mark with approved Dual Spark 02 across the existing AppIcon/ICNS and Menu Bar assets, using the existing generator/build integration. Added SVG masters, small-size optical correction, decoded-asset checks and ignored preview exports. Source functionality and real profiles/associations are unchanged; no native Codex operation, installed-app update or publication is included.

Remaining product tasks: Account Usage Monitoring (available 5-hour/weekly windows), EN/RU/UZ localization, compact Settings window, presented DMG, and GitHub README/Release. These tasks remain deferred.

## Stage 3.2 — Account Usage Monitoring

Implemented sanitized per-context usage models, dynamic separate quota buckets, defensive parsing and sparse-update semantics, existing identity-verifier anchors, memory-only cache, manual refresh, deduplication, finite timeout, cancellation/late-response guards, freshness, bounded backoff and explicit lifecycle polling policy. The shipping provider is blocked; native account/usage transport and polling remain disabled. Compact profile Usage sections support all ten honest states, remaining bars, reset help and successful-update time; no fixture values appear in real profiles.

Synthetic executable and offscreen UI checks plus local Debug/Release/resource validation are documented in [ACCOUNT_USAGE.md](ACCOUNT_USAGE.md). Native account calls, Desktop lifecycle/activation, credentials, real profile metadata, installed Swoop, Git mutations and publication are outside this stage. Existing two profiles, revision 3 Work Managed association, Primary and retained unbound A are preserved; Dual Spark assets are unchanged.

Next smallest scope: establish the supported owner-bound Desktop transport and stable account-subject/usage-scope contract, then validate an adapter synthetically behind the closed gate. Without those proofs, live read remains NO-GO. A future single bounded live identity/usage read needs separate explicit permission after implementation review. Preserve EN/RU/UZ localization, compact Settings, styled DMG, public README/Release, live identity validation and safe switching E2E as open backlog.

## Stage 5.0 — First-run Onboarding & Accessibility

Implemented Welcome for healthy empty active storage, retained-account discovery, early Codex compatibility guidance, read-only permission status, truthful SMAppService status, friendly recovery summaries, three-language strings, selected-card semantics, keyboard focus and native account menus. The existing two-card form, manager/store/coordinator architecture and security gates remain in use.

Validation and remaining manual keyboard/VoiceOver/login/platform checkpoints are tracked in [ONBOARDING_ACCESSIBILITY.md](ONBOARDING_ACCESSIBILITY.md). This stage remains uncommitted. Do not equate offscreen AX/render checks, fixture state or Universal compilation with real account identity, VoiceOver speech, Login Items startup or macOS 14/Intel runtime acceptance.

Accepted automatic/local checkpoint (2026-10-13): 43 XCTest via SwiftPM/native, 492 CoreChecks, 95 Python tests, native Debug/Release/Archive, SwiftPM Universal Release, SDK/resource/signature checks, 192 setup renders/12 AX checks/three localized Escape modals, 132 Usage renders, disposable anchor checks and working-copy/current-index security scans passed. Live fixture checks covered welcome/list/retained/missing/unverified/denied/corrupt/interrupted/cancel/restart/language states. Implementation remains uncommitted; full spoken VoiceOver, real Login Items registration and user-controlled logout/login, system visual/display matrix, complete recovery keyboard acceptance, macOS 14/Intel runtime and distribution signing/notarization remain open. No real account or official Desktop lifecycle acceptance is claimed.

- **Live installation blocker, 2026-10-13:** authorized Stage 5.0 installation preparation found unresolved opening recovery in the running installed Swoop. The context is currently in memory and not restored at startup. Verified app/allowlisted metadata/preferences backups exist; installation stopped before quit/swap, with all bytes and process generations unchanged. Safely resolve the live result or preserve/reconstruct recovery across restart before retrying. See [the preparation report](ONBOARDING_ACCESSIBILITY.md#manual-acceptance-installation-preparation--blocked-before-shutdown-2026-10-13). Do not clear it by restarting or equate Codex discovery with compatibility approval.


## Stage 5.1 — durable opening recovery

Local implementation and independent-audit fixes are complete, preserving Stage 5.0.
Required automatic checks passed: final CoreChecks 532, SwiftPM/native XCTest 55,
Python 95, Universal native Debug/Release/Archive and SwiftPM Release, localization,
local signatures, 204 setup renders / 12 AX checks, 132 Usage renders and zero
security-scan findings. Operational and distribution gates remain separate.
Journal/watermark persistence, atomic intent snapshot validation, exact build/generation
binding, startup review and read-only reconciliation are documented in
[Durable Opening Recovery](DURABLE_OPENING_RECOVERY.md). See the
[Stage 5.1 handoff](STAGE_51_REPORT.md) for final evidence and operational limits.
The installed older app's volatile recovery remains unresolved by this development
stage. No installation, live bootstrap, commit, push or publication is authorized.

## AS-001 — AgentSwoop

Implemented: product rename (app, bundle identifier, Xcode project, scripts, docs), versioned and
idempotent migration from CodexSwoop with metadata backup and rollback, provider architecture
(`AgentSwoopCore`: provider model and registry, profile registry, process inspector, launch
service, migration, redaction), Codex provider with an always-available Open path, Claude Desktop
provider (Experimental isolation) and Claude Code CLI provider (`CLAUDE_CONFIG_DIR`), menu
sections per application, Settings › Applications and Migration, 50 new XCTest.
Results and open items: [AS-001 report](AS-001_REPORT.md).

Open:

- Manual two-account sign-in acceptance for Claude Desktop and Claude Code (procedure in
  [CLAUDE_ISOLATION.md](CLAUDE_ISOLATION.md)).
- New overview screenshots for the README (current files show the CodexSwoop UI and are pinned by
  the baseline audit).
- Further providers (Cursor, Windsurf, Antigravity) following [PROVIDERS.md](PROVIDERS.md).

## AS-002 — Runtime reliability and Claude multi-account readiness (2.1.0 build 6)

Implemented: non-blocking Codex compatibility check, update-tolerant ownership, Claude Desktop
launch diagnostics and cross-profile guarantees, separate embedded Claude Code capability,
per-profile sign-in guide (EN/RU/UZ), account notes, Claude Code launcher hardening, Show Running
Session, shell configuration audit, legacy CodexSwoop notice with confirmed quit, duplicate
AgentSwoop prevention, 33 new XCTest. Results: [AS-002 report](AS-002_REPORT.md).

Open:

- Owner's manual acceptance (checklist in the AS-002 report), in particular the second Claude
  Desktop account and its embedded Claude Code.
- New README screenshots.

## AS-003 — Version-independent application management (2.1.1 build 7)

Implemented: removed every version-based restriction (Codex compatibility notice and Close Others
refusal, reviewed-build constants, build-fingerprint comparisons in the opening journal, CLI
version check in the dormant usage transport, "unverified version" onboarding state); documented
and test-enforced the provider invariant. Results: [AS-003 report](AS-003_REPORT.md).
- Further providers (Cursor, Windsurf, Antigravity) following [PROVIDERS.md](PROVIDERS.md).