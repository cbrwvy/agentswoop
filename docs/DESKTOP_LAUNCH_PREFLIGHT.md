# Stage 2.3 — official Desktop launch preflight

Privacy: exact local identifiers are redacted. Original local evidence is retained only in ignored build/research. Historical runbooks are not execution permission; see [current readiness](SWITCHING_READINESS.md).
Historical preflight record: the human subsequently approved exactly one startup. See [DESKTOP_LAUNCH_RESULT.md](DESKTOP_LAUNCH_RESULT.md) for its actual observations and passed operator-reported visual checkpoint. See [SESSION_PERSISTENCE.md](SESSION_PERSISTENCE.md) for the later human sign-in report and restart proposal. The proposal below grants no retry permission.

Status on 2026-10-11: **PREFLIGHT COMPLETE; NO OFFICIAL TEST INSTANCE LAUNCHED. Await explicit human confirmation before the first launch.** Account isolation/routing is unverified. Production switching stays disabled. This extends the [guarded same-user lab](SAME_USER_LAB.md), without bypassing strict mode or implementing a production driver.

## Authorized scope and evidence

The user authorized static research, safe preflight, own-process tests and preparation in the existing macOS user. The user explicitly requires a stop before any official test-instance launch. No login/logout, account/read, OAuth, credential copy, Keychain operation, working-instance quit/restart, force termination, sudo, existing CodexSwoop profile mutation or publication is permitted.

Safe preliminary work actually completed:

| Check | Result | Limit |
| --- | --- | --- |
| Official installation | `/Applications/ChatGPT.app`, com.openai.codex, 26.1007.21159/build 20052 | Installation/code identity only |
| Integrity/trust | Deep/strict codesign and explicit OpenAI team 2DC432GLL2 requirement passed | Does not prove runtime isolation or safe startup |
| Static archive | SHA256 `97b8e5fddfced82d782c5f3f3e7c5aba7940b8cb1068dd214ffa3d71687d9fdb`, unchanged | Same reviewed archive, not a real launch result |
| Current instance | One main Desktop: PID <private-PID>, UID <example-UID>, started <private-start-time>; 34 in-bundle processes at the sample | Presence/descendants are not task activity; status remains Unknown |
| Guarded environment | Fresh run `<private-UUID>`; own diagnostic children passed A/B/A | No official executable ran |
| Candidate paths | Fresh A backend/Electron directories, empty, private, UUID-based, wholly under `/private/tmp` | Directory existence alone proves no auth/runtime isolation |
| Descriptor baseline | Partial lsof metadata sample: zero open-name matches in candidate A/B directories | No file contents read; absence at one instant is not complete coverage |
| Checks | 72 Python checks passed: previous 64 plus eight observer checks; lint passed | New observer privacy tests use synthetic metadata; live preflight uses actual OS metadata |

Ignored local evidence: `build/research/stage23/launch-plan.json`, `preflight-runtime.json`, `lab-tests.log`. The plan includes the exact root/profile UUID, environment, argv, reviewed code hash, lab-marker hash and explicit `official_launch_executed=false`. These artifacts contain no account identity, auth/session content, raw process arguments, process environment or raw file-descriptor names. Do not publish them as real-isolation proof.

The initial sandbox denied process inventory. A read-only elevated metadata check succeeded; no system privilege changes or sudo were used. Code-sign requirement verification was corrected to use codesign's inline `-R=...` form and then passed. No failed metadata check was interpreted as an empty process list or Idle.

## Routing findings

Installed bootstrap evidence, tied to the archive above:

- `.vite/build/bootstrap-Du6FqCuH.js`: `oD` at character 420114 resolves CODEX_ELECTRON_USER_DATA_PATH; startup at 457408 calls setPath(userData) before requestSingleInstanceLock.
- `iD` at 417765 enables the explicit packaged macOS lock when an explicit Electron override is present. A primary instance started without that override follows a different condition. These facts do not establish the actual lock/IPC namespace across these two cases.
- A failed lock exits the second process; the primary's second-instance handler can queue arguments. The runtime destination must be observed, not inferred from `-n` or an exit code.
- `startup-requirements-C6B1x9gL.js` at 99851/100760 loads interactive shell exports and restores the explicit incoming CODEX_HOME when the paired Electron override exists. Other auth/provider values can still be introduced by shell startup. No personal shell configuration or environment values were inspected.

