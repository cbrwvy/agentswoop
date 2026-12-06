# Architecture and Codex Desktop investigation

Research date: 2026-10-11. The stage-one overview below is retained for context. Stage 2.0 rechecked the installed version/archive and investigated backend keyring namespaces and callback collisions; see [ACCOUNT_ISOLATION.md](ACCOUNT_ISOLATION.md) for current evidence, limits and the future driver design. Findings are version-specific; static evidence is not an authentication-isolation guarantee.

Current integration (2026-10-12): [ACCOUNT_BINDING.md](ACCOUNT_BINDING.md) supersedes historical statements that only Tests implement a driver. A build-pinned native adapter and metadata association sidecar now exist, but native lifecycle is compiled off and account identity verification is unavailable. Historical research and controlled stage-2.3/2.4 results do not enable production switching.

## Stage-one research evidence and environment

- macOS 27.0.1 (26A434), arm64.
- Apple Swift 6.4, Swift language mode 6; deployment target macOS 14.0.
- Active developer directory: `/Library/Developer/CommandLineTools`. Full Xcode was not found; `xcodebuild -version` reports that full Xcode is required. XCTest and Swift Testing imports are unavailable in this installation.
- Official installed application: `/Applications/ChatGPT.app`; bundle identifier `com.openai.codex`; executable `Contents/MacOS/ChatGPT`; version 26.1007.21159, build 20052. Its archive identifies the package as `openai-codex-electron`.
- `codesign -dv` reports identifier `com.openai.codex` and team `2DC432GLL2`. This is observed signature metadata, not a complete trust validation or a supported integration contract.
- Local GitHub API inspection confirmed repository `cbrwvy/codexswoop`. The app identifier is therefore `io.github.cbrwvy.codexswoop`.
- Installed `app.asar` SHA-256: `97b8e5fddfced82d782c5f3f3e7c5aba7940b8cb1068dd214ffa3d71687d9fdb`.

No credential files, cookies, Keychain entries, user configuration or transcript contents were opened. No second Codex instance was launched. No termination, sign-in, migration or switching experiment was performed.

## Evidence matrix

