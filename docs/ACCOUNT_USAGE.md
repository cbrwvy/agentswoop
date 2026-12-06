# Account Usage Monitoring — Stages 3.2 / 3.2.1

> **Superseded in 2.2.0 (AS-004).** Usage is now read per profile through `codex app-server` and the
> Claude Code `statusLine`, with attribution proven differently; see [USAGE_MONITORING.md](USAGE_MONITORING.md).
> The Desktop-connection design below stays closed, and the `UsageCoordinator` /
> `BlockedAccountUsageProvider` code it describes is no longer used by the interface.

Status: **safe implementation complete; NO-GO for live account reads**. No live account method, existing-process connection, App Server launch, official Codex lifecycle/activation, credential access or installed-app replacement was performed. Usage and switching production gates remain closed. Synthetic success is not account acceptance.

## Official protocol review (2026-10-12)

Reviewed current official `main` at `6e5f665feb9b71e1500a5721036fbdb8e871f4b0` and the project's previously matched source revision `740e5af33c71225640e0c1c1555c514c2c93ab74`. The downloaded account wire and plan source files are byte-identical across those revisions. This is source compatibility evidence, **not binary equivalence or permission to connect**. A fresh read of the installed Info.plist confirms 26.1007.21159 / build 20052. The prior backend manifest review concerns 0.162.0-alpha.17.2; no binary equivalence or live capability probe was performed. See [identity evidence](ACCOUNT_IDENTITY.md).

| Method | Official role | Stage 3.2 behavior |
| --- | --- | --- |
| `account/read` | Authentication/account information; optional experimental workspace routing | Never called; blocked identity reader remains default |
| `account/rateLimits/read` | Fetch backend usage snapshot | Never called; injected fictional provider only |
| `account/rateLimits/updated` | Rolling notification, potentially sparse | No subscription; synthetic parsing/merging only |
| `account/updated` | Authentication/plan changes | Future lifecycle must invalidate identity, contexts, cache and in-flight requests |

