# Safe Account Switching

Mandatory for the first public release with working account switching. Real switching remains disabled: authenticated identity and complete isolation are still unproven. Stage 2.5 binds the existing native confirmation presenter to the existing coordinator and adds a build-pinned driver whose native lifecycle remains compiled off. See [current adapter, tests and release gates](ACCOUNT_BINDING.md); fixture success is not Desktop acceptance.

## Evidence and limits (2026-10-11)

The [official App Server protocol](https://learn.chatgpt.com/docs/app-server) describes runtime thread statuses, turn lifecycle events, approval flags, loaded-thread enumeration and experimental per-thread background-terminal enumeration. Its transports include stdio, experimental TCP WebSocket and Unix sockets. These mechanisms describe a connected server's scope; starting another empty server does not establish that Desktop is idle. Background enumeration can include command/path fields, so it cannot be consumed indiscriminately under this feature's metadata-only rule.

Static inspection of installed `com.openai.codex` version `26.1007.21159` confirmed `thread/status/changed`, `waitingOnApproval`, `waitingOnUserInput` and a remote Unix-socket bootstrap in bundled application code. This is version-specific internal evidence, not proof of a complete, supported external read-only Desktop status connection. No server was started, socket connected, user history loaded or live Codex task inspected.

Cloud coordination does not prove remote execution: [local computer access](https://learn.chatgpt.com/docs/enterprise/cloud-local-access) can attach local execution to cloud work. Classify by verified execution location. A process being present, absent or using CPU cannot establish task activity or inactivity. Child/background ownership, freshness, pagination and complete coverage must be proven by a future bridge; lack of that proof remains Unknown. Detached work and other hosts cannot be assumed covered.

## Implemented policy

- **Idle:** fresh, complete evidence establishes no unfinished operations. No activity warning.
- **Busy:** fresh positive evidence of turns, approval/input waits or meaningful background operations. Show the required Busy warning and known counts; disclose partial coverage. Approval/input waits are subsets of tasks, not additional tasks. Cloud work is still unfinished; its continuation is not guaranteed.
- **Unknown:** missing/unverified connection, incomplete empty inventory, stale evidence or check failure. Never converted to Idle. Show a separate inability-to-verify warning.

`ConservativeActivityChecker` is the production default and always returns Unknown without I/O. No fixture data, PID heuristic, credential read or transcript parsing exists in production. `ActivityOperation` is a future metadata-only policy input; its assessment helper is not an implemented Desktop bridge.

The coordinator validates the target and generic interruption consent, inspects process existence for lifecycle ordering only, checks activity and requests specific consent, then stages the isolated environment. Immediately before graceful quit/launch it checks activity again. Every warning confirmation also triggers a fresh check. A changed non-idle result requires new consent; unchanged Unknown remains Unknown even when explicitly accepted. Consent is scoped to one attempt. Repeated state churn aborts after three confirmations per gate. Cancel is the native default button; Switch Anyway is explicit. Cancellation after staging requests rollback with an uncancelled cleanup task. The driver contract forbids automatic SIGKILL escalation and requires bounded exit waiting.

The native `NSAlert` presenter is bound by ProfileManager to the coordinator; the current disabled Switch Account action does not invoke it because identity and lifecycle gates remain closed. Omitting a confirmation handler fails closed for Busy/Unknown. The isolated Debug `--preview-switch-warning` flag shows only the genuine conservative Unknown warning and performs no switch, launch or quit.

## Release gate

Before enabling switching, bind the native confirmation handler to the verified driver, exercise the whole flow with disposable official accounts, and prove cancellation, rollback, identity, version compatibility and graceful exit. Until a full Desktop bridge is proven, retain the conservative warning on every attempt. A final recheck reduces the race with newly started work; no atomic quiescence/quit handshake has been established, so interruption-free switching is not promised. Never weaken the guard to make an unsupported version appear Idle.

## Tests

`./scripts/check.sh` runs 52 executable scenarios, including 16 safety scenarios: tri-state evidence, approval/input/background work, local/cloud counts, warning contract, consent, cancellation, check failure, repeated attempts, state/count changes, bounded churn and cancellation during confirmation. All switching drivers and activity sequences used to simulate operations are confined to `Tests/`; no real Codex process is operated by them. Full native Xcode/XCTest and real Desktop integration are separate acceptance gates.

Stage 2.0 adds an [account-isolation study](ACCOUNT_ISOLATION.md) and fixture checks showing that consent does not bypass environment/identity gates and that cancellation/failure retains the prior synthetic account. No Desktop bridge was connected; the production Unknown policy and disabled switching remain unchanged.

## Stage 2.6 strategy boundary

The same coordinator now has an activation-only branch. It validates and prepares, calls only the strict activation interface, then verifies the target identity. That branch does not call quit/launch or the activity checker; synthetic event assertions prove this separation. The native activation implementation is independently gated off and no real activation is accepted. A running protected standard reference may eventually use this branch; absence/ambiguity never triggers an automatic primary restart. No missing-window fallback exists.

Restart/launch continues to use all Idle/Busy/Unknown warnings, Cancel, post-consent/preparation rechecks and changed-status consent. Production activity remains Unknown without I/O. Do not infer Idle from an account response, process/window count or API method presence. Current evidence and first-test gates: [SWITCHING_READINESS.md](SWITCHING_READINESS.md). Use `./scripts/check.sh --safe-process-checks`; the default legacy command includes two own-worker crash tests outside this stage's no-force scope.