The installed `/usr/bin/open -h` confirms `-n` (new instance), `-g` (background), `--env` (environment override) and `--args`. Launch Services may otherwise reuse a running app; Electron can also forward internally. A successful `open` exit establishes only request delivery. A new PID/window or separately created directories is insufficient.

Candidate route: **one background Launch Services request** for profile A, exact signed bundle path, both explicit overrides and `--user-data-dir=<A Electron path>`, no URL/file/deep-link arguments. No `-F` fresh-state reset, bundle-ID-only launch, backend execution, protocol registration, plist editing or app re-signing. The exact review-only argv is in the plan. The launcher working directory is the owned run, not a user project; Launch Services does not thereby guarantee the app's effective cwd.

`env -i` isolates the `open` launcher process. The app gets explicit overrides for PATH, LANG and both Codex paths, but Launch Services plus subsequent shell loading do **not** establish an empty effective app environment. The successful own-child probe must not be used to claim that equivalence. No undocumented flag is proposed to disable auth/Keychain/network/update behavior.

Sources: [Apple new-instance configuration](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/createsnewapplicationinstance), [Apple environment](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration/environment), [Electron app/second-instance lifecycle](https://www.electronjs.org/docs/latest/api/app), and the local `open` help. See [stage-2.0 research](ACCOUNT_ISOLATION.md) for public backend/source scopes.

## Metadata-only observation

`scripts/desktop-observer.py` is a read-only tool, separate from the shipping app, using existing lab ownership/UUID validation. It requires `--guarded-same-user` each time and accepts only the generated private temporary root. It never executes the official app or a backend, sends signals, uses network/auth APIs, or changes/deletes files.

It reads only controlled lab.json and OS process/descriptor metadata:

1. `ps`: PID, PPID, UID, start time and executable path (`comm`, never argv/environment). Filter to the exact physical official bundle and current UID; output only PID/PPID/UID/start/role.
2. Optional `lsof -n -P -a -p <filtered PIDs> -Fpn`: classify open names by A/B backend/Electron roots, known default backend/Electron prefixes or `other`. Emit counts only. Never open/stat/resolve descriptor names, output names/socket addresses, or read auth files, cookies, logs, SQLite databases, transcripts or Keychain items.
3. Revalidate fixed lab root/marker/profile directories using ownership/mode/type checks. After an official launch, unknown Desktop-created files can be observed without opening/walking them; this does **not** relax mutation/cleanup allowlists. Symlink substitution of the owned profile directories refuses observation.

Example safe observation command (never launches Desktop):

```sh
python3 -I -B scripts/desktop-observer.py \
  --root /private/tmp/codexswoop-lab-<private-UUID> \
  --guarded-same-user --files
```

Compare fresh samples with the saved baseline. Correlate newly started exact-code desktop/backend processes by parentage, UID and start time, then look for positive use of A Electron/backend paths. Existing primary processes opening A paths or new candidates opening default roots are stop conditions. Recheck PID/start/code metadata around descriptor samples; a recycled PID must not be treated as the same process. Reparented/shared helpers and external executables remain ambiguous and must be reported.

Descriptor counts are **partial point-in-time observations**, not an exclusive access trace: short-lived opens, closed files, kernel IPC, Keychain service operations and unobserved helpers are not covered. No raw syscall tracing, sudo, process injection, debugger, private runtime attachment or secret/file-content inspection is allowed. Failed/unavailable observation stays Unknown.

No automatic UI snapshot is planned: it could expose existing chats/account information. Window-owner PID/count metadata could be added without titles/content, but would still be corroboration only. The human must privately check whether the primary changed and whether the test instance shows an unauthenticated screen; provide only pass/fail/unknown, never an email, token, auth URL or dialogue. If that cannot be established, stop with Unknown. No account/read request is an acceptable substitute in this scope.

## Residual risk and hard limits

The [official auth documentation](https://learn.chatgpt.com/docs/auth) describes cached auth and automatic refresh; [CODEX_HOME documentation](https://learn.chatgpt.com/docs/config-file/environment-variables) establishes a state-root override, not a Desktop no-auth mode. The reviewed backend derives some keyring namespaces from the canonical home, but full Desktop storage/recovery behavior remains unproven.

A new process retains the user's OS privileges, official code identity, common browser/Launch Services/Keychain services and shared app/updater. Startup may independently check/recover authorization, load shell exports, contact services or perform maintenance outside the candidate roots. The agent will not initiate login/logout/account/read/OAuth or any Keychain operation, but cannot prevent or certify the absence of those autonomous effects in the official app. No approved supported no-Keychain/no-auth startup option or complete read-free monitor was established.

**If zero autonomous Keychain/auth/session changes is an absolute technical prerequisite, launch is NO-GO under this same-user setup.** A confirmation must not be represented as proof that this risk is eliminated. If the human accepts a bounded experimental startup despite the explicitly disclosed residual risk, that is the scope that must be confirmed before launch. Do not silently reinterpret a generic continuation as changing the zero-change requirement.

The primary's current UI/auth/data were deliberately not read or checksummed; process continuity cannot prove they are unchanged. The baseline is metadata only. There is no automatic primary-auth rollback and no promise that stopping subsequent agent actions stops the official app's autonomous startup work.

## Exact proposed sequence after confirmation

1. Revalidate the same installation/signature/archive, plan/marker hashes, current primary PID/start, guarded ownership, absence of a pending probe, and both empty A directories. Recheck the baseline immediately before launch. A missing/changed resource or competing experiment means stop; never repair, recreate, switch to B or fall back to default paths.
2. The human confirms no outstanding OAuth flow in the primary and privately records its current state. Activity remains Unknown. The launch is cancellable before submission; no permanent Idle claim is made.
3. Submit the exact **single** background `open -n -g` request described above. Disconnect launcher input/output streams rather than collecting potentially sensitive app logs. Do not retry on failure, try another launch route, run a second profile or inject URLs.
4. Collect bounded metadata samples, e.g. immediately, after five seconds and after fifteen seconds. Refresh process identity around samples. Interpret a failed/slow launch conservatively; no force termination or restart. Request human observations of unauthenticated test UI and unchanged primary without reading chats ourselves.
5. Stop further automation immediately for unexpected authorization, primary state/focus/window/session changes, forwarding, default-path use, path/ownership ambiguity, recovery/update activity, unexpected callback/browser activation, Keychain prompt, mixed local state or unavailable evidence. Do not login/logout, inspect credentials, dismiss/approve Keychain prompts, clean resources or retry to diagnose it.
6. Report routing, positively observed path use and evidence gaps separately. No new PID/window alone can produce GO. Lack of evidence is Unknown and NO-GO for further account tests. Even a successful routing/root observation does not authorize two-account logins.

The proposed confirmation covers **one launch and metadata-only observation**, not application termination. No Codex instance will be quit automatically. Normal quit of an unambiguously owned test instance and any real-app-created resource cleanup require separate permission; no broad bundle-ID quit or force-quit fallback exists. An anomalous test may therefore remain running until the human decides how to stop it safely. This is an additional residual risk, not permission to touch the primary.

Before launch, Cancel can safely retain or clean the synthetic owned run through its exact UUID and the existing guarded cleanup command. After Desktop creates unknown files, automatic cleanup must refuse. Preserve the root; no recursive removal, real-auth export, browser/Keychain deletion or production-profile modification.

## Decision at the current stop point

- Preflight/tooling: **PASS**, within the metadata-only limits above.
- Real launch/routing/effective directory isolation: **NOT TESTED**.
- Guaranteed zero autonomous auth/Keychain/session changes: **NOT ESTABLISHED; NO-GO if required absolutely**.
- Any official launch: **WAIT FOR EXPLICIT HUMAN CONFIRMATION of the concrete scope and residual risk**.
- Real A/B accounts and production switching: **NO-GO / separately gated**.

No commit, push, publication, real login/logout, account/read, OAuth, credential copy, Keychain operation or official test-instance launch occurred during preflight.
