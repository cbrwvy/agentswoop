# Account isolation research — stage 2.0

Research date: 2026-10-11. **CONDITIONAL GO for an explicitly authorized disposable-account experiment; NO-GO for production switching today.** No real Codex process was launched, terminated or contacted. Authentication and live activity remain unverified.

Stage 2.1 authorization covers preparation and safe fixtures only. Real user/VM creation, login, Keychain changes and process termination remain permission-gated. See the [prepared lab and manual runbook](ISOLATION_LAB.md); no real-account acceptance result supersedes this study.

## 1. Objective and scope

Establish whether the unmodified official Codex Desktop can retain two independent authenticated environments, including local settings/history, across sequential switches, restarts and normal updates. CodexSwoop must not own, copy, export, refresh or replace credentials. This stage delivers evidence, a test-only harness and a future-driver design, not a working account switcher.

The current UI manages local records only. `AccountSwitchingCoordinator` accepts an optional driver; its default has none. `ConservativeActivityChecker` always returns Unknown without I/O. Existing mocks validate coordination, not Desktop integration. Rollback is an adapter contract, not a demonstrated restoration of a real application or authentication session.

## 2. Installed Desktop baseline

Safely rechecked public application files and signature metadata:

| Property | Observed value |
| --- | --- |
| Application | `/Applications/ChatGPT.app` |
| Bundle / executable | `com.openai.codex` / `Contents/MacOS/ChatGPT` |
| Version / build | `26.1007.21159` / `20052` |
| Architecture | Main executable is Mach-O arm64 |
| Electron package | `openai-codex-electron`; entry `.vite/build/early-bootstrap.js` |
| Runtime framework | `Codex Framework.framework`, version `155.0.8059.40` |
| Update framework present | Sparkle `2.9.1`, build `2054` |
| Bundled backend | `codex-cli/codex-package.json`: `0.162.0-alpha.17.2`, `aarch64-apple-darwin` |
| Backend executable | `codex-cli/bin/codex` is a wrapper for `CodexCLI.app/Contents/MacOS/codex` |
| Code identity metadata | Desktop identifier `com.openai.codex`; backend identifier `codex`; both designated requirements name OpenAI team `2DC432GLL2` |
| `app.asar` SHA-256 | `97b8e5fddfced82d782c5f3f3e7c5aba7940b8cb1068dd214ffa3d71687d9fdb` |

Signature metadata is not a complete trust/integrity check. Framework presence does not establish update behavior with custom environments. Neither executable was invoked, including for `--version`. The public tag matching the backend manifest resolves to commit `740e5af33c71225640e0c1c1555c514c2c93ab74` (tag dated 2026-10-08); matching version labels do not prove binary/source equivalence.

## 3. Sources and evidence vocabulary

- **DOC**: official documented behavior, within its stated product scope.
- **STATIC**: observed installed code or pinned public source; not a runtime guarantee.
- **MOCK**: executed only against our own temporary fixtures/processes.
- **HYPOTHESIS**: plausible behavior requiring acceptance tests.
- **UNKNOWN**: insufficient evidence; must block success or trigger conservative activity consent.

Official sources checked on the research date:

