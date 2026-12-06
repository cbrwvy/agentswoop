# Decisions

1. **Fail closed on real integration.** Static Desktop code supports a promising two-directory approach, but credentials and account identity isolation are unverified. The shipped app cannot terminate or launch Codex. Adding a local profile never claims sign-in; switching remains disabled.
2. **Swift 6, macOS 14, standard frameworks only.** SwiftPM gives a local build path with Command Line Tools; a native Xcode project supports development, signing and future distribution. The Xcode app links the same local package core rather than maintaining another copy of domain code.
3. **NSStatusItem + NSPopover hosting SwiftUI.** Explicit lifecycle and focus control support compact forms, confirmation sheets and a bounded scrolling account list. LSUIElement and accessory activation avoid a persistent Dock presence. SwiftUI supplies semantic appearance and native accessibility. No dashboard or main window is needed.
4. **UUID identity and metadata-only profiles.** Display names never become paths. Names accept compound emoji/language joiners within the existing character/byte limits, are NFC-normalized, trimmed and compared case-insensitively with a fixed locale. Duplicate names are rejected with an error rather than silently changed. There is no authorization boolean or fake active checkmark.
5. **Transactional cooperating writers.** A storage actor isolates I/O; nonblocking flock covers other processes; every mutation reads fresh disk state. A private mkstemp file is fully written and synced before atomic rename; no fallible chmod follows commit. A previous-version backup protects normal interruption. Killed-writer temporary files remain private and are never automatically promoted. Unknown schema, corruption and symbolic links fail closed. Explicit recovery preserves damaged bytes. The schema is bounded by 1 MiB, not by an arbitrary two-account cap.
6. **Remove record and remove data are distinct.** Stage one implements only record removal, with a confirmation explaining data retention. A future data-erasure feature needs a second confirmation and a credential-aware retention policy.
7. **Existing authentication stays in place.** Installation discovery reads app bundle metadata only. Safe import is deferred; no auth.json copying, account logout, Keychain access, browser cookie access or global environment changes.
8. **Only useful settings now.** Launch at Login uses SMAppService; manual installation location is saved in UserDefaults. Names always appear. Launch-after-switch is omitted until switching is real. Actual system registration is refreshed on menu/settings opening; pending approval is explicit. Login registration needs installed-app/relogin validation and was not toggled on the developer's system.
9. **Truthful test evidence.** XCTest tests are included. A standalone Swift executable also checks real temporary-filesystem behavior and test-only switching drivers when XCTest is unavailable. Its results are reported separately; it does not masquerade as XCTest or real Codex integration evidence.
10. **No publishing in stages one/1.5.** Local Git only; no remote mutation, push, release or signing-credential setup. The verified repository owner determines the bundle namespace. Ad hoc signing is explicitly development-only.

11. **Prepare before interruption, clean up after cancellation.** Test-only switching inspects the process and stages its environment before requesting quit. Finite exit waiting is a future driver contract. Controlled per-stage errors and a separate cleanup task prevent cancellation from silently leaving a mock transaction half-applied. Neither mock success nor a new PID enables real UI switching.
12. **One check command, honest skips.** Local Command Line Tools run real executable scenarios and build both app configurations. CI requires XCTest/native Xcode execution with an explicit per-job `DEVELOPER_DIR`; this does not change the developer machine's system selection. Xcode 16.4 is listed on the [official macOS 15 runner image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-Readme.md); remote execution remains unverified.
13. **Allowlist local packaging and diagnostics.** Rebuild bundles from known inputs, strip Release debug data, and package only the app/Applications shortcut. Diagnostics read metadata without initializing it and never emit account names. DMG creation and read-only mounted inspection are local evidence only, not notarization or public release acceptance.

14. **Conservative activity safety.** Unknown is never Idle. Use the metadata-only tri-state policy, native Cancel/Switch Anyway warning and a fresh check after consent and staging. A documented protocol is not proof of external Desktop coverage; default to Unknown on every attempt. Keep this mandatory for the first public switching release. See [verified mechanisms and limits](SAFE_SWITCHING.md).
15. **Original pixel artwork, native tint.** Maintain one small Swift master for app exports and a separate monochrome menu template. Preserve the existing asset catalog and explicit SwiftPM packaging allowlist; add no graphics dependency.

16. **Conditional environment-isolation candidate, no credential swapping.** Stage 2.0 recommends immutable per-profile CODEX_HOME plus Electron userData and sequential official launches. Installed overrides and matching-tag home-dependent keyring source support a disposable-account experiment, not production acceptance. Stable non-secret identity, complete Desktop storage, callback and update gates remain open. No production driver is added; see [evidence and permission boundary](ACCOUNT_ISOLATION.md).

17. **Stage 2.1 is non-actuating preparation.** A separate lab models A/B/A/logout/failure behavior and renders a manual handoff without executing Desktop commands, sending process signals or handling credentials. Protected-UID checks and allowlisted cleanup reduce accidental misuse; operator observations remain unverified. Run only the dedicated safe checks under the current authorization, preserving older crash tests for a separately permitted scope. See [the manual gates](ISOLATION_LAB.md).

