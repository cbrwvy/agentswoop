# Release Candidate 1.0.0-rc.1 validation

Prepared on 2026-10-14 for the owner-approved experimental Pre-release. Application **1.0.0 (4)**, arm64 only, minimum deployment **macOS 14.0**. This report binds local automated evidence to a fresh artifact; it does not establish stable-release, downloaded-app, installation or official Codex runtime acceptance.

## Source and toolchain

- Branch: `main`; base HEAD: `1abc811a8dc513b67ec2e811919cd892ee94ec4a`.
- The candidate includes the existing uncommitted working tree. HEAD alone is not its source identifier.
- Build/validation input snapshot SHA-256: `85eb7f60d3926eb5210a457f89309123257313f97c048a9251d136fac8e082cb`.
- The snapshot is `build/rc1/evidence/build-inputs.json`: sorted file records containing relative path, SHA-256 and permission mode for Git tracked/nonignored untracked build/validation inputs, excluding README and `docs/`. Exact canonical encoding: JSON `sort_keys=True`, `separators=(',', ':')`, followed by one LF; hash its UTF-8 bytes. It covers source, resources, project, package, scripts, tests, CI and ignore rules (131 files). It is verified unchanged after all checks. The separate final full repository candidate snapshot `build/rc1/evidence/source-tree.json` includes documentation; its identifier is retained in `build/rc1/evidence/source-tree.sha256`. That manifest uses the same canonical encoding and file records and is generated after this report is finalized, avoiding a circular self-hash.
- Host: Apple Silicon arm64, **macOS 27.0.1 (26A434)**.
- Xcode **27.1 (27A9275)**; Apple Swift **6.4** (`swiftlang-6.4.0.34.1`, `clang-2100.3.34.1`); macOS SDK **27.0**.
- Global developer-directory selection was not changed. No signing identities, notary credentials or account data were read.

## Files changed during RC preparation

Version configuration: `Resources/Info.plist`, `CodexSwoop.xcodeproj/project.pbxproj`.

User documentation: `README.md`, `docs/GETTING_STARTED.md`, `docs/USER_GUIDE.md`, `docs/TROUBLESHOOTING.md`, `docs/SECURITY.md`.

Release/build documentation: `docs/BUILDING.md`, `docs/DISTRIBUTION.md`, `docs/RELEASE_ACCEPTANCE.md`, `docs/TASKS.md`.

New handoff documents: `docs/RELEASE_NOTES_v1.0.0-rc.1.md`, `docs/RC_1_VALIDATION.md`.

The 13-file list is measured against the initial working tree, not against HEAD. Pre-existing source, tests and tooling changes are included in the candidate and preserved without edits during this task. Generated app, DMG, scripts, manifests and logs remain ignored under `build/rc1/`; none are staged. The screenshots and branding files match their initial bytes.

## Fresh artifact production

The RC executable was compiled from scratch with Release optimization into previously nonexistent `build/rc1/fresh-swiftpm`, using explicit `--arch arm64`, SDK 27.0 and linker minimum 14.0. The bundle was assembled from the same resource allowlist as `scripts/build-app.sh`, stripped with `strip -S`, and ad hoc signed with Hardened Runtime and no timestamp. The exact executed script is retained at `build/rc1/build-fresh.sh`; build output is `build/rc1/evidence/fresh-build.log`. Old `.build`, app, archive and DMG outputs were not used as the RC executable/payload.

The existing `local-preview` packager copied this app, generated its allowlisted image, and validated it. The completed image was relabeled for the approved experimental Pre-release, then the DMG container was ad hoc signed with no timestamp and its checksum sidecar regenerated. Payload bytes inside the image remain unchanged. No release-tooling source or test changes were necessary. Strict `public-release` mode remains unchanged.

## Verification results

