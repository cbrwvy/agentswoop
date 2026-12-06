# Stage 5.1 — implementation and audit handoff

Status: local implementation and audit fixes complete; the required automatic
checks passed. Operational blockers and validation limits remain explicit below. No installation, commit, push, publication, real account write,
Keychain access, or official Codex lifecycle action is part of this stage.

## Recovery of the interrupted development run

The original two commits and the uncommitted Stage 5.0/5.1 work were retained. The
interrupted run's logs showed a completed successful pipeline, not an incomplete
implementation restart: 507 CoreChecks, 51 SwiftPM/native XCTest, 95 Python tests,
native universal Debug/Release/Archive and signatures, 204 setup renders with 12
accessibility checks, and 132 Usage renders. Those counts describe the pre-audit
candidate. The candidate was subsequently extended using the independent audit;
its final evidence must not be confused with those earlier results.

The exact Stage 5.0 baseline patch and original commit list were retained under
the ignored local `build/stage51/` evidence directory. An incremental comparison
against that baseline was used to preserve previous app/fixture/document changes.
The Xcode project was not replaced or regenerated.

## Findings checked against the code

| Audit item | Finding | Result |
| --- | --- | --- |
| Missing journal accepted as clean | Confirmed: the original reader returned nil on ENOENT without an initialization anchor. | Versioned journal/watermark pair; existing legacy metadata without the pair is blocked; missing/rolled-back/torn records fail closed. |
| Standalone/PID snapshot race | Confirmed: another metadata operation could finish between recheck and intent publication. | Current catalog digest and pending setup are checked synchronously under metadata.lock while publishing intent, with the operation lease acquired first. |
| Check Again proves activation success | Ownership proof establishes current safety, not historical foreground/window success. The prior UI did not explicitly say “Operation completed successfully,” but the distinction needed to be clearer. | Typed safeForNewOperation resolution, no openingResult from recovery, explicit localized safety text and explanatory Details. |
| Missing official build fingerprint | Confirmed. | Pending and latest settled evidence bind policy revision, official version/build, signing requirement/CDHash, archive hash and bundle-generation metadata hash. Drift blocks effects/reconciliation. |
| Recovery after boot/intent-only/unknown launch | Intentional conservative limitation. | Needs Review remains. A safe investigation procedure is documented; no timeout/reset/delete-journal escape is added. |
| PID and child-generation precision | ps lstart alone had only second resolution. | libproc microsecond start times are cross-checked with UID/parent/executable/UTC ps metadata; complete descendant generations are compared. |
| fsync and same-UID threat model | Absolute power-loss/tamper guarantees were not justified. | Explicit process-crash and filesystem boundaries, torn-pair refusal, and no absolute same-UID/full-snapshot rollback resistance claim. |
| Older installed app's volatile recovery | Cannot be reconstructed from new empty files. | Installed app and its Check Result were left untouched. Separate live resolution and separately authorized bootstrap/update remain required. |

## Implemented behavior

The root cause was process-local state in the coordinator, driver recovery scope,
dispatch ledger and UI review latch. The ledger never persisted its arrays.
`OpeningOperationJournal` now persists intent before native authority/effects and
each possible launch/quit/activation before dispatch. Existing process ownership,
association, signature/build, consent, unknown-instance and no-force-quit gates
remain in place.

The journal uses format 2 and a format-1 watermark. Watermark-first atomic writes,
file/directory fsync, store UUID, revision and exact-byte hash detect torn pairs,
single-file rollback and loss after initialization. Automatic bootstrap is limited
to empty new metadata stores. An older existing store requires a separate reviewed
bootstrap; the narrow API does not prove or resolve an older live operation.
The latest settled technical record lets a second Swoop explicitly recheck the
same operation after its owner finishes, without replaying it.

Startup and coordinator entry restore/block pending or invalid states. Check Again
acquires an exclusive lease, reconstructs an expired evidence-only scope and uses
read-only observations. It checks boot/build/catalog/association/process evidence
again before marking the journal settled. It never launches, closes, foregrounds
or authenticates Codex. Success of normal postflight, safety for a new operation,
and unresolved review are separate outcomes.

The menu has the short warning “Previous operation needs review.” and “Check Again.”
EN/RU/UZ-Latn are complete. Details shows the diagnostic section immediately;
visual inspection found that the previous native Form scroll proxy could leave it
outside the viewport, so the existing section is presented first when requested.

