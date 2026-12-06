# Stage 3.4: First real Open Separately preparation

Date: 2026-10-12. **Installed-app update and exercised UI: PASS. First real activation: NO-GO pending Accessibility permission and a confirmed AX window.** No real Codex activation, launch or termination occurred.

## Installed Release and backups

The latest Release was rebuilt from the current workspace, including a small read-only diagnostic entry for the installed app's own AX trust identity. All installed file hashes/sizes/modes match the reviewed Release. Strict deep code-signature verification passed. The executable SHA-256 is:

`e467eddda0f96c26289f58006ac136b4c8078af14ed285f7abe998a32549644b`

Version/build remain 0.1.0/1. This is local ad hoc signing, not Developer ID/notarization acceptance. No system rights, owner/group settings or Keychain were changed; sudo was not used.

Before replacement, the previous installed bundle was copied and verified by file hashes/modes and signature. Six existing Swoop metadata/lock files were snapshotted under the existing shared read-only lock into a private 0700 evidence directory with 0600 metadata files. The optional managed registry backup was absent and was not created. Both profiles, original UUIDs, Standard External Primary, Managed Work and association revision 3 were validated. Current and retained temporary A directory identities were checked with directory metadata only.

Only the exact installed Swoop was terminated normally, after fixed-field process UID/start/executable and native PID/bundle/executable/launchDate checks. No force termination was used. Bundle replacement used the previously reviewed atomic swap procedure with a verified staging copy and retained displaced bundle. A second small Release update installed the diagnostic mode after the standalone helper could not establish the app's permission status. Every replaced Swoop bundle was retained. Both replacements passed the same backup/metadata/official-process guards.

Private local evidence is under ignored `build/research/stage34/`: original and intermediate verified bundle backups, displaced bundles, original/current manifests, exact metadata backup, installation results, process snapshots, source audit, build/test/branding logs and read-only window reports. These are not publication artifacts or credentials backups. Rollback requires a separate decision; no metadata restoration or automatic rollback was needed.

## Actual installed UI

The GUI inspection selected `/Applications/CodexSwoop.app` by its exact path because other workspace copies share the same bundle identifier. The final installed app was left running.

| Item | Observed result |
| --- | --- |
| Primary and Work | Both real profile rows present |
| UUIDs and bindings | Exact metadata bytes/inodes/modes/mtime retained; revision 3 unchanged |
| Open Environment | Menu section present |
| Open Separately | Present, disabled; separate activation-only trial still required |
| Close Others & Open | Present, disabled |
| Launch Environment | Separate disabled item; no activation-to-launch fallback |
| Verify Account | Separate disabled technical action |
| Usage | Verification required; refresh disabled; no quota values shown |
| Product errors/crash | None visible in the exercised popover/menu scope |
| Dual Spark AppIcon | Exact installed ICNS/PNG assets passed decoding, size, geometry and payload checks; Finder/Dock icon presentation not independently inspected |
| Menu Bar | Correct Dual Spark appearance explicitly confirmed by the human |

The GUI tool captured the actual popover and disabled menus, without inspecting or activating any official Codex window. Physical Menu Bar appearance is human evidence, not an agent screenshot claim. Light/Dark, keyboard/VoiceOver and every other UI path were not reaccepted in this stage.

## Read-only process and window preflight

The existing NativeDesktopSystem and NativeWindowIdentity checks were reused. A new explicit `inspectEnvironmentWindow` entry calls the existing capture routine only; it does not call activation, launch, quit or permission-prompt APIs. Its evidence cannot open an effect gate. The installed app has an early `--window-ownership-preflight --profile <existing UUID> --revision 3` diagnostic mode. It inspects Swoop metadata without load/mutation, emits allowlisted ownership results, and exits without creating app UI or invoking the coordinator. The standalone inspection helper shares the same implementation.

The initial standalone helper reported no AX trust. This was not promoted into a claim about the installed app. The final preflight was therefore run through the executable inside the verified installed bundle, using the exact Work UUID from the metadata backup and expected revision 3.

