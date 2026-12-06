# Native build and release validation

## AgentSwoop (AS-001)

The product is **AgentSwoop** (`AgentSwoop.app`, bundle identifier `io.github.cbrwvy.agentswoop`,
version 2.8.1 build 20). The Swift package is `AgentSwoop` with the products `CodexSwoopCore` (Codex
engine), `AgentSwoopCore` (providers), the `AgentSwoop` app and the `agentswoop-checks` executable.
The Xcode project is `AgentSwoop.xcodeproj` with the shared scheme **AgentSwoop**.

```sh
./scripts/check-fast.sh                  # fast tier: lint, localization, project, audit, AgentSwoopCoreTests
./scripts/check-fast.sh 'Usage.*Tests'   # focused tier: same gates, then swift test --filter <regex>
./scripts/check.sh --require-xctest      # full tier: lint, audits, CoreChecks, XCTest, bundles, native Xcode
./scripts/check-account-setup-ui.sh      # offscreen menu/settings renders
./scripts/build-app.sh release           # build/release/AgentSwoop.app (ad hoc signed)
./scripts/measure-idle.sh                # read-only idle CPU/memory/process-walk measurement
```

### Test tiers (2.5.0)

| Tier | Command | Typical time | When |
| --- | --- | --- | --- |
| Fast | `scripts/check-fast.sh` | about 40 s | after every change; lint, localization catalog, Xcode project registration, security audit, then the AgentSwoopCore unit tests |
| Focused | `scripts/check-fast.sh '<regex>'` or `swift test --filter <regex>` | seconds | while working on one area (usage, alerts, coordinator, launch policy) |
| UI renders | `scripts/check-usage-ui.sh`, `scripts/check-account-setup-ui.sh` | about 75 s each | after changing a view; offscreen, synthetic data |
| Full | `scripts/check.sh --require-xctest` | about 10 min | once before a release build; it also produces `build/release/AgentSwoop.app` |

Run the full tier once at the end, not after each commit; the fast tier is the working loop. The
installed bundle is the one the full run produced: build once, verify the signature
(`codesign --verify --deep --strict`), then copy that exact bundle.

Launch the installed app from Finder, Spotlight or Login Items. `open` passes the caller's
environment to the app it starts, so launching AgentSwoop from a terminal (in particular from a
Claude Code session) gives it that terminal's variables, and Settings will then report them. For
scripted launches use `env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin open /Applications/AgentSwoop.app`.

Installing: quit AgentSwoop if it runs, then copy `build/release/AgentSwoop.app` to
`/Applications/AgentSwoop.app` (`ditto` keeps the signature). Do not overwrite
`/Applications/CodexSwoop.app`; it is the rollback (see [MIGRATION.md](MIGRATION.md)). No
Developer ID or notarization is required for this development build. The rest of this page is
the CodexSwoop-era history of the same build system.

The existing Swift package, Xcode project and shared scheme are the build authorities. Minimum deployment is macOS 14.0, Swift language mode 6. No account credentials or official Codex process are needed to compile or run the automated suites.

## Full Xcode and command-scoped selection

The current Stage 4.0 host has **Xcode 27.1 (27A9275)** installed at `/Applications/Xcode.app`, Apple Swift 6.4 and macOS SDK 27.0. At the start of the native continuation, `xcode-select -p` already selected that application's Developer directory. The agent did not change the global selection. The earlier CLT-only checkpoint is historical.

Use the installed Xcode only for project commands:

```sh
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -version
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift --version
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -showsdks
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check.sh --require-xctest
env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check-xcode.sh
```

Open `AgentSwoop.xcodeproj`, choose **AgentSwoop**, and use Product → Test. `CodexSwoopCoreTests` (Codex engine) and `AgentSwoopCoreTests` (providers, registry, launch policy, migration) are hostless unit-test bundles linking the local package products; they do not launch the app. Opening `Package.swift` discovers the same 39 XCTest methods.

