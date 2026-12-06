# Stage 2.4 — profile A session persistence

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Date: 2026-10-11. Status: **ONE APPROVED A NORMAL QUIT/RESTART COMPLETED; HUMAN VISUAL CHECK PASSED.** Verdict: **CONDITIONAL GO to propose a separately authorized A → B → A experiment; production remains NO-GO and disabled.** No further experiment is authorized.

## Conditions and evidence

This extends the actual [stage-2.3 startup](DESKTOP_LAUNCH_RESULT.md), not its historical empty-profile proposal. The human subsequently reported independently completing official browser sign-in to a separate free test account in A, and visually confirming distinct accounts in A and the existing paid primary. These are **operator-reported observations**, not machine-verified identity. The agent did not participate in login or inspect credentials. Existing CodexSwoop records remain unchanged and Not connected.

Initial permission covered preparation only. The human subsequently explicitly approved exactly one targeted normal A quit, at most ten seconds of exit waiting and one same-directory restart only after all gates passed. That permission is now consumed. The exact prepared sequence is retained below as an audit record; it grants no retry. No B, login/logout/OAuth/account/read, private App Server request, Keychain inspection/mutation, credential copy, primary quit, retry, cleanup, update or publication is included.

Preparation baseline, freshly checked at that time rather than inferred from historical PIDs (actual authorized-trial observations follow below):

| Item | Observed now | Limit |
| --- | --- | --- |
| Installed app | `/Applications/ChatGPT.app`, `com.openai.codex`, 26.1007.21159 / 20052 | Reviewed build only |
| Signature/archive | Deep/strict OpenAI team 2DC432GLL2 requirement passed; archive SHA256 matches stage 2.3 | Disk code identity, not complete runtime attestation |
| Primary | PID <private-PID>, UID <example-UID>, started <private-start-time> | Same process identity; UI/auth contents not inspected |
| A Desktop | PID <private-PID>, UID <example-UID>, started <private-start-time> | Fresh ps and native application metadata agree |
| A backend | PID <private-PID>, UID <example-UID>, direct parent <private-PID>, started <example-time> | Positive parentage and A-root use |
| A main descriptors | 4 A backend and 205 A Electron name records; zero known default-root records | Partial point-in-time lsof sample, not distinct files or exclusive access tracing |
| A backend descriptors | 21 A backend records; zero known default-root records | Same partial-observation limit |
| Scope attribution | 15 observed in-bundle processes in A's parentage closure; no A use outside it or B use in sample | External, detached, shared or reparented work remains unverified |
| Sampling continuity | Observed PID/UID/start/role identity stable around descriptor sample | Does not exclude events outside the sample |
| Native application handles | Both exact executable/bundle paths, distinct PID and launchDate, finished launching, not terminated | Native object identity must be checked again immediately before a request |
| Guarded resources | Original marker hash, UUIDs, ownership/private modes and original A paths verified; no pending probe | No app-created file contents were inspected |

The prepared environment is still present under `/private/tmp/codexswoop-lab-<private-UUID>`. A UUID is `<private-UUID>`; its fixed subdirectories are `codex-home` and `electron-user-data`. Nothing was recreated, emptied, moved or reset. Directory device/inode/UID/mode metadata was captured for new pre/post-operation comparisons. There is no historical inode baseline from before stage 2.3 and no credential/content-integrity claim. Expected content changes caused by the human's login are not interpreted as profile replacement.

Ignored own evidence is in `build/research/stage24/`: `preflight-runtime.json`, `persistence-plan.json`, `quit-request-template.json`, source-only baseline, compiled helper, checks and source references. Reports contain controlled IDs/paths and metadata only. Raw descriptor names, process argv/environment, app logs, window titles/screenshots, history, auth files/cookies and Keychain values are not collected. Do not stage or publish runtime evidence.

## Reviewed normal-quit sequence — executed once after approval

[Apple NSRunningApplication.terminate](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate()) requests normal termination of its receiver. A successfully delivered request does not establish exit; the terminated property must be observed. Sandboxed callers can be refused. The current AppKit SDK header also explicitly warns against PID-only identity comparison and documents object equality and optional launchDate. The reviewed helper is a research CLI, not a production adapter.

