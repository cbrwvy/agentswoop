# Providers and Architecture

AgentSwoop is a menu bar profile manager for AI applications on macOS. Each integrated
application is a **provider**. A provider declares what it can do; the core never assumes two
applications behave the same way.

## Modules

| Module | Role |
| --- | --- |
| `CodexSwoopCore` | The existing Codex engine: Codex profile store, environment associations, directory-identity validation, Close Others & Open coordinator, opening journal, localization. Codex-specific by design; unchanged behavior. |
| `AgentSwoopCore` | Provider model, `ProviderRegistry`, `ProfileRegistry` (non-Codex profiles), `ProcessInspector`, `LaunchService`, `MigrationService`, `Redaction`, `ShellEnvironmentAudit`, `ManagerInstances`, and the providers: `CodexProvider`, `ClaudeDesktopProvider`, `ClaudeCodeCLIProvider`, `AntigravityProvider`, `CursorProvider`. |
| `AgentSwoopCore/Usage` | Per-profile usage monitoring: snapshot model, store, Codex app-server provider, Claude statusLine cache and setup, refresh coordinator, presentation rules. See [USAGE_MONITORING.md](USAGE_MONITORING.md). |
| `AgentSwoop` (app) | Menu bar UI, Settings, `AgentWorkspace` (main-actor model joining providers, registry and launch service), `ProfileManager` (Codex UI model). |

## Integrated applications

| | Codex | Claude Desktop | Claude Code CLI | Antigravity | Cursor |
| --- | --- | --- | --- | --- | --- |
| Profiles stored in | Codex store (adopted CodexSwoop folder) | AgentSwoop registry | AgentSwoop registry | AgentSwoop registry (default account only) | AgentSwoop registry |
| Default account | Adopted CodexSwoop profiles | "Main account" (seeded at migration) | "Main account" (seeded at migration) | "Main account", adopted once when installed | "Main account", adopted once when installed |
| Isolation mechanism | `CODEX_HOME`, `CODEX_ELECTRON_USER_DATA_PATH`, `--user-data-dir` | Electron `--user-data-dir` (+ `CLAUDE_CONFIG_DIR` for its embedded Claude Code) | `CLAUDE_CONFIG_DIR` (documented by Anthropic) | None: state lives in `~/.gemini`, outside `--user-data-dir` | `--user-data-dir` and `--extensions-dir` (`~/.cursor` stays shared) |
| Separate profiles | Supported | Experimental | Supported | **Not supported** ([why](ANTIGRAVITY_PROVIDER.md)) | Experimental ([details](CURSOR_PROVIDER.md)) |
| Separate sign-in | Experimental (not verified technically) | Experimental (owner-reported acceptance; undocumented by Anthropic — see [Claude isolation](CLAUDE_ISOLATION.md)) | Supported (documented) | Not supported | Experimental (not verified; no second account used) |
| Several at once | Supported | Experimental (verified live + owner-reported multi-account acceptance) | Supported (one terminal session per Open) | Not supported (single-instance lock) | Experimental |
| Embedded Claude Code configuration | Not applicable | Experimental (passed at launch; owner-reported acceptance where subscription supports it; undocumented) | Not applicable | Not applicable | Not applicable |
| Open | Activate the profile's own instance, else launch | Activate the profile's own instance, else launch | New terminal session; Show Running Session brings its terminal app forward | Activate the running instance, else `open -n -a` (a duplicate launch is handed to it) | Activate the profile's own instance (by `--user-data-dir`), else `open -n -a` |
| Close others | Supported (existing confirmed flow) | Not supported | Not supported | Not supported | Not supported |
| Usage | Experimental (`codex app-server`) | Experimental (per-account `claude.ai` web session, Pro & Free) | Experimental (optional `statusLine` cache + optional `claude.ai` web session) | Experimental (`agy usage --json`, labelled **agy CLI**) | Experimental (per-account `cursor.com` web session, unified weekly & legacy) |

Settings › Applications lists every capability with its support level and a note.

