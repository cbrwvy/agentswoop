# AS-015 Report — AgentSwoop Public Open-Source Release (v2.8.1)

- **Baseline:** `main` at `e37defe`, installed AgentSwoop **2.8.0 (build 19)**
- **Final version:** AgentSwoop **2.8.1 (build 20)** (`v2.8.1`, Apple Silicon `arm64`, local ad hoc signature, MIT License)
- **Public repository URL:** <https://github.com/cbrwvy/agentswoop>
- **GitHub release URL:** <https://github.com/cbrwvy/agentswoop/releases/tag/v2.8.1>
- **Direct installation archive URL:** <https://github.com/cbrwvy/agentswoop/releases/download/v2.8.1/AgentSwoop-v2.8.1-macos-arm64.zip>
- **Checksums URL:** <https://github.com/cbrwvy/agentswoop/releases/download/v2.8.1/SHA256SUMS.txt>
- **Archive size:** `3,598,656` bytes (~3.43 MiB)
- **Archive SHA-256:** `7a0e9f51d4f7b0cef65cd4e75cfad72934a1e1b4bea4e077f0ac4a2daa0af598`

## Overall Verdict

**PASS — AgentSwoop 2.8.1 (build 20) is published as a public MIT open-source repository at `cbrwvy/agentswoop` with verified release artifacts, sanitized Retina screenshots, comprehensive documentation, transparent human and AI contributor acknowledgments, 100% green public GitHub Actions CI across all three parallel macOS jobs, zero published personal data or credentials, and safe local installation with 2.8.0 (build 19) preserved for rollback.**

---

## 1. Version & Commits

### Published public repository (`cbrwvy/agentswoop`, branch `main`, tag `v2.8.1`)

- **`v2.8.1` tag (`3de5aae`)** — `feat: AgentSwoop 2.8.1 public open-source release` (clean privacy-audited publication snapshot authored with `cbrwvy <28759025+cbrwvy@users.noreply.github.com>`)
- **`655ecd7`** — `test: make CoreChecks run helper explicitly @MainActor @Sendable for Swift 6.1 CI`
- **`6e8afd8`** — `ci: select newest installed Xcode (Swift 6.2+) on macos-15 runner`
- **`87a7511`** — `fix: simplify error description lookup in ProfileManager for Swift 6.2 type-checker`
- **`5d00722`** — `fix: wrap UserDefaults in UncheckedSendable box for Swift 6.2.4 CI`
- **`f705df9`** — `ci: run Native macOS checks on macos-26 to match Xcode 26 Swift 6.2 runtime`
- **`9a288da`** — `fix: use Task.sleep(nanoseconds:) in UsageRefreshCoordinator to avoid Swift 6.2/6.3 task_dealloc crash`
- **`6ecb713`** — `perf(ci): encode localization catalog as compiled JSON literal and remove redundant CI builds`
- **`f784dd3`** — `ci: run UI checks in parallel and drop redundant universal SwiftPM build`
- **`c506ccc`** — `ci: parallelize account-setup and usage UI render suites with explicit timeouts`
- **`e2f3030`** — `fix: reserve scrollbar gutter inside ScrollView content for macOS 14-27 consistency` (verified 100% green CI run `47682811989`)
- **Final commit** — `docs: AS-015 report`

### Local development repository (`main`, original private history preserved non-destructively)

- `881d2f1` — `docs: add public open-source documentation, sanitized screenshots, and GitHub templates`
- `e51f2be` — `chore: version 2.8.1 (build 20)`
- `212d134`, `2865575`, `5d116b5`, `2a1cd8e`, `21d107e`, `09d4347` (matching `Task.sleep(nanoseconds:)` fix), `17da447`, `a479f2e`, `dedd75b`, `6dc36f6` — CI & cross-macOS compatibility fixes
- Final commit — `docs: AS-015 report`

---

## 2. Original History Backup & Publication History Strategy

- **Private history backup:** Full bare mirror of the original local development repository (`e37defe`, 54 commits) created and preserved in owner-only (`0700`) private storage at `~/Library/Application Support/AgentSwoop/Backups/git-private-history-backup-e37defe.git`.
- **Non-destructive local history:** The owner's original local `main` branch was never rewritten, rebased, or force-pushed.
- **Sanitized publication history:** Because AS-014 identified historical personal metadata in the 54 pre-release commits (a historical doc-comment email, an old test user path, masked email hints in older reports, and personal commit author email metadata), public publication used a clean, single-root orphan branch (`public-main`) built from the verified `v2.8.1` tree and authored strictly with the owner's GitHub noreply address (`cbrwvy <28759025+cbrwvy@users.noreply.github.com>`). All subsequent CI and compatibility commits were appended fast-forward with zero force-pushes.

