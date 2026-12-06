# Stage 2.1 — account-isolation lab preparation

Status: **READY for synthetic rehearsal and manual handoff preparation. Real Desktop isolation is UNVERIFIED. Production switching remains disabled.**

Stage 2.2 adds [Guarded Same-User Mode](SAME_USER_LAB.md) through explicit per-invocation consent. The separate-user restrictions below still govern Strict Isolation Mode and `prepare-manual`; they are not bypassed. Only the guarded `probe` command starts our own diagnostic children. It never starts official Codex. All commands and live experiments described below remain subject to their own permission gates.

## Authorization and current boundary

The user authorized preparation and safe tests without real authentication. Creating a macOS user/VM, official A/B login, Keychain changes and process termination need separate confirmation. Do not quit/restart the current Codex, switch its account, connect to its private runtime, change the primary user's Codex directories, or automatically enter another login session.

The stage-2.1 fixture/manual commands perform only local filesystem operations and synthetic state transitions. They do not execute applications, send process signals, create sockets, make network requests, query Keychain, inspect credentials, or change system users. The fixture rehearsal can run against its own temporary directories from this development checkout; **real Desktop testing under Strict Isolation Mode must occur in a separate GUI test-user session or VM**. Neither environment was created as part of preparation. A separately permission-gated current-user experiment now has its own stage-2.2 runbook; no real launch or login has been authorized or performed.