## Capabilities

`ProviderCapability` is a closed list. Every provider must declare every capability as
`supported`, `experimental` or `unsupported`, each with a one-line reason. Unit tests enforce
that every capability is declared and that authentication isolation is only claimed where it is
documented by the vendor.

| Capability | Meaning |
| --- | --- |
| `multipleProfiles` | More than one profile can be registered. |
| `isolatedStorage` | A profile can use its own data folder. |
| `isolatedAuthentication` | Sign-in state is known to follow the data folder. |
| `simultaneousInstances` | Profiles can run at the same time. |
| `launch` | AgentSwoop can start the application for a profile. |
| `activateExisting` | A running instance owned by the profile can be brought forward. |
| `processDetection` | Running instances can be attributed to a profile. |
| `closeOthers` | Other instances can be closed (only with confirmation and ownership checks). |
| `cliIntegration` | A terminal command for the profile is available. |
| `embeddedCodeConfiguration` | A Claude Code runtime embedded in a desktop app follows the profile's configuration folder (reported separately from the app's own storage). |
| `usageMetadata` | Usage information can be read. |

## Opening a profile

Every Open click goes through `LaunchService`, with one policy for every application:

1. **Every click is a real attempt.** The button is never disabled; a spinner shows an attempt
   in flight.
2. **Re-detect on every click.** Installation and running instances are read again, so an app
   update, a quit, or a stale process ID from an earlier refresh does not matter.
3. **Owned instance running → activate it** (by process ID). If it has no window and the app is
   known to forward a duplicate launch on the same data folder to the running instance (Claude
   Desktop), AgentSwoop sends that launch so the app reopens its window. Codex does not get a
   duplicate launch on the same data folder; AgentSwoop reports "running without a window".
4. **No owned instance → launch** through `/usr/bin/open` (Launch Services), never a shell.
   AgentSwoop then waits up to 20 seconds for the new instance and activates it; if it does not
   appear, the result is "open requested", never a silent failure.
5. **Rapid clicks are coalesced** per profile: a repeated click activates the instance when it
   exists, or reports "already opening". An attempt older than 30 seconds is considered abandoned
   and never blocks a new click.
6. **Nothing is ever terminated** by Open. Errors are shown with their reason.

Ownership is exact: the main executable of the detected bundle **and** the value of
`--user-data-dir` (desktop apps) or `CLAUDE_CONFIG_DIR` (CLI). Only processes of the current user
are inspected; only that single environment variable is read from a process.

Since 2.1, ownership survives application updates. Any main executable in the installed
bundle's `Contents/MacOS` counts (an update may rename it). For an isolated or managed profile, a
main executable with the same name at another path also counts, for example a bundle that an
update replaced while the instance kept running, because that profile's `--user-data-dir` value
is unique. The default profile has no such distinctive switch and still requires the installed
bundle path. Ownership is only ever used to activate; nothing is terminated on this basis.

### Version independence (permanent requirement)

> **Application versions are informational metadata, never authorization gates for otherwise
> valid operations. Operational safety is determined by actual runtime capabilities, verified
> process ownership, storage isolation and validated execution targets.**

This applies to every provider, present and future, and to every operation: detection, Open,
launch, activate, New Session, Close Others & Open, profile management and process detection.
AgentSwoop must keep working after a managed application updates, without an AgentSwoop update.

Never add:

- a reviewed, tested, minimum or maximum version or build, or a version allowlist;
- a comparison of an application's version, build or fingerprint that can refuse, disable or
  delay an operation (including "unknown version", "missing metadata" or "parse failure");
- a notice, prompt or acknowledgement that the user must answer because a version changed;
- a launch path that embeds a version-specific location (for example a CLI's
  `versions/<x>` file) when a stable entry point exists.

Allowed: showing the version in Settings and diagnostics, and refusing an operation for a
**specific technical reason** that is checked at run time, such as:

