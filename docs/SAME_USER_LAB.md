# Stage 2.2 — guarded same-user preparation

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Historical preparation record. Later approved startup results are in [DESKTOP_LAUNCH_RESULT.md](DESKTOP_LAUNCH_RESULT.md); the separately gated authenticated-A restart proposal is in [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md). The original scope below is not standing lifecycle permission.

Verdict: **CONDITIONAL GO for preparation; real account isolation is unverified.** Production switching, sign-in and import remain unavailable. No official launch, login/logout, Keychain access or working-app termination is authorized by this stage. This document adds a same-user route to the [strict lab](ISOLATION_LAB.md); it does not remove its protected-UID guard.

## Scope and layout

The user chose their existing macOS session instead of creating a test user/VM. This avoids OS setup, but shares the user's Keychain, browser, Launch Services registration, application bundle/updater, shell configuration, projects and OS privileges. UUID directories are state separation, not a security sandbox. Strict Isolation Mode remains the default: `prepare` creates synthetic fixtures, and `prepare-manual` still requires a separately confirmed GUI session with a different UID. Root is forbidden in every mode.

Guarded Same-User Mode requires `--guarded-same-user` on **every CLI invocation**, including cleanup. Nothing persists an enabled setting. The flag grants access only to lab resources, never permission for real authentication or Desktop lifecycle actions. It adds no production UI control.

The permitted root is `/private/tmp/codexswoop-lab-<run UUID>`, created exclusively, mode 0700, owned by the invoking UID. This location is writable in the development sandbox and requires no writes to the user's Library. There is no arbitrary `--base` option. Do not use a synthetic lab for authenticated data or depend on temporary storage for a future real account. A persistent production path under Application Support remains a later, separately reviewed decision.

```text
codexswoop-lab-<run UUID>/
  lab.json                    # schema, mode, owner/protected UID, run/profile UUIDs only
  lab.lock
  Profiles/<UUID-A>/codex-home/
  Profiles/<UUID-A>/electron-user-data/
  Profiles/<UUID-B>/codex-home/
  Profiles/<UUID-B>/electron-user-data/
  rehearsal.json              # synthetic-only, real_isolation=unverified
  probe-A.json, probe-B.json   # four allowed launch-environment values only
  probe-pending.json           # present only during an own-child probe or unresolved failure
```

Reports and fixtures stay in the run root using a fixed allowlist. Names such as “Primary” and “Additional” never determine paths. Synthetic session files are named `fixture-session.json`, not `auth.json`; their labels/booleans cannot be mistaken for real tokens. Unicode fixture contents round-trip; malformed Unicode UUIDs are refused.

## Safe commands available now

From this repository, create a fresh run:

```sh
python3 -B scripts/isolation-lab.py prepare --guarded-same-user
```

Copy the generated `root` and `run_id` into the two variables below. These are test identifiers, not account identifiers:

```sh
SWOOP_LAB_ROOT='/private/tmp/codexswoop-lab-<printed UUID>'
SWOOP_LAB_ID='<printed UUID>'
python3 -B scripts/isolation-lab.py plan --root "$SWOOP_LAB_ROOT" --guarded-same-user
python3 -B scripts/isolation-lab.py rehearse --root "$SWOOP_LAB_ROOT" --guarded-same-user
python3 -B scripts/isolation-lab.py probe --root "$SWOOP_LAB_ROOT" --guarded-same-user
```

`rehearse` exercises the existing mock lifecycle A/B/A, synthetic logout/reauth, cancellation, launch/identity failures, timeout and failed rollback. It preserves profile fixtures and marks real auth unverified. It refuses to overwrite a completed rehearsal. A new CLI invocation can reload both profiles; `probe` can be repeated, with naturally exiting new children each time. The Swift tests exercise the actual switching coordinator, including changing activity and consent, rather than adding a second production coordinator to this tool.

`probe` executes only the current Python interpreter with this exact lab script in isolated mode, a fixed internal verb, fixed A/B label and owned root. No shell or arbitrary executable is accepted. The incoming environment contains exactly PATH, LANG, CODEX_HOME and CODEX_ELECTRON_USER_DATA_PATH. Both overrides point into that profile's UUID directories. The child checks these four values, checks for unexpected environment key names and writes only the four allowed values plus fixed non-secret result fields. Python/macOS may add LC_CTYPE or __CF_USER_TEXT_ENCODING after exec; their values are not read or logged. Child input/output streams are disconnected. No host API keys, HOME, cookies, tokens or authorization headers are inherited by the launcher.

