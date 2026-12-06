# Stage 5.1.4 — Historical association alias grouping

Date: 2026-10-14 (Asia/Tashkent). Scope: read-only installation evidence and
synthetic tests only. Installation, legacy bootstrap, real profile/association
writes, installed-app lifecycle actions, official Codex lifecycle/activation,
Check Result, account/credential access, commits, tags and publication are excluded.

## Changed files

- `Sources/CodexSwoopCore/InstallationAssociationGrouping.swift` — new internal
  provenance, observation, canonical grouping and validation types.
- `Sources/CodexSwoopCore/InstallationProcessPreflight.swift` — opaque grouped
  report retaining both complete samples and per-reference evidence; aggregate
  counts/group indices; installation session observation capture.
- `Sources/CodexSwoopCore/NativeDesktopSystem.swift` — installation-only collector
  and read-only catalog provenance acquisition; optional evidence capture in the
  existing observer, active only for an installation preflight session.
- `scripts/installation-process-preflight.swift` — current no-argument native
  preflight API and anonymized reference/group summaries.
- `Tests/CodexSwoopCoreTests/ReadinessTests.swift` — 26 new grouping regressions
  and synthetic evidence fixture; existing tests retained.
- `Tests/CodexSwoopCoreTests/OpeningSafetyTests.swift` — one new regression proving
  successful grouping cannot settle pending recovery; existing tests retained.
- `docs/STAGE_514_REPORT.md` — this handoff and validation/release-plan boundary.

The public installation method acquires current metadata through read-only
ProfileStore observers itself. Callers cannot label arbitrary references as
historical aliases or supply a filtered reference list.

## Grouping and retained evidence

Each distinct reference is independently revalidated and observed through the
existing descriptor, DesktopOwnership, native identity and live-signature checks.
All references are revalidated again after observation. Complete selected official
process-tree rows, original descriptor counts, exact DesktopInstances, metadata
catalogs/revisions and source provenance stay private in RAM in the opaque report.
An exact duplicate association occurring in multiple sources retains all source
occurrences; an ID with different association metadata refuses instead of being
silently skipped. No live metadata is changed or historical record discarded.

Cross-reference overlap is checked for both roles and every reference, including
unobserved retained references. A group with multiple references is eligible only
when both canonical paths and full directory identities (device, inode, owner,
permissions) agree in their original roles, every reference is Standard External
with current-defaults origin, exactly one current association owns the pair, and
all remaining references are retained-only and absent from active profiles/current
bindings. Every independent observation must agree on the complete DesktopInstance
and stable process evidence. An owner selects the comparison baseline; there is
no arbitrary selection among historical records.

Unbound retained/prepared singletons remain in the report when unobserved. If such
an environment is observed running, installation refuses. Multiple retained-only
aliases without a current owner cannot be used to manufacture a verified group.

The unchanged DesktopInstanceInventory validator is applied internally to the
verified group owners for unique main PIDs, environment IDs, disjoint related
members and complete native-instance coverage. Partial/nested/cross-role overlap,
two active owners, a main matching independent pairs, unknown native instances,
missing descriptors, conflicting/stale metadata or inconsistent instance evidence
continue to refuse. The report exposes only aggregate counts and numeric group
indices; it exposes no lifecycle inventory, account proof or native handle.

## Stability and security boundaries

Each native call collects two sequential bounded snapshots using the existing
five-second observation deadlines. The same terminal-witness session spans all
samples. Full selected process topology/generations and native PIDs must agree
within collection; reference metadata is reread between and after snapshots;
build/signature fingerprints are checked at both ends of each collection. The
report is returned only if the two snapshots agree. The helper calls this twice
and compares the reports again: four complete snapshots, no polling loop.

Rows are canonicalized by process PID before comparison. Exact generations,
parents, roles, membership, native launch dates, root evidence presence and build/
terminal evidence must be stable. Positive descriptor counts may fluctuate while
remaining positive, as in the existing ownership resolver. Both original raw
count samples remain stored privately; stability equality does not equate counts
with process identity. Unrelated user-process rows with no official ownership role
are excluded from retained installation evidence.

The ordinary collectInstanceInventory block, descriptorCounts, live-signature
validator and lifecycle/recovery implementation blocks retain their pre-stage
bytes. Open Separately, Close Others & Open, coordinator policy, durable recovery,
pending quit proofs, ProfileStore, root directories and credential/account policy
were not changed. Ordinary inventory still rejects duplicate alias attribution
and follows the strict zombie path. Installation reports cannot satisfy recovery
or grant account identity/Usage/activation authority.

## Synthetic regressions