| Check | Result | Local evidence |
| --- | --- | --- |
| `./scripts/check.sh --require-xctest` | **PASS**, exit 0 on permitted rerun; no unavailable-check skips | `build/rc1/evidence/check-permitted.log` |
| `./scripts/check-xcode.sh` | **PASS**, invoked by the required `check.sh`: native hostless XCTest, universal Debug/Release, Archive, metadata/resources, and ad hoc signature QA copies | Same log; native `.xcresult`/archive paths are recorded there |
| CoreChecks | **532 passed, 0 failed** | Same log |
| XCTest | **96 passed, 0 failed** through SwiftPM and **96 passed, 0 failed** through the native Xcode scheme | Same log |
| IsolationLab Python | **101 passed** | Same log |
| ReleaseTooling regression | **All 18 passed** | `build/rc1/evidence/release-tooling.log` |
| Fresh arm64 RC build | **PASS**, new scratch directory; version 1.0.0/build 4, SDK 27.0, minimum 14.0 | `build/rc1/evidence/fresh-build.log` |
| Static project/plist/localization consistency | **PASS**; 380 keys, 1145 translation forms, EN/RU/UZ-Latn | Full check log and fresh build log |
| App/resources/signature validation | **PASS**, all Mach-O files inspected, deep/strict app signature and decoded icon checks | `artifact.json`, `app-signature.txt`, `rc-icons.log` under evidence |
| Final signed DMG validation | **PASS**: `hdiutil verify`, read-only content validation, exact Applications symlink, app manifest equality, ad hoc container signature, SHA-256 sidecar | `payload-verification.log`, `final-dmg-validation.log`, `dmg-signature.txt` under evidence |
| Strict public-mode negative check | **PASS**: the actual ad hoc RC is rejected for lacking a real Developer ID Application signature | `build/rc1/evidence/public-mode-negative.log` |
| Security working-tree scan | **PASS**, 185 candidates, 31 ignore checks, **0 findings** | `build/rc1/evidence/security-worktree.json` |
| Security index scan | **PASS**, 160 index blobs, 31 ignore checks, **0 findings** | `build/rc1/evidence/security-index.json` |
| `git diff --check` | **PASS** | Final check exit 0 |
| Source preservation | **PASS**, all 131 build/validation inputs unchanged; screenshots/branding unchanged; index unchanged | Source/app manifests and `rc-changed-files.json` under evidence |

The security scan is heuristic; ignored runtime/private data is deliberately not inspected. No assertion is made that automated scanning proves the absence of every possible secret. Native universal QA products are separate from the distributed arm64-only RC; no Intel compatibility is advertised.

Initial sandboxed `check.sh` stopped after **531 passing CoreChecks and one failure**: `libproc` returned `Operation not permitted` for the synthetic QA process's own generation metadata. The full command was rerun with the permitted execution boundary; assertions and safety gates were unchanged. Retain both logs; do not interpret the initial environment restriction as a passing run.

The RC app contains only one Mach-O: `Contents/MacOS/CodexSwoop`. Every bundle file was inspected; its only slice is arm64, macOS platform, minimum 14.0 and SDK 27.0. Mandatory icon resources, localization declarations, bundle metadata and absence of test-only payloads are validated. Localization is compiled into the executable, not a runtime JSON file. The sealed app inside the mounted final DMG matches the original app manifest byte-for-byte, including paths and permission modes.

## Artifact identifiers

- App: `build/rc1/app/CodexSwoop.app`.
- DMG: `build/rc1/CodexSwoop-1.0.0-rc.1-macos-arm64-unnotarized.dmg`.
- SHA-256 sidecar: the same DMG path plus `.sha256`.
- DMG SHA-256: `9aad2ad6944f7b49125240d667e485038cb5de6ea5540ea56b9155b03a331ab4`.
- Executable SHA-256: `063c64688fa6178b201fa65ea57bbd1e066043fdeab8e09fd4c9e8267e094266`.
- App bundle canonical manifest SHA-256: `f0a0bc6b4c16a4e41f8b4ce5e2d9742e5393c04e58cede425e6f14fbe53446f1`.

