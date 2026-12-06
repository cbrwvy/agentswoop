# lmonitor review (AS-004)

Reviewed: [mrxzotic/lmonitor](https://github.com/mrxzotic/lmonitor) at
`c6dd9ac91e506f5f7572ed26deb4aeffb32246c9` (MIT, Copyright (c) 2026 Alex Kornev). The repository
was read from a temporary clone outside this repository; nothing was built or run, and its
install scripts were not executed. Provenance and the license text are in
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

lmonitor is a single-account menu bar monitor. AgentSwoop is a per-profile manager, so the main
difference is *attribution*: lmonitor shows one global number per provider; AgentSwoop must show
each profile's own numbers or say plainly that it cannot.

## What AgentSwoop took

| lmonitor behaviour | AgentSwoop 2.2.0 |
| --- | --- |
| Codex limits from `codex app-server` (`account/rateLimits/read`) | Yes, per profile with strict attribution (server-confirmed `CODEX_HOME`, account evidence, collision withholding, from-scratch environment) |
| Claude limits from the official `statusLine` JSON through a local cache | Yes, per profile id, optional, consent-based setup, reversible, atomic owner-only cache |
| Chain an existing `statusLine` | Yes, without ever executing it during setup |
| About 5 min Codex cadence, short Claude cache polling | Codex 5 min, Claude 45 s, with backoff, rate-limit respect and bounded concurrency |
| Refresh after wake | Yes, delayed 8 s and staggered per profile (no burst) |
| Manual refresh | Yes, per profile and "Refresh All Now" (Claude refresh only re-reads the cache) |
| Hide providers that are not installed | Already present: installation detection per application |

## Feature evaluation

Priority scale: **now** (done in 2.2.0), **next** (reasonable follow-up), **later**, **no**
(conflicts with a permanent requirement or is outside the product).

| Feature | Already supported? | Reusability | Complexity | Security considerations | Priority |
| --- | --- | --- | --- | --- | --- |
| **Antigravity usage** (`agy usage --json`) | No. An `agy` binary exists on some machines, but its output format, authentication model and per-account selection are unverified here | Medium: the provider protocol (`UsageProvider`, coordinator, snapshot model with variable windows and model-specific limits) is already generic, so this would be one new provider | Medium: needs a verified, documented JSON contract and a way to bind a run to one account profile (lmonitor runs it with the ambient login, which is not per-profile attribution) | Runs a third-party CLI with its own credentials; needs the same from-scratch environment, bounded I/O and attribution proof as Codex. Without per-account selection it cannot be attributed, so it would have to show Unverified | later (blocked on a documented per-account contract) |
| **DeepSeek balance** (`GET api.deepseek.com/user/balance`) | No | Low: it is an API-key product, not a profile-managed application; the model has an optional `UsageBalance`, so display would fit | Low for the call, high for key handling | Requires reading an API key and making an external network call. This conflicts with the invariant that AgentSwoop never reads credentials, and with this task's rule against enabling external network probes. A key would have to be entered into the macOS Keychain by the owner and used only by an explicit opt-in | no (revisit only with an explicit credential design) |
| **Menu bar indicators** (percentages or a status dot in the menu bar item) | No. The menu bar item is a static icon | High: `UsagePresentation` already provides levels and the single threshold table (≤10 % critical, ≤30 % warning) | Low to medium: a tint or badge on the status item, an opt-in setting, plus a policy for "which profile counts" (there is no single active account) | Display only; no new data. The design question is honesty: a global indicator can hide a bad profile or imply an active account, which AgentSwoop deliberately avoids (no auto account switching) | next (opt-in, worst-profile semantics, off by default) |
| **Availability detection** (hide uninstalled providers; show unavailable states) | Yes. Installation detection exists, and usage adds explicit Unavailable/Unverified/Auth-required/Not-configured states with reasons | n/a | n/a | n/a | now |
| **Manual refresh shortcut** (`⌘R`) | Partly: a per-profile refresh button and "Refresh All Now" in Settings; no keyboard shortcut | High | Low | A shortcut must stay a request, not a bypass: the coordinator still applies the manual cooldown and rate-limit pause | next (add `⌘R` inside the menu) |
| **Wake refresh** (3 s after wake) | Yes, with an 8 s hold, per-profile stagger of 4 s for Codex and cancellation of attempts that straddled the sleep | n/a | n/a | A shorter delay risks hitting the network before it is back; no catch-up burst after long sleeps | now |
| **VPN / egress country** (`SCNetworkConnection` plus `/cdn-cgi/trace` to `chatgpt.com` and `claude.ai`) | No | Low: unrelated to profiles | Medium | The trace calls are external network probes that reveal the user's egress to third parties on a schedule. Outside this task's rule and outside the product's purpose. The local-only half (VPN state from the system configuration) has no privacy cost but also no value for profile management | no |
| **Login at startup** (LaunchAgent written by `install.sh`) | Yes: "Launch at Login" through `SMAppService` (user-approved in System Settings), no LaunchAgent files written | n/a | n/a | AgentSwoop's way is the safer one | already done |
| **Homebrew install** (formula, tarball SHA pinning) | No. AgentSwoop is distributed as a signed app bundle / DMG | Low | Medium (tap, formula, release pipeline) | Supply-chain surface: a formula that builds from source or pins a tarball needs its own release process | later (distribution decision, not a usage feature) |

## Things deliberately done differently

- **No global cache.** lmonitor writes one `claude-usage.json`. A single file cannot tell which
  Claude profile produced the numbers, so AgentSwoop keeps one cache per profile id and session
  class, and the helper refuses to write for a session whose `CLAUDE_CONFIG_DIR` does not match
  the profile.
- **No automatic settings edit.** lmonitor's installer wires the helper into
  `~/.claude/settings.json` by itself. AgentSwoop shows a plan and edits nothing without consent.
- **No ambient environment.** The Codex subprocess is started from an empty environment with only
  `CODEX_HOME`, `HOME`, a minimal `PATH`, `LANG` and the proxy/CA variables, so an inherited `CODEX_HOME`, API key or
  endpoint override can never decide whose numbers are read.
- **No reading of the owner's login.** AgentSwoop never opens `auth.json` or the Keychain; Codex
  itself decides which account the profile folder belongs to.
- **Unverified instead of wrong.** When two profiles resolve to the same account, or a profile's
  account cannot be tied to its folder, numbers are withheld.