| Evidence | Result |
| --- | --- |
| Existing Work association and directory identities | Verified |
| Reviewed official installation/version/archive/signature | Verified |
| Main/related process UID, PID/start generation, executable and live signature | Verified by the existing native observer |
| Positive use of both managed roots and backend ancestry | Verified by the existing ownership resolver |
| NSRunningApplication executable/bundle/launchDate | Verified by native observation |
| AX trust reported from installed app diagnostic | **False** |
| AX application element and concrete AX window | **Not confirmed**; adapter stopped on missingPermissions |
| Activation candidate | Work only, existing managed process; **not armed or authorized** |

No arbitrary window was selected and no window title, project, conversation content or screenshot of official Codex was inspected. AXIsProcessTrusted was called without a prompt; the capture routine stopped before querying AX windows. No retries followed either blocked preflight. Running the installed diagnostic after the standalone helper was an explicit check of a different permission identity, not an activation or fallback.

Three official Codex main processes existed before the update. Final fixed-field snapshots retain the same PID/UID/start/executable generations for all three, including the retained A instance. The current and reserve directory device/inode/owner/mode tuples remain equal. This proves the checked metadata/process continuity; current account authorization/content was not privately inspected and is not technically verified.

## Tests and boundaries

- 344 CoreChecks passed, zero failures, after the final diagnostic source change. The existing 37 environment-opening scenarios retain ownership, consent, stale generation/window/binding, cancellation, Usage/Close Others denial and no-fallback coverage. Two legacy forced-worker crash checks were skipped in safe process mode.
- 91 Python tests passed.
- Release app bundle built and strict deep signature verified; all installed file bytes/sizes/modes match the final Release.
- Installed branding checks passed: ten AppIcon slots, 16–1024px, decoded ICNS, exact bundled assets and independent 18/36px template masks.
- Formatting/shell/project checks passed. The candidate-only heuristic secret scan reported zero findings and 12 ignore checks passed. This is not a comprehensive secret detector or permission to publish.
- Full Xcode/XCTest, Intel/macOS 14 and native activation acceptance remain open. This stage did not rerun the already unavailable XCTest path or claim its success.
- Environment activation, global lifecycle, primary lifecycle and live Usage constants remain false. Account usage and App Server transport code were not changed or invoked. No account/read, rateLimits/read, credential/Keychain access, actual EnvironmentAssociation mutation, A removal, staging, commit, push or release publication occurred.

## Exact next step

The human must grant the verified installed **CodexSwoop.app** its Accessibility permission, if they choose to continue. Apple's documented path is **System Settings → Privacy & Security → Accessibility**; turn on CodexSwoop, or use the Add button to select `/Applications/CodexSwoop.app` if it is absent. See [Apple's permission guide](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac). This stage did not open/change those settings or request the permission through an API. The label may follow the system language; the required permission is AX access for Swoop, not Full Disk Access or permission for official Codex.

After the human reports permission is granted, perform a separately scoped **read-only preflight only**, from the installed app diagnostic, and refresh every association/process/native/window check. Any absent target, ambiguity, stale evidence or unavailable permission stops. Do not assume this report's process snapshot or any previous window token remains fresh.

Only after a unique current AX window is confirmed can a concrete one-shot trial be armed for the exact existing Work association/revision, process generation/native launchDate and retained window token. That later gate must be bound to one explicit user confirmation and consumed before dispatch, without enabling global lifecycle, Primary, Close Others or Usage. No such gate is armed now, because a window is not yet confirmed. Do not flip the global environment activation constant to work around the blocker.

Then ask for a separate explicit authorization for exactly one **Open Separately → Work → Activate existing window**. Recheck immediately before action, verify foreground and retained process ownership after it, and obtain private human pass/fail for the intended environment and retained account authorization. Preserve Primary and A. Stop after that one attempt: no retry, return activation, launch, quit, login/logout, account API or automatic recovery.

**Verdict: NO-GO for activation now; CONDITIONAL GO for continuing read-only preparation after the human grants Swoop AX permission.** No activation permission is requested before the missing window guarantee is established.
