# Stage 2.3 — one approved profile-A startup

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Status: **ONE APPROVED LAUNCH COMPLETED; BOUNDED METADATA OBSERVATION FINISHED. Human visual confirmation passed (operator-reported).** No further experiment, authentication or application termination is authorized. Verdict: **CONDITIONAL GO for the observed startup mechanism only**, not account-isolation or production acceptance.

The human explicitly approved one current-user launch and accepted the disclosed risk of autonomous Desktop auth/Keychain effects. This superseded the [preflight's stop-before-launch gate](DESKTOP_LAUNCH_PREFLIGHT.md) only for that concrete request. All other boundaries remain active.

## Revalidation and actual request

Immediately before dispatch, the one-shot runner checked:

- The same reviewed physical bundle, version 26.1007.21159/build 20052, deep/strict signature and OpenAI team 2DC432GLL2 requirement; app.asar matched the reviewed SHA256.
- Main PID <private-PID>, UID <example-UID>, start <private-start-time>, identical to the preflight identity. Activity remained Unknown; no auth/state API was queried.
- The exact owned guarded run `<private-UUID>`, original lab-marker hash, paired A paths, private ownership/permissions, no pending own probe and empty A/B directories.
- A fresh process/descriptor baseline, with no candidate-root open-name matches.
- Exact argv equality with the approved plan: one `/usr/bin/open -n -g` request through the reviewed minimal launcher, explicit CODEX_HOME, CODEX_ELECTRON_USER_DATA_PATH, PATH/LANG overrides and matching `--user-data-dir`. No URL/file argument, fresh-state reset or alternate route.

An exclusive, fsynced `launch-consumed.json` barrier was created **before** dispatch. It is retained and must never be reset for retry. The runner contains one official launch call, no retry loop, signal/auth/cleanup operation, or configurable executable. Input/output streams were disconnected, so app logs were not collected. Launch Services returned **0**; this alone was not treated as successful isolation.

Ignored evidence: `build/research/stage23/before-launch.json`, `launch-consumed.json`, `launch-observation.json`, `startup-summary.json`, and the exact one-shot runner `run-approved-once.py`. The original `launch-plan.json` is preserved as the historical preflight proposal, not current runtime state or permission for another launch.

## Three metadata samples

Samples were taken after request completion, then after five and ten additional seconds. Each descriptor sample was bracketed by process-identity metadata checks for its observed PIDs. Additional newly spawned helpers did not become proof of isolation; PID/start/UID/role continuity was checked for sampled processes.

| Observation | Actual result | Interpretation |
| --- | --- | --- |
| Primary | PID <private-PID> and its original start/UID persisted in all three samples | No primary process quit/restart observed; UI/auth/session contents were not inspected |
| Candidate main | PID <private-PID>, UID <example-UID>, started <private-start-time> | A distinct live official Desktop process, corroborated by path use below |
| Candidate backend | PID <private-PID>, direct parent <private-PID>, same UID, started <example-time> | Backend belongs to the new Desktop process by observed parentage/identity |
| Main A path use, last sample | 232 A Electron and 5 A backend open-name matches | Positive use of both prepared A roots, not merely a new window/PID |
| Backend A path use, last sample | 26 A backend matches, zero default-root matches | Positive use of the separate backend home by its child |
| Existing baseline processes → A | Zero matches in every sample | No sampled primary/baseline use of candidate directories |
| New in-bundle processes → known default roots | Zero matches in every sample | No sampled use of default backend/Electron roots by new processes |
| B path use | Zero matches in every sample; no B launch requested | B was outside the experiment |
| Sampled process identity | Stable around each descriptor sample | No observed PID replacement during attribution |

Counts are lsof name records, **not distinct files, tasks or complete access traces**. The first sample was too early to show A file use; later samples provided the positive observations. Process/file metadata only was stored: no raw argv/environment, descriptor filenames, file contents, logs, screenshots, chats, auth URLs, account identities or Keychain items.

## Routing and isolation conclusion

The request resulted in a separate persistent Desktop/backend using both candidate roots. It was **not merely redirected into the primary with no independent candidate startup**, based on positive root-use/parentage evidence rather than PID/window existence alone.

This does not exclude every secondary IPC message or side effect reaching the primary. No exclusive syscall trace, complete helper inventory, UI/auth inspection, Keychain monitoring or supported live identity check was performed. Known default-root counts were zero only in three partial snapshots; short-lived access and activity categorized as `other` remain outside that conclusion.

No agent-initiated login/logout/OAuth/account/read, credential copy/modification/deletion, Keychain operation, primary/test quit/restart, force termination or cleanup occurred. Autonomous official-app operations were not prevented or certified absent. Both instances were left running. No token/auth-file inspection was used to infer whether A is signed in.

## Human visual checkpoint — passed (operator-reported)

The human reported: **A shows sign-in; the primary is unchanged**. This is operator-reported visual evidence, not a machine-verified account identity or Keychain result. No additional runtime observation or experiment was performed after that reply.

The requested checkpoint was, without clicking Sign in, starting OAuth, logging out or closing either instance:

1. The new test window shows an unauthenticated entry/sign-in screen, rather than an already connected account or existing work.
2. The primary window retains its previous account/workspace, sessions and visible state, with no unexpected login, recovery, browser/Keychain prompt or other change.

Report only pass/fail/unknown; do not send email, secrets, auth URLs or chat content. If A is already authenticated, the primary changed, the instances cannot be distinguished, or any unexpected prompt/state appears: **NO-GO and stop all further experimentation**. Do not automatically quit, logout, inspect secrets, remove files or retry to diagnose it. The user decides any later safe termination separately.

The visual checkpoint passed. Authentication isolation and complete isolation remain **Unknown**. A passing visual checkpoint does not prove independent real A/B authentication, refresh/logout/callback behavior, no autonomous Keychain changes or release readiness, and does not authorize another launch or login.

## Current boundaries

Production switching remains disabled. Existing CodexSwoop profile records were not opened or changed. No source/assets/build/installer update was needed for the approved request, and no new tests/builds were claimed. Earlier preflight Python results remain separate from this real-startup evidence. No commit, push or publication occurred.

Do not run the synthetic mutation/cleanup CLI against the now Desktop-populated roots, reset the consumed launch ticket, reuse this authorization or delete the test environment. Await separate human authorization for any further experiment.