Use the existing [stage-2.0 research](ACCOUNT_ISOLATION.md) for version-specific evidence and limitations. OpenAI documents [CODEX_HOME](https://learn.chatgpt.com/docs/config-file/environment-variables) and [official authentication/storage](https://learn.chatgpt.com/docs/auth); these do not guarantee full Desktop isolation. The Electron override remains version-specific static evidence.

## Files and requirements

- `scripts/isolation-lab.py`: Python standard-library CLI, independent of the shipping app.
- `scripts/check-isolation-lab.sh`: filesystem/state tests only, without process fault injection.
- `Tests/IsolationLab/test_isolation_lab.py`: unit/integration checks of the lab itself.
- Python 3.9+ and macOS/Unix filesystem support. Preparation used Python 3.14.7; no dependencies or system tools were installed.

The ordinary `scripts/check.sh` now includes these tests, **but also retains older process crash tests that send signals to their own workers**. Do not run that full command under the stage-2.1 preparation authorization. Use the dedicated safe command below. Builds do not require those crash tests.

## Safe automated rehearsal — permitted now

From the repository root:

```sh
./scripts/check-isolation-lab.sh
python3 -B scripts/isolation-lab.py prepare
```

`prepare` prints the generated root and run UUID. Copy those two values; never substitute an existing Codex directory:

```sh
SWOOP_LAB_ROOT='/private/tmp/codexswoop-lab-<generated UUID>'
SWOOP_LAB_ID='<same generated UUID>'
python3 -B scripts/isolation-lab.py rehearse --root "$SWOOP_LAB_ROOT"
python3 -B scripts/isolation-lab.py handoff --root "$SWOOP_LAB_ROOT"
python3 -B scripts/isolation-lab.py plan --root "$SWOOP_LAB_ROOT"
```

The lab creates owner-only directories and files:

```text
codexswoop-lab-<run UUID>/
    lab.json                     # immutable ownership/profile metadata
    lab.lock                     # exclusive nonblocking operation lock
    handoff.json                 # non-secret portable preparation plan
    rehearsal.json               # synthetic results only
    Profiles/<UUID A>/codex-home/
    Profiles/<UUID A>/electron-user-data/
    Profiles/<UUID B>/codex-home/
    Profiles/<UUID B>/electron-user-data/
```

Each environment supplies paired CODEX_HOME / CODEX_ELECTRON_USER_DATA_PATH values. The generated environment is an explicit allowlist; it does not inherit host API keys, redirect HOME or fall back to default Codex paths. The mock uses benign `fixture-session.json`, `fixture-history.json` and `fixture-settings.json` only. Session labels are A/B, not credentials.

`rehearse` automatically exercises A → B → A, synthetic logout B, denial of its expired synthetic session, continued access to A, scoped reauthentication of B, cancellation, failed launch/unknown identity with restoration of A, exit timeout retaining A, and failed rollback reporting recovery required. History/settings remain distinct. Rehearsal refuses to overwrite an existing completed report; create a fresh fixture to retry. A new mock object represents a restart; no OS process restart is claimed.

Results always identify evidence as **synthetic-only**, real isolation as **unverified** and activity as **Unknown**. No result authorizes production switching. The mock cannot be used with a manual lab. The fixture plan intentionally emits no live launch commands.

To retain the non-secret handoff, copy only `handoff.json` to a private review location before cleanup; it contains the protected UID, run UUID and two profile UUIDs. Do not copy any Codex/Keychain/browser/profile data. The handoff is configuration, not a permission grant.

## Safe cleanup

```sh
python3 -B scripts/isolation-lab.py cleanup \
  --root "$SWOOP_LAB_ROOT" --confirm-id "$SWOOP_LAB_ID"
```

Cleanup requires the exact run UUID, current-user ownership, private permissions, canonical paths and a known metadata schema. It validates the entire tree before deleting anything. Symlinks, hard links, missing paths, concurrent operations and unexpected resources cause refusal. It deletes only the owned allowlisted run tree; unrelated runs/directories remain.

If real Codex has populated a manual environment, its additional files cause cleanup to **refuse before deletion**; the tool never reads those files. There is no force-cleanup option. Never replace this refusal with `rm -rf`, global process killing or Keychain deletion. Preserve the environment and agree on disposal of the dedicated user/VM separately.

For an empty manual lab, cleanup can remove the owned run tree and its own observation journal. It leaves the dedicated parent folder and any newly created empty parent directories in the test user's home; remove those manually only after verifying they are empty. Partial setup cleanup is best effort over resources created by that call; unexpected resources or filesystem failures are preserved for review.

## Manual test environment — STOP until separately approved

The steps below are instructions for the operator after a new explicit authorization. They were not executed. Do not use `sudo -u`, change HOME, automate Fast User Switching or launch another user's app from the primary session.

1. Obtain approval for creation/use of a separate environment. Prefer an isolated VM when available, because a separate macOS user still shares the application installation and some system services. No VM software is installed by the lab.
2. If using macOS Users & Groups, the operator creates a dedicated standard test user through System Settings, then manually logs into that user's GUI session. Keep the primary session and its Codex running unchanged. In a VM, use a dedicated user inside the VM and a separate installation. Do not share the primary user's home, Keychain, browser profile or Codex data into it.
3. Keep a clean **pre-login** VM snapshot if the operator wants reversible disposal. Do not export credentials or copy a post-login profile/Keychain as a backup. Cloud-side login/logout changes are not reversed by local snapshot restoration.
4. Confirm the test user has no pre-existing Codex account/session. Verify the GUI session identity manually. The recorded primary UID must differ from the test UID, and root is forbidden. A VM can reuse UID values; if its test user matches the protected UID, the current tool refuses. Do not edit the handoff or bypass the guard; arrange a distinct test user with separate approval.
5. Transfer only `isolation-lab.py`, this runbook, and the non-secret `handoff.json` into a test-owned directory. Confirm the copied handoff's content/UID against the reviewed original; it must be owned by the test user with mode 0600. In the copied, test-owned kit directory, run `chmod 600 handoff.json`; do not change permissions in the primary user's directories. The UID guard prevents accidental primary-user use; it is not cryptographic proof of a VM or of human authorization.
6. In that GUI session, prepare empty directories only:

```sh
python3 -B isolation-lab.py prepare-manual \
  --handoff /absolute/test-owned/handoff.json --test-session-confirmed
```

The flag attests to the manually checked session. It does not authorize login, quitting, Keychain changes or runtime access. On the primary UID, preparation is refused before looking up or creating a home-directory path. The tool uses the OS user record rather than an inherited HOME value.

The manual root is below the test user's `Library/Application Support/CodexSwoopIsolationLab/codexswoop-lab-<run UUID>`. Save the printed path as SWOOP_LAB_ROOT and its run UUID as SWOOP_LAB_ID in that session.

7. Inspect only installation metadata/signature in the test environment. The researched baseline was com.openai.codex, Desktop 26.1007.21159/build 20052, backend 0.162.0-alpha.17.2, OpenAI team 2DC432GLL2. A different build needs renewed static review; a bundle ID alone is insufficient trust evidence. Do not patch/re-sign the official bundle. Do not test the updater against the primary machine's shared installation.
Read-only installation checks in the test session (no backend execution):

```sh
/usr/bin/codesign --verify --deep --strict /Applications/ChatGPT.app
/usr/bin/codesign -d -r- /Applications/ChatGPT.app
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' /Applications/ChatGPT.app/Contents/Info.plist
/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' /Applications/ChatGPT.app/Contents/Info.plist
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' /Applications/ChatGPT.app/Contents/Info.plist
```

These checks establish installation metadata/integrity, not account identity or isolation. If the installed path/build differs, stop rather than modify the command to use an unreviewed app.

8. Generate the review plan:

```sh
python3 -B isolation-lab.py plan --root "$SWOOP_LAB_ROOT"
```

In a separate manual environment, `plan` prints two proposed shell-quoted launch commands with UUID paths, both overrides and a minimal incoming environment. **It never executes them.** These are experimental commands, not a supported launch guarantee. Desktop may subsequently load shell exports; effective auth mode/root verification remains a gate. Keep the test user's shell free of auth/backend overrides without reading/copying their values from the primary user.

**Stop here.** Obtain separate permission for official launches, human A/B sign-in, normal quitting/restarting and official logout (including Codex's own writes to the test user's Keychain). Creating empty directories does not authorize any of those actions.

## A → B → A acceptance procedure — after that permission

Two disposable accounts must be available; the human performs all official browser sign-in. Do not send credentials to CodexSwoop or this agent. Use a scratch repository and harmless test content only. No parallel login attempts, local callback interception, token dumps, auth-file copying or private App Server calls.

Before each normal quit/relaunch, treat activity as **Unknown**, review unfinished work in the disposable Codex UI, and allow Cancel to retain the current instance. Do not infer Idle from a PID, an empty window or no visible chat. This manual procedure does not prove integration of the shipping app's native warning; that remains a production-driver gate.

| Checkpoint | Operator action | Expected observation / stop condition |
| --- | --- | --- |
| `baseline` | Confirm separate GUI session, reviewed version/code identity, empty UUID paths and permission scope | Stop for any mismatch, existing test data, ambiguous process ownership or unverified version |
| `a-login` | Execute the reviewed A command; sign in through official Codex/browser as test account A. Check account/workspace visibly. Create a harmless LAB-A scratch session and an app-local preference marker if available | Record only A/B and pass/fail/unknown. Never record email, auth URL, token or conversation contents. Missing/ambiguous identity is Unknown and blocks the sequence |
| `a-restart` | With confirmation, quit A normally from its own UI; wait for actual test-instance exit. Repeat A command; no second login | Same A, preference and LAB-A local session retained. Window closure alone is insufficient exit evidence |
| `b-login` | Confirm interruption, quit only the test instance normally, wait for exit, execute B command, then perform official login B | B visibly distinct; no inherited A account or LAB-A local state. If B reused the default/previous context, stop |
| `b-restart` | Create LAB-B and a different app-local marker; normal quit/relaunch B | B identity/markers retained without login |
| `a-return` | Normal quit B, launch A again | A remains signed in, with A markers; B markers absent from A's local state |
| `b-logout` | Normal quit A, launch B, log out through official Codex UI, then normal quit/relaunch B | B requires login; no manual deletion of auth files/Keychain. If logout scope is unclear, stop |
| `a-after-b-logout` | Normal quit B and launch A | A still authenticated with its original markers. Otherwise record failure and preserve both environments |
| `b-reauth` | Normal quit A, launch B, official login B again, then return normally to A | B reauth does not change A; local data retained. No credentials are restored by copying |

Visibility of account labels is operator evidence only. Cloud/server-side history is not expected to be separated by directories; test local markers without treating shared cloud/project state as an isolation guarantee. Stable machine-verifiable user/workspace identity still requires a separately authorized supported mechanism.

For exit observation, the operator may use Activity Monitor restricted to the current test user, without ending processes or logging arguments. Check only the experiment-owned instance and relevant owned helpers. Ambiguous ownership or remaining background work is Unknown; do not launch B into it. Process presence is lifecycle evidence, never proof of task activity.

Record controlled observations, for example:

```sh
python3 -B isolation-lab.py record --root "$SWOOP_LAB_ROOT" \
  --step baseline --outcome pass
```

Repeat with the checkpoint names above. Basic checkpoints must pass in order; a fail/unknown blocks advancement until the operator resolves it and records another observation. The journal preserves prior outcomes and accepts only fixed step/outcome values, without free text. Every entry remains **operator-reported** and real isolation remains **unverified**, even if all entries say pass.

## Errors, cancellation and open checks

These optional checkpoints require completion of the basic sequence. An unknown optional result does not block recording the other optional checks. Stop real actions on any unexpected ownership, auth, data or process behavior; do not force termination.

| Checkpoint | Safe procedure / limit |
| --- | --- |
| `cancel` | While A is active, decline the proposed switch before executing any B command. Confirm A is unchanged. No quit/launch should occur |
| `launch-failure` | After an explicitly confirmed normal quit of the test A, use a deliberately nonexistent app path, without moving/modifying the official bundle. Expect a launch error; manually use the reviewed A command to recover and verify its identity/markers. This proves manual recovery only |
| `exit-timeout` | Current lab proves this synthetically. No real timeout-enforcing adapter exists; record Unknown. Do not hang, suspend, kill or force-quit Codex to manufacture evidence |
| `missing-path` | Current fixture tests cover refusal without fallback. Do not rename/move authenticated CODEX_HOME: it affects keyring lookup. Real adapter refusal remains Unknown until an authorized driver exists |
| `callback-cancel` | If separately authorized within a fresh official B login, cancel using the official UI/browser flow and verify A remains usable. Never send `/cancel` yourself, occupy callback ports, or run simultaneous logins |
| `refresh` | Observe normal official refresh/expiry over time if possible, without reading tokens or forcing server-side revocation. If it cannot be observed, record Unknown; reauth success is not proof of refresh isolation |

No app update, private runtime connection or direct Keychain action is part of this procedure. Experimental account/read workspaceRouting may expose useful identity metadata, but its handler can perform network/auth recovery even with refreshToken=false; a new narrow consent is needed before trying it. The existing primary Codex remains outside all tests.

## Evidence, stop criteria and disposal

Keep synthetic results and operator observations separate. Share only controlled checkpoint outcomes, versions and run IDs; do not attach auth files, cookies, raw Desktop logs, environment dumps, login URLs or screenshots containing secrets/personal chats. A modelled success cannot close a native adapter, real auth, callback, refresh, update or production release gate.

On failure: do not launch another profile into an ambiguous instance; preserve both UUID environments; cancel further operations. An authenticated home must never be relocated as rollback. If normal recovery cannot be verified, report manual recovery required. No automated cleanup or retry should destroy profile data.

Before real login all current changes are owned files/directories and can be removed using the guarded cleanup above. After real login, official Keychain/browser/cloud effects are outside the tool's undo capability. Agree separately on official test-account logout and disposal of the dedicated test user/VM or restoration of the clean pre-login VM snapshot. Do not touch the primary user's data or export credentials as part of disposal.

Readiness at the end of preparation: fixture automation and handoff are ready; separate environment and real accounts have not been created/used; real isolation remains unverified; production switching and the conservative Unknown policy remain unchanged. Stop and await the next instruction.