---

## 3. Privacy & Security Audit Results

- **Baseline security audit (`scripts/audit-baseline.py` and `--staged`):** **278 candidates, 31 ignore checks, 0 findings**.
- **Exhaustive reachable-blob audit on public history:** Every commit header and every reachable blob in `public-main` was scanned for personal usernames, personal email domains, masked non-example emails, real names, local home-directory paths outside synthetic test fixtures, private keys, API keys, service tokens, JWTs, bearer headers, and runtime credential files: **0 findings**.
- **Release archive contents:** Verified `AgentSwoop-v2.8.1-macos-arm64.zip` contains strictly the 6 allowlisted bundle files (`Info.plist`, `Contents/MacOS/AgentSwoop`, `AppIcon.icns`, `MenuBarIcon.png`, `MenuBarIcon@2x.png`, `Contents/_CodeSignature/CodeResources`)—zero user data, credentials, private configuration, or authenticated sessions.
- **GitHub security configuration:** Enabled **GitHub Private Vulnerability Reporting** (`enabled: true`), configured `.github/ISSUE_TEMPLATE/config.yml` redirecting security reports to private advisories, and published root `SECURITY.md`.

---

## 4. Updated Documentation & GitHub Configuration

### Created / Updated Documentation

- `README.md` — Complete public open-source README with Dual Spark icon, version/platform/Swift/MIT/release badges, sanitized screenshots, provider capability matrix (explicitly separating Verified, Owner-accepted, Experimental, and Unsupported), profile isolation, usage monitoring & side effects, menu bar indicators, notifications, privacy guarantees, GitHub Releases install + Gatekeeper warning, source build, Claude Desktop multi-account sign-in instructions, limitations, troubleshooting, contributing, security reporting, and license/acknowledgments.
- `FEATURES.md` — Structured feature catalog across all five providers.
- `CONTRIBUTING.md` — Permanent architectural invariants, local build/test tiers, localization rules, provider guidelines, and privacy checklist.
- `CONTRIBUTORS.md` — Explicit separation of human contributors, AI-assisted development tools, and MIT open-source inspirations.
- `SECURITY.md` — Root GitHub security policy and private vulnerability reporting channel.
- `CHANGELOG.md` — Full version history from `1.0.0-rc.1` through `2.8.1`.
- `LICENSE` — MIT License updated cleanly to `Copyright (c) 2026 AgentSwoop contributors (originally CodexSwoop contributors)`.
- `THIRD_PARTY_NOTICES.md` — Preserved full MIT license text for `lmonitor` (Alex Kornev), Cursor schema references, zero-dependency declaration, and vendor trademark disclaimers.
- `docs/INSTALLATION.md`, `docs/ARCHITECTURE.md`, `docs/PROVIDERS.md`, `docs/TROUBLESHOOTING.md`, `docs/BUILDING.md`, `docs/RELEASE_NOTES_v2.8.1.md`.
- `.github/ISSUE_TEMPLATE/{bug_report.yml,feature_request.yml,config.yml}`, `.github/PULL_REQUEST_TEMPLATE.md`, `.github/workflows/ci.yml`.

### Repository Metadata (`cbrwvy/agentswoop`)

- **Visibility:** Public (`isPrivate: false`), Issues enabled (`hasIssuesEnabled: true`), Private Vulnerability Reporting enabled (`enabled: true`).
- **Description:** *"A native macOS menu bar manager for AI coding applications, independent profiles, multiple accounts, and usage monitoring."*
- **Topics (17):** `agentswoop`, `macos`, `swift`, `swiftui`, `menu-bar`, `developer-tools`, `ai-agents`, `ai-coding`, `codex`, `claude`, `claude-code`, `cursor`, `antigravity`, `multi-account`, `usage-monitoring`, `local-first`, `open-source`.

---

## 5. Sanitized Public README Screenshots

Replaced legacy CodexSwoop screenshots (`docs/assets/screenshots/`) with five 2× Retina screenshots rendered directly from AgentSwoop's production SwiftUI/AppKit views using sanitized fictional `@example.com` / `@example.org` / `@example.net` fixture data, stripped of EXIF/text metadata chunks, visually inspected, and hash-pinned in `scripts/audit-baseline.py`:

| File | Dimensions | Size (bytes) | SHA-256 | Content |
| --- | --- | ---: | --- | --- |
| `docs/screenshots/overview-light.png` | `1000×1506` | `231,211` | `8a48af6b39ff406603b40f88c5d904bdef42a30c0232b2de0cd6b04523dfccdc` | Main popover overview (Light Mode) |
| `docs/screenshots/overview-dark.png` | `1000×1506` | `239,700` | `9a1e0a72a0d138a0e39d6a47a433c1ad669cf4f1fff30a99f1dc00cee7fe3cd8` | Main popover overview (Dark Mode) |
| `docs/screenshots/multi-account.png` | `1000×1488` | `250,548` | `cad5717ad52bf12dcf373f03f025e263f6784d33ec3112522b488076d1e42a29` | Multi-account Codex, Claude Desktop (Pro/Max/Free), and Claude Code CLI |
| `docs/screenshots/usage-monitoring.png` | `1000×1716` | `264,311` | `ecefd78943a32e74a5490d8a8f8c657beea6619128590a992f70262b559d8f6a` | Usage bars, reset timers, credits, warning/critical colors across all 5 providers |
| `docs/screenshots/settings.png` | `1112×1906` | `224,974` | `736ea623543aebe6fc8239402b96eca1de665fcdf7e1de7ecd8e073165bc6647` | Settings view (General, Usage monitoring, Menu bar & notifications) |

---

## 6. Contributor Acknowledgments

Documented in `CONTRIBUTORS.md` with clear distinction between human contributors and AI-assisted development tools:

- **Human contributor:** `cbrwvy` (<https://github.com/cbrwvy>) — Creator, maintainer, architecture, macOS testing, and release oversight.
- **AI-assisted development tools:**
  - **Claude Code (Anthropic)** — Assisted extensively across AgentSwoop 2.x development (multi-provider architecture, isolation research, usage monitoring, alerts, UI refinements, tests, and documentation).
  - **Antigravity (Google)** — Assisted with the v2.8.1 public open-source release preparation, documentation suite, sanitized screenshots, CI optimization, and publication.
- **Open-source inspirations:** `lmonitor` by Alex Kornev (MIT License) and MIT-licensed Cursor schema references (`THIRD_PARTY_NOTICES.md`).

---

## 7. Verification & CI Results

### Local Release Verification (macOS 27 / Xcode 27.1 / Apple Silicon)

| Suite | Result | Details |
| --- | --- | --- |
| `./scripts/check.sh --require-xctest` | **PASS** | Lint, 680 localization keys (2,049 EN/RU/UZ-Latn forms), static project checks, baseline audit (0 findings), 95 Python isolation/audit/release tests, 499 `CoreChecks`, 107 `CodexSwoopCoreTests` + 350 `AgentSwoopCoreTests` (2 opt-in live probes skipped, 0 failures) in both SwiftPM and native Xcode, Debug/Release bundles, universal Debug & Release Archive, branding/icon checks, and local ad hoc signature verification |
| `./scripts/check-account-setup-ui.sh` | **PASS** | 198 offscreen account-setup renders, 60 static layout renders, 16 AppKit scrollbar clearance checks (8 overlay + 8 legacy, Light/Dark, 464 pt & 372 pt) |
| `./scripts/check-usage-ui.sh` | **PASS** | 240 offscreen Usage renders (20 states, EN/RU/UZ-Latn, Light/Dark) |
| Release archive verification | **PASS** | `AgentSwoop-v2.8.1-macos-arm64.zip` (`arm64`, min macOS 14.0, ad hoc signed), `shasum -a 256 -c SHA256SUMS.txt` OK, clean temp extraction verified with `codesign --verify --deep --strict`, `release_artifact.py validate --mode local-preview --expected-version 2.8.1`, and clean-`HOME` `--diagnostics` |
| Public URL & asset verification | **PASS** | HTTP `200` on public repo, `README.md`, `LICENSE`, `CONTRIBUTORS.md`, `SECURITY.md`, `v2.8.1` release page, direct ZIP archive download, `SHA256SUMS.txt`, and raw screenshot assets |

### Public GitHub Actions CI (`Native macOS checks` on `macos-26` / Xcode 26.6 / Swift 6.3.3)

During initial CI execution, public CI uncovered and allowed us to resolve four real cross-toolchain / cross-macOS issues without weakening any test or security check:

1. **70+ minute Release `-O` compile hang (cancelled run `47669852991`):** Root-caused to `Sources/CodexSwoopCore/LocalizationCatalog.swift` emitting a single 680-key nested 3-level Swift dictionary literal (`2,720` nested `Dictionary` allocations), which stalled `swift-frontend -O -whole-module-optimization`. Updated `scripts/generate-localization.py` to embed the exact compiled UTF-8 JSON literal decoded once via `JSONDecoder` (zero runtime file I/O), cutting `-O -whole-module-optimization` compile time from >30s timeout / 70+ min CI hang down to **1.10s**.
2. **Swift 6.1/6.2/6.3 CI compatibility:** Fixed `@MainActor @Sendable` signature in `Tests/CoreChecks/CoreChecks.swift`, simplified chained `??` error lookup in `ProfileManager.swift`, wrapped `UserDefaults` in an `@unchecked Sendable` box in `AgentWorkspace.swift`, and switched `UsageRefreshCoordinator` default sleep and tests to `Task.sleep(nanoseconds:)` to avoid a Swift 6.2/6.3 cross-module `swift_task_dealloc` crash.
3. **macOS 26 overlay scrollbar clearance:** On macOS 26, SwiftUI's `.contentMargins(.trailing, ..., for: .scrollContent)` shifted `NSScroller` inward onto trailing controls (`clearance=-17`). Moved the trailing gutter to `.padding(.trailing, scrollTrailingMargin)` inside `ScrollView`'s content `VStack` so `NSScroller` stays pinned at the outer edge with `>= 4 pt` clearance on every `NSPopUpButton` and `NSButton` across macOS 14–27.
4. **CI workflow optimization & timeouts:** Eliminated redundant universal Release builds, added concurrency cancellation and explicit per-job/per-step timeouts, and split checks into three parallel `macos-26` jobs.

**Final verified CI run:** <https://github.com/cbrwvy/agentswoop/actions/runs/47682811989> — **ALL 3 JOBS PASSED (`success`)**:
- **Core, XCTest, and native universal bundles:** `success` (`8m 17s`)
- **Usage rendering UI checks:** `success` (`1m 44s`)
- **Account setup and scrollbar UI checks:** `success` (`14m 22s`)

---

## 8. Local Installation & State Preservation

- **Installed application:** `/Applications/AgentSwoop.app` — **2.8.1 (build 20)**, `codesign --verify --deep --strict` passed, launched cleanly with `env -i` and running as a menu bar accessory app.
- **Verified rollback preserved:** `~/Library/Application Support/AgentSwoop/Backups/app-2.8.0-build19/AgentSwoop.app` — **2.8.0 (build 19)**, `codesign --verify --deep --strict` passed.
- **Owner configuration preserved:**
  - **6 active profiles intact:** 2 Codex + 2 Claude Desktop + 1 Antigravity + 1 Cursor (the owner's intentional removal of the default Claude Code CLI profile was preserved and not auto-restored).
  - **3 authenticated web usage connections intact** (`Usage/web/connections.json`, mode `0600`).
  - Existing settings preserved; all running AI applications (including Antigravity and Claude Desktop) remained untouched and uninterrupted.

---

## 9. Remaining Known Limitations

- Multi-account Claude Desktop (`--user-data-dir`), extra Cursor profiles, and all usage monitoring interfaces remain **Experimental** (undocumented vendor interfaces or unverified isolation boundaries).
- macOS delivers `claude://` callbacks to one running `Claude.app` instance (use the built-in Sign-in Guide).
- Antigravity supports one account only (`~/.gemini` is global) and its CLI usage is labeled **agy CLI** because desktop account attribution is not verified.
- Public release archives are Apple Silicon (`arm64`), macOS 14.0+, locally ad hoc signed (`codesign --sign -`), and not notarized by Apple; users downloading the ZIP must verify `SHA256SUMS.txt` and approve first launch via **System Settings › Privacy & Security › Open Anyway** or build from source.
- The `v2.8.1` tag (`3de5aae`) predates the subsequent CI/macOS 26 compatibility commits on `main` (through `e2f3030`); those improvements will automatically be included in the next release build (`v2.8.2` or later).

## 10. Public Safety & Privacy Confirmation

Confirmed: **No personal account emails, personal usernames, credentials, tokens, cookies, private paths, owner usage values, or authenticated sessions were published in the `cbrwvy/agentswoop` Git repository, commit metadata, documentation, screenshots, or release artifacts.**