| Refusal | Reason |
| --- | --- |
| Not installed / bundle identity wrong / main executable missing or not runnable | No valid execution target. |
| Installation files changed or unreadable during an operation (for example mid-update) | Integrity check (`EnvironmentError.installationChanged`); retry once the update finishes. |
| Directory identity changed, symbolic link, other owner, outside `Providers/` | Storage isolation. |
| A process cannot be attributed to exactly one profile | Ownership; Close Others & Open never closes it. |
| No confirmation for Close Others & Open | Explicit consent before any quit request. |
| JSON-RPC schema not understood (dormant, disabled usage transport) | Wire-format check; the CLI version itself is not compared. |
| AgentSwoop's own data written by a newer AgentSwoop (schema/migration version) | AgentSwoop's own storage format, not an application version. |

Enforced by `VersionIndependenceTests` (every provider launches and activates with newer,
older, unknown, malformed and missing versions and across an update; a source scan rejects
version comparisons and reviewed-version identifiers in `Sources/`) and by the legacy engine
tests `testOpeningFingerprintIsIdenticalForEveryCodexVersion`,
`testCloseOthersAndOpenStillWorksAfterACodexBuildChange`,
`testCloseOthersStillRefusesUnattributedInstancesWhateverTheVersion` and
`testCodexUpdateBetweenOperationAndRecoveryDoesNotBlockRecovery`.

History: AS-002 (2.1.0) compared Codex with a reviewed build, showed a once-per-build notice and
refused Close Others & Open for unrecognised versions. AS-003 (2.1.1) removed all of that.

Codex's **Close Others & Open** keeps the existing journaled coordinator with confirmation and
recovery. Only plain **Open** uses the direct path above, so a pending review in the old
coordinator can no longer block opening a profile.

## Usage monitoring (2.2; menu bar indicator and notifications 2.5)

AS-008 adds `UsageAlerts.swift` (pure indicator model and notification engine) and
`UsageAlertController.swift` (preferences, permission flow, delivery queue) to `Usage/`. They read the
coordinator's cached snapshots only and are exercised through the `UsageNotificationDelivering` protocol,
which the app implements with `UNUserNotificationCenter` (`UsageNotifier.swift`). The old Desktop-scoped
`UsageCoordinator` (CodexSwoop era, never started in production since 2.2.0) was removed in 2.5.0.

Usage is a read-only side channel, separate from `ProviderCapability` and the open policy. A
provider's `usageMetadata` capability is **experimental** across all five providers: Codex
(`codex app-server`), Claude Code CLI (optional `statusLine` cache + optional `claude.ai` web
session), Claude Desktop (per-account `claude.ai` web sessions), Antigravity (`agy usage --json`,
labelled **agy CLI**), and Cursor (per-account `cursor.com` web sessions).
Each profile has its own `UsageSnapshot` keyed by provider and profile id; Open and New Session never
read it. Details, scheduling, monitoring side effects, and the
verification status are in [USAGE_MONITORING.md](USAGE_MONITORING.md).

### Capability matrix (2.8.1)

Legend:
- **Verified (automated / live)** = verified by automated tests and/or live read-only observation on this Mac.
- **Owner-reported (manual)** = manually accepted by the owner on their Mac, **not** automated verification.
- **Implemented** = built and tested with synthetic fixtures, not observed live.
- **Experimental** = uses an unsupported or undocumented mechanism (for example `--user-data-dir` on an app without vendor multi-account docs, or undocumented dashboard endpoints); remains labeled **Experimental** even when working on the owner's Mac.
- **Unsupported** = no supported mechanism; nothing is attempted.

