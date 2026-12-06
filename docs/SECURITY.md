# Security

Stage 3.3 separates [environment-scoped activation](ENVIRONMENT_SCOPED_OPENING.md) from account-scoped lifecycle and Usage. Explicit environment purpose consent can authorize only an already running, uniquely owned process/window after independent native admission; the native activation gate remains false. Manual account observation never becomes technical verification. No account APIs, credential/Keychain operations or launch/quit fallback exist in the environment path.


CodexSwoop is independent of OpenAI. It has no network client, backend, analytics, updater or credential transport. Stage 2.5 adds environment-reference metadata and a build-pinned native adapter with lifecycle compiled off; production authentication and switching remain unavailable. Earlier separately approved research controlled one test instance only; it did not modify the official executable. See [current integration and acceptance limits](ACCOUNT_BINDING.md).

## Stored data

The app writes profile UUIDs, display names, timestamps, schema version and metadata revision under its own Application Support directory. Stage 2.5 adds a separate reference sidecar containing environment UUID, kind, original directory paths, device/inode/owner/mode and directory-check provenance/date. Runtime identity and active claims are never persisted. Directory names derive from UUIDs. No token, email, password, cookie or authorization state is part of the persisted model. An installation path is stored in UserDefaults; launch-at-login state is owned by macOS ServiceManagement.

App storage and reserved profile directories are owner-only (0700); metadata and backup files are 0600. Metadata replacement uses a same-directory temporary file created as 0600, checked writes, fsync and atomic rename within the private root. Permissions are established before commit. A nonblocking file lock serializes cooperating processes. All current metadata is reread and validated before every change. Existing symbolic links in storage paths are rejected and the lock is opened without following links. Bounded file size avoids unbounded decoding.

These measures protect against accidental overwrites and other OS users; they do not protect against malicious software already running as the same user, root, compromised OS services or all filesystem time-of-check/time-of-use attacks. Atomic writes do not guarantee survival of every power-loss scenario. File-system errors may leave an unused empty directory; no automatic cleanup guesses which data to erase.

## Damage and removal

Unreadable, corrupt and unknown-version metadata does not become an empty writable catalog. UI mutations are disabled. Retry rereads disk. Explicit Recover Backup validates the previous snapshot, copies a damaged original to a unique file and then restores the backup. The previous snapshot may omit the most recent edit; the UI says so. A newer schema is never overwritten by recovery. If both primary and backup are invalid, manual recovery is required and existing bytes remain.

Remove Profile deletes only the record. The directory remains, and metadata backups may retain the removed name. This is deliberately not secure erasure. There is no data-erasure command in stage 1.5.

## Authentication boundary

All login must eventually happen in official Codex. Neither CODEX_HOME nor an Electron userData override proves complete credential isolation. Desktop Keychain namespacing, token refresh, callback routing, shared browser sign-in, session ownership, expired sessions and update compatibility remain unverified. Do not copy auth.json, weaken official credential storage or write credentials into profile JSON. Do not infer identity from PID, open windows or process launch success.

A future production adapter must verify app code identity, support a tested version, isolate all relevant stores, confirm authenticated account identity, warn before interrupting work, request graceful termination, wait with a timeout and handle rollback without destroying existing accounts. Default integration is unavailable and test drivers have no system-process access.

The Debug app-only Light/Dark override does not change system appearance. Test application choices stay in memory. The Debug test-storage option accepts only dedicated `/private/tmp/codexswoop-` paths without traversal; it is absent from Release behavior. It must never be pointed at real credentials. Temporary core-check fixtures are created and removed by the check runner.

## Diagnostics and distribution

Diagnostics print only app/OS/Codex versions, installation presence, local profile count, controlled metadata status and switching availability. Inspection is read-only: no initialization, permission repair or lock-file creation. A failed read never reports a misleading zero count. Error messages are controlled strings; raw filesystem errors and contents are not logged. No account names, process arguments, environment or auth/cookie files are included. Detection based on bundle metadata is for display only and is not sufficient for trusting a future executable launch.