## Final verification

Final local verification on 2026-10-14 (Asia/Tashkent):

| Gate | Result | Local evidence under build/stage51/ |
| --- | --- | --- |
| ./scripts/check.sh --require-xctest | PASS; all required gates available | final-check-required.log |
| ./scripts/check-xcode.sh (separate invocation) | PASS | final-check-xcode.log |
| Final full CoreChecks | 532 passed, 0 failed | final-core.log |
| SwiftPM XCTest | 55 tests, 0 failures | final-xctest.log |
| Native hostless XCTest | 55 tests, 0 failures | final-check-xcode.log |
| Python isolation/security fixtures | 95 tests, 0 failures | final-check-required.log |
| EN/RU/UZ-Latn | 380 complete keys / 1145 forms; parameters and generated source checked | final-check-required.log |
| Setup/recovery UI | 204 Light/Dark renders; 12 AppKit accessibility tree checks; three localized native Escape modals | final-ui-setup.log |
| Usage UI | 132 offscreen renders | final-ui-usage.log |
| SwiftPM Debug / Release | PASS, packaged resources/plists/SDK stamps and local signatures | final-check-required.log |
| Native Universal Debug / Release / Archive | PASS, arm64 and x86_64 each verified | final-check-xcode.log |
| SwiftPM Universal Release | PASS, both architecture slices and package validation | final-swiftpm-universal.log |
| Local signatures | Native unsigned artifacts plus disposable ad hoc hardened-runtime copies passed deep/strict checks; SwiftPM bundles passed local ad hoc checks | final-check-xcode.log / final-swiftpm-universal.log |
| Security scan | 0 findings in 166 working-copy candidates; 0 in 160 current-index candidates; 30 ignore checks | final-security.log |
| Preservation | Both original commits, final source manifest and unchanged unrelated Stage 5.0 files verified; git diff --check clean | final-preservation.log / final-source-sha256.json |

The prescribed check.sh pipeline recorded 531 CoreChecks before the additional
pending-setup-gap regression was added. The separate final **full** CoreChecks run
passed 532 on the final source; final SwiftPM/native XCTest and Universal builds
also passed on that source. The source manifest remained unchanged through those
final checks. Earlier failed compile/test/sandbox attempts remain in local logs
for diagnosis and are not counted as passing evidence; no tests were disabled.

The native boot-session observation was also verified read-only outside the tool
sandbox; the identifier was neither logged nor saved. Sandbox refusal was not
replaced with a fake boot identity in production code. Test adapters explicitly
supply synthetic boot/build evidence.

All lifecycle tests use synthetic adapters, disposable QA processes and temporary
stores. Restart evidence consists of abrupt separate QA-process exit/relaunch and
a fresh ProfileManager reading a real pending fixture journal. UI evidence includes
native accessibility trees and visual inspection of the rendered warning/Details;
no installed-app restart, real account/official lifecycle acceptance, or spoken
VoiceOver acceptance is claimed. The optional live menu-bar-anchor check is not
included in the accessibility script invocation; that Stage 5.0 behavior was not
changed by this work.

## Unresolved operational states and limits

- Intent-only, an unobserved launch with no retained launcher/result, a changed boot,
  unknown ownership, build drift, missing/corrupt/future records and torn pairs can
  remain unresolved. The warning persists until sufficient evidence or a separately
  reviewed investigation/migration exists. No generic reset is available.
- Deliberate coherent rollback of the entire pair and all relevant metadata by the
  same UID, or full-volume snapshot restoration, needs an external trusted anchor
  for detection. No Keychain/server counter is introduced or implied.
- Abrupt QA-process exit is tested; physical power loss, failing hardware/storage,
  every APFS recovery mode, actual Mac reboot and every OS/hardware combination are
  not simulated. Universal compilation is not Intel/macOS 14 runtime acceptance.
- Local ad hoc signatures do not establish Developer ID distribution signing or
  notarization. Real account identity and lifecycle acceptance remain separate.
- The installed older Swoop's live recovery remains an explicit update blocker.

The complete architecture, crash ordering, investigation procedure and future
update sequence are in [Durable Opening Recovery](DURABLE_OPENING_RECOVERY.md).
Only after the operator resolves the older running app's result may a separately
authorized backup, reviewed legacy bootstrap and Swoop bundle update be considered.
This handoff does not authorize any of those live operations.
