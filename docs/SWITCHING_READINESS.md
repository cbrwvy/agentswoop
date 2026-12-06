Current implementation and manual handoff: [Complete Account Opening](COMPLETE_ACCOUNT_OPENING.md). The stage-specific restrictions and trial instructions below are historical.

# Switching readiness

Stage 3.3 update: [Environment-scoped Open Separately](ENVIRONMENT_SCOPED_OPENING.md) is the current source for limited activation. It separates environment/process/window ownership from manual and technical account identity. Native execution remains gated. The account-scoped behavior and historical identity-dependent trial below remain separate and do not govern the new activation-only path.

Current source of truth: [Stage 3.0 dual account opening](ACCOUNT_OPENING.md). Both actions are implemented through the existing coordinator and covered by synthetic scenarios. **CONDITIONAL GO for prepared code; NO-GO for real native operations.** Production lifecycle and primary lifecycle gates remain false; native identity remains unavailable. No native operation or installed-app update occurred in Stage 3.0.

Stage 2.9.1 separately completed one Work reference replacement from Temporary Research to Managed at revision 3. Primary and its reference were retained; A remains unbound and preserved. Stage 3.0 leaves these live catalogs unchanged. [Replacement contract](ENVIRONMENT_REPLACEMENT.md) and private evidence distinguish that completed metadata operation from pending identity/window/lifecycle acceptance.

The remaining sections record Stage 2.6 evidence and proposals. They are historical, including statements that Work is still temporary or that replacement is pending. Current first-trial prerequisites and activation-only scope are in ACCOUNT_OPENING.md; historical plans grant no new permission.

## Historical stage 2.6 evidence

Verdict: **CONDITIONAL GO for further separately scoped preparation; NO-GO for a real account-switch round trip today.** Production lifecycle remains compiled off, account identity is unavailable and temporary A is retained. No installed-app replacement occurred.

## Implemented and exercised safely

- Six-state account identity policy with independent expected anchors, scoped routing/generation checks, cancellation and controlled errors. Native reader has no I/O. Manual confirmation is informational only.
- Persistent empty managed environment preparation, private UUID roots, pending registry, atomic backups and explicit metadata recovery through ProfileStore. Existing profile/reference schemas remain unchanged.
- One AccountSwitchingCoordinator, now selecting activation, launch or restart. Activation uses a separate strict activation-only system interface; it never calls lifecycle methods, the activity checker or interruption confirmation. Preparation and post-action identity checks still apply. Failure never falls back to restarting.
- DesktopSwitchingDriver revalidates retained references, roots, reviewed build, unique process/native generation and fresh account proof. Typed EnvironmentError detail survives through SwitchingError.environment and the UI. Unavailable/mismatch/auth-required/changed-process failures do not become Active.
- Prepared native activation implementation uses current process/root observation, native executable/bundle/launchDate and CoreGraphics owner PID/layer/opaque window numbers; no title, AX text or image is accessed. It rechecks windows and generation before address-specific NSRunningApplication.activate, then checks process continuity and isActive. All native activation/window-query entry points independently reject while the compiled lifecycle gate is false. It is code preparation, not real activation acceptance.
- Existing normal quit/ten-second wait/one-shot launch machinery remains gated. It cannot quit or launch a Standard External primary. A running Standard External reference can take only the verified activation branch. Absent standard target, temporary lifecycle target, ambiguity or missing window evidence stop without fallback.
- UI adds an explicit manual observation note and empty managed preparation for unbound records. Recheck Environment remains directory-only. No fake Verify Account/Open Account action or production mock success exists.

## Real observations this stage

The official installation still matches 26.1007.21159 / 20052 and the reviewed signature/archive. Fresh fixed-field process metadata found two official mains and one installed Swoop. Existing own catalog/reference bytes matched the initial private snapshot; only specified directory identities were inspected, never Codex contents.

One read-only window-mapping research attempt stopped on `EnvironmentError.ambiguousInstance` from native ownership observation. It yielded no usable window result and was not retried. This demonstrates a conservative failure under current runtime observation conditions, not a window-isolation proof. The precise source of ambiguity was not diagnosed by expanding data collection. No activation/quit/launch/account request was performed. The diagnostic main originally propagated the controlled error through Swift's top-level handler; no official process was its target.

Historical human session-persistence reports remain operator evidence only. No current account contents, history, activity or credentials were inspected to claim that they stayed unchanged.

## Strategy choice

| Strategy | MVP policy | Remaining real gate |
| --- | --- | --- |
| Activate existing instance | Preferred: retains tasks and protects the primary from lifecycle changes; multiple windows of the same confirmed process can be brought forward together | Supported stable identity, stable unique roots/native/window ownership, actual foreground behavior across Spaces/minimized windows and identical bundle IDs |
| Launch missing additional target | Managed environment only, explicit operation; no implicit primary launch or fallback | Permanent enrollment, startup/auth recovery and routing acceptance, identity, shared-store behavior |
| Restart additional instance | Explicit fallback operation only, not the default way to change foreground account | All launch gates plus Busy/Unknown consent, fresh pre-quit checks, actual related-process exit, timeout/cancellation/recovery acceptance |