## Stage 2.2 decisions

- Retain strict-user preparation and its protected UID. Add an explicit per-command guarded same-user mode in the existing research CLI, without any production UI enablement.
- Own only canonical `/private/tmp/codexswoop-lab-<UUID>` runs for this stage. Avoid modifying the current user's Library, default Codex roots, credentials or profile records. Persistent real-auth storage is a later decision.
- Prove environment delivery only through fixed own diagnostic processes, with a minimal incoming environment, interprocess lock, natural child exit and pending lease on failure/timeout. No shell or arbitrary executable; no signal actuator.
- Keep real executable resolution disabled in same-user dry-run output. First authorize and verify unauthenticated launch routing separately; only then consider two disposable-account official logins. Directory/PID existence is not isolation or account identity.
- Reuse the existing coordinator and ConservativeActivityChecker. Real identity, full Desktop activity coverage and exact owned-instance targeting remain production-driver gates. Preserve Unknown and native cancellation/renewed consent.
- Do not implement current-account import without supported identity and ownership proof. Prefer an untouched external reference, or separately authorized official reauthorization into a new profile. Never copy/move tokens or present local records as Connected.
- Provide safe regression mode that explicitly skips the two legacy own-worker crash checks. This is a documented partial run, not full-suite or XCTest acceptance.
- CONDITIONAL GO for preparation; no real multi-account acceptance or release claim. See [manual gates](SAME_USER_LAB.md).


## Stage 2.5 decisions

- Preserve profiles.json schema 1 and existing UUID/name records. Add a separate version-1 environment-reference sidecar under the existing lock and atomic writer; do not migrate real user data. Metadata-only link and disconnect never copy auth or remove environments.
- Model standard external, isolated external, managed and temporary research references separately from runtime instance/account proof. Unknown identity remains Verification required; Connected/Active require fresh matching proof and are not persisted.
- Reuse AccountSwitchingCoordinator and its native tri-state warning handler. Keep ConservativeActivityChecker and an unavailable identity verifier. Compile native lifecycle off independently of UI state.
- Prepare a reviewed-build, structured Launch Services driver, stable generation/directory ownership matcher and targeted NSRunningApplication normal quit with bounded observation and no signal escalation/retry. Synthetic tests do not authorize real process use.
- Use sequential management of a confirmed additional instance as the minimum lifecycle scope. The primary is reference-only, never an automatic quit target. Full primary/additional foreground switching remains an open product gate.
- Do not relocate authorized temporary A. A later persistent environment requires separately authorized official sign-in to the same existing free account, leaving A intact. No third account or OS user is demanded.
- After any delivered lifecycle request, report recoveryRequired rather than pretend external state was transactionally restored. A future identity adapter and real two-account acceptance remain critical gates.
- Keep localization, compact Settings, pixel DMG presentation and public README work recorded and deferred. See [ACCOUNT_BINDING.md](ACCOUNT_BINDING.md) for current evidence, the GUI-validation limitation and exact next permission boundary.

## Stage 2.6 decisions

- Prefer verified activation of a running instance over closing it. Retain one coordinator and distinct strict strategy interfaces; no launch/quit fallback from an activation failure. Standard primary lifecycle stays prohibited.
- Do not promote experimental workspaceRouting to stable user identity. Keep an unavailable native reader until supported subject semantics, owned transport and explicit live-query approval exist. Manual observations never mint runtime proof.
- Prepare empty persistent storage through the existing actor/lock/atomic writer and a separate pending catalog. Never move authenticated A or replace its reference during preparation; retain incomplete directories on failure.
- Redact public local trial identifiers after retaining private originals in ignored build/research. Audit only Git candidates, never scan ignored user credentials. No commit or publication without separate authorization.

## AS-001 decisions (AgentSwoop)

- **Rename the product, not the Codex engine.** The app, bundle identifier, Xcode project and
  documentation become AgentSwoop. `CodexSwoopCore`, its file names, lock files and test-fixture
  keys stay, because they are the Codex provider's engine and its on-disk contract.
- **New bundle identifier, separate app.** `io.github.cbrwvy.agentswoop` gives AgentSwoop its own
  preferences and login item, so `CodexSwoop.app` remains a working rollback.
- **Adopt the Codex store in place.** Managed Codex environments are validated against the
  CodexSwoop root, bound to device/inode identities and contain sign-in data. Moving or copying
  them would risk authentication and break validation, so migration backs up metadata only and
  records the adopted root. AgentSwoop's own data lives in its own folder.