The official [App Server documentation](https://learn.chatgpt.com/docs/app-server) describes remaining windows through `usedPercent`, duration in minutes and Unix reset seconds. `rateLimitsByLimitId` is the keyed view; legacy `rateLimits` is a single-bucket compatibility view. A client-owned stdio App Server is a separate process, not an existing Desktop connection. Documentation of stdio/WebSocket does not establish a supported, owner-proven way to attach to an arbitrary Desktop instance.

The reviewed [wire schema](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/app-server-protocol/src/protocol/v2/account.rs) provides optional response `accountId`, optional primary/secondary windows, optional plan, and independent credits/spend-control fields. `RateLimitWindow.usedPercent` is an integer at this App Server boundary; conversion already rounds the core numeric value. CodexSwoop cannot recover discarded precision. The parser also accepts finite fractional numeric fixtures without additional display rounding. Unknown plans are omitted; reviewed [plan variants](https://github.com/openai/codex/blob/740e5af33c71225640e0c1c1555c514c2c93ab74/codex-rs/protocol/src/account.rs) are preserved only as metadata, never account identity.

The [current handler](https://github.com/openai/codex/blob/6e5f665feb9b71e1500a5721036fbdb8e871f4b0/codex-rs/app-server/src/request_processors/account_processor.rs) obtains authenticated HTTP context and performs backend usage requests, potentially an additional reset-credit lookup. `excludeResetCreditDetails` skips the detail lookup; `supportsLunaReserve` can allow experiment exposure and must not be enabled speculatively. Missing authentication, unsupported auth modes, empty responses and backend failures can produce errors. Neither this method nor account reads should be advertised as side-effect-free. `account/read` has an explicit refresh option, and [workspace discovery](https://github.com/openai/codex/blob/6e5f665feb9b71e1500a5721036fbdb8e871f4b0/codex-rs/app-server/src/request_processors/account_processor/workspace_routing.rs) can attempt unauthorized recovery. No auth refresh behavior was exercised here.

## Implementation and identity contract

`AccountUsage.swift` defines sanitized runtime models, typed states, decoder, memory cache, provider protocol and blocked default. `UsageCoordinator.swift` owns requests and lifecycle policy. Existing `AccountIdentityVerifier` supplies independent expected-identity anchors; its new `expects` query rejects an unexpected context before any read. `ProfileManager` owns one default-blocked coordinator, synchronizes association changes and exposes view state/manual refresh. A coordinator may be explicitly injected for synthetic integration; no runtime preference enables native usage. `AccountUsageView` is presentation only.

A `UsageContext` binds all of:

- Profile UUID and full current `EnvironmentAssociation`, including both canonical roots and directory device/inode/owner/permissions.
- Desktop main/related process generations, owner UID and launch identity.
- Independently established stable account identity plus independently expected backend usage account scope.
- Exact transport UUID and reviewed protocol fingerprint.

The stable subject and usage scope are separate equality-only SHA-256 keys. A workspace/account ID alone is not a stable user proof. Names, Plus/Free, human visual confirmation, matching directories and request labels never establish identity. No response learns or replaces an expected anchor.

Before usage, the provider must prove current root identities, process ancestry/ownership/generations and connection ownership; the existing verifier must produce fresh matching proof; ownership is rechecked after verification. Reply source, expected scope and body `accountId` must match. Identity and ownership are checked again after the reply, and the in-flight token/current context must still match before cache insertion. The provider and identity reader must use the **same proven connection and auth owner**. Supplying unrelated readers is not a production transport implementation. No native adapter currently meets this contract. Stage 3.2.1 explicitly distinguishes Desktop backend evidence from owned App Server evidence: both the verifier and coordinator reject the latter for this Desktop-scoped context. The protocol foundation and exact native blockers are documented once in [ACCOUNT_IDENTITY.md](ACCOUNT_IDENTITY.md).

Any association, account, generation, transport, protocol or owner uncertainty must call `invalidate`. Removed/rebound profiles cancel attempts. Late results cannot repopulate either the original profile or a newly selected profile. Fatal verification/auth/protocol failures purge the profile cache and halt refresh until a new independently verified binding. There is no cross-profile fallback. Cache insertion also rejects a payload scope inconsistent with its destination context.

## Data and categories

`remaining = clamp(100 - usedPercent, 0...100)`. Finite out-of-range percentages clamp consistently in text and bar; booleans, strings, missing used values, nonfinite numbers, invalid durations and invalid reset timestamps fail validation. No missing data becomes 100%. No token estimate is used.

Only duration 300 is labelled `5h`; only 10080 is `Weekly`. Other positive durations show actual minutes, absent duration shows `Unknown window`. Missing reset is explicitly unavailable. The `codex` bucket is primary; every other identifier stays separate under Additional limits. Percentages are never added. Credits, spend-control `remainingPercent`, reset-credit actions, banners and token summaries are discarded rather than presented as quota windows. Reset expiry marks old values stale; it does not imply restored quota or permission to use Codex.

Full snapshots replace all buckets and prefer a present keyed map, even an empty one. Sparse updates require an existing same-context snapshot and a fresh, independently attested reply account scope; they never inherit ownership from cached data. Omitted windows retain their value **and original observation time**. Explicit null windows clear conservatively. Missing/null plan metadata retains the previous known plan in a rolling update; unknown non-null plans clear it. A new full read clears absent metadata. Notifications without sufficient scope evidence cannot be assigned; a future authorized controller should mark them unverified and request a fresh full snapshot only under its approved refresh policy. There is no live notification listener in this stage.

## Refresh and memory cache

Default Refresh is disabled with an explanation and performs zero provider/source/identity I/O. With an explicitly injected synthetic provider, manual refresh is functional. One in-flight attempt per profile is deduplicated. Initial requests show Loading; subsequent requests show Refreshing with only that context's still-fresh cache. Errors are sanitized, never raw transport messages.

Coordinator defaults: 10-second timeout, 5-minute freshness, 7-minute polling interval, exponential 30-second backoff bounded at 15 minutes. A finite server retry delay is bounded at the same ceiling. Automatic attempts stop per profile after three failures; fatal identity/auth/protocol failures halt immediately. Manual refresh honors backoff. An explicit application-lifecycle owner must start/stop automatic refresh; view creation never does. The shipping manager never starts it. A deadline settles UI even if a defective provider ignores cancellation; the late response is rejected. A future real provider must enforce its own transport deadline and cancellation to release resources.

`UsageCache` is memory-only, stores sanitized windows/plan/timestamps/equality keys, provides per-profile and all-cache clearing, and expires on relaunch. No new permanent store or permissions are needed. No raw account response, email, credentials, token, cookie, URL or header is persisted or logged. Unchanged sparse windows do not get a new TTL. Error views retain last-successful-update time even when expired values are hidden.

## UI and validation

Each existing profile has a compact Usage section below its account actions: thin coral remaining bars, secondary labels, reset tooltip, trusted plan and successful-update time. Non-current values use a neutral tint and explicit state. The ten states are Loading, Available, Refreshing, Unavailable, Verification required, Authentication required, Stale, Error, Rate limited and Unsupported protocol. No percentages appear when identity is unverified. Long names truncate; the bounded account list scrolls vertically. Additional categories are disclosed separately. VoiceOver labels say quota remaining and reset availability; actual VoiceOver interaction remains unrun.

Validation commands:

```sh
./scripts/check.sh --safe-process-checks
./scripts/check-usage-ui.sh
CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang" swift scripts/check-icons.swift --bundle "$PWD/build/debug/CodexSwoop.app"
CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang" swift scripts/check-icons.swift --bundle "$PWD/build/release/CodexSwoop.app"
```

Validation result: **307 executable Swift checks passed, including 53 existing Usage checks and 26 transport/identity-boundary checks; 91 Python tests passed**. Debug and Release SwiftPM builds passed.

Executable checks cover parsing/precision/normalization, missing fields, dynamic buckets, sparse semantics, independent identities, parallel accounts, wrong/missing scope, source evidence, rebindings, PID reuse, protocol/transport changes, cancellation, late/noncooperative responses, timeout, errors/backoff, bounded auto retries, cache poisoning, expiry and zero permission. Four XCTest methods are included; full Xcode is unavailable in this environment, so XCTest/native Xcode builds are not claimed. Two legacy force-termination worker checks remain deliberately skipped in safe mode.

Offscreen SwiftUI tests render ten states plus weekly-only, two fictional profile cards, long names, 240/308-point widths and Light/Dark (44 PNGs). They create no windows and prohibit activation. Render sizes and output are checked; representative images are visually inspected. This is component/UI-state evidence, not native menu interaction, keyboard or VoiceOver acceptance. Synthetic UI numbers are labelled fictional and never injected into real profiles.

Local Debug/Release SwiftPM bundles and Dual Spark resource/signature validation are required. Real metadata and all resource fingerprints are compared with the stage preflight; Primary, Work at revision 3 and unbound A are retained. Stage 3.2 evidence remains under ignored `build/research/stage32/`; Stage 3.2.1 evidence is under `build/research/stage321/`.

## Stage 3.2.1 transport boundary and next gate

Owned-child stdio is the documented candidate for future profile-scoped App Server work. `AppServerProtocolSession` implements synthetic-only JSONL framing, handshake, multiplexing, bounded deadlines, cancellation and retirement. `OwnedAppServerLaunchPlan` builds an explicit environment proposal without executing it. This is a protocol foundation, not a native adapter or account acceptance. `AppServerIntegrationPolicy.nativeEnabled` remains false, non-synthetic channels are rejected before initialize, and `NativeAppServerAccess` always rejects access. The shipped ProfileManager still uses its original blocked dependencies and never opens a connection or starts polling.

`OwnedAppServerAccountBoundary` implements the existing reader/provider interfaces with zero I/O and fail-closed results. It cannot fabricate a Desktop identity or `UsageSourceEvidence` from a child process. The coordinator rejects owned-child evidence and purges an existing Desktop cache before another usage read. No second monitor, cache, persistence layer, profile or identity enrollment was introduced. A correct account adapter remains blocked: the reviewed interface does not provide the required stable user subject, external Desktop ownership contract or atomic auth-owner generation proof. Missing accountId remains Verification required; matching usage scope is necessary but insufficient. See the [identity and transport contract](ACCOUNT_IDENTITY.md) for the comparison, evidence and exact blockers.

**NO-GO for live usage, opening admission and production switching.** The [three separately authorized trial steps](ACCOUNT_IDENTITY.md#controlled-first-live-trial--proposal-only) are connection, identity and usage, initially scoped to Managed Work at revision 3. Startup itself may access/refresh authorization and write state. With the currently reviewed identity fields the trial must stop at Verification required and never reach a usage request. A separately scoped transport-only diagnostic cannot certify an account or unlock Desktop actions. No live experiment is authorized by Stage 3.2.1.

Remaining backlog: EN/RU/UZ localization, compact Settings, styled DMG, truthful public GitHub README/Release, live account identity validation and safe switching E2E. Installed-app updates, distribution, commit and push remain separate decisions.