1. After explicit approval, revalidate the same installation/signature/archive, marker/UUID/path ownership and directory identity. Collect a new bracketed metadata sample and require the exact prepared primary/A generations, positive A root use, direct backend ownership and no mixing. A changed generation, unavailable evidence, ambiguous target or unexpected extra Desktop means stop; do not retarget by name or bundle ID.
2. Activity remains **Unknown**. The human must review A for unfinished turns, approval/input waits and background work and explicitly accept possible interruption. Process presence and an empty-looking UI do not establish Idle. Consent may be cancelled before dispatch; after a normal quit request has been sent, cancellation cannot retract it and must prevent further launch actions.
3. Create a fresh private one-operation authorization file only after that approval and renewed checks. The existing template has `authorized=false`; `quit-authorization.json` does not exist during preparation. Keep the stage-2.3 consumed ticket intact. No standing permission is stored in profile metadata.
4. Invoke the compiled `scripts/targeted-desktop-quit.swift` helper's `request-approved-normal-quit` mode once. It selects **one NSRunningApplication by PID plus exact native launchDate, executable and bundle paths**, verifies both primary and target handles and their inequality, creates an exclusive consumed marker before dispatch, rechecks object equality, then calls `target.terminate()` once. No bundle-wide AppleScript, signal, force-quit method, process-name matching or group operation exists in the helper.
5. Let the main run loop advance while observing the captured target's isTerminated and primary object continuity, with a ten-second deadline. Refusal, timeout, primary change or cancellation ends the experiment; no escalation, second request, recovery of primary auth or overlapping launch. An app may display its own unsaved-work/quit prompt; do not automatically answer it.
6. After confirmed native exit, take fresh stable process/descriptor metadata. Require the primary generation intact, all previously observed A-lineage PIDs absent, no new Desktop and no remaining observed A-root use. An orphan or ambiguous helper blocks restart; do not kill it. Revalidate directory identities and installation again. A native quit return, disappearance of a window or absence of a PID alone is insufficient.

This precisely scopes the **recipient**, not every possible effect of official application internals. Same-user shared services and autonomous behavior could still affect another instance. Stop immediately on any sign of primary/account change; do not automatically restore it. If process/native/resource identity cannot be established at execution time, withdraw the automatic proposal and ask the human to quit the visibly identified test instance normally. Manual window closure alone is insufficient: actual exit still requires verification before restart.

During preparation the helper was compiled and exercised only in inspect mode. After separate approval its normal-quit mode was invoked exactly once: normal request delivery, native target termination and primary continuity were confirmed. The full observation took approximately **2.13 seconds**, within the ten-second deadline. The preceding fixture results are not substituted for this actual lifecycle evidence.

## Reviewed restart sequence — executed once after all exit gates passed

Only after the exit gate passes, submit **one** request with the unchanged structured argv saved in `persistence-plan.json`. It exactly matches stage 2.3: `/usr/bin/open -n -g`, the same physical signed bundle, explicit CODEX_HOME and CODEX_ELECTRON_USER_DATA_PATH pointing to the existing A UUID, PATH/LANG overrides and matching `--user-data-dir`. Use the owned run as launcher cwd and disconnect app input/output. Preserve its authenticated data; do not call the synthetic mutation/probe/cleanup CLI on these populated roots.

Use a new exclusive one-shot restart ticket; never reset the stage-2.3 ticket. Bound launcher completion to ten seconds without timeout signals. Nonzero exit/timeout means stop with no retry or alternate route. Missing/replaced/symlinked/foreign/insecure directories, a changed marker/build, another A already running or unresolved helpers mean stop **before** launch. Do not create a new UUID, repair paths, fall back to default locations, relocate credentials or initiate another login.

After dispatch, collect bounded bracketed metadata samples and correlate the new Desktop/backend generations by parentage and positive use of both A roots. Recheck primary continuity and all mixing criteria. A PID/window or open's success code cannot establish identity or persistence. Preserve every directory and leave the restarted A running; no additional automatic termination is included.

