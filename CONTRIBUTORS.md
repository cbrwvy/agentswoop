# Contributors

AgentSwoop is an open-source macOS developer tool created and maintained by human contributors with transparent AI-assisted development support.

## Human Contributors

- **cbrwvy** ([@cbrwvy](https://github.com/cbrwvy)) — Creator, maintainer, architecture, macOS testing, and release oversight.

## AI-Assisted Development Tools

AgentSwoop was built using AI coding assistants under continuous human review, testing, and architectural direction. In the interest of transparency, the AI tools with documented involvement in the project's development history are acknowledged below (distinct from human contributors and copyright holders):

- **Claude Code (Anthropic)** — Assisted extensively across the AgentSwoop 2.x development cycle (multi-provider architecture, Claude Desktop/CLI isolation research, read-only usage monitoring, menu bar alerts, multi-account web sessions, popover UI refinements, test suites, and technical documentation).
- **Antigravity (Google)** — Assisted with the v2.8.1 public open-source release preparation (documentation structure, sanitized public screenshots, privacy audit, release packaging, and verification).

> **Attribution policy:** Human contributors and AI-assisted development tools are always listed separately. AgentSwoop does not fabricate contributor identities, GitHub accounts, commit authorship, or contribution statistics.

## Open-Source Inspirations & Acknowledgments

AgentSwoop has **zero third-party runtime or Swift package dependencies**, linking exclusively against Apple system frameworks. Its read-only usage monitoring architecture was informed by reviewing open-source community work:

- **[lmonitor](https://github.com/mrxzotic/lmonitor)** by Alex Kornev (MIT License) — Reviewed for `codex app-server` JSON-RPC rate-limit discovery and Claude Code `statusLine` chaining ideas (implemented independently in Swift with per-profile isolation and attribution).
- **Cursor dashboard schema references** — Public MIT-licensed projects (`CursorMeter`, `CodexBar`, `cursorbar`, and `usagenow`) were reviewed solely to cross-check undocumented Cursor dashboard response field semantics (no code copied).

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for full license texts and trademark disclaimers.

## Contributing

Contributions from the community are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.