Builds are locally ad hoc signed. A fresh bundle is assembled from known inputs and Release debug information is stripped before packaging. The local DMG contains only this app and the Applications shortcut; it is unnotarized and intended for testing. The owner-approved experimental 1.0.0 (4) / v1.0.0-rc.1 Pre-release uses this ad hoc, unnotarized path with explicit labeling and disclosure; its DMG container is also ad hoc signed. It does not satisfy the separate strict public-release mode, which still requires Developer ID, notarization, stapling and Gatekeeper acceptance. Users must not be instructed to disable OS protection or remove quarantine. See [Distribution](DISTRIBUTION.md) and [Release Notes](RELEASE_NOTES_v1.0.0-rc.1.md). Signing keys belong in protected CI secrets, never the repository.

Git ignores credentials, runtime profile data, private keys, cookies, token JSON, local IDE state and build artifacts. Do not include real user data in issues or logs. Security reports should contain reproduction steps with disposable profiles and redacted diagnostics, never credentials. A private disclosure channel must be established before public distribution; none is invented here.

## Activity safety

Safe Account Switching uses only controlled status metadata/counts. The production checker currently performs no I/O and always returns Unknown: no complete external Desktop status connection is established. Unknown is never considered Idle, and absence of a process or an empty separate server inventory is not proof of safety. The coordinator requires explicit per-attempt consent for Busy/Unknown and rechecks after consent and staging before graceful quit/launch. Test activity sequences are confined to Tests. Native warning preview is isolated Debug-only and cannot operate Codex. See [evidence, conservative policy and release gate](SAFE_SWITCHING.md).

## Stage 2.0 isolation research

Matching-version public backend source namespaces keyring lookup by canonical home path; this is not an OS access boundary or proof of all Desktop credential stores. Official login can cancel an existing loopback login listener when its callback port is occupied. Immutable disjoint roots, sequential official enrollment and independent non-secret identity verification are mandatory candidates, not established guarantees. CodexSwoop never queries Keychain or owns OAuth tokens.

All new mock auth/process/launcher types live under Tests. Their child process writes only benign markers below a parent-owned temporary root with an explicit environment; unrelated fixture bytes are checked and only own fixtures are removed. No actual Codex user data is read to claim an unchanged-file check. Real account launches/login/logout and update tests require the separate disposable-environment permission described in [ACCOUNT_ISOLATION.md](ACCOUNT_ISOLATION.md).

The matching-tag experimental account/read workspaceRouting field is only an identity candidate. Its handler can perform network discovery and unauthorized recovery even with refreshToken=false; metadata-shaped queries are not automatically side-effect-free. No live request was made. See the research for the separate runtime-test permission gate.

## Stage 2.1 preparation boundary

The separate lab CLI has no application/process/network/Keychain actuators. Manual preparation rejects the protected UID/root before home lookup; it uses the OS user record, not HOME. Generated roots are owner-only and UUID-based. Handoff imports reject standard credential filenames/data-directory paths before reading, and only a generated non-secret handoff belongs in that input. The guard assumes the reviewed handoff is intact and the human actually entered a disposable GUI session; it is not an adversarial security boundary.

Cleanup validates the whole owned tree and exact run UUID before removal; unexpected data, aliases, hard links, unknown schema, unsafe permissions or concurrent operations block it. Authenticated manual environments normally contain unknown files and therefore cannot be automatically cleaned. There is no force-delete or process-kill option. No secrets, free-form observations or raw OS errors enter the journal/output. Synthetic and operator-reported evidence never enable production switching. See [the runbook](ISOLATION_LAB.md) for separately authorized disposal and the remaining real-auth risks.

## Guarded same-user research