Temporary storage can be removed by macOS independently. This test does not authorize relocation to persistent storage. Missing resources are a failed gate, never a reason to re-enroll automatically.

## Actual trial result and human visual check

The pre-restart user report was: **A is signed into a separate test account; primary remains its existing account**. The previous unauthenticated startup checkpoint remains historical.

After the one authorized restart, the human explicitly confirmed: **A retained the intended free test account without a new browser login; primary authorization, projects and history were unchanged**. This closes the requested visual checkpoint. Account identity and visible history are operator-reported, not machine-read. No account/read, token/auth-file/Keychain inspection or screenshot was used.

Actual execution and metadata:

| Check | Actual result |
| --- | --- |
| Fresh pre-quit verification | Original primary and A generations, native handles, signed build/archive, marker and directory device/inode/UID/mode revalidated |
| Targeted normal quit | One native request to A PID <private-PID>; delivery and native exit confirmed in 2.13 seconds; no signal or escalation |
| Related process exit | All 16 observed A-related PIDs absent before restart: 15 in-bundle processes plus one external descendant; freshly checked twice before launch |
| Primary continuity | PID <private-PID>, original UID/start and native launchDate retained before quit, after quit and across restart samples |
| Retained environment | Same original A UUID and both directories, unchanged device/inode/UID/mode across quit/restart; contents never read or compared |
| Restart | One exact stage-2.3 Launch Services request; launcher exit 0; no retry/alternate route/B |
| Restarted main | PID <private-PID>, UID <example-UID>, started <private-start-time> |
| Restarted backend | PID <private-PID>, direct PPID <private-PID>, UID <example-UID>, started <private-start-time> |
| Positive last-sample root use | Main: 204 A Electron plus 4 A backend name records; backend: 25 A backend records |
| Mixing checks | No observed restarted-lineage default-root use, non-A-lineage A use or B use in the three restart samples |
| Visual persistence | Passed by human report: same free test account, no browser re-login |
| Primary visible state | Passed by human report: authorization, projects and history unchanged |

There were three bounded restart samples. Descriptor counts are name records, not distinct files or complete access traces. The extended pre-quit process inventory retained only metadata for A's observed descendants, including the external child; it stored no external executable name/path or argv. External work that was already detached/reparented before observation, short-lived processes and shared services cannot be fully attributed. Zero counts do not prove no transient access or Keychain effects.

Ignored actual-trial evidence: `trial-result.json`, `trial-summary.json`, `trial-consumed.json`, `quit-authorization.json`, its exclusive `.consumed` marker, `restart-consumed.json` and the exact scoped `run-approved-trial-once.py`, all under `build/research/stage24/`. The authorization file contains process handles only, no credentials. Prepared plans and the stage-2.3 ticket remain unchanged historical records. Never reset consumed markers or reuse this approval.

The restarted A and primary were left running. No agent-initiated auth request, login/logout/OAuth, credential mutation/copy, Keychain operation, cleanup, B launch, production-profile change or further runtime test occurred.

The requested post-restart checkpoint was to ask the human privately to confirm: A opened as the same intended test account, stayed signed in without a browser login, and the primary retained its account, projects and history. Ask only pass/fail/unknown; no email, password, token, screenshot or transcript. If A shows primary identity, a new login/recovery prompt, unexpected account state or the primary changed, stop with NO-GO. Do not log in again to make the test pass.

| Acceptance item | Current result |
| --- | --- |
| Correct current A identified | Confirmed by fresh process/native/root metadata; account identity is operator-reported |
| Primary continuity through trial | Process/native identity retained; human confirmed authorization/projects/history unchanged |
| Correct normal quit and observed-lineage exit | Confirmed once; all 16 observed related PIDs absent before restart; detached/shared coverage remains partial |
| Same-directory restart | Confirmed once; same original A directory identities and positive runtime root use |
| A authenticated after restart without browser login | Passed by explicit human confirmation of intended free test account |
| Primary UI/account/projects/history unchanged after restart | Passed by explicit human confirmation |
| Keychain independence, refresh/logout independence | Unverified |
| Update compatibility, future sessions | Unverified |