The parent holds a nonblocking interprocess file lock across A/B/A, waits for each exact child to exit and validates its diagnostic schema/values. A 10-second timeout does not send a signal; it retains a pending lease and stops. Failed launch/result also conservatively retains the lease. Further probe, rehearsal and cleanup refuse until an operator establishes that every own child has exited. There is no force-clear command. Do not remove a lease merely to bypass this protection. `internal-probe` is a fixed diagnostic worker, not a Desktop launcher or switching interface.

## Filesystem and concurrency boundaries

- Canonical absolute generated paths only; `/tmp` aliases, traversal, wrong UUIDs, duplicate profile IDs, arbitrary bases and foreign owners are refused. Guarded roots outside `/private/tmp` are refused before metadata reads.
- Every expected directory/file is checked for owner, type and 0700/0600 permissions. Symlinks inside or outside the lab, hard-linked files, incomplete layouts, corrupt/oversized metadata and unknown files block operations. Unexpected files are never opened to classify their contents.
- Atomic exclusive temporary writes, fsync and replacement preserve old metadata on injected write failure. Creation never repairs/reuses an existing root. Partial creation removes only resources created by that call.
- Mutations revalidate after acquiring the lock; conflicting CLI requests fail without starting a switch. Two real CLI processes commit at most one rehearsal. The own-child probe lease additionally prevents cleanup after an unresolved process outcome.
- Cleanup requires the exact run UUID and successful validation of the entire tree before deleting anything. It touches only the owned run. A sibling lab and an unrelated sentinel are preserved in tests. Unknown files, including files a real Desktop would create, stop automatic cleanup.

These controls prevent accidental scope mistakes among cooperating tools. A malicious process with the **same UID** can replace files, interfere with advisory locks or race path checks. There is no claim of race-proof protection against that actor, power-loss durability of every directory entry, or an OS sandbox. Stop on any unexpected concurrent modification; do not “repair” an authenticated profile. Full descriptor-relative filesystem transactions would require separate hardening before a real driver ships.

Safe cleanup of a completed **synthetic** run:

```sh
python3 -B scripts/isolation-lab.py cleanup --root "$SWOOP_LAB_ROOT" \
  --confirm-id "$SWOOP_LAB_ID" --guarded-same-user
```

Never use `rm -rf`, follow symlinks, edit metadata to gain cleanup access or run recursive cleanup over the research parent. Real-auth filesystem/Keychain/browser/cloud cleanup is not implemented and requires a separate reviewed plan and permission. Local deletion would not undo cloud actions or revoke sessions.

## Launch research and future integration

Read-only revalidation on 2026-10-11 found `/Applications/ChatGPT.app`, bundle ID `com.openai.codex`, version 26.1007.21159, build 20052, OpenAI team 2DC432GLL2. Deep/strict codesign verification passed. The app.asar SHA256 remains `97b8e5fddfced82d782c5f3f3e7c5aba7940b8cb1068dd214ffa3d71687d9fdb`, matching the [stage-2.0 static evidence](ACCOUNT_ISOLATION.md). No backend binary was executed. Revalidate the physical path, signature and build after an update; neither filename nor bundle ID alone is trust evidence.

| Route | Confirmed mechanism | Remaining gate |
| --- | --- | --- |
| Foundation `Process` | Explicit executableURL, arguments, environment and working directory; existing Swift fixtures launch only our own check executable | Direct execution of Desktop may differ from Launch Services for URL routing/updater/helpers. Do not equate a new PID with an isolated instance |
| NSWorkspace | OpenConfiguration supports environment and createsNewApplicationInstance; default false can reuse an existing app | Environment is ignored for a sandboxed caller; Launch Services configuration does not override Electron IPC/locks or prove effective roots |
| Launch Services / `/usr/bin/open` | Candidate `-n`, two `--env` overrides and `--args --user-data-dir=<UUID path>`; the installed app uses a similar internal launcher | `open` exiting successfully proves request submission only. Never select/quit a target by bundle ID alone |
| Installed Electron bootstrap | Sets userData from CODEX_ELECTRON_USER_DATA_PATH before requestSingleInstanceLock. Packaged macOS explicit overrides enable its explicit lock | The primary without an override follows a different condition. Lock namespace/callback/helper routing must be checked in the real build; forwarding remains a critical open risk |