The 26 new grouping tests cover independent current pairs; three historical aliases
with all five references and duplicate registry provenance retained; unobserved
retained-only visibility; observed retained-only refusal; two current owners;
active-profile aliases; incompatible kind/origin; one main using independent pairs;
partial/nested/cross-role overlap; equal paths with different filesystem identity;
conflicting complete instance evidence; conflicting duplicate reference IDs;
missing active profile metadata; incomplete home/Electron/backend descriptors;
unknown native instances; PID reuse within a snapshot; generation changes between
snapshots; descriptor enumeration order; positive count variation with original
counts retained; changed evidence presence; build/signature fingerprint drift;
changed/disappearing terminal witnesses; unchanged strict lifecycle refusal; and
fresh stale-directory rejection using disposable directories.

The additional recovery test creates a pending operation in a temporary store,
constructs a successful two-group/five-reference installation report, and verifies
unchanged journal/watermark bytes, pending operation, recovery-required coordinator
state and zero synthetic effects. The prior terminal-witness and historical pending
quit regressions remain present and must also pass. All processes/stores used by
tests are synthetic/disposable; no native Codex observer is invoked by these tests.

## Validation

Both mandatory complete pipelines finished successfully on the final Stage 5.1.4
implementation. A SHA-256 comparison on resume confirmed that none of their
validated source/test/helper inputs changed. They were not redundantly rerun.
The separate Xcode process finished normally with exit 0.

| Gate | Result | Evidence under build/stage514/ |
| --- | --- | --- |
| ./scripts/check.sh --require-xctest | PASS, exit 0 | full-check-required.log |
| ./scripts/check-xcode.sh, separate sequential invocation | PASS, exit 0 | full-check-xcode.log |
| CoreChecks | 532 passed, 0 failed | full-check-required.log |
| SwiftPM XCTest | 96 tests, 0 failures | full-check-required.log |
| Native hostless XCTest, both runs | 96 tests each, 0 failures | both full-check logs |
| New regressions | 26 grouping + 1 pending-recovery regression passed | focused.log and both full-check logs |
| Python isolation/security fixtures | 95 tests, 0 failures | full-check-required.log |
| Universal native Debug / Release / Archive | arm64 and x86_64 checks passed in both runs | both full-check logs |
| SwiftPM Debug / Release and native local signatures | PASS; disposable ad hoc copies only, no public signing | full-check-required.log / full-check-xcode.log |
| Localization | 380 complete EN/RU/UZ-Latn keys, 1145 forms | full-check-required.log |
| Initial security scan on tested stage inputs | 0 findings, 170 worktree / 160 index candidates | full-check-required.log |
| Resume lint, including new parallel shell scripts | PASS | resume-lint.log |
| Resume security scan of combined working tree | 8 REVIEW findings; unresolved, listed below | resume-security-worktree.log |
| Resume staged security scan | 0 findings, 160 candidates | resume-security-index.log |
| Fresh real-Mac read-only installation preflight | PASS; two groups, five references, unknown=0 | final-live-preflight.log |

The reviewer follow-up reused the unchanged validated module and fixtures in an
ignored one-shot helper. It freshly confirmed six source occurrences across five
references, refusal to join a running group when a retained alias has no positive
evidence, and retention of original descriptor counts while positive counts vary.
The conflicting duplicate-metadata case already passed in the full XCTest runs.
No production or tracked test source was changed to repeat these checks.
Evidence: audit-followup.swift / audit-followup.log.

The earlier preflight helper link had conflicting default macOS minimums. It was
recompiled with explicit target arm64-apple-macosx14.0 against the same validated
core objects. The final compile log has no warnings; vtool reports minos 14.0 and
SDK 27.0. This confirms its build settings, not runtime acceptance on macOS 14.
Evidence: installation-process-preflight-compile-final.log / preflight-mach-o.txt.

## Fresh real-Mac preflight

One detached helper was run after all compilation and full test processes ended.
It performed four complete bounded snapshots (two internally repeated native calls),
with independent mandatory checks for every reference and report equality. The
fresh result was:

| Metric | Observed result |
| --- | --- |
| Verified active canonical environment groups | 2 |
| Official main generations | 2 |
| Backend generations | 3, stable within this preflight |
| Original distinct references / historical aliases | 5 / 3 |
| Confirmed terminal zombies | 1 |
| Unknown or ambiguously owned active instances | 0 |
| Root identities, metadata and full report stability | PASS |
| Legacy journal initialization state | Uninitialized; neither journal file was created |

| Reference | Canonical group |
| --- | --- |
| A | 1 |
| B | 2 |
| C | 1 |
| D | 1 |
| E | 1 |

All five references remain represented; A/C/D/E are the verified Standard External
pair with one current owner, B is the separate Managed pair. Native/process/root
and signature evidence passed on the current Mac. Backend count is now three,
where Stage 5.1.3 observed six. The current Mac was not assumed unchanged across
the pause; only the fresh observations were used, and generations were stable
within the bounded preflight. No claim is made about why older backends disappeared
or about equality of anonymized historical labels across separate runs.