On another machine without full Xcode, download a host-compatible version from the [Mac App Store](https://apps.apple.com/us/app/xcode/id497799835) or [Apple Developer downloads](https://developer.apple.com/download/all/?q=Xcode), check [Apple's compatibility table](https://developer.apple.com/xcode/system-requirements), and complete the application license/component setup manually. Do not substitute CLT for required XCTest/native builds, or change the global developer directory in project scripts.

CI retains Xcode 16.4 on its macOS 15 runner as a separate compiler compatibility lane. This lane has not run remotely; local Xcode 27.1 acceptance does not establish success on Xcode 16.4.

## Local SwiftPM bundles and architectures

```sh
./scripts/build-app.sh debug
./scripts/build-app.sh release
./scripts/build-app.sh release arm64
./scripts/build-app.sh release x86_64
./scripts/build-app.sh release universal
```

Native builds go to `build/debug` and `build/release`; explicit architecture builds go to `build/release-arm64`, `build/release-x86_64` and `build/release-universal`. Each contains `AgentSwoop.app`. The universal mode compiles both slices, verifies them with lipo and signs the completed bundle locally. All generated outputs remain ignored. These commands never install or launch a bundle.

The build script pins the selected SDK by absolute `SDKROOT` and explicit `--sdk`, scoped to its process. Since swiftbuild filters SDKROOT from link jobs, scripts also supply `-platform_version macos` using the plist minimum and selected SDK version. It checks Mach-O minimum OS and SDK stamps before accepting a bundle. The build script copies only the executable, explicit Info.plist, ICNS and two Menu Bar PNGs. Localization comes from the generated Swift catalog compiled into CodexSwoopCore; `Resources/Localization/catalog.json` is the generator input, not a missing runtime resource.

## Native Xcode checks

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check-xcode.sh
```

This required full-Xcode path runs the shared scheme's XCTest, universal Debug and Release builds, and a Release archive. It checks architecture slices, bundle plist and icons for each product. XCTest results are saved as ignored `.xcresult` bundles, and archives under `build/archives/`. Signing is explicitly disabled for native build/archive. For each resulting product, the script creates a separate ignored QA copy, signs any embedded Debug dylibs before the app bundle, and verifies deep/strict local ad hoc hardened-runtime signatures with no Keychain identity. The unsigned native archive and ad hoc copies are not distribution artifacts. Xcode's asset compiler owns the generated AppIcon.icns and Assets.car, while the two raw Menu Bar masks are copied explicitly. Native icon validation checks the ICNS legacy fallback sizes plus all ten named AppIcon slots in Assets.car, and both compiled Menu Bar template masks. `COMBINE_HIDPI_IMAGES=NO` preserves the two raw PNG masks instead of merging them into TIFF; SwiftPM validation requires byte-identical source icon payloads.

`./scripts/check.sh` always runs lint, localization generation/coverage, static project/resource consistency, working-tree and index security scans, startup regression, Python tests, standalone CoreChecks and signed local Debug/Release packaging. With full Xcode it additionally runs `swift test` and `check-xcode.sh`. `--require-xctest` makes a missing native toolchain fail the command instead of reporting an available-checks pass. The two own-worker crash tests use only disposable QA processes. `--safe-process-checks` explicitly skips those two tests for environments that prohibit even QA-worker termination.

Offscreen rendering checks use synthetic data and temporary storage. Live popover anchor checks create only their own windows and disposable status items, and require an ordinary logged-in GUI session. A restricted GUI sandbox can fail these checks; retain the failure and run the same test in a permitted GUI session. Do not change the assertions to accept the sandbox failure.

## Accepted local checkpoint

The Stage 4.0 full-Xcode continuation completed both mandatory commands with exit 0, ran all 39 XCTest through SwiftPM and the native scheme, and built universal native Debug/Release/Archive plus a SwiftPM Universal Release. Each accepted binary has minimum OS 14.0 and selected SDK 27.0. Local signature checks passed on SwiftPM bundles and separate native QA copies; Developer ID/notarization and actual macOS 14/Intel runtime remain open. See [NATIVE_VALIDATION.md](NATIVE_VALIDATION.md) for the exact scope, corrected test/resource/linker issues and retained evidence.

## Distribution gates

The approved experimental candidate is **1.0.0 (build 4)** in Info.plist and both Xcode configurations. See [DISTRIBUTION.md](DISTRIBUTION.md) for the authorized ad hoc, unnotarized `local-preview` packaging path. Only arm64 is distributed. Automated candidate checks run on macOS 27.0.1 (26A434), Xcode 27.1 (27A9275); Sonoma runtime acceptance, VM and clean-machine tests are not performed. This Pre-release does not require Developer ID/notarization. The strict `public-release` mode remains unchanged.

For a future fully accepted, notarized distribution (these gates are not claims about the experimental RC):

- Complete full-Xcode XCTest/build/archive acceptance and a real CI run for the exact approved commit.
- Test the final artifact on macOS 14 and the intended newer systems, with real Apple Silicon and Intel runtime coverage if Intel is advertised. Cross-compilation and lipo inspection do not provide runtime acceptance.
- Obtain an Apple Developer Program membership, a **Developer ID Application** certificate and its private key under the user's control, plus the intended team/bundle identity. Do not add entitlements without an exercised technical need.
- Sign the final app with Developer ID, hardened runtime and a secure timestamp. Sign any nested code individually first if packaging later adds it. Check the complete signature after packaging. A **Developer ID Installer** identity is only relevant if a signed PKG is later chosen; this project's DMG path does not require a PKG identity.
- Submit the final distribution payload through `xcrun notarytool submit ... --wait`, using an operator-configured Keychain profile or another approved credential method. Inspect acceptance/logs, staple the supported app/DMG with `xcrun stapler staple`, then validate with stapler and Gatekeeper. No signing credentials are read or provisioned by repository tests.
- Test the signed, notarized payload on a clean separate machine: install, first launch without a Gatekeeper bypass, permissions, login item, upgrade and recovery. Record artifact checksums and exact compiler/SDK/OS evidence, including mandatory comparison of Mach-O SDK stamps with the selected SDK (the SwiftPM SDKROOT fix is documented in NATIVE_VALIDATION.md).

Developer ID signing, notarization, stapling, clean-machine acceptance and publication are separate authorized operations. Local ad hoc signature verification does not satisfy those gates.

Apple's current distribution guidance: [Developer ID](https://developer.apple.com/developer-id/), [notarizing macOS software](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) and [custom notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

## Stage 5.0 verification

First-run, compatibility, permission and keyboard changes use the same build commands and command-scoped Xcode selection. The suite now contains 43 XCTest (the original 39 plus four first-run/permission/localization tests). The existing 492 CoreChecks and 95 Python tests remain required.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check.sh --require-xctest
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check-xcode.sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check-account-setup-ui.sh --with-accessibility
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/check-usage-ui.sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer ./scripts/build-app.sh release universal
```

The accessibility variant needs an unlocked desktop and may display disposable component windows. The normal UI-render command remains offscreen. `--with-menu-bar` also exercises disposable status-item anchoring. None of these tests authorize official Codex effects or change system permission/Login Items settings. See [ONBOARDING_ACCESSIBILITY.md](ONBOARDING_ACCESSIBILITY.md) for evidence and manual acceptance gates.

Accepted on 2026-10-13: both mandatory commands and Universal Release exited 0 on unchanged build inputs; 43 XCTest through SwiftPM/native, 492 CoreChecks, 95 Python tests, 192 setup renders/12 AX checks/three localized modal cancellations, 132 Usage renders and live disposable anchor checks passed. The uninstalled artifact is `build/release-universal/CodexSwoop.app`; both slices use SDK 27.0 and minimum OS 14.0. This ad hoc development artifact does not close distribution, macOS 14/Intel runtime, VoiceOver speech or real Login Items acceptance.