- OpenAI: [authentication](https://learn.chatgpt.com/docs/auth), [advanced configuration](https://learn.chatgpt.com/docs/config-file/config-advanced), [environment variables](https://learn.chatgpt.com/docs/config-file/environment-variables), [App Server](https://learn.chatgpt.com/docs/app-server).
- Matching public backend tag: [reference](https://github.com/openai/codex/tree/rust-v0.162.0-alpha.17.2), [auth storage](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/login/src/auth/storage.rs), [secrets namespace](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/secrets/src/lib.rs), [encrypted local store](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/secrets/src/local.rs), [keyring adapter](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/keyring-store/src/lib.rs), [login server](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/login/src/server.rs). Apache-2.0 repository; no implementation copied.
- Matching-tag identity candidate: [account schema](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/app-server-protocol/src/protocol/v2/account.rs), [workspace-routing handler](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/app-server/src/request_processors/account_processor/workspace_routing.rs).
- Electron: [app paths, sessions and instance lock](https://www.electronjs.org/docs/latest/api/app), [safeStorage](https://www.electronjs.org/docs/latest/api/safe-storage).
- Apple: [macOS keychain implementations](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains), [code signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), [keychain access groups](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps), [native launch configuration](https://developer.apple.com/documentation/appkit/nsworkspace/openconfiguration).

Installed STATIC evidence is tied to the archive hash above. Locations are character offsets in decoded UTF-8 extracted files under `.vite/build/`, useful for repeating inspection of this exact build:

| File / offset | Observation |
| --- | --- |
| `bootstrap-Du6FqCuH.js`, 420114 | `oD` resolves the explicit Electron data override, otherwise appData/Codex or build-flavor variant |
| Same file, 457408 vicinity | Calls `app.setPath("userData", ...)` before instance-lock/startup handling |
| Same file, 417765 | `iD` enables packaged app's explicit lock on macOS when an explicit user-data override exists |
| `startup-requirements-C6B1x9gL.js`, 99851 / 100760 | Captures incoming CODEX_HOME only with explicit Electron override, restores it after loading shell environment |
| `application-network-startup-CfAQmSYg.js`, 64758–65098 | Native home resolver uses CODEX_HOME, otherwise OS home plus `.codex`; WSL paths have separate logic |
| `main-39FdJ_vp.js`, 1078482 vicinity | Internal demo launcher supplies both environment overrides and `--user-data-dir`; gated to an internal release channel |
| `src-BJv5Mk7n.js`, 1087111–1089300 | Consumes account/read workspaceRouting; this is an internal path, not an external connection contract |
| `src-BJv5Mk7n.js`, login methods | App Server `account/login/start`, correlation by loginId, `account/login/completed`, cancellation and account-update handling |

Downloaded public source, documentation and extracted installed code stay in ignored `build/research/stage20/`; they are not app resources or distributable project source. The project research is this analysis, not a copy of the proprietary archive.

## 4. Established facts

| Finding | Evidence | Meaning |
| --- | --- | --- |
| CODEX_HOME redirects documented backend state | DOC; installed home resolvers STATIC | Relevant to Desktop, but not proof that every store follows it |
| This Desktop build explicitly sets Electron userData | STATIC bootstrap | A candidate isolation control exists in this version |
| Pairing overrides matters during shell-environment loading | STATIC startup requirements | CODEX_HOME alone must not be assumed sufficient |
| Public backend keyring lookup is home-dependent | STATIC matching-tag auth/secrets source | Same bundle ID does not necessarily mean the same credential item |
| Official login is initiated through App Server | DOC and STATIC Desktop client | Use Codex's own flow; do not build a token broker |
| A second login can cancel an existing loopback login listener | STATIC matching-tag login server | Directory separation does not isolate callback ports |
| A documented server exposes activity events | DOC | External observation of the complete running Desktop is still unestablished |
| Fixtures retain disjoint state across own-process restarts | MOCK | Validates our fixture contract only |

## 5. Unconfirmed hypotheses

**HYPOTHESIS:** paired home/userData overrides, immutable paths and sequential official launches can provide independent Desktop accounts without credential movement. **UNKNOWN:** complete Desktop credential-store inventory, the actual selected backend on this machine, browser/session interactions, stable non-secret account identity, all callback/deep-link routing, helper lifetimes and compatibility after updates.

No real profile directory, account, Keychain item, cookie database, auth file, transcript or private runtime endpoint was inspected. No assertion that the actual user stores stayed byte-identical is possible without reading them; they were deliberately outside the experiment. Our own unrelated fixture sentinel was compared instead.

## 6. CODEX_HOME boundary

DOC: CLI, IDE extension and App Server use this environment variable for their local state root; the default is `~/.codex`. It covers configuration and relevant session/history/log/cache/skill state. Authentication may be a file below that root or an OS credential-store entry. [Environment-variable reference](https://learn.chatgpt.com/docs/config-file/environment-variables).

STATIC: Desktop reads the override and has shell-environment restoration logic coupled to the Electron override. This confirms a code path, not the eventual environment of every native helper. Disk-backed state should survive a restart with the same paths (HYPOTHESIS for real Desktop; demonstrated only by fixtures).

Candidate per-profile layout, never populated with real accounts in this stage:

```text
~/Library/Application Support/CodexSwoop/Profiles/<immutable UUID>/
    codex-home/
    electron-user-data/
```

The profile display name must never become a path. Canonical, existing, owner-only roots must be distinct and free of symlink aliases; reject missing/inaccessible paths instead of falling back. Do not relocate a home after sign-in: public keyring lookup derives from its canonical path.

Project `.codex/config.toml`, repository contents/worktrees, system/managed policy, shell startup, browser sign-in and `~/.agents` resources are outside a home-only boundary. Separate directories do not isolate cloud history, server-side workspaces or shared project files. The configuration hierarchy can still influence each environment. [Advanced configuration](https://learn.chatgpt.com/docs/config-file/config-advanced).

## 7. Electron user data and launch semantics

DOC: Electron's sessionData defaults to userData and contains browser-session data such as cookies, local storage and cache; overriding paths must happen early. This describes Electron generally. [Electron app API](https://www.electronjs.org/docs/latest/api/app).

STATIC: this Codex build explicitly honors `CODEX_ELECTRON_USER_DATA_PATH` through `app.setPath`. Its internal demo launcher passes CODEX_HOME, this override and `--user-data-dir` together. That launcher requires an internal channel; it is evidence for a candidate mechanism, not a supported public profile API. The switch alone is not proven: explicit application `setPath` can determine a different effective path.

On packaged macOS builds the bootstrap enables its explicit instance lock when the override is present. Launch Services can also activate an existing app. We therefore need both native launch configuration and verified ownership of the resulting process/environment. A successful `open`, PID or window is insufficient. The preferred future adapter uses `NSWorkspace.OpenConfiguration` with structured environment/arguments and new-instance intent, subject to real validation; direct executable launch is a separately tested alternative, not an automatic fallback.

System browser cookies, macOS URL handlers, preferences outside userData and updater coordination can remain shared. Do not clone, rename, patch or re-sign the official app to manufacture isolation. Sparkle's presence does not prove that custom environments survive its relaunch; updates invalidate the compatibility gate until revalidated.

## 8. Keychain and credential persistence

DOC: Codex supports `file`, `keyring`, `auto` and `ephemeral` credential-storage modes. File storage uses CODEX_HOME/auth.json; auto may fall back to a file; ephemeral is not a persistent account solution. Preserve official protection and report failure instead of forcing plaintext. Default CLI/IDE clients share their auth cache, so logout can affect another client using that environment. [Official auth guide](https://learn.chatgpt.com/docs/auth).

STATIC, matching backend tag:

| Backend | Public-source namespace | Consequence |
| --- | --- | --- |
| Direct keyring | service `Codex Auth`, account `cli|` plus first 16 hex characters of SHA-256 of canonical home path | Distinct canonical homes normally select distinct items; aliases select the same item |
| Secrets keyring | service `codex`, account `secrets|` plus the analogous home hash; auth in `secrets/codex_auth.age` | Home-dependent encrypted store; primary auth, managed secrets and MCP OAuth share that home's encryption-key namespace |
| File / auto fallback | auth file below the supplied home | Scope depends on correct effective home; never move or read the file |

Sources: [auth storage](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/login/src/auth/storage.rs), [secrets keys](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/secrets/src/lib.rs), [encrypted files](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/secrets/src/local.rs). Direct logout deletes the scoped item/file; secrets logout also handles the legacy direct entry. No runtime backend selection was queried. These source findings do not cover every Desktop/browser credential.

Path hashing is lookup namespacing, not an OS security boundary between accounts. The same official binary can access items permitted to its identity. macOS has file-based keychains with ACL/code-identity behavior and data-protection keychains with entitlement/access-group controls; a bundle identifier alone is neither a separate store nor authorization to impersonate another app. [Apple keychain overview](https://developer.apple.com/documentation/technotes/tn3137-on-mac-keychains), [sharing rules](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps).

A new login can overwrite the prior login if both launches resolve to the same effective namespace. Moving paths, changing the storage backend or a migration/update can change lookup behavior. Consistent signing requirements matter for access across updates. Electron documents Keychain-backed encryption on macOS, but our limited JS inspection did not establish whether Codex uses its safeStorage API for a particular credential. [Apple code requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements), [Electron safeStorage](https://www.electronjs.org/docs/latest/api/safe-storage).

**Gate:** only disposable-account sign-in/restart/refresh/logout tests can validate independent retained sessions in this Desktop build. No Keychain query, value extraction, export, mutation or ACL change was performed by CodexSwoop or the research tools.

## 9. Official OAuth and callbacks

DOC/STATIC: Desktop asks its backend for `account/login/start` using managed ChatGPT authentication, receives loginId/authUrl, and correlates completion by loginId. The official application owns browser opening and cancellation. CodexSwoop should activate the chosen official environment and let the user sign in there. The external-token App Server mode would make the caller responsible for secrets/refresh; reject it for this design. [App Server auth protocol](https://learn.chatgpt.com/docs/app-server).

STATIC, matching-tag [login server](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/login/src/server.rs): PKCE/state and a loopback callback `/auth/callback`, normally port 1455 with fallback 1457; storage is passed the server's codex_home. When its preferred address is occupied it can send `/cancel` to the existing listener before retrying/falling back. This is a concrete cross-process risk even with different roots.

The installed bundle also registers `codex`, `http` and `https` URL schemes and has open-url/deep-link handlers. This does not establish that the primary login uses a custom scheme. Separate remote-control enrollment code also exists; do not confuse it with account login or assume all callbacks follow one route.

Future mitigation: one official login at a time, no concurrent login in the unmanaged application, no token interception/local server of our own, and explicit selection of the intended account in the browser. Never log auth URLs or callback payloads. A late callback must not authorize another profile. Expired/revoked sessions require official reauthentication in the same environment; automatic refresh and retry limits belong to Codex. Independent browser cookie jars are not promised by userData isolation.

## 10. Architecture comparison and third-party evidence

| Option | Benefits | Risks / complexity | Public-product decision |
| --- | --- | --- | --- |
| A: immutable per-profile CODEX_HOME + Electron userData, sequential official launches | No credential movement; retained local state; rollback can restore launch selection | Private version-specific override; keychain/callback/instance/update gates; medium-to-high validation cost | Preferred candidate, CONDITIONAL GO for testing only |
| B: back up and replace current authentication/global data before relaunch | Superficially simple single default environment | Reads/copies secrets; refresh races, mixed GUI/history, partial replacement and destructive rollback; high security/maintenance cost | NO-GO; conflicts with this task's credential boundary |
| C: documented official profile/account selection, if provided | Best long-term support and update story | Reviewed documentation has no established persistent Desktop account-list/select API. App Server managed login is a component, not complete GUI isolation | Prefer an actual supported API when available; current standalone solution unestablished |

Official App Server authentication can support A through Codex's own UI/backend; spawning an unrelated server does not select the existing Desktop account. Configuration profiles for model/settings are not demonstrated account containers.

Public projects were inspected as evidence, not installed or executed:

| Project / pinned revision | Mechanism and safeguards observed | Limits for CodexSwoop |
| --- | --- | --- |
| [edihasaj/codex-account-switcher](https://github.com/edihasaj/codex-account-switcher/tree/5acfb58360969746fc75718d52113db5cc10c5e3), 2026-08-18; [MIT license](https://github.com/edihasaj/codex-account-switcher/blob/5acfb58360969746fc75718d52113db5cc10c5e3/LICENSE) | [Swift launcher](https://github.com/edihasaj/codex-account-switcher/blob/5acfb58360969746fc75718d52113db5cc10c5e3/Sources/CodexAccountSwitcher.swift) launches primary/secondary homes with `open -n`; secondary adds `--user-data-dir`; focuses an existing process. No token-copy or Keychain access path found in reviewed launcher | Does not set the observed Electron environment override; primary GUI data remains default. PID/argument matching and simultaneous-instance claims do not prove identity, current-build isolation or Safe Switching. No tested 26.1007.21159 matrix established |
| [Ducksss/codex-profiles](https://github.com/Ducksss/codex-profiles/tree/b8733b556a8f94c54b984fa6e4010a1ae2760181), 2026-10-11; [MIT license](https://github.com/Ducksss/codex-profiles/blob/b8733b556a8f94c54b984fa6e4010a1ae2760181/LICENSE) | [Launcher source](https://github.com/Ducksss/codex-profiles/blob/b8733b556a8f94c54b984fa6e4010a1ae2760181/bin/codex-profile) uses both environment overrides and the user-data argument for named profiles, retains the original signed app, rejects a host access-token override, and separates private state from its configuration-sharing allowlist | Closest candidate to A, but explicitly leaves account identity unverified and opens windows without sequential termination. Default profile retains stock GUI state. [Usage](https://github.com/Ducksss/codex-profiles/blob/b8733b556a8f94c54b984fa6e4010a1ae2760181/USAGE.md) disclaims Keychain/OS/server isolation; remove deletes profile data. No current-build integration evidence established; do not adopt optional sharing, deletion or background-service behavior |
| [Lampese/codex-switcher](https://github.com/Lampese/codex-switcher/tree/a25af87f18cb778a7aa19e2e1a40f7f96d342212), 2026-10-05 | [Account implementation](https://github.com/Lampese/codex-switcher/blob/a25af87f18cb778a7aa19e2e1a40f7f96d342212/src-tauri/src/commands/account.rs) serializes auth operations, preserves refreshed tokens, writes the default auth file; its process implementation includes force termination and elevated paths. Separate OAuth implementation exists | Public source, but no root project license identified in the inspected tree/API; not treated as reusable licensed code. File/token ownership and termination policy violate our constraints. No evidence of complete paired Desktop directory isolation or safe Keychain separation |

These projects establish alternative techniques, not compatibility guarantees. No source was copied. Their README claims are not accepted as proof of safety, refresh behavior or absence of data loss.

## 11. Recommended driver design

Retain the current coordinator and native presenter. Implement no production adapter until section 15 passes. Prefer one managed official Desktop instance at a time. Model a verified environment separately from an authenticated account; a local UUID only identifies our record.

| Operation | Required future behavior |
| --- | --- |
| `prepareProfile` | Create new empty owner-only directories only with authorized enrollment; never adopt/move existing auth. Preserve immutable canonical paths |
| `verifyProfileEnvironment` / `validate` | Verify executable identity/integrity, version capability, both paths, access and ownership; reject symlinks, collisions, missing app and unknown versions |
| `inspectCurrentActivity` | Use a verified metadata bridge with freshness/coverage; otherwise Unknown. Preserve approval waits, local/cloud location and child/background work |
| `requestUserConfirmation` | Native Cancel default; Busy/Unknown distinct warnings. Recheck after every confirmation and preparation; changed evidence renews consent |
| `requestCodexTermination` | Revalidate app version/owned running handle immediately before a graceful request. Do not terminate an unmanaged/manual instance or unrelated helpers |
| `waitForTermination` | Bound actual exit observation, initially 10 seconds. Timeout/cancel stops switching; no default SIGKILL or overlapping launch |
| `launchCodexWithProfile` | Structured native launch configuration, both overrides, curated environment without inherited auth/backend overrides. No default-home fallback |
| `verifyLaunch` | Verify expected executable/version, ownership, effective environment and readiness; launch completion alone is insufficient |
| `verifyAccountIdentity` | Obtain supported non-secret stable account/workspace identity tied to this process/environment. No auth-file/JWT parsing. Missing, expired or mismatched identity cannot become Active |
| `restorePreviousState` | Stop only a newly owned target if needed, then restore prior launch selection and, when safe, relaunch verified previous environment; preserve both directories |

The documented `account/read` example exposes email and plan; email can be absent and is insufficient for workspace identity. Additional STATIC research of the matching-tag [account schema](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/app-server-protocol/src/protocol/v2/account.rs#L557) found optional experimental `account/read.workspaceRouting`, including `chatgptAccountId`. Installed Desktop code also consumes workspaceRouting. This is a candidate non-secret workspace identifier, not a confirmed stable identity mechanism for the intended user plus workspace. Availability, semantics, freshness, connection ownership and experimental capability must be validated. Supplying an ID in external-token mode does not verify managed login. Do not manufacture identity from a profile UUID, window title or cached label.

The matching-tag [routing handler](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/app-server/src/request_processors/account_processor/workspace_routing.rs#L157) can make an accounts-check network request and invoke unauthorized recovery even when `refreshToken` is false. A metadata-shaped response is not a guarantee of a side-effect-free read. Any live experiment with this candidate needs separate authorization and must stay in the disposable environment; no such request was sent here.

The existing actor serializes requests, rejects concurrent switches, supports task cancellation and requests separate cleanup after preparation failures. A real adapter must additionally:

- Keep a transaction journal containing only profile IDs, phases and validated app capability, with atomic pointer commit after identity verification. Process/auth changes are not atomic; do not promise transactional OAuth rollback.
- Capture prior state before preparation. Reconcile interrupted transactions after restart using current evidence, never automatically replay quit/login. Bound every launch/readiness/verification/rollback operation; the current coordinator delegates timeout enforcement to the adapter.
- A minimal incoming environment does not prevent Desktop from subsequently loading shell exports. Verify effective auth mode and both roots after shell loading without collecting secret values; fail closed if this cannot be established.
- Recheck process generation/ownership and installed version at mutation boundaries. Manual launch, manual termination, update or identity change invalidates captured handles; abort/reinspect instead of using stale PID state. Running helper PID is not activity evidence.
- After cancellation before quit, retain the existing instance. After quit, attempt bounded recovery if safe; if rollback fails, retain both environments and expose Recovery Required with original cause. Never report success or delete either profile.
- Allow an explicit retry after a fresh preflight, not an automatic destructive retry loop. Cancellation stays available during waits and warnings; consent never bypasses environment/identity checks.

## 12. Threat model and safe fixture experiments

| Threat / failure | Required control |
| --- | --- |
| Wrong or shared effective home | Paired verified overrides, immutable canonical roots, reject default fallback |
| Shared keychain namespace / migration | Official storage unchanged; independent-session acceptance and version gate |
| Wrong browser account or cross-profile callback | Sequential official login, correlated completion and independent identity verification |
| Shared project/cloud data mistaken for isolation | Explain shared boundaries; profile separation is not a sandbox or separate OS user |
| Interrupted local work / approval wait | Tri-state consent and fresh checks; Unknown never Idle |
| Orphaned background work | Verified owned exit/child coverage or disclose Unknown; no broad process-name killing |
| Update/manual launch races | Revalidate code/version/owned handle at each destructive boundary |
| Failed launch/recovery | Preserve data and prior pointer; explicit Recovery Required |
| Metadata request triggers auth/network recovery | Inspect actual handler behavior; separately authorize disposable runtime tests; never assume refreshToken=false is side-effect-free |
| Private data in diagnostics | Controlled IDs/status only; no environment dumps, auth URLs, command text or transcripts |

`Tests/CoreChecks/IsolationFixtures.swift` provides a test-only layout, mock process manager, synthetic auth map, mock callback correlation and mock launcher/driver. Child mode runs only our own `codexswoop-checks` executable with a minimal explicit environment. It writes benign `fixture-history.txt` and `fixture-settings.txt`; it never executes Codex, opens a port or uses Keychain.

`IsolationChecks.swift` adds 15 scenarios: disjoint owner-only roots; paired environment allowlist; own-process restart persistence; missing-override rejection; symlink/unowned-root rejection before writes; scoped mock logout/reauth; callback ownership; Busy/Unknown cancel retaining prior account; absent app/unverified update/unmanaged-process rejection; missing target environment; confirmation not bypassing identity; failed launch/recovery/retry; exit timeout preventing launch; failed rollback preserving profiles; profile history/settings and unrelated fixture sentinel unchanged.

All resources are under the runner's unique `/private/tmp/codexswoop-checks-<UUID>/` root, removed on exit. Parent-owned marker and canonical path checks constrain the child. Own children have a finite wait and SIGTERM on timeout, without force killing. Mock timeout tests model a driver-reported timeout; they do not establish a native Desktop adapter's deadline enforcement. Existing safety tests additionally cover Idle, changing activity/counts, waiting approvals/input, cancellation and concurrent requests.

**MOCK boundary:** fixture auth is not Keychain; callback correlation is not a browser test; fixture persistence is not Desktop persistence; fixture rollback is not real session restoration. Production contains none of these mocks.

## 13. Activity observation and remaining limits

DOC: App Server provides thread status and active flags including approval/user-input waits, turn start/completion and turn outcome states. Its experimental background-terminal listing can expose commands/paths, which must not enter a metadata-only safety adapter. Loaded-thread inventories are limited to that server; local/cloud execution and child work require explicit coverage. [Protocol reference](https://learn.chatgpt.com/docs/app-server).

No supported connection granting CodexSwoop complete, read-only external Desktop coverage was established. A separate empty server is not Idle. No runtime connection was attempted. Keep the production checker Unknown and warn on each future attempt; confirmation must still be followed by a new check. A future bridge must avoid retrieving conversation content or command payloads, not merely redact them after logging.

Other open gates: real independent auth/refresh/logout; stable identity; effective per-helper paths; browser callbacks; shared OS services; normal updating; graceful exit/helper coverage; installer/distribution acceptance; macOS 14/Intel; full Xcode/XCTest. The current UI stays disabled, with its existing native warnings and profile management unchanged. The test executable is not packaged into the application bundle.

## 14. Proposed disposable-account validation — permission required

This plan has **not** been run. Use a separate macOS test user or VM with two disposable OpenAI accounts and no existing Codex session/data. Testing on the currently active developer account is excluded from this proposed authorization.

1. With consent, install/use the unmodified official signed application in the disposable environment; record code identity/version. Create two fresh UUID roots owned by the test user; do not copy the working user's files or Keychain.
2. First launch with empty roots and the paired controls. Compare native Launch Services/NSWorkspace behavior and effective non-secret path/ownership metadata. Stop on fallback, unexpected reuse or unverifiable roots. Do not concurrently launch two accounts.
3. Sign in to A through official Codex/browser; record only independently verified non-secret account/workspace identity. Set distinct benign GUI preferences and create harmless local test sessions in a scratch repository.
4. Check activity, accept any Unknown warning, quit gracefully and verify actual exit. Launch B and sign in through the same official flow, explicitly selecting B in the browser. Repeat benign preference/history markers. Never collect auth URLs, tokens or keychain values.
5. Alternate A/B/A across normal restarts, verifying identity, settings and local history each time. Test expired/revoked sessions and official reauthentication; observe genuine refresh when available, or leave it unverified. Logout B through official Codex and verify A remains signed in. Reauthenticate B only in B's environment.
6. Test canceled/late official browser flows sequentially; never send our own `/cancel` or seize ports 1455/1457. Demonstrate that no callback authenticates the wrong environment. Stop if another login/application is active or ownership becomes ambiguous.
7. Exercise native warnings, cancellation, bounded graceful-quit failure, manual launch/exit, missing paths, launch/identity failure and recovery. Use controlled test failures without deleting auth files or altering Keychain manually. Background/cloud continuation remains unguaranteed without evidence.
8. With separate explicit consent for an update, exercise the official updater in this disposable setup; revalidate both environments after relaunch and record the new capability matrix. Preserve all directories on failure. If no update is available, keep the gate open.
9. Inspect only non-secret filesystem/path metadata for unexpected writes in the disposable user's default environment; obtain separate permission before any additional observer/runtime bridge. Do not read real history/credentials. Close only experiment-owned apps and retain test account data until the user authorizes its removal.

Possible effects: new test-user directories and official Keychain items; browser sign-in cookies; network authentication/refresh/revocation; test-session/cloud records; interruption of unfinished disposable tasks; login conflicts; updater relaunch or loss of test authentication. Test account logout/reauth does not guarantee reversal of all server-side changes. No manual Keychain intervention or credential export is authorized by this plan.

**Permission to request:** approve this exact disposable-user/VM two-account launch/login/logout/restart plan, provide the test environment and account availability, and separately authorize updater testing or any runtime observation. Do not start it under the current stage's static/mock authorization.

## 15. Criteria for implementation and verdict

A production driver may be implemented/enabled only after all critical gates have evidence:

- The tested signed Desktop version honors both effective roots through restarts, shell environment loading and helper launches, without default-environment writes or ambiguous instance reuse.
- A and B retain independent official authentication and local settings/history; refresh, expiry, reauth and logout do not mutate the other account's usable session. Credential storage protection is preserved.
- Supported non-secret stable account/workspace identity can be verified against the intended process/profile; unknown identity always fails closed.
- Official callback ownership and sequential-login cancellation are understood and tested without interception.
- Graceful termination, finite waits, cancellation, recovery, manual launch/update races and owned-helper handling are validated. Both environments survive every failure.
- Unknown activity warnings remain mandatory unless complete fresh coverage is proven. Native presenter and production coordinator integration are exercised, including approval waits, local/cloud distinction and changing status.
- Normal updates are validated or explicitly block switching on the new version pending revalidation. No clone/re-sign/plaintext workaround is required.

**Final verdict: CONDITIONAL GO for the bounded disposable-account validation in section 14, requiring user permission.** Paired installed-code overrides and home-namespaced public backend storage make option A technically credible. Callback conflicts, unverified full Desktop storage/identity and update behavior prevent claiming proven isolation. **Production switching remains NO-GO and disabled.** If the identity or independent-auth gates cannot be satisfied through official mechanisms, stop rather than implement credential swapping.

## Stage 2.2 scope update

Stage 2.2 authorizes guarded synthetic preparation in the current user without creating a VM/user. [SAME_USER_LAB.md](SAME_USER_LAB.md) records launch/identity/import/quit research, unchanged installed build/archive revalidation, and a two-gate manual plan. The protected-UID strict mode remains intact. Own-process environment delivery is not real Desktop isolation; live startup, auth, Keychain, callbacks, app-server access and termination remain separately gated. The original separate-user proposal above remains the stricter option, not a mandatory same-user prerequisite. Verdict remains CONDITIONAL GO, with launch-forwarding and stable identity unresolved.