| | Codex | Claude Code CLI | Claude Desktop | Antigravity | Cursor |
| --- | --- | --- | --- | --- | --- |
| Detect installation | Verified | Verified | Verified | Verified | Verified |
| Open / New Session (always enabled) | Verified | Verified | Verified (activation also owner-accepted) | Verified | Verified |
| Separate profiles | Verified | Implemented (documented by Anthropic) | **Experimental** (`--user-data-dir` + `CLAUDE_CONFIG_DIR`; owner-accepted) | Unsupported (state in `~/.gemini`) | **Experimental** (`--user-data-dir` + `--extensions-dir`) |
| Default account adopted | n/a (CodexSwoop profiles) | n/a | n/a | Verified | Verified |
| Simultaneous instances | Verified | Verified (independent terminal sessions) | **Experimental** (verified live + owner-accepted for 2 accounts) | Unsupported (single-instance lock) | **Experimental** |
| Independent account authentication & persistence | **Experimental** (account identity not verified technically) | Supported (documented via `CLAUDE_CONFIG_DIR`) | **Experimental** (owner-reported manual acceptance across restarts; undocumented by Anthropic) | Unsupported | **Experimental** (not verified live) |
| Embedded Claude Code behavior | n/a | n/a | **Experimental** (`CLAUDE_CONFIG_DIR` verified on process; owner-reported account-specific behavior where subscription supports it) | n/a | n/a |
| Usage numbers | **Experimental** — verified live (2 profiles, `codex app-server`) | **Experimental** — verified live via optional `statusLine` + optional linked `claude.ai` connection | **Experimental** — verified live via per-account `claude.ai` connections (Pro & Free) + owner-accepted | **Experimental** — verified live as **CLI** usage (`agy usage --json`; Desktop account not verified) | **Experimental** — verified live via `cursor.com` unified weekly & legacy schemas |
| Multi-account web usage | n/a (per-profile `CODEX_HOME`) | **Experimental** — per-account `claude.ai` connections | **Experimental** — verified live & owner-accepted (independent `WKWebsiteDataStore` per account, incl. Free) | n/a | **Experimental** — per-account `cursor.com` connections |
| Menu bar indicator and notifications | Implemented (tested with synthetic fixtures) | Implemented (tested with synthetic fixtures) | Implemented (tested with synthetic fixtures) | Implemented (tested with synthetic fixtures), labelled CLI | Implemented (tested with synthetic fixtures) |

## Default accounts of Antigravity and Cursor (2.3)

Applications whose provider declares `adoptsDefaultAccountAutomatically` get one **Main account** profile
(`isolation: system`, no AgentSwoop folder) the first time they are seen installed. The profile uses the
application's own configuration and sign-in in place; nothing is moved, copied, opened or modified.

- The registry records each adopted provider in the optional `adoptedDefaults` list
  (`ProfileRegistry.adoptDefaultProfiles`). A provider is adopted **once**: restarts, updates and reinstalls
  do not add profiles, and a profile the owner removed is not recreated. **Restore default account** in the
  section registers it again by hand. A provider that already has a default profile is only marked.
- Not installed → nothing is registered and the next refresh tries again; the unavailable-provider conventions
  (orange "Not installed", profiles kept) are unchanged.
- The field is optional JSON, so registries from 2.2.x load unchanged and 2.2.x ignores it (rollback is safe).
- Add Profile is shown only where the provider declares `multipleProfiles` (`ProviderRegistry.canAddProfiles`);
  Antigravity declares it unsupported because its state is outside any profile folder.
- Instances are attributed with `DesktopInstanceRules`: exact main executable, not an Electron child
  (`--type=`), not the executable run in Node mode for a command line (`…/out/cli.js`), and the
  `--user-data-dir` value. An instance started with some other folder belongs to no profile.
- Usage (2.4): Antigravity through `agy usage --json`, Cursor through a dashboard link only. See
  [Antigravity](ANTIGRAVITY_PROVIDER.md), [Cursor](CURSOR_PROVIDER.md) and [USAGE_MONITORING.md](USAGE_MONITORING.md).

## Manager instances (2.1)

- **Legacy CodexSwoop:** when the installed `CodexSwoop.app` (bundle `io.github.cbrwvy.codexswoop`)
  is running, the menu shows a short notice with **Quit CodexSwoop…**. After confirmation,
  AgentSwoop re-verifies the exact process (PID, start time, executable, bundle identifier
  reported by macOS and on disk) and sends a normal Quit request (`NSRunningApplication.terminate`),
  never a forced termination. CodexSwoop and its data stay installed for rollback. Codex, Claude
  and every other process are never candidates.
