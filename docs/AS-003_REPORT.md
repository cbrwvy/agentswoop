# AS-003 — Version-Independent Application Management

**Verdict: PASS** for the scope of AS-003. Every version-based restriction found in production code
was removed. The invariant is documented and test-enforced. 2.1.1 (7) is installed and opens the
installed Codex, which AS-002 classed as "newer than reviewed". Remaining items are listed under
Limitations; none is a version gate.

- Start: `a18d14d` (AgentSwoop 2.1.0 build 6 installed). Branch `main`.
- Invariant (now in [PROVIDERS.md](PROVIDERS.md#version-independence-permanent-requirement) and
  [AGENTS.md](../AGENTS.md)): *Application versions are informational metadata, never authorization
  gates for otherwise valid operations. Operational safety is determined by actual runtime
  capabilities, verified process ownership, storage isolation and validated execution targets.*

## Version-dependent behavior found

| # | Where | Behavior | Effect in 2.1.0 |
| --- | --- | --- | --- |
| 1 | `AgentSwoopCore/CodexCompatibility.swift`, `AgentWorkspace.startCodexOpening` | Close Others & Open refused when the Codex version could not be parsed | **Active gate** |
| 2 | `CodexCompatibility`, `CompatibilityNoticeView`, `codexCompatibilityNoticeAcknowledged` | Once-per-build notice the owner had to dismiss after each Codex update | **Active prompt** |
| 3 | Settings › Codex "Version check" row | "Newer/older than reviewed", "needs a recognized version" text | Active warning |
| 4 | `CodexSwoopCore/CodexInstallation.swift` `ReviewedCodexBuild` | Reviewed version, build, archive hash, signing string, `matches()` | Unused in production; invited reuse |
| 5 | `CodexAvailability.unverified` and its strings | "This Codex version hasn't been verified", "Compatibility not confirmed" | Fixture-only state; strings in catalog |
| 6 | `DesktopSwitchingDriver` (4 sites), `NativeDesktopSystem` (1 site) | Build-fingerprint equality between journal start, effects and recovery → `incompatibleBuild` | Dormant (fingerprint constant in 2.x). A journal written with a different fingerprint, or any future real fingerprint, would block recovery after an update |
| 7 | `AppServerProtocolSession.connect` | Codex CLI version must equal `reviewedCLIVersion` | Dormant (usage transport disabled) |
| 8 | `EnvironmentError.incompatibleBuild` message | "This Codex build has not been verified. Switching requires a new compatibility review." | Misleading text for what are file-integrity failures |
| 9 | Preflight report key `installationSignatureAndReviewedBuildVerified` | Research tool wording | Wording only |

Not version gates, kept: AgentSwoop's own storage schema and migration versions; a version-free
Claude Code launcher (already calls the stable `~/.local/bin/claude`, re-checked at run time).

## Changes

- Deleted `CodexCompatibility`, the compatibility notice, its acknowledgement key handling, the
  Settings row and 10 catalog keys. Settings shows the installed version and one line: any Codex
  version can be opened and AgentSwoop keeps working after Codex updates.
- `startCodexOpening`: Close Others & Open is never refused for a version. Its confirmation and
  ownership checks are unchanged.
- `ReviewedCodexBuild` → `CodexDefaults` (install path only). `CodexAvailability` is
  `missing | checking | installed`.
- Opening journal: the fingerprint field stays (format compatibility) but is constant
  (`versionIndependentFingerprint`) and never compared. Each former comparison now runs
  `validateInstallation()`, a run-time check that the app is present and runnable.
- `EnvironmentError.incompatibleBuild` → `installationChanged`, with an actionable message
  ("files changed or could not be read, for example during an update … try again").
- App-server transport: the CLI version is informational. The JSON-RPC schema check stays, as a
  wire-format check on a disabled feature (see Limitations).
- Docs: PROVIDERS.md (invariant, allowed refusals, provider checklist), new AGENTS.md and
  CLAUDE.md (development rules), DECISIONS.md, SECURITY.md, USER_GUIDE.md, TROUBLESHOOTING.md
  (removed the stale "exact version required" section), README.md, TASKS.md, BUILDING.md.
- `scripts/audit-baseline.py`: AGENTS.md and CLAUDE.md allowed, with the same document-identifier
  checks as README.
- Version 2.1.1 (7).

## Remaining legitimate runtime refusals

Not installed or wrong bundle identity; main executable missing or not runnable; app files
changed or unreadable during an operation; directory identity changed, symbolic link, foreign
owner or outside `Providers/`; a process that cannot be attributed to exactly one profile (never
closed); Close Others & Open without confirmation; an unknown wire schema in the disabled usage
transport; AgentSwoop data written by a newer AgentSwoop.

## Tests (new results, this task)

| Suite | Result | Time |
| --- | --- | --- |
| `swift test` CodexSwoopCoreTests | 107 passed (104 + 3 new) | 1.3 s (20 s with build) |
| `swift test` AgentSwoopCoreTests | 83 passed (8 compatibility tests replaced by 8 version-independence tests) | 1.1 s |
| Core checks (`agentswoop-checks`) | 532 passed, 0 failed (two scenarios rewritten for the new contract) | 33 s with lint, localization, project, audit, startup, isolation lab |
| Python (audit + isolation lab) | 101 passed | 3.5 s |
| Localization | 479 keys, EN/RU/UZ-Latn complete | <1 s |
| Offscreen UI renders | 198 passed (12 fewer: the removed "unverified version" state) | included below |
| Release build + bundle/icon checks + UI renders + XCTest | EXIT 0 | 7 min 54 s |

New and updated tests:

- `VersionIndependenceTests`:
  - Codex and Claude Desktop detect, launch and activate with newer, older, unknown, malformed,
    empty, 200-character and missing version and build metadata.
  - Codex process detection is identical for every version.
  - Codex activation continues across an update between launches.
  - Claude Code New Session uses the stable command path for any version.
  - CLI sessions are still detected after a CLI update.
  - The catalog has no compatibility or approval strings.
  - A source scan rejects version comparisons and reviewed-version identifiers in `Sources/`.
- Legacy engine:
  - the fingerprint is identical for every Codex version;
  - Close Others & Open succeeds after a build change;
  - Close Others still refuses an unattributable instance whatever the version, with no quit
    request;
  - a Codex update between an operation and its recovery no longer blocks recovery. This
    replaced two tests, XCTest and core check, that had asserted the opposite.

**Reused evidence (not re-run):** the native Xcode universal Release build and archive from the
AS-002 recheck (EXIT 0, 8 min 59 s). Since then the Xcode project changed only in its version
numbers; `check-project.py` passed statically. The SwiftPM release bundle was built fresh.

## Build and installation

- Artifact `build/release/AgentSwoop.app`: 2.1.1 (7), arm64, ad hoc signature valid.
- 2.1.0 quit through a normal Quit request and moved to `build/rollback/AgentSwoop-2.1.0-6.app`
  (signature verified). `build/rollback/AgentSwoop-2.0.0-5.app` and CodexSwoop are untouched.
- Installed at `/Applications/AgentSwoop.app`, launched with a clean environment, running.
- Data snapshot before and after: identical. This covers AgentSwoop registry, migration and
  backup, the CodexSwoop store metadata and directory identities, the CodexSwoop binary and both
  preference domains. No migration ran. 2 Codex profiles and 2 Claude profiles remain.
- Live: Codex 26.1123.101703 (33106) opened both profiles through the production Open path:
  profile 1 activated its instance in 0.21 s, profile 2 in 0.54 s. Close Others & Open was not
  exercised live, because it would quit a Codex window the owner is using; it is covered by
  tests.
- Claude Desktop (same process and start time) and this Claude Code session were not
  interrupted.

## Limitations

- The disabled Codex usage transport keeps a JSON-RPC schema fingerprint. It is a wire-format
  check, not an app-version check, and the feature cannot run (`BlockedAccountUsageProvider`).
  If live usage is enabled later, replace it with runtime schema negotiation.
- Claude Code session detection across updates covers the official installer layout
  (`…/versions/<version>`). A session started from a package-manager path that an update
  replaces may not show **Show Running Session**. New Session is unaffected.
- The orphaned preference `codexCompatibilityNoticeAcknowledged` from 2.1.0 is left in place
  (unused, harmless). Preferences were not modified.
- AS-002's open items (second Claude Desktop account, two-account CLI sign-in) still need the
  owner and are unchanged by this task.