The ordinary strict inventory still returned processChanged, as expected for the
separate strict zombie path; it was not changed or converted to a grouped lifecycle
inventory. The installation-only path passed its stronger repeated group checks.
No recovery was resolved, no bootstrap/operation lock was created, no historical
reference was deleted and no lifecycle action or installation occurred.

## Preservation and release decision

The pre-resume SHA-256 comparison verified exactly the five listed changed existing
implementation/test/helper files, plus the two listed additions. Prior Stage 5.0–5.1
code, resource and project work remains preserved; the ordinary inventory,
descriptor, signature and lifecycle/recovery blocks retain their earlier bytes.
On resume all 128 files in the validated-code manifest still matched. HEAD and
index remain unchanged. Evidence: preservation.json / validated-code-sha256.json.

README and the separately listed documentation/release tooling were changed by the
parallel agent while this work was paused. They are not attributed to this stage
or overwritten to restore the older baseline. All twelve explicitly protected
parallel files were hashed at resume and remained unchanged during this handoff.
The untracked .idea directory was also left untouched.

CodexSwoop 1.0 targets Apple Silicon M1 and newer with an arm64 public DMG. macOS
14+ is the target minimum subject to runtime confirmation; Intel support is not
required. Real Usage Monitoring and automatic technical ChatGPT account identity
verification move to 1.1. No new features were added. Current Universal build
scripts/checks remain unchanged and passed. Final packaging, Developer ID and
notarization are separate work; no public packaging/signing was performed here.

## Parallel work and unresolved combined-tree audit

Stage 12 added/updated the approved English README, docs/GETTING_STARTED.md,
docs/USER_GUIDE.md, docs/TROUBLESHOOTING.md and docs/assets/screenshots/. These files
were preserved exactly. Stage 9.1 added scripts/package-release-dmg.sh,
scripts/release_artifact.py, scripts/validate-release-artifact.sh,
Tests/ReleaseTooling/test_release_tooling.py and docs/DISTRIBUTION.md. The other
agent reported 18 synthetic tests and a test DMG. Those are reported peer results,
not independently accepted integration/public-release evidence in this stage.
No release packaging script was run here.

The current combined-tree baseline scanner returns eight REVIEW findings:

- .idea/.gitignore — outside-baseline-allowlist
- .idea/codexswoop.iml — outside-baseline-allowlist
- .idea/go.imports.xml — outside-baseline-allowlist
- .idea/modules.xml — outside-baseline-allowlist
- .idea/vcs.xml — outside-baseline-allowlist
- docs/assets/screenshots/codexswoop-overview.png — unexpected-file-extension
- docs/assets/screenshots/recovery.png — unexpected-file-extension
- docs/assets/screenshots/settings.png — unexpected-file-extension

These are actual scanner policy-review failures, not reported secret matches and
not ownership/preflight failures. The scanner and protected assets were not changed
to hide them. The earlier zero-finding scan cannot be substituted for acceptance
of the newly combined working tree. A separately scoped integration review must
resolve editor-file Git scope and the reviewed documentation PNG audit policy,
preserve the approved assets, and rerun the affected security checks. The untracked
editor files were not opened or deleted by this stage.

## Installed application and safe installation handoff

The installed Swoop bundle was not replaced, quit, restarted or activated by this
work. Its current recovery UI/running status was not independently inspected here;
there is no claim of a clean historical result. A visually disappeared warning
cannot prove the old operation or initialize the new journal. The fresh helper only
established legacy journal-file absence and current process/root ownership.

The future procedure must follow Durable Opening Recovery's separately authorized
update sequence: document the older operation's safe outcome (or stop for an agreed
investigation), verify installed/candidate identities and allowlisted backups,
review the exact catalog digest for an explicitly authorized narrow legacy bootstrap,
verify both journal files/revisions and unchanged metadata, then perform only the
separately authorized Swoop replacement with rollback copies and startup/journal
verification. No step is performed or authorized by this report. Official Codex,
account/environment roots and authorization data must stay untouched.

## Decision

**B. BLOCKED** for an unconditional installation handoff from the current combined
checkout: its security scan still has eight unresolved REVIEW findings. The
installation-only implementation, mandatory pipelines on its unchanged final
sources and fresh real-Mac preflight are complete and PASS; there is no remaining
association-grouping/ownership blocker. The minimal safe next step is the separate
integration review of these eight findings, without rewriting the approved docs,
deleting references, loosening process gates or performing installation. After
that review passes, legacy-transition and installation authorization remain separate
explicit user decisions.

Even a successful installation process preflight does not settle the older
installed Swoop's volatile recovery or authorize legacy initialization, app shutdown
or bundle replacement. A separately reviewed Stage 5.1 installation procedure and
new explicit user authorization remain required. This stage stops at the report.