The [stage-2.2 lab](SAME_USER_LAB.md) requires an explicit flag per invocation and operates only on owned private UUID temporary roots. Strict-user UID checks remain in place. Canonical paths, full-tree allowlists, owner/mode/link checks, exclusive creation, atomic replacement and nonblocking locks reject ambiguous resources. Unknown files are not read or deleted. Exact-UUID cleanup refuses unresolved own-process leases.

Only the fixed own-script probe can create processes; it accepts no executable override, inherits only four allowed environment values and sends no signals. It never opens the official app, a real account server, Keychain or sockets. Timeout/failure preserves resources and requires review. Safe regression skips two older signal-based crash tests. The app bundles contain no lab code or fake account data.

These are accidental-interference controls, not an OS sandbox or protection from malicious same-UID races. Same-user real Desktop instances share Keychain/code identity, browser/callbacks, shell environment and the updater. App launch can forward to the existing instance; OAuth may interfere with another listener; account/read may trigger network/auth recovery. All remain explicit permission/acceptance gates. Do not automatically clean authenticated roots, export credentials or attempt to undo official logout by copying tokens. Current-account import is design-only. Current user profiles and default Codex data were not inspected or modified in this stage.

## Stage 2.6 identity and activation boundary

Native account reads remain unavailable with no I/O or runtime unlock. Six policy states preserve unknown/error/mismatch distinctions; independent expected identity and exact routed directory/native generation are required. Runtime subject digests are not persisted and are not anonymization. Manual confirmation is a session-only note without lifecycle authority.

Prepared native activation reads only owner PID/layer/opaque window number, not titles, accessibility content or images; it targets a retained native handle and never calls launch/quit/auth or fallback. Its compiled gate currently rejects before these queries/actions. The one separate read-only research observer stopped on ambiguous process ownership; no real window-activation result is claimed.

Permanent preparation creates empty storage only. A pending registry cannot authorize sign-in, create a real binding or move A. Failed preparation retains directories; no recursive cleanup is provided. Same-UID races and shared official-app services remain outside an isolation guarantee. Real account identity, auth refresh, Keychain and full activity coverage remain acceptance gates.

Git audit excludes runtime/managed metadata, private backups/reports, bytecode and build products. Public historical identifiers were redacted while private evidence was retained in ignored storage. The heuristic audit outputs only candidate paths/rules, never matched values; manual privacy review is still required before publication.

## AgentSwoop (AS-001)

AgentSwoop extends the same boundaries to Claude Desktop and Claude Code.

- **No shared or copied authentication.** Each isolated profile gets its own folder; nothing is
  copied between folders, and no credential, cookie or Keychain item is read. AgentSwoop never
  asks for passwords, tokens or recovery codes.
- **Private storage.** `~/Library/Application Support/AgentSwoop` and every profile folder are
  0700, must be real directories owned by the user (symbolic links are refused), and profile
  folders must lie inside `Providers/`. Folder names are profile identifiers, never names.
  Registry writes use the same lock, backup and atomic writer as the Codex store; corrupt or
  newer registries are never overwritten.
- **No termination.** Open activates or launches; it never quits, kills or restarts a process.
  Codex Close Others & Open keeps its confirmed, ownership-checked flow; it is not offered for
  Claude.
- **Exact ownership.** Only the current user's processes are inspected. A process is attributed
  to a profile only by the detected bundle's main executable path plus `--user-data-dir`, or by
  the standalone CLI path plus `CLAUDE_CONFIG_DIR`. Only that one environment variable is read
  from a process; the rest of its environment is discarded.
- **Safe command construction.** Applications start through `/usr/bin/open` with an argument
  array and a minimal environment; no shell is involved. The Claude Code launcher is an
  owner-only script (written with `mkstemp`, 0700, atomic rename) whose paths are POSIX
  single-quoted; profile names appear only inside a quoted window title.
- **Removal keeps data.** Removing a profile removes its record. Its folder and sign-in stay on
  disk until the user deletes them.