- **Providers declare capabilities.** A closed capability list with supported / experimental /
  unsupported and a reason per provider. Authentication isolation is claimed only where the
  vendor documents it (Claude Code's `CLAUDE_CONFIG_DIR`).
- **One launch policy.** `LaunchService` makes every click a real attempt, coalesces repeated
  clicks, treats attempts older than 30 seconds as abandoned, re-detects on every click and never
  terminates anything. Codex plain Open uses it directly, so an unresolved review in the old
  coordinator no longer blocks opening; Close Others & Open keeps the coordinator.
- **Claude Desktop isolation is experimental.** `--user-data-dir` is honored by the installed app
  but undocumented; URL-scheme sign-in callbacks and the per-app Keychain key are shared.
  AgentSwoop shows a one-time explanation and never reports sign-in isolation as verified.
- **Claude Code sessions open in the user's terminal** through an owner-only `.command` launcher.
  AgentSwoop does not embed a terminal or manage session lifetimes.
- **No live second Claude Desktop instance during development.** It could interfere with the
  active Claude session (deep links, shared caches). That acceptance step is documented as a
  manual procedure.

## AS-002 decisions (AgentSwoop 2.1)

- **Codex version mismatches inform, they do not block.** Codex updates frequently and the Open
  path's safety comes from ownership and directory identity, not from the version. Unknown
  versions only lose Close Others & Open, the one path that terminates processes.
- **Notices are shown once.** The Codex version note is remembered per build; the Claude Desktop
  sign-in guide per profile. Both can be found again in Settings.
- **Embedded Claude Code is reported separately.** Passing `CLAUDE_CONFIG_DIR` to Claude Desktop
  is not proof that its Code tab honors it. Static evidence supports it; it stays Experimental
  until the manual check confirms it.
- **No automatic second Claude Desktop instance.** Starting one could not be shown to be safe for
  the Claude session running this development work (URL-scheme callbacks, shared Keychain key,
  updater), so it remains a manual acceptance step.
- **Legacy CodexSwoop is quit only on request.** It is the rollback, so AgentSwoop never quits or
  removes it automatically, during installation or otherwise.
- **Account labels are user-entered.** AgentSwoop cannot read the signed-in account without
  touching private data, so the user types an optional note per profile.

## AS-003 decisions (AgentSwoop 2.1.1)

- **Version independence is permanent.** "Application versions are informational metadata, never authorization gates for otherwise valid operations. Operational safety is determined by actual runtime capabilities, verified process ownership, storage isolation and validated execution targets." This replaces the AS-002 decision that
  version mismatches inform and that unknown versions lose Close Others & Open.
- **No version notices.** Versions remain visible in Settings and diagnostics; nothing asks the
  owner to acknowledge an application update.
- **Journal fingerprint kept, never compared.** The opening journal format keeps its build
  fingerprint field (constant for every version) so existing journals stay readable; recovery no
  longer compares it, so an update between an operation and its recovery cannot block recovery.
- **Wire-protocol check is not a version check.** The dormant, disabled Codex usage transport
  still refuses a JSON-RPC schema it cannot parse (protocol fingerprint); the CLI version it used
  to compare is now informational. If live usage is ever enabled, replace the fingerprint with
  runtime schema negotiation.

## AS-004 decisions (AgentSwoop 2.2.0)

- **Usage is back, with a different design.** The AS-003 note about enabling usage "with runtime
  schema negotiation" is superseded: the Codex reply is parsed leniently and nothing is gated on a
  version or fingerprint. The old Desktop-connection and identity-anchor design stays closed.
- **Old code left in place, unused.** `UsageCoordinator`, `BlockedAccountUsageProvider` and their
  tests in `CodexSwoopCore` / `ProfileManager` remain for rollback of the old design but no longer
  feed the interface. Removing them is a separate cleanup.
- **Claude is opt-in per profile.** The only supported source is the `statusLine`; AgentSwoop does
  not start Claude, call an API or infer numbers. Refresh re-reads the cache only.
- **Desktop support is not claimed.** The capability is experimental until a signed-in Desktop Code
  session is observed running the helper.
- **Unverified beats wrong.** Two profiles on one account both show Unverified.
- **Not adopted from lmonitor:** global cache, automatic settings edit, DeepSeek key use, egress
  probes, Homebrew, menu bar indicators (see [LMONITOR_REVIEW.md](LMONITOR_REVIEW.md)).

## AS-005 decisions (AgentSwoop 2.2.1)

- **Popover width 464 pt** (was 320 pt, +45 %). Chosen from the usage block: its four fixed columns
  are 278 pt wide, the profile row needs name, plan, running dot, Open and menu columns, and 464 pt
  keeps "New Session" / "Novyj seans" untruncated in EN, RU and UZ. The width is clamped to the
  visible screen width minus 24 pt (never below 372 pt) and the popover content size is clamped to
  the screen's visible frame again when it is shown. Fonts are unchanged.
- **One scroll area.** Codex and provider sections share one scroll view that shrinks to its
  content and scrolls above min(560 pt, screen height - 230 pt); the old per-section height
  estimates are gone.
- **Provider headers** show icon, name, profile count, an orange "Not installed" tag when needed and
  Add. The version is a tooltip and stays in Settings > Applications. It never gates anything.
- **Short statuses.** `UsageRowModel` carries `shortMessage` / `shortFreshness` for the menu next to
  the full `message` / `freshnessText` for tooltips and Settings. Every state still has both.
- **Six-provider fixtures** are drawn from the production row components in
  `Tests/UI/LayoutFixtureChecks.swift`; no fake provider is registered.
- **Set-up state is read from AgentSwoop's own setup record**, not from the usage switches, so the
  profile menu offers Remove (not Set Up) even while monitoring is switched off.