Sources: [Apple Process](https://developer.apple.com/documentation/foundation/process), [NSWorkspace environment](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/environment), [new application instance](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/createsnewapplicationinstance), [Electron app lifecycle/second-instance](https://www.electronjs.org/docs/latest/api/app). Incoming env isolation does not prevent Desktop subsequently loading shell exports; static code preserves explicit CODEX_HOME under the paired override, but other auth-related shell settings remain a gate. No shell config was read here.

`plan` supplies a typed-by-schema launch specification (paired environment and argument array), with an **UNRESOLVED** executable and an explicit single-instance-unverified result. It never renders an executable official same-user command. This specification is the boundary for a future adapter to the existing AccountSwitchingDriver; it is not an alternative production switching mechanism. The only implemented launcher is the fixed own-child probe. No live adapter, import path or experimental UI switch is present.

Before any future adapter can quit an app, it must bind the exact owned launch handle to verified executable/code identity, effective roots and authenticated identity, then revalidate this binding immediately before quit. A Boolean process-presence snapshot is insufficient. [NSRunningApplication.terminate](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate()) requests normal termination; successful request delivery does not mean the app exited. Observe isTerminated with a deadline, account for owned helpers, preserve cancellation and refuse ambiguous ownership. Avoid bundle-ID-wide AppleScript quit and Process.terminate as substitutes for normal Desktop quit. No SIGKILL escalation. Current production activity remains Unknown; a separate empty app-server cannot establish Desktop Idle.

## Identity, Keychain, OAuth and Import Current Account

[OpenAI App Server](https://learn.chatgpt.com/docs/app-server) documents account/read and active thread flags, including user approval/input waits. This stage made no runtime request. The pinned backend shows account/read(refreshToken:false) can perform network/account checks and auth recovery. Email/plan alone do not reliably distinguish the intended user/workspace; experimental workspace routing is a candidate, not a proven stable identity contract. No supported external attachment to the working Desktop with complete activity coverage was established. Unknown identity must remain Unknown, and cannot set a production profile Connected.

No real Keychain items were queried or written. The pinned backend's canonical-home-dependent namespaces can be checked statically and modelled with UUID labels. This proves a naming algorithm, not Desktop auth independence. Both official instances share code identity/OS user and may access common items. Other backend storage modes, browser state, callback routing, refresh and logout scope remain unverified. [Official auth documentation](https://learn.chatgpt.com/docs/auth) is not a Desktop multi-profile guarantee. Do not force plaintext storage, copy auth.json, export Keychain, dump environment or call private bridges.

The pinned OAuth backend uses loopback ports and may cancel an existing listener when its preferred port is occupied. Only one official login flow may run at a time; never bind/intercept callback ports, issue `/cancel` requests, capture URLs, inspect browser cookies or edit protocol registrations. A browser already signed into the primary account can select the wrong account: the human must explicitly verify the disposable test identity.

Import Current Account remains **research only**:

1. Candidate adoption: represent the existing default environment as an external, read-only, non-owned reference, with explicit opt-in and supported non-secret identity verification. Do not move/copy credentials, rename homes or change shell/app settings. Reference registration must not imply successful import or permission to terminate the current app.
2. Blockers: machine-verifiable identity, default-instance targeting, shared Keychain/callback scope, update compatibility and safe monitoring are not proven. The existing owned-UUID profile model cannot silently turn a local record into this external reference.
3. Required consent: adoption/identity runtime calls and any later lifecycle operation each need reviewed scope. Rollback removes only new CodexSwoop reference metadata and restores its previous selection; it must never restore/copy auth or reverse official logout silently.
4. Preferred fallback if adoption cannot be proven safe: leave the primary environment outside management and obtain permission for a new, empty, persistent UUID environment and official reauthorization. This retains the original. Never relabel “Primary” or “Additional” as Connected to simulate import.

## Manual test plan — stop before real actions

The human must first arrange **two disposable OpenAI accounts**, A and B. Their availability is unconfirmed; this tool creates none. The primary account is excluded unless separately and explicitly authorized. Do not provide credentials to the agent or put account email/URLs in reports. Use only A/B labels and pass/fail/unknown; journal entries are operator evidence, never a machine identity guarantee.

**Gate 1: separate permission for an unauthenticated second-instance routing experiment.** Specify reviewed build/path, fresh empty persistent test-only UUID roots, allowed non-secret diagnostics, test-instance-only normal quit, and acceptance of residual same-user risk. This permission is not requested/granted by the CLI flag. Keep the primary running, with no outstanding primary login flow. The human notes primary account/workspace and work state privately; no automated credential/user-data checksum is taken. Before each test lifecycle action review activity as Unknown, with Cancel available.

After that permission, prepare a new empty candidate outside the synthetic runs, revalidate installation and review the proposed launch route. Launch **one unauthenticated test A only** with both overrides. Do not click Sign in. Establish that the request did not foreground/forward into or close the primary, that A is unauthenticated, and that effective backend/Electron roots and ownership belong exclusively to A through an explicitly authorized supported diagnostic. A new window, process or empty directory is insufficient. If effective roots or instance ownership cannot be established without secrets/private unsupported interfaces, record Unknown and stop. Do not initiate login to discover which account was affected. Normal quit only an unambiguously owned test instance after renewed confirmation. Never quit the working primary to make the experiment pass.

**Gate 2: separate permission for official logins, test-instance normal quit/relaunch, logout B, real test Keychain writes and callback handling.** Require Gate 1 to pass. No automatic execution is implemented in this release; the human performs login/browser steps and confirms identity in the official UI. A later supported machine identity mechanism must be separately authorized before integration can be accepted.

| Order | Human action after the relevant permission | Required evidence / stop condition |
| --- | --- | --- |
| 1 | Launch fresh test A; official sign-in A; verify intended user/workspace | A confirmed by the human; machine identity still Unknown unless separately established. Primary remains unchanged |
| 2 | Create harmless LAB-A scratch data and an app-local preference marker, outside real work; quit only A normally; wait for actual exit; restart A | Same A and local markers without another login; no B/primary local state |
| 3 | Quit A with renewed Unknown review; launch fresh B; official login B; verify identity; create LAB-B/different preference | B is distinct; no inherited A/primary authorization or local marker |
| 4 | Quit B normally; return to A, then B | Both keep independent auth and local markers without login |
| 5 | Repeat normal A/B restarts and reload lab-independent reviewed metadata | No fallback/default context; shell/launch mode remains verified |
| 6 | With specific logout consent, log out B in official UI; quit/restart B | B requires login. No manual credential/Keychain deletion |
| 7 | Quit only B; return to A | A still authenticated, with its local markers; otherwise fail and stop |
| 8 | Reauthorize B officially; return A/B | B recovers without changing A. Do not restore token copies |
| 9 | Cancel a proposed test switch before quit; exercise a nonexistent launch target only after a separately confirmed test-A quit; manually recover A | Cancel leaves A running. Failed launch preserves both data roots; recovery verified, never assumed |
| 10 | Observe natural refresh over time and official callback cancellation only within approved scope | Remain Unknown if not observed. No forced expiry/revocation, callback capture, artificial real-app hang or timeout kill |

Cloud history may be shared by the same account and is not a local-isolation marker. Do not inspect actual dialogues to test isolation. No update test is authorized; a build change invalidates this matrix and requires static review again.

**Immediate stop criteria:** primary window/account/workspace/session changes; a test starts already authorized as the primary/A unexpectedly; launch forwarding; unknown effective roots; ambiguous process/helper ownership; concurrent OAuth; callback delivered to another instance; shared auth/logout effects; unexpected file/symlink/metadata changes; update activity; unknown task activity not accepted by the human; or any need for sudo, force quit, credential reads/copies or default-directory modification. Preserve test resources. Do not attempt an automatic rollback of primary auth, retry login, remove Keychain items or end ambiguous processes. Inform the human and stop.

## Permissions and acceptance

Automatic now: repository code/docs, static public installed code/metadata, synthetic owned files, fixed own-process probes, tests and app builds. Separate permission: every official second-instance launch, real app-server/identity request, test login/logout, real test Keychain write, callback experiment, normal official-instance quit/restart and eventual real-auth cleanup. Forbidden now: primary auth/data mutation, secret access/export, forced working-app termination, sudo, SIP/Gatekeeper changes, third-party auth managers, commit/push/publication.

Preparation proves filesystem and own-process environment separation, mock recovery, and the tested coordinator's consent policy. It does **not** prove real Desktop single-instance isolation, stable identity, helper scoping, auth persistence/refresh/logout/callback independence or public release readiness. Production remains disabled until those gates and native driver/warning integration pass. The verified “Primary”/“Additional” local-profile persistence scenario is preserved by leaving production sources and real storage untouched; no runtime UI or user-storage inspection was repeated here.

## Stage 2.3 preflight stop point

The [official launch preflight](DESKTOP_LAUNCH_PREFLIGHT.md) prepares one exact background A launch and a metadata-only observer. No official test instance has been launched. The current-user no-Keychain/no-auth mutation guarantee cannot be established for autonomous Desktop startup; if absolute, it blocks launch. The human must explicitly confirm the concrete scope and residual risk before any request is submitted. No login/logout/account/read/OAuth or automatic quit is included.
