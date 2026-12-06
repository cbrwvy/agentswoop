Current implementation and manual handoff: [Complete Account Opening](COMPLETE_ACCOUNT_OPENING.md). The stage-specific restrictions and trial instructions below are historical.

# Stage 3.0 — dual account opening modes

Stage 3.3 update: [Environment-scoped Open Separately](ENVIRONMENT_SCOPED_OPENING.md) is the current source for limited activation. It separates environment/process/window ownership from manual and technical account identity. Native execution remains gated. The account-scoped behavior and historical identity-dependent trial below remain separate and do not govern the new activation-only path.

Status: prepared implementation with synthetic acceptance; **CONDITIONAL GO for preparation, NO-GO for native account operations**. Both production lifecycle gates remain compiled false. No official Codex launch, quit, activation, authentication, account/limits request or installed Swoop update was performed in this stage.

Stage 2.9.1 previously applied the separately authorized Work reference replacement once: Temporary Research → Managed, revision 2 → 3. Primary remains Standard External; original unbound research A is retained. Stage 3.0 reads existing Swoop metadata for continuity only and does not change it. Exact local identifiers/evidence remain in ignored build/research.

## Menu and shared coordinator

Each account row opens a native SwiftUI menu:

- **Open Separately** — Open this account without closing others.
- **Close Others & Open** — Close other Codex instances and open this account.

The adjacent management menu retains rename, connect/disconnect, directory checks, manual observation and removal protection. Semantic colors support system appearance; controls have accessibility labels/hints and busy/disabled reasons. No persisted PID or profile name establishes Running. The current linked profiles remain Verification required; manual confirmation remains informational.

Both actions call the existing AccountSwitchingCoordinator and DesktopSwitchingDriver, sharing the busy guard, ProfileStore, EnvironmentValidator, native system, identity verifier and activity policy. Runtime plans retain exact profile/reference catalogs, target generation/window evidence and affected instances. They are never persisted. Legacy switching stays compatible; no new process manager or alternate authorization path exists.

## Open Separately

1. Check the exact profile, association, canonical/private directory identities, pinned installation and unique process ownership.
2. For a running target, require fresh technical identity and owned window evidence. Revalidate before addressing that window; verify environment/process continuity and identity afterwards. Repeat selection revalidates the existing instance.
3. For an absent target, require an explicit supported launch-readiness proof before launch. The default verifier refuses this proof. Use the existing paired-home launch specification once, then observe the actual new generation/roots and verify identity before reporting Launched.
4. Ambiguous or unavailable windows, permission denial, stale generation or failed identity stop the operation. There is no launch fallback for an existing instance and no other-instance quit or activity query.

Managed launch is prepared. Standard External launch additionally requires its independent compiled adapter gate; no primary launch is possible in the shipped configuration. Temporary research is not a launch target for these product actions.

## Close Others & Open

The target is preflighted first, including launch readiness when absent and confirmed window readiness when present. Full inventory compares native running applications and fixed-field process snapshots, maps known references and accounts for other official copies sharing the bundle identifier. Unknown mains, unbound A, overlapping ownership, ambiguous roots or changed generations block the whole operation. Unknown is never silently ignored or terminated.

All identified others receive fresh technical identity checks and instance-scoped Idle/Busy/Unknown activity checks. An adapter without scoped support returns Unknown, even if its global result would be Idle. Native activity currently always returns Unknown. Incomplete coverage, pending approvals, background work and local/cloud risk retain the existing safety warning.

A native warning lists the affected count, account names, current PIDs, activity, unknown count and target to keep open. Cancel is the default and Escape action. Confirmation is required even for Idle or zero affected instances. Standard External also requires an explicit unchecked primary-consent checkbox and an independently approved primary adapter. That adapter must be available before any other quit is attempted. Neither checkbox nor selecting a profile unlocks a compiled gate or authorizes a real trial.

After confirmation and immediately before each action, recheck catalogs, roots, installation, exact remaining inventory, target window, technical identity and scoped activity. Changed activity requires renewed confirmation and a stable recheck; the consent loop is bounded. Request only address-specific normal termination, then wait at most ten seconds for the captured process group and root ownership to disappear. Stop on refusal, timeout, replacement or inspection failure. No mass signal, force quit or fallback is present.

When the target already exists, keep it running and activate its confirmed window after all others exit. When absent, launch it last after readiness and confirmed exits. This ordering preflights failures before interruption but cannot guarantee an open Codex if launch fails after successful quits. Multi-instance closing is not atomic. Starting the target first was not adopted because it would itself be an extra external effect on a failed close. Any future alternative ordering needs explicit review and acceptance.