- **Redacted diagnostics.** Errors and diagnostics pass through `Redaction`, which removes API
  keys, bearer tokens, JWTs, `token=`/`password:` values and the home folder path. Diagnostics
  identify profiles by position, never by name.
- **Migration never touches authentication.** Only CodexSwoop metadata JSON is backed up (with
  checksums); environment folders are adopted in place. See [MIGRATION.md](MIGRATION.md).

Not protected: software already running as the same user, root, and sign-in state that an
application itself keeps outside its data folder (Claude Desktop's per-app Keychain key and URL
scheme routing; Claude Code Console sign-ins without an API key). See
[CLAUDE_ISOLATION.md](CLAUDE_ISOLATION.md).

## AgentSwoop 2.1 (AS-002)

- **Versions are never a safety mechanism.** Since 2.1.1 (AS-003) no version is compared with a
  reviewed one. Ownership, directory-identity revalidation and data isolation apply identically
  to every version; Close Others & Open still needs confirmation and verified ownership of every
  instance it would close, and refuses for that technical reason when ownership is unclear.
- **Ownership across updates.** Widened ownership (a renamed or relocated main executable) applies
  only to isolated/managed profiles whose `--user-data-dir` value is unique, and is used only to
  activate a window.
- **Legacy manager quit.** Only `CodexSwoop.app` (bundle `io.github.cbrwvy.codexswoop`) is
  considered. Quitting requires confirmation; the process is re-verified (PID, start time,
  executable path, on-disk bundle identifier and the identifier macOS reports) after the
  confirmation, and AgentSwoop sends the normal Quit request, never a forced kill. Nothing is
  deleted.
- **Duplicate AgentSwoop.** A newer copy exits before reading any storage. Nothing is terminated.
- **Shell audit reads names, not values.** Startup files are read line by line (regular files
  owned by the user, at most 1 MB, symbolic links skipped); only "file F sets variable V" is kept.
- **Account notes** are user-typed labels stored in the 0700 registry and excluded from
  diagnostics.
- **Claude Desktop sign-in.** AgentSwoop does not redirect sign-in callbacks, intercept tokens or
  touch cookies; it only explains the risk once per profile.
## AgentSwoop 2.2 usage monitoring (AS-004)

- **No credentials.** Nothing opens `auth.json`, the Keychain or any token. Codex decides which
  account a profile folder belongs to; AgentSwoop only compares an equality digest of account
  evidence to detect two profiles on one account (numbers are then withheld).
- **Codex subprocess.** Started from an empty environment (`CODEX_HOME`, `HOME`, minimal `PATH`,
  `LANG`, proxy/CA variables), standard error discarded, 20 s / 1 MiB-per-frame / 4 MiB / 400-frame
  bounds. Only the child it created is signaled, after its pid and start time are re-verified.
  The protocol method set is pinned by a test: no login, logout, token refresh or inference method
  exists, and server-initiated requests are refused. The executable is the CLI named by the installed
  application's own manifest or a stable command location, never writable by group or others.
- **Attribution fails closed.** Directory identity, server-confirmed `CODEX_HOME`, ChatGPT account
  type and account evidence must all hold; otherwise the state is Unverified or Unavailable.
- **statusLine setup.** Never touches `~/.claude/settings.json` automatically. A plan is shown, a
  consent value bound to the plan fingerprint is required, the edit is byte-preserving, a backup is
  kept, an existing command is chained and never executed during setup, and removal changes only the
  member AgentSwoop added. Unsafe situations produce manual instructions and no change.
- **Cache.** Per profile id, owner-only, atomic, bounded, validated; only window ids, percentages and
  reset times are stored. No conversation, model, cost, path or credential.
- **Diagnostics** contain states and counts only, passed through a sanitizer.
- **No external probes.** No network request is made by AgentSwoop for usage; the Codex child talks
  to its own backend exactly as Codex does.