## Keychain interpretation

[Official OpenAI authentication guidance](https://learn.chatgpt.com/docs/auth) describes cached authentication in files or the OS credential store and automatic refresh. [CODEX_HOME](https://learn.chatgpt.com/docs/config-file/environment-variables) selects a state root; neither document establishes full Desktop account isolation. The actual backend storage mode was not read. Home-derived namespaces in the earlier pinned source are static evidence only.

This experiment demonstrates one normal restart retaining the human-verified A session while the human-verified primary remained usable on this build. It would not identify the credential source, prove separate Keychain ACLs/items, exclude shared secret access/autonomous writes, or establish refresh, expiry, logout, browser callback, cloud data or update isolation. No manual Keychain action or logout is proposed. Permission for startup accepts residual autonomous official-app behavior; it cannot make that behavior absent.

## Architecture assessment

| Concern | Existing architecture / remaining requirement |
| --- | --- |
| Process ownership | Coordinator has a Boolean lifecycle probe; real driver must retain verified instance/generation/resource handles. The research gates now reject stale PID, wrong parentage, missing root evidence and mixing |
| Graceful quit/exit | Protocol separates request from bounded wait; research helper addresses a native instance and waits ten seconds. One real scoped normal quit and observed-lineage exit passed; broader lifecycle behavior remains unverified |
| Preserved environment | Research restart specification reuses original A and rejects missing/replaced directories without repair. Production path enrollment remains unimplemented |
| Launch failure/timeout | Protocol delegates deadlines to driver. Proposed experiment stops and retains resources; no retry, force termination or implicit primary manipulation |
| Safe Account Switching | Production checker remains Unknown; coordinator rechecks after consent/preparation and warns on changed evidence. No real complete activity bridge exists |
| Cancellation/rollback | Coordinator is serial and supports cancellation plus independent cleanup; mock recovery is tested. Real auth rollback is not demonstrated. This experiment preserves data and reports recovery needed rather than restoring/copying credentials or automatically relaunching after a failed gate |
| Authenticated identity | No machine-verifiable Desktop profile identity established here. Operator report cannot mark a production record Connected or enable UI |

No production source, profile storage, assets, package, Xcode project or README was changed. Research tools are not bundled into the application.

## Checks and next gate

- Lint passed; native research helper compiled successfully. Read-only native inspections succeeded for both exact processes. No quit mode was called during preparation; after approval, one real targeted normal quit and one restart passed as recorded above.
- **88 Python checks passed**, including 16 new persistence gate tests, plus existing isolation/observer checks. These test actual owned fixture directories and synthetic process metadata, never real auth/quit/restart. Missing-path, replacement/symlink, stale identity, wrong lineage, mixing, incomplete observations, remaining helpers and native-exit requirements are covered.
- Swift Safe Switching/isolated executable checks use `--safe-process-checks`, which skips the two legacy force-terminated worker-crash scenarios. Final results are recorded in VALIDATION.md; no forced Desktop action is part of these checks. They were not rerun during the authorized live trial because source/test code did not change.
- Full Xcode remains unavailable; native XCTest is **not run** and is not replaced by standalone checks. No Debug/Release app rebuild is needed because production code is unchanged.

The approved one-trial scope has been completed and consumed. Both instances remain running with data retained. **Stop: no further lifecycle, authentication, B, cleanup or update action is authorized.** Preparation readiness and the actual trial are separate evidence; there was no test/build rerun during this live-operation turn.

Recommended later experiment, only after separate consent: prepare a new persistent test-only B UUID without copying A, let the human perform B's official login sequentially, confirm distinct identity, then test A → B → A using scoped normal quit/exit checks and the same conservative activity consent. Require both sessions to persist and primary to remain unchanged. B/logout, callback conflict, refresh and update tests remain separate explicit gates. Do not start them now.