CoreGraphics owner PID alone is insufficient; NSRunningApplication's shared bundle identifier alone is insufficient. The adapter correlates them with fresh native generation and both-root ownership. Desktop windows disappearing, moving Spaces, becoming hidden or process churn may cause conservative rejection. Activation dispatch success is not proof of foreground or identity. Foreground changes themselves cannot be transactionally rolled back; post-dispatch failure reports recoveryRequired and retains all data. No claim of an atomic process/window/auth/activity snapshot is made.

Restart/launch retains existing Idle/Busy/Unknown policy and native Cancel/Switch Anyway warnings, including after confirmation and preparation, changed activity and pending approval/background operations. Cloud and local risk counts remain separate. Native activity is always Unknown without a confirmed complete bridge; process presence is never task evidence. Only the strictly non-interrupting activation branch bypasses interruption consent.

## Permission and readiness gates

1. Stable non-secret identity semantics and a supported Desktop-scoped transport are unestablished. No query to an existing or newly spawned App Server is approved or performed. refreshToken:false cannot guarantee no autonomous auth recovery.
2. Real native process/window matching was not accepted; the read-only attempt stopped on ambiguity. No real activation is accepted.
3. Additional account remains in temporary research storage. Only synthetic permanent directories were created. Actual persistent enrollment and an atomic accepted-reference replacement still need separate approvals/implementation acceptance.
4. Keychain, callback, refresh/logout and update independence are not established. No logout test is proposed as part of a first foreground-switch test.
5. Full Xcode/XCTest, Intel/macOS 14, new UI appearance/accessibility coverage and real safety/recovery acceptance remain open. Synthetic success cannot close them.

## Exact future first E2E — DO NOT RUN

Prerequisites: reviewed supported build/signature, unique stable directory/process/native/window ownership, both real identities independently confirmed through an approved supported bridge, additional account in accepted permanent storage, metadata backups, gates reviewed in a purpose-scoped trial build, no concurrent enrollment, user present. An unknown prerequisite stops the trial; never remove the production gate to make it pass.

1. Record only approved root/native/window/identity evidence and own metadata hashes; leave both accounts running and primary auth/history in place. Ask the human for private pass/fail confirmation of initial visible states.
2. User selects the additional profile in the reviewed trial. Validate associations/build/identity and choose activation-only. No termination, launch, sign-in, forced refresh or retry is allowed in this first foreground test.
3. Revalidate native generation/windows/identity immediately before address-specific activation. If anything changed, cancel. After one action, verify target foreground and fresh identity; ask the human to confirm correct account. No transcript/email capture.
4. Stop at that checkpoint. Only with a separately agreed return operation, select primary and perform the same activation-only checks once. Verify retained additional process and primary account/projects/history through private human pass/fail observation.
5. Retain all environments. No failure recovery launch, logout, credential copy, Keychain edits or cleanup. Restart-based acceptance is a later independently scoped test with mandatory conservative activity warning.

Current next minimal proposal: prepare only an empty permanent candidate for the existing additional-profile UUID, without replacing its reference, launching, authenticating or touching A. This is a real user-storage operation and is not performed in stage 2.6. A later empty-candidate launch requires separate approval, and official reauthentication is another gate. Only the two existing accounts are needed.

## Git baseline and privacy

Run `python3 scripts/audit-baseline.py --json` to obtain the exact current candidate list; the local audited manifest is ignored under build/research/stage26. Intended allowlist: .gitignore, LICENSE, Package.swift, README.md, .github/, CodexSwoop.xcodeproj/ (shared project/scheme only), Resources/ (original asset/source exports), Sources/, Tests/ (synthetic fixtures), scripts/, docs/ (redacted technical documents only).

Excluded: build/.build/DerivedData, app/DMG/ZIP products and local backups, private research/extracted vendor code/source, real runtime profiles/associations/managed registry and damaged copies, credentials/cookies/token files, secrets/signing keys, .env, Python bytecode and private reports. Existing report identifiers were redacted after retaining private originals in ignored build/research/stage26/private-docs-before. No Git index/commit/remote mutation occurred.

The candidate-only heuristic scanner reports rule/path without matched values and verifies ignore rules; tests cover generated key detection, ignored runtime files and symlink refusal. It is not a comprehensive secret detector or approval to publish. Final manual review of exact candidate bytes/history, license/third-party attribution and privacy remains required. Recommended first local commit title: `feat: add guarded account environments and switching readiness`. No commit, push or release is authorized here.
