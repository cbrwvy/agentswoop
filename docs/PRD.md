# Product requirements

CodexSwoop is a free MIT-licensed macOS 14+ menu bar utility. Its eventual goal is one-click switching between arbitrary named Codex Desktop accounts, with official sign-in and independent account environments. It has no backend, subscriptions, analytics or cloud integration.

## Stage one contract

Create a working native app, not a switching demonstration. Local profiles are organizational metadata, not verified accounts. Every profile is visibly **Not connected**. No profile is marked active. Switch Account is disabled; adding a profile does not open Codex or claim authentication.

Support create, list, rename and metadata-only removal; stable UUID identity; persistence; controlled errors; explicit metadata recovery; installation detection; an optional application location; launch at login through ServiceManagement. Account names are normalized, trimmed, 1–80 characters and at most 512 UTF-8 bytes, with no control characters. Case-insensitive canonical duplicates are rejected. Names never determine paths. Fifteen profiles fit a bounded scrolling list without an artificial two-account limit.

Use native SwiftUI, system typography, semantic colors, accessibility labels, keyboard shortcuts and a compact popover. Add/rename forms have Cancel and Continue/Save; removal explains retained data. No primary window or persistent Dock entry. Strings are English; use SwiftUI's localizable text infrastructure for later localization.

Damaged or unsupported metadata must block mutation. Recovering a backup is explicit, preserves damaged bytes, and explains the possible loss of the most recent metadata change. Records and local data are separate; data deletion is not implemented in stage one.

## Future switching gate

Do not enable sign-in, import or switching until tests prove all credential/session stores are isolated and the authenticated target identity can be confirmed. Preserve the user's current Desktop session during development. Existing installations are detected, but existing authentication is never automatically imported or duplicated.

After proof, require a controlled switch sequence: validate profile and installation; check activity and obtain required consent; stage the isolated environment; recheck activity and renewed consent if it changes; request graceful quit; wait for actual exit; launch; verify authenticated identity; only then mark active. Reject concurrent switches. Define failure recovery and rollback without moving secrets between profiles. No force quit by default.

Settings that imply implemented switching, such as launch-after-switch, are deferred. Account names are always shown because they are the primary selector. Release signing, notarization, DMG packaging and universal validation are separate gates.

Safe Account Switching is mandatory for the first public release with working switching. Use Idle, Busy and Unknown; Unknown always requires its own warning, including when Desktop status cannot be verified. Include pending approvals and meaningful child/background work where verified; distinguish execution locations. Never use process presence as task evidence. Preserve Cancel, use the specified Busy copy and native Cancel/Switch Anyway buttons, and recheck after consent before quitting. See [the safety contract](SAFE_SWITCHING.md).
