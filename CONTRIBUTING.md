# Contributing to AgentSwoop

Thank you for your interest in contributing to AgentSwoop! This guide covers the project's permanent design invariants, local development workflow, testing requirements, localization rules, and privacy standards.

## Permanent Product Invariants

Every pull request must preserve these non-negotiable rules (also documented in [AGENTS.md](AGENTS.md) and [docs/PROVIDERS.md](docs/PROVIDERS.md)):

1. **Version independence.** Managed application versions are informational metadata only—never authorization gates. Do not add minimum, maximum, reviewed, or allowlisted vendor version/build constants, or version comparisons that refuse or delay valid operations. (`VersionIndependenceTests` enforces this across `Sources/`.)
2. **Open and New Session are always available.** Every click is a real attempt that re-detects installations and running processes on demand. Previous failures, stale state, or usage monitoring errors must never disable launching.
3. **Usage monitoring is read-only and decoupled.** Usage monitors must never block or delay launching, never send inference requests or consume model quotas, and never switch accounts automatically. (`UsageIndependenceTests` enforces this.)
4. **Safety and isolation are never weakened.** Never extract, copy, or read credentials (`auth.json`, Keychain items, cookies, `state.vscdb`, browser profiles). Never modify official vendor app bundles. Never terminate processes without explicit user confirmation and verified ownership.
5. **Honest capability labeling.** Mechanisms relying on undocumented or unsupported vendor behavior (such as `--user-data-dir` for multi-account desktop apps or undocumented web dashboard endpoints) must remain explicitly labeled **Experimental**.

## Development Environment

- **Hardware:** Apple Silicon Mac (`arm64`)
- **OS:** macOS 14.0 (Sonoma) or later
- **Toolchain:** Xcode (Swift 6) / macOS SDK 14+
- **Dependencies:** None. AgentSwoop has zero external Swift packages and links only against Apple system frameworks. No account credentials or live AI sessions are required to build or run tests.

## Building & Testing

Run checks from the repository root:

```bash
# Fast iteration loop (~40s): lint, localization, project checks, security audit, AgentSwoopCoreTests
./scripts/check-fast.sh

# Focused unit tests (seconds)
./scripts/check-fast.sh 'Usage.*Tests'
swift test --filter VersionIndependenceTests

# Offscreen UI & layout checks (synthetic fixtures only, Light/Dark, EN/RU/UZ-Latn)
./scripts/check-account-setup-ui.sh
./scripts/check-usage-ui.sh

# Full release verification suite (required before release builds)
./scripts/check.sh --require-xctest

# Build local release bundle -> build/release/AgentSwoop.app
./scripts/build-app.sh release
```

See [docs/BUILDING.md](docs/BUILDING.md) for detailed build and Xcode instructions.

## Localization Rules

All user-facing strings must go through `L10n.text("literal.key")`:

1. Add entries for all three supported languages (`en`, `ru`, `uz-Latn`) in `Resources/Localization/catalog.json`.
2. Regenerate the compiled Swift catalog:
   ```bash
   python3 scripts/generate-localization.py
   ```
3. Verify localization coverage:
   ```bash
   python3 scripts/check-localization.py
   ```

## Adding a New Provider

AgentSwoop's provider architecture is designed to be extensible without modifying the core launch or registry engine. Before adding a provider:

1. Research the application's storage, single-instance lock, and authentication boundaries using vendor documentation first.
2. Implement `RegistryProfileProvider` in `Sources/AgentSwoopCore`, declare all 11 `ProviderCapability` entries conservatively, and register the provider in `ProviderRegistry.standard`.
3. Add unit tests covering capability honesty, process ownership, path containment, launch arguments, and version independence.

See the "Adding a provider" section of [docs/PROVIDERS.md](docs/PROVIDERS.md) for step-by-step guidance.

## Privacy & Repository Hygiene

Before opening a pull request, ensure:

- `python3 scripts/audit-baseline.py` and `python3 scripts/audit-baseline.py --staged` report **0 findings**.
- No real email addresses, personal usernames, absolute home-directory paths, tokens, cookies, UUIDs from real environments, or real account screenshots are included. Use `@example.com` / `@example.org` and synthetic fixtures only.
- Any new screenshots in `docs/screenshots/` are generated strictly from sanitized fixture data and registered in `scripts/audit-baseline.py`.

## Pull Request Process

1. Fork the repository and create a focused branch from `main`.
2. Keep changes scoped, well-tested, and documented.
3. Run `./scripts/check-fast.sh` (and UI checks if modifying SwiftUI/AppKit views).
4. Fill out the pull request template, clearly noting what was verified by automated tests vs. manual testing.
5. Never weaken existing security, privacy, version-independence, or usage-independence tests to make a change pass.
