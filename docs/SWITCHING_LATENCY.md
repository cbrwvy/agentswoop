# Switching latency and pre-dispatch failures

The later [opening reconciliation correction](OPENING_RECONCILIATION.md) also handles submitted requests with failed postflight checks. This document records the earlier performance/pre-dispatch change.

The user reported slow switching and a failed Close Others & Open from a running second profile to a completely closed first profile: the second instance stayed open. The installed diagnostic reported `processChanged`. This establishes a rejected operation, but does not identify the particular live process change. The agent did not repeat a real Codex lifecycle operation.

## Changes

`NativeDesktopSystem` previously repeated the complete deep signature and pinned archive hash validation at each planning and dispatch checkpoint. It now retains an in-memory successful proof for one exact application bundle generation. Every use still enumerates and compares the complete bundle metadata: device/inode, size, mode, owner/group, nanosecond modification/change times and symlink destinations. A change invalidates the proof and requires full validation; enumeration errors, unsupported entries and links outside the bundle fail closed. No on-disk cache or account data is used. ProfileManager warms this read-only proof in the background. Live signatures, roots, native launchDate, process ownership and consent checks are unchanged.

The coordinator previously marked an effect as possible before calling a driver whose final preflight could reject the request before macOS received anything. A thread-safe operation ledger now records submission immediately before native activate, terminate or launcher run, after receiver checks. A known no-dispatch failure with no confirmed closures revokes the old scope and permits a new manual choice without a recovery latch. An actual submission, unknown disposition or completed closure retains recovery. No automatic retry, fallback or rollback was added.

## Evidence

Two separate read-only LaunchServices probe runs used the same installed official Codex build and catalogs. They did not authorize an operation or call launch, activate or terminate. Both close plans and their rechecks passed. These are individual local measurements, not end-to-end switching benchmarks:

| Stage | Before | After |
| --- | ---: | ---: |
| First full application validation | 2.31 s | 2.34 s |
| Repeated application validation | 2.01 s | 0.10 s |
| Close plan, profile 0 | 2.97 s | 0.79 s |
| Close recheck, profile 0 | 3.19 s | 0.85 s |
| Close plan, profile 1 | 2.62 s | 0.91 s |
| Close recheck, profile 1 | 2.75 s | 0.83 s |

Private reports: `build/research/switching-latency/baseline.json` and `optimized.json`. Only sanitized timings, environment kinds and equality/count summaries are retained. Process/root routing does not establish account identity.

`build/switching-validation-final.log`: 477 executable Swift checks, 91 Python checks, main-thread startup/lint/localization and Debug/Release bundles passed. Tests cover cache invalidation on contents with restored mtime, atomic replacement, permissions, additions/deletions and link changes; no-dispatch activation/launch/quit failures followed by fresh manual choices; uncertain submitted activation; partial closure; and closing Work before launching absent Standard External. Lifecycle effects are fixtures. XCTest/native Xcode builds remain unavailable; safe process mode skips two legacy worker-crash checks.

`build/switching-ui.log`: 120 offscreen renders passed. No real account, authentication or lifecycle operation was performed. The exact user-reported reverse scenario still needs a fresh manual trial in the installed build. Production keeps background validation and exceptional recovery for uncertain effects; it must not block a subsequent manual choice merely because preflight rejected an unsent command.

## Installed result

Release replaced only `/Applications/CodexSwoop.app` using a verified backup and atomic swap. Evidence is under `build/research/switching-latency-update/`. Post-launch verification confirmed the exact source bundle/signature, unchanged Swoop metadata, two active profiles and associations, and unchanged official Codex native PID/launchDate generations. Native GUI inspection found no warning and both opening commands enabled in each profile menu; the menus were cancelled without selecting either command. The official application was neither launched nor closed. No commit, push or publication was performed.