| Question | Evidence | Conclusion and boundary |
| --- | --- | --- |
| Does Codex have a home override? | [Official advanced configuration](https://learn.chatgpt.com/docs/config-file/config-advanced), plus installed archive `.vite/build/application-network-startup-CfAQmSYg.js` and `worker.js` resolve `process.env.CODEX_HOME` with a home-directory fallback. | Static Desktop code uses CODEX_HOME. Complete runtime isolation remains unproven. |
| Can GUI state use a separate directory? | Installed `.vite/build/bootstrap-Du6FqCuH.js` reads `CODEX_ELECTRON_USER_DATA_PATH`, resolves it and passes it into Electron's userData path before instance-lock handling. | A version-specific override exists in this build; it is not a documented compatibility promise. |
| Is CODEX_HOME alone enough? | Installed `startup-requirements-C6B1x9gL.js` captures the incoming CODEX_HOME for restoration after shell-environment loading only when the explicit Electron data-path override is present. | Setting only CODEX_HOME is insufficient as a design assumption. Shell startup can affect the environment. |
| Is `--user-data-dir` proven? | Installed `main-39FdJ_vp.js` contains an internal launch path using `/usr/bin/open -n`, both environment overrides, and a user-data-dir argument. | This confirms an internal launch candidate, not that the flag alone isolates credentials, deep links or every data store. |
| What stores credentials? | [Official authentication documentation](https://learn.chatgpt.com/docs/auth) describes file, OS credential-store, auto and ephemeral CLI modes. | Stage 2.0 found home-dependent keyring namespaces in matching-version public backend source. Actual storage selection and complete Desktop isolation remain unverified; no credentials/current settings were read. |
| Is only one instance permitted? | Installed bootstrap uses `requestSingleInstanceLock` and conditions its behavior on platform, packaging and an explicit user-data path. [Electron app documentation](https://www.electronjs.org/docs/latest/api/app) explains its lock and lifecycle APIs. | Do not infer independent processes from arguments or assume a new launch created a new identity. |
| Can a running app be found? | AppKit `NSRunningApplication.runningApplications(withBundleIdentifier:)`; CUA inventory observed the existing ChatGPT app running. | Use bundle identity, not process-name substring or PID changes. The managed shell's read-only NSWorkspace probe returned no visible processes, and `ps` was denied. Zero visible processes is not proof of absence under restrictions. |
| How can it quit? | [NSRunningApplication.terminate](https://developer.apple.com/documentation/appkit/nsrunningapplication/terminate()) requests termination; Electron lifecycle handlers can defer or cancel quitting. | A future adapter must wait for actual exit with a timeout. Window closure is insufficient. Nothing called terminate on Codex here. |

These observations came from reading the installed application archive, not copying third-party switching code. No proprietary archive or extracted source is included in this repository.

## Launch alternatives, not implemented

`open` uses Launch Services. A normal open can activate an existing app; the installed command's usage documents `-n`, `--env` and `--args`. Electron may still enforce its own instance lock. `NSWorkspace.OpenConfiguration` provides native environment/argument and new-instance controls ([Apple reference](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration)); this is preferable to shell command construction for a future adapter.

Foundation `Process` can launch a bundle executable directly with an explicit environment and capture process exit. That path bypasses normal Launch Services behavior and needs separate testing of URL callbacks, activation, helpers, update handling and cleanup. Neither route was tested against the live Codex application. A launch result or new PID is never evidence of correct authentication.

## Candidate isolation boundary

Investigate two separate per-profile paths: a Codex home for configuration, sessions/history and backend state; an Electron userData directory for Chromium storage and GUI preferences. Use UUID-derived paths and official sign-in without copying credentials. The evidence does **not** establish isolation of Keychain services, browser login sessions, callback routing, OS protocol registration, shared shell configuration, `~/.agents` skills, project-local configuration, worktrees, updates or remote state. Some of those should remain shared, but their ownership and security consequences must be explicit.

Desktop updates can change all internal overrides. Revalidate against a version/signature capability matrix; reject an unverified version rather than silently falling back to the default account. Never downgrade official credential storage to plaintext to make switching work. If full isolation or account verification cannot be demonstrated, keep switching unavailable.

## Implemented application

- `CodexSwoopApp` owns an accessory AppKit lifecycle, an `NSStatusItem` and transient `NSPopover`. `NSHostingController` renders SwiftUI. There is no default window.
- `MenuBarView` owns presentation state, forms, menus and confirmations. A type alias selects the existing native `SwiftUI.State` property wrapper without depending on the new macOS 27 State macro plugin absent from Command Line Tools.
- `ProfileManager` runs on MainActor, exposes loading/error state, delegates I/O to the storage actor and integrates `SMAppService` and the optional application picker. The picker stores the path, not credentials, in UserDefaults; isolated Debug testing keeps this choice in memory. `SMAppService.mainApp.status` is refreshed when the menu/settings opens and after a registration request. Requires-approval registration is shown with an explicit approval message. Registration is never automatic and was not toggled during testing.
- `AccountProfile` contains UUID, validated name and timestamps. `directoryIdentifier` is computed from UUID. There is no persisted authorization or active flag.
- `ProfileStore` is an actor. Each operation locks and reloads the latest JSON, validates schema/IDs/names, then writes a previous-version backup and atomically replaces primary metadata. JSON is bounded to 1 MiB. Roots/directories use 0700 and metadata uses 0600. Symbolic-link paths are rejected; the lock uses O_NOFOLLOW. Deleting metadata retains local directories.
- `CodexDetector` combines manual, Launch Services, `/Applications` and `~/Applications` candidates. `CodexBundleInspector` reads fresh bounded plist data, validates `com.openai.codex` and a regular executable, and reads the version without relying on the app filename or cached Bundle metadata. Missing/stale/other-app candidates fall through to the next valid candidate. Discovery is not code-signing trust or authentication proof.
- `AccountSwitchingCoordinator` validates, obtains confirmation, inspects process state, prepares isolated staging, requests graceful quit if running, waits with a ten-second deadline contract, launches and verifies authenticated identity. Every stage has a state and normalized error. Cancellation is checked before/after awaits; cleanup uses a separate uncancelled task. Preparation failure rolls back before any quit; recovery failure retains the original error plus `rollbackFailed`. The actor's busy gate spans rollback. Its default driver is nil; only test code implements the protocol, with no real launch/quit/authentication adapter. Deadline enforcement belongs to a future adapter, not a tested production process manager.
- Diagnostics allow only app/OS/Codex versions, installation presence, profile count, controlled metadata status and switching availability. `ProfileStore.inspect()` reads with a shared lock and creates/repairs nothing. An inaccessible/corrupt store reports an unavailable count rather than zero. No names, paths, environment, process arguments or authentication data are printed.

Profile storage:

```text
Application Support/CodexSwoop/
  metadata.lock
  profiles.json
  profiles.backup.json       # previous successful metadata snapshot
  profiles-damaged-UUID.json # preserved during explicit recovery
  Profiles/UUID/             # reserved empty local directory; retained on removal
```

Storage actor isolation prevents UI-thread disk I/O. Nonblocking flock prevents conflicting cooperating processes. The critical section has no suspension. `mkstemp` creates a same-directory 0600 file, a checked write loop handles short writes/EINTR, fsync completes before atomic rename, and defer closes/unlinks temporary files on ordinary failure. No throwing permission update happens after commit. A killed writer can leave a private temporary file; it is ignored, never promoted or deleted automatically. The lock is validated as a regular, singly linked file. A failed write leaves previous metadata intact; an uncommitted new empty directory may remain and is never automatically deleted. Atomic replacement is not a claim of full power-loss durability across two separate files. Recovery never writes over a future schema version.

## Stage 1.5 audit and packaging

No production force unwraps, external dependencies, descriptor accumulation or identified retain cycle remain. MainActor owns AppKit/SwiftUI state; actor-critical storage sections are synchronous. Actual tests cover repeated loads, process-lock contention, four concurrent writer processes, failed pre-commit writes and a disposable worker killed immediately before atomic rename. This verifies process interruption, not every power-loss/filesystem failure.

The metadata schema stays at version 1; UUIDs, dates, revision semantics and reserved directories remain compatible. Name validation now accepts compound emoji and language joiners U+200C/U+200D while rejecting other controls, bidi overrides and joiner-only names, with unchanged 80-character/512-byte limits.

SwiftPM and Xcode use the same local core. The Xcode app scheme contains no test target; XCTest belongs to Package.swift. `scripts/check.sh` performs a dependency-free formatting floor, 52 executable scenarios, XCTest/native Xcode checks when available, and Debug/Release app builds. Strict CI refuses to skip Xcode checks. No toolchain installation or system Developer Directory change is performed.

App bundles are freshly assembled from an allowlist before replacement, so stale resources cannot enter a package. Release debug information is stripped before local ad hoc signing. `package-dmg.sh` uses ditto/hdiutil and an Applications symlink; it has no external dependencies, credentials or release upload. The native Xcode project has hardened runtime enabled, but public Developer ID signing/notarization remains a separate unverified gate. The tested SwiftPM artifact is arm64 only.

## Activity safety boundary

The coordinator now gates graceful quit/launch on Idle/Busy/Unknown with per-attempt consent and fresh checks. The production checker has no I/O and returns Unknown until a complete Desktop connection is verified. The native presenter is available for the future driver; it cannot enable switching by itself. See [Safe Account Switching](SAFE_SWITCHING.md) for protocol evidence, minimal status inputs, tests and remaining race/coverage limits.

## Stage 2.0 test boundary

The existing driver protocol/coordinator and UI are unchanged. `Tests/CoreChecks/IsolationFixtures.swift` and `IsolationChecks.swift` model future isolation contracts using owner-scoped temporary roots, synthetic auth, a mock launcher/process manager and our own child executable. They cannot launch Codex or authenticate users and are excluded from app bundles. See [research and implementation gates](ACCOUNT_ISOLATION.md).

## Stage 2.1 preparation tools

The separate Python standard-library lab performs file-only synthetic rehearsal, renders reviewed launch candidates only in a guarded separate-user manual setup, and records fixed operator outcomes without claiming verified authentication. It never executes launch commands or sends process signals. The primary UID is carried in a non-secret handoff; this is an accidental-use guard, not proof of VM identity or human permission. The shipping Swift targets/resources are unchanged. See [ISOLATION_LAB.md](ISOLATION_LAB.md) for commands, cleanup limits and the precise manual procedure.

## Stage 2.2 tooling boundary

The existing Python lab supports invocation-scoped Guarded Same-User Mode beside unchanged strict-user checks. It owns only UUID temporary runs, supplies a validated paired environment/argument dry-run specification, and launches only its own fixed diagnostic worker. It has no configurable executable or official Desktop actuator. Production Swift sources, profile storage/schema and UI remain unchanged; no new switching coordinator is introduced. See [SAME_USER_LAB.md](SAME_USER_LAB.md) for path/lock/lease rules and the Process/NSWorkspace/Launch Services comparison.

The future adapter must use AccountSwitchingCoordinator, establish instance/root/code identity ownership immediately before quit, retain Unknown activity consent and rechecks, observe actual graceful exit with a deadline, then verify authenticated user/workspace identity before changing selection. Neither an NSWorkspace completion nor a Process handle alone proves this. Import Current Account remains a proposed external reference or explicit reauthorization, never a credential-copy operation. No live implementation is claimed.

## Stage 2.6 current architecture

The earlier adapter-absent descriptions are historical. ProfileManager wires the same coordinator to DesktopSwitchingDriver and NativeDesktopSystem; every native lifecycle/activation path remains compiled off. AccountIdentityVerifier now supplies six-state policy with an unavailable no-I/O reader and independent runtime-only expected subjects. No live transport/identity anchor has been enrolled. Manual confirmation cannot enable a lifecycle operation.

ProfileStore additionally owns the pending managed-environment schema-1 catalog using its existing lock/writer. Preparation creates private empty UUID storage without linking or rewriting legacy profile metadata. Explicit recovery retains damaged metadata and all directories; record removal protects prepared/retained storage. No independent EnvironmentStore is needed.

The coordinator selects activation, launch or restart. Activation uses generation/window metadata, no lifecycle fallback or activity warning, and post-action identity proof. Restart retains the tri-state safety path. Typed environment failures are preserved through SwitchingError.environment and controlled UI messages. See [readiness and current limitations](SWITCHING_READINESS.md), [identity contract](ACCOUNT_IDENTITY.md) and [persistent storage](PERSISTENT_ENVIRONMENTS.md).