## Process and specific window identity

Existing ownership resolution correlates fixed ps PID/UID/start/executable fields, stable parent-child groups, in-memory descriptor counts for both environment roots, absence of unexpected default-root use, and NSRunningApplication executable/bundle/launchDate. The native adapter additionally checks the live main's signature requirement and code identity against the reviewed installation. Paths and Free/Plus labels are not account proof.

Prepared window addressing uses [AXIsProcessTrusted](https://developer.apple.com/documentation/applicationservices/1460720-axisprocesstrusted) without a permission prompt and [AXUIElementCreateApplication](https://developer.apple.com/documentation/applicationservices/1459374-axuielementcreateapplication) for the confirmed PID. It validates AX window role/PID, retains a concrete AX handle and runtime token, and chooses the app's focused window only if present in its validated window list, otherwise its sole owned candidate. Multiple candidates without trustworthy focus fail closed. Calls have a one-second AX messaging timeout.

CoreGraphics contributes opaque owner-PID/layer/window-number continuity, not a claimed public CG-number-to-AX mapping. The selected AX handle is the addressable window identity. Rechecks require the same generation, native launchDate, AX handle/token and CG window set. Activation raises that retained window, requests activation on its exact NSRunningApplication, sets that AX focused window and verifies the same focused handle plus active/native continuity. It never activates all windows by a shared bundle identifier.

No window titles, conversation/project names, coordinates, text attributes or screenshots are read. These native APIs are prepared code only: actual permission behavior, Electron AX support, multiple windows, Spaces, minimized windows, foreground timing and same-bundle isolation have not been accepted. AX/CG queries and every native action remain independently gated.

## Outcomes and recovery

Typed errors cover unlinked/unverified targets, existing-instance/window/ambiguity/permission failures, changed process, launch failure, timeout, busy/unknown activity, cancellation, partial completion and recovery required. Results are Activated Existing or Launched only after post-action checks. The coordinator retains the precise cause separately from partial/recovery disposition and the list of confirmed closed profiles.

External effects are consumed before dispatch. After a possibly delivered action, the coordinator blocks another operation until manual review; it never retries, restores processes or launches a recovery account automatically. Cancellation before effects permits a later fresh selection. No environment/profile/selection metadata or credentials are written by either action.

## Minimum supported identity and first trial — DO NOT RUN

The existing AccountIdentityVerifier must receive a supported Desktop-scoped response independently matched to an expected stable non-secret account key, exact association and current generation. Its bounded fresh proof must reject signed-out/mismatch/unavailable/changed-generation responses. A separately launched App Server, profile name, subscription label, visual observation or paired path is insufficient. Current native reader has no transport and no I/O. Absent-target readiness additionally needs a supported account/environment attestation without speculative startup or credential inspection; its default implementation refuses.

Next minimal preparation is to establish and review that supported identity transport, with separate explicit permission for any real identity request. Do not call account/read or rateLimits/read under Stage 3.0. Do not flip gates merely to enable the menu.

Only after supported identity and native ownership prerequisites are satisfied, propose one explicitly authorized **activation-only Open Separately** for the already running Managed account in a reviewed isolated trial build. Refresh read-only metadata/root/build/process/native/window/identity evidence; any uncertainty stops. Keep Primary and A running. Perform exactly one addressed activation, check actual foreground/generation/identity and obtain private human pass/fail confirmation. Stop without return activation, launch, termination, auth or automatic recovery. Close Others, primary lifecycle and a missing-target launch each need separate later permission and acceptance.

## Validation and remaining gates

Synthetic scenarios cover both branches, repetition, wrong/missing identity, permissions/windows/PID changes, scoped Unknown/Busy, cancellation, ambiguity/unbound A, normal quit failure/timeout, partial multi-quit, post-close launch failure, changing activity, concurrent metadata, primary consent/gates, shared busy guard and exact revision-3/profile/data continuity. Tests never create official processes or invoke native window/account APIs.

Debug/Release app bundles are built locally without installation or launch. Full Xcode/XCTest/native project build, real macOS 14/Intel, native menu subtitles and Light/Dark/keyboard/VoiceOver acceptance, AX permissions/foreground behavior and real lifecycle/auth/activity isolation remain untested. Synthetic success is not real E2E acceptance. Existing live catalog fingerprints are compared before/after; Codex directory contents are neither read nor used to claim account-content continuity.

Deferred product work remains in [TASKS.md](TASKS.md): Dual Spark 02, account usage, EN/RU/UZ, compact Settings, DMG presentation and truthful GitHub README/Release. None is implemented by this stage.