- **Duplicate AgentSwoop:** at startup, a production instance that finds an older production
  AgentSwoop running posts a reopen notification (the running instance shows its menu) and exits
  before touching any storage. Ties are broken by PID so that two simultaneous launches never
  both exit. Disposable test-storage instances are exempt.

## Storage

```
~/Library/Application Support/AgentSwoop/            (0700)
  registry.json, registry.backup.json, registry.lock  Claude Desktop and Claude Code profiles
  migration.json, migration.lock                      migration state
  Backups/migration-<time>/                           copies of CodexSwoop metadata
  Providers/claude-desktop/<profile-id>/user-data     isolated Claude Desktop data
  Providers/claude-desktop/<profile-id>/claude-code   its embedded Claude Code configuration
  Providers/claude-code/<profile-id>/config           CLAUDE_CONFIG_DIR of a CLI profile
  Providers/claude-code/launchers/<profile-id>.command
  c/<first-8-hex-of-profile-id>/u                     isolated Cursor user data (--user-data-dir)
  c/<first-8-hex-of-profile-id>/e                     its extensions (--extensions-dir)
                                                      (short on purpose: Cursor's single-instance socket lives in
                                                      the user-data folder, limited to 103 bytes by macOS)
  (Antigravity has no folders here: its default account uses the application's own folders in place.)
  Usage/claude/<profile-id>/{cli,desktop}.json        statusLine cache (0600), written by the optional helper
  Usage/claude/<profile-id>/setup.json, backups/      setup manifest and settings backups
  Usage/Helpers/claude-statusline.sh                  the statusLine helper
~/Library/Application Support/CodexSwoop/            Codex profiles (adopted in place; see Migration)
```

Folder names are profile identifiers, never profile names. Every folder is created owner-only
(0700), refused if it is a symbolic link or owned by someone else, and must stay inside
`Providers/`. Removing a profile removes its record only; folders and any sign-in stay on disk.

## Adding a provider

A new application (for example Antigravity, Cursor or Windsurf) is added without changing the
core:

1. Research how the application can be isolated, using vendor documentation first. Record the
   findings next to the provider type, as `ClaudeProviders.swift` does.
2. Add a case to `ProviderID` (its raw value becomes the folder name under `Providers/`).
3. Implement `RegistryProfileProvider` in a new file in `Sources/AgentSwoopCore`. Follow
   [Version independence](#version-independence-permanent-requirement): the installed version is
   display metadata only.
   - `descriptor` and `capabilities` (declare all eleven; be conservative);
   - `detectInstallation()` (read-only; for bundles use `ApplicationBundleLocator` with the
     vendor's bundle identifier);
   - `launchTarget(for:layout:installation:)` returning a `LaunchPlan` (`.open` arguments for
     Launch Services, or `.terminalScript` for a CLI) and an exact `owners` closure;
   - `runtimeStatus` and `dataLocations`.
4. Register it in `ProviderRegistry.standard`.
5. Add tests in `Tests/AgentSwoopCoreTests`: capability honesty, ownership rule with mock
   processes, path containment, launch arguments, and a version-independence case (add the
   provider to `VersionIndependenceTests`).

The menu, Settings › Applications, registry, launch policy and diagnostics pick the provider up
automatically. Notes for the named candidates:

- **Windsurf** and other Electron/VS Code–based apps: verify each app's single-instance behavior, URL
  scheme handling for sign-in callbacks, where state really lives, and whether a signed build ignores or
  blocks a switch before declaring anything above `experimental`. AS-006 showed that VS Code lineage cannot
  be assumed: Cursor follows `--user-data-dir`, while Antigravity keeps its core state in `~/.gemini`
  and offers no profile isolation. Declare `multipleProfiles` honestly; the menu follows it.
- Never modify an application bundle, inject code, or copy credentials between folders.
