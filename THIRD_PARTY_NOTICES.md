# Third-party notices

AgentSwoop is MIT licensed (see [LICENSE](LICENSE)). The usage monitoring added in 2.2.0 was
designed after reviewing the open-source project below. This file records exactly what was
reviewed, what was reused, and the license text that applies to that project.

## lmonitor

- Project: <https://github.com/mrxzotic/lmonitor>
- Reviewed revision: `c6dd9ac91e506f5f7572ed26deb4aeffb32246c9` (v0.2.0 line, reviewed 2026-12-06)
- License: MIT, Copyright (c) 2026 Alex Kornev
- How it was reviewed: the repository was cloned into a temporary directory outside this repository
  and read. Nothing from it was built, installed or executed. Its install, uninstall and Homebrew
  scripts were not run.

### What was reused

AgentSwoop's implementation is written independently in Swift for this code base (per-profile
state, different attribution rules, different cache format and helper). No source file of lmonitor
was copied. The following *ideas and interface facts* were taken from it, and are credited here
out of courtesy and to keep the MIT attribution requirement satisfied even for a design derived
from the project:

| Idea or fact | Where it appears in AgentSwoop |
| --- | --- |
| Read Codex limits from a locally started `codex app-server` with the JSON-RPC method `account/rateLimits/read` | `Sources/AgentSwoopCore/Usage/CodexUsageProtocol.swift`, `CodexUsageProvider.swift` |
| Read Claude Code limits from the official `statusLine` JSON (`rate_limits.five_hour` / `seven_day`, `used_percentage`, `resets_at`) through a small local cache, with no API call | `Sources/AgentSwoopCore/Usage/ClaudeUsage.swift` (`ClaudeStatusLineHelper`) |
| Chain an existing `statusLine` command instead of replacing it | `StatusLineSetup.swift` |
| Refresh cadence of about five minutes for quotas, a short interval for local caches, and a refresh shortly after wake | `UsageRefreshCoordinator.swift` (different values, staggering and backoff) |
| Child processes run with a minimal, allow-listed environment | `CodexUsageEnvironment` |

Everything else (per-profile attribution, account-evidence digests, cross-profile collision
withholding, byte-preserving settings edits with backup and rollback, owner-only atomic caches
keyed by profile id, the scheduler, the UI) is original to AgentSwoop. Features of lmonitor that
were deliberately **not** adopted are listed in [docs/LMONITOR_REVIEW.md](docs/LMONITOR_REVIEW.md).

### License text

```
MIT License

Copyright (c) 2026 Alex Kornev

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Other reviewed open-source references

AgentSwoop has **no third-party runtime or Swift package dependencies**; it links only against
Apple system frameworks.

During AS-010 (Cursor unified weekly and legacy monthly dashboard parsing), public MIT-licensed
implementations (`CursorMeter`, `CodexBar`, `cursorbar`, and `usagenow`) were reviewed solely to
cross-check undocumented Cursor dashboard response field semantics. No source code, assets, or
configuration files were copied from any of those projects.

## Trademarks

Codex and ChatGPT are trademarks of OpenAI. Claude and Claude Code are trademarks of Anthropic.
Cursor is a trademark of Anysphere. Antigravity and Gemini are trademarks of Google. AgentSwoop is
an independent open-source project and is not affiliated with, endorsed by, or officially supported
by any of these vendors.