A bundle is a directory. Its digest hashes canonical JSON plus LF (same encoding as the source snapshot), containing sorted relative file paths, permission modes, entry types and each regular file's SHA-256 (or a symlink target, if present). The manifest is retained at `build/rc1/evidence/app-manifest.json`. This is a manifest digest, not an unspecified hash of a directory. The DMG file checksum above is suitable for download verification.

The app signature is **ad hoc** with Hardened Runtime, no Developer ID, no Team Identifier, and no secure timestamp. The DMG container is **ad hoc signed**, with no Developer ID or secure timestamp. Neither app nor DMG is notarized or stapled. No Gatekeeper acceptance is claimed and no Gatekeeper/quarantine setting was changed.

## Required public disclosure and remaining limits

- Apple Silicon arm64 only; no Intel support.
- macOS 14.0 is the deployment target; Sonoma runtime acceptance is not performed. The actual automated validation host is macOS 27.0.1 (26A434).
- Only official Codex 26.1007.21159 (20052) at `/Applications/ChatGPT.app` is supported. Other builds/locations remain unsupported.
- Technical ChatGPT identity verification is absent. Complete authentication isolation is not guaranteed. Live Usage is disabled; live identity/Usage are deferred to 1.1.
- Ad hoc app / ad hoc DMG / non-notarized experimental Pre-release; Gatekeeper may block first launch.
- No RC installation, final first-launch/real account lifecycle, Sonoma, VM or clean-machine tests were performed. Finder visual placement, real Login Items, VoiceOver speech and remote CI are not accepted by this run.

These are disclosed scope limits approved for this experimental candidate, not newly imposed requirements for notarization or clean-machine testing. README design, icons and approved screenshots were preserved. No new product features or production safety gate changes were made during RC preparation.

## Publication readiness and separately authorized next steps

**Artifact preparation is complete. No artifact blocker remains for the explicitly approved experimental Pre-release scope.** The fresh final DMG, checksum, English release notes and installation/limitations guidance are ready for owner review and subsequent publication authorization. Developer ID/notarization and the excluded runtime tests are disclosed limitations, not closed acceptance gates. GitHub publication setup is still needed because no remote is configured.

No commit, push, tag, GitHub Release, installation, backup restoration, real profile/environment/credential mutation or official Codex process operation was performed.

The current repository has **no configured Git remote**. The owner must choose the GitHub repository/remote URL before publication. After separate authorization, review all existing and RC changes, commit the approved current tree, configure `origin` if needed, push `main`, create/push the annotated `v1.0.0-rc.1` tag, and create a GitHub **Pre-release** attaching exactly the DMG and checksum. Preserve the source manifest and compare it before tagging; rebuild/revalidate if build inputs change.

Illustrative commands below are **not executed**. Replace the URL placeholder only with the owner's chosen repository; stage only explicitly reviewed paths (including existing implementation/tooling required by this RC):

```sh
git diff --check
python3 scripts/audit-baseline.py
# git add -- <explicitly reviewed paths>
python3 scripts/audit-baseline.py --staged
git diff --cached --stat
git commit -m "release: prepare CodexSwoop 1.0.0-rc.1"
# Only if origin is absent, using the real owner-approved URL:
# git remote add origin <owner-approved GitHub repository URL>
git push -u origin main
git tag -a v1.0.0-rc.1 -m "CodexSwoop 1.0.0-rc.1 (build 4)"
git push origin v1.0.0-rc.1
gh release create v1.0.0-rc.1 --verify-tag --prerelease --latest=false \
  --title "CodexSwoop 1.0.0-rc.1 — Experimental, unnotarized" \
  --notes-file docs/RELEASE_NOTES_v1.0.0-rc.1.md \
  build/rc1/CodexSwoop-1.0.0-rc.1-macos-arm64-unnotarized.dmg \
  build/rc1/CodexSwoop-1.0.0-rc.1-macos-arm64-unnotarized.dmg.sha256
```

After publication, replace pending-download wording in README/Getting Started with the actual release URL; no URL is invented here. Enable GitHub Issues on the selected repository if needed. Check the uploaded asset hashes against the retained sidecar before announcing availability.
