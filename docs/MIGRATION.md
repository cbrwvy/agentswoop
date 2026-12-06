# Migration from CodexSwoop and Rollback

AgentSwoop replaces CodexSwoop. It is a separate app (`AgentSwoop.app`, bundle identifier
`io.github.cbrwvy.agentswoop`), so the old `CodexSwoop.app` keeps working and can be used as a
rollback.

## What happens on first launch

Migration version 1 runs once, before any Codex data is opened. It is idempotent and serialized
by a file lock, so two launches cannot run it at the same time.

1. Create `~/Library/Application Support/AgentSwoop` (0700).
2. If `~/Library/Application Support/CodexSwoop` exists (a real folder owned by you):
   - copy its top-level metadata files (`*.json`: profiles, environments, managed and retained
     environments, opening journal) into `AgentSwoop/Backups/migration-<time>/`, verify each copy
     with SHA-256, and write a manifest;
   - **adopt the folder in place**: Codex profiles keep being read from the CodexSwoop folder.
     Managed Codex environments are validated against that folder and bound to directory
     identities, and they hold Codex sign-in data, so they are never moved or copied.
3. Copy the preferences `interfaceLanguage` and `codexApplicationPath` from the CodexSwoop
   preferences domain if AgentSwoop has none yet.
4. Register a "Main account" profile for Claude Desktop and for Claude Code, each using the
   application's normal data (nothing is created or changed in Claude's folders).
5. Write `migration.json` last. If any step fails, the backup created by this attempt is
   removed, CodexSwoop data is untouched, and AgentSwoop keeps reading Codex profiles from the
   CodexSwoop folder; the menu shows the reason. The next launch retries.

New installations without CodexSwoop data use `AgentSwoop/Providers/codex` for Codex profiles.

Nothing is deleted, renamed or rewritten in the CodexSwoop folder. Authentication data is never
read, copied or logged. Profile names, identifiers, environment links and the opening journal
are preserved because they are the same files.

Settings › Migration from CodexSwoop shows which folder is in use and the backup name.

## Upgrading from AgentSwoop 2.0 to 2.1

No migration step is added: the migration version stays 1 and is not run again. 2.1 reads the
2.0 registry unchanged; the new optional `accountNote` field is written only when you set a note
(AgentSwoop 2.0 ignores it when reading, but would drop it if it saved that profile again).
New preferences: `codexCompatibilityNoticeAcknowledged` (a build string) and
`claudeDesktopSignInGuideShownProfiles` (profile identifiers). The 2.0 preference
`claudeDesktopExperimentalAcknowledged` is no longer read; it is left in place.

## Rollback

- **Use CodexSwoop again:** quit AgentSwoop and open `CodexSwoop.app`. Both apps use the same
  Codex store and the same file locks, so profiles created in either app appear in both. Avoid
  running both at once to prevent two menu bar icons. Since 2.1 AgentSwoop shows a notice while
  CodexSwoop is running and offers **Quit CodexSwoop…** (confirmation required; only CodexSwoop
  quits, and it stays installed).
- **Restore Codex metadata from the migration backup:** the backup folder
  `~/Library/Application Support/AgentSwoop/Backups/migration-<time>/` contains the original
  files and `manifest.json` with checksums. `MigrationService.restoreLegacyMetadata` (used by
  tests) restores them after saving the current files to a new `pre-restore-<time>` backup; to
  do it by hand, quit both apps and copy the files back into the CodexSwoop folder.
- **Remove AgentSwoop entirely:** quit it, delete `AgentSwoop.app`, and optionally delete
  `~/Library/Application Support/AgentSwoop` (this deletes isolated Claude profiles, including
  their sign-in data). CodexSwoop data is unaffected.

## Verifying a migration

```bash
plutil -p ~/Library/Application\ Support/AgentSwoop/migration.json
```

The file states the migration version, the Codex store folder, whether the CodexSwoop folder was
adopted and the backup name. The menu should list the same Codex profiles as CodexSwoop.
