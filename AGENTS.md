# Instructions for development agents

AgentSwoop is a macOS menu bar profile manager for Codex, Claude Desktop and the Claude Code CLI.
Architecture: [docs/PROVIDERS.md](docs/PROVIDERS.md). Build and checks: [docs/BUILDING.md](docs/BUILDING.md).

## Permanent product requirements

1. **Version independence.** Application versions are informational metadata, never
   authorization gates for otherwise valid operations. Operational safety is determined by
   actual runtime capabilities, verified process ownership, storage isolation and validated
   execution targets.
   - Never add reviewed/tested/minimum version or build constants, version allowlists, version
     or fingerprint comparisons that can refuse an operation, or update-acknowledgement prompts.
   - Refuse only for a specific technical reason checked at run time (missing executable, wrong
     bundle identity, changed directory identity, unattributable process, missing confirmation).
   - `VersionIndependenceTests` scans `Sources/` and fails on version comparisons. Comparisons of
     AgentSwoop's own storage formats (schema, migration) are the only exception. Do not weaken
     the test to make a change pass; see "Version independence" in docs/PROVIDERS.md.
2. **Open is always available.** Every Open and New Session click is a real attempt; a previous
   failure or stale state never disables the button.
3. **Safety is never weakened.** Keep authentication isolation, directory validation, path
   containment, exact process ownership and credential protection. Nothing is terminated without
   explicit confirmation and verified ownership.
4. **The owner's running applications are off limits.** Never quit, restart, sign out of or
   reconfigure Codex, Claude Desktop or Claude Code sessions, and never modify official
   application bundles or read credentials.

## Working rules

- Strings shown to users go through `L10n.text("literal.key")` with EN, RU and UZ-Latn entries in
  `Resources/Localization/catalog.json`; run `python3 scripts/generate-localization.py`.
- Run `swift test` for focused changes and `scripts/check.sh` before a release build.
- Commit on `main` with logical commits; never force-push.
