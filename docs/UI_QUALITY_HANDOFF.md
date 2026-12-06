# UI quality and launch-readiness handoff

The current local build is 0.1.0 (2). Historical staged research documents are background; this file, ACCOUNT_SETUP.md and COMPLETE_ACCOUNT_OPENING.md describe current behavior. No public release, commit or push is part of this work.

## Interface

The 320pt Menu Bar popover contains compact account rows, two opening actions on the account name, a distinct ellipsis management menu, Add Account, short error status with Details and a small detection/footer area. Only rows with a verified Usage snapshot display Usage. Missing live transport is explained once in Settings; no synthetic quota enters production.

Settings is a retained native NSWindowController. Its grouped form covers General, Accounts & Storage, and Permissions & Diagnostics. Closing and reopening reuse the same window. Resizing/scrolling handles small screens and long translations. Reset retains its existing Cancel-default native confirmation and unchecked additional consent. Saved Managed environments remain explicit restore actions with original UUIDs. Login registration is disabled for isolated QA storage.

## Localization

Resources/Localization/catalog.json is the canonical EN/RU/uz-Latn catalog. generate-localization.py emits the dependency-free compiled catalog into the existing core module. The application has no Python runtime dependency. check-localization.py verifies every locale/form, placeholders, plural rules, Latin-only Uzbek and literal source references. Dynamic keys are exercised through core and UI checks.

Language selection is stored under interfaceLanguage in this app's preferences. System Default resolves the preferred system language, with English fallback. Runtime changes update the popover, Settings title, warnings and captured error descriptions. Profile names, paths, UUIDs, product names and protocol identifiers are preserved. Locale-aware quota/date formatting uses the selected locale. Tests use isolated preferences and never change production selection or AppleLanguages.

## Established launch defect and fix

The former launch loop called strict observe(...).unique() immediately after Launch Services. Its first ambiguousInstance/processChanged exception escaped the entire loop. Strict ownership correctly rejects a GUI without its direct backend; this produced a false immediate failure during a reproducible synthetic startup sequence. This defect is established by source inspection and executable checks. The user's exact earlier process timeline was not recorded, so its complete real-world cause is not claimed as proven.

DesktopReadiness now repeats only read-only strict observations, for at most 20 seconds, with each observation capped at five seconds. It requires two consecutive identical complete snapshots. GUI/backend startup ambiguity or changing generations reset the candidate; security/install/path failures remain fatal. Launch is submitted once. No account API, duplicate launch, quit or relaxed identity check is introduced. Timeout retains Unknown/Needs Review and a specific explanation that the launch may already have occurred.

Ownership still requires signature, UID, canonical paired directory identities, GUI generation/native launchDate, backend ancestry and stable process evidence. An unknown process is never adopted or closed. Standard External and Managed use the same existing coordinator and operation-specific authority. Environment routing and operator visual confirmation remain separate from technical ChatGPT identity. Live Usage remains blocked by the previous strict transport/identity gates.

Review asks for confirmation, revalidates installation and directories, and performs a fresh global ownership inventory including retained research A. Only a validated inventory clears the recovery latch. Unknown/ambiguous processes keep the latch. Review never launches, activates or closes an instance. No new metadata schema or migration is introduced.

## Verification and limitations

Core mock/integration checks exercise delayed backend, GUI-before-backend, generation replacement, all-closed Standard/Managed startup, inactive saved directories, one-shot launch and repeat activation, bounded timeout, fatal errors/cancellation, confirmed/unknown Review, both opening modes and storage preservation. UI checks cover 0/1/2/6 profiles, long names, errors, Add scenarios, saved/reset/interrupted storage, narrow Settings, native confirmation defaults, all three languages, light/dark, and real/mock Usage states. Production account environments are never UI fixtures.

Actual GUI checks use a separately identified Debug QA bundle with a pinned /private/tmp/codexswoop-* root and SetupPreviewDesktopSystem, which refuses native lifecycle effects. QA display flags are Debug-only and fixture-only; Release ignores them. The ordinary installed app receives no QA flags or fixture root. Evidence logs and screenshots live under build and are not distributed.

Full Xcode/XCTest execution is unavailable in the selected Command Line Tools environment. SwiftPM Debug/Release, standalone Swift checks, Python lab checks and native/offscreen UI checks run locally. Real official Codex startup/switch/close acceptance is deliberately handed to the user. No credential or Keychain data is read to assert preservation; preservation evidence is absence of those operations plus unchanged allowlisted Swoop metadata and directory identities.

## Local installation and TCC

Before installation, the updater verifies the existing app signature and complete file inventory, backs up the app, and backs up only Swoop metadata, including retained sidecars and coherent SetupBackups snapshots. It pins current metadata hashes/inodes/revisions, environment directory identities and existing official GUI process generations. It normally quits only the verified installed Swoop, atomically swaps only /Applications/CodexSwoop.app, verifies the new payload and reopens Swoop. Pending setup journals or changed preconditions block replacement. No real reset, profile restore or environment mutation occurs.

Both previous and new local apps use ad hoc signing. Bundle identifier and installed path stay fixed, but the default designated requirement includes the executable cdhash and therefore changes with this build. This is an expected, recorded local development limitation; a stable Developer ID identity requires the user's signing setup. No TCC database or Accessibility grant is edited, reset or requested. PID opening has no AX dependency; any future window-specific permission acceptance remains a user action.

## Manual checklist

1. Open the installed menu; check current names, compact rows and distinct opening/management menus.
2. Open/close/reopen Settings; choose EN, RU, Uzbek and System Default; restart Swoop and check persistence.
3. Inspect long text, scrolling and Light/Dark appearance. Inspect the new icon previews and approve or request adjustments.
4. With accounts closed by you, use Open Separately once for each existing linked environment. Allow up to 20 seconds; verify the visible account yourself. Repeat and return to a running account; check no duplicate.
5. Cancel Close Others & Open and confirm nothing closes. Then confirm a listed, known set and check normal termination and the selected account. Unsaved data requires your review.
6. If a result is uncertain, use Details → Check Result. A confirmed inventory should clear the warning; an unknown process should keep the block without hidden effects.
7. Inspect saved environments and removal/reset dialogs; cancel first. Only perform real data-setup changes if you intend them.

## Completed local evidence

- 454 executable Swift core checks and 91 Python checks passed.
- 72 account/setup/Settings and 132 Usage offscreen renders passed across EN/RU/Uzbek Latin and light/dark. Narrow-window, long-name, error translation and native confirmation/reuse checks passed.
- 334 complete catalog keys / 1007 translation forms passed parameter, plural, Latin-script and generation checks.
- Debug and Release bundles built and verified. Full Xcode/XCTest checks explicitly skipped because full Xcode is unavailable.
- Sixteen SVG/PNG/ICNS resources regenerated byte identically; decoded asset checks passed for Debug, Release and installed app.
- Native GUI observations are recorded in build/research/ui-overhaul/gui-observations.md. Screenshots are in the task's Computer Use outputs; file previews are in build/account-setup-ui, build/usage-ui and build/branding/dual-spark.
- Read-only current ownership inventory confirmed two instances and zero unknown instances. This is current observation, not a real launch/switch test or ChatGPT identity proof.
- Release 0.1.0 (2) was installed at /Applications/CodexSwoop.app and reopened. Fresh PID/launchDate and live/disk signature equality passed. The two current profiles, association revision 8, all twelve Swoop metadata files, four coherent setup snapshots, preferences and environment directory identities remained unchanged. Existing official GUI generations remained unchanged.
- Verified backups: build/research/ui-overhaul/CodexSwoop-before.app, CodexSwoop-displaced.app and metadata-before (including preferences). Machine-readable evidence: backup-manifest.json, installation-result.json, postflight-result.json and verification-summary.json in the same directory.

The icon proposal still needs user visual approval. Live Usage/technical identity and real official lifecycle acceptance remain separate gates. No credentials/Keychain access, real setup action, official launch/termination, TCC modification, commit, push or publication occurred.

## User-selected icon follow-up

The attached Dual Spark 02 reference supersedes the earlier Dual Spark 03 proposal. Release build 3 is installed and verified; details and scoped backup evidence are in [ICON_REFERENCE_HANDOFF.md](ICON_REFERENCE_HANDOFF.md).
