## Summary

<!-- Briefly describe what this pull request changes and why. -->

## Verification

- **Automated checks run:**
  - [ ] `./scripts/check-fast.sh`
  - [ ] `python3 scripts/audit-baseline.py && python3 scripts/audit-baseline.py --staged`
  - [ ] `./scripts/check-account-setup-ui.sh` / `./scripts/check-usage-ui.sh` (if UI changed)
  - [ ] `./scripts/check.sh --require-xctest` (if release/core/build change)
- **Manual checks (if any):**
  <!-- Clearly note any manual macOS verification performed separately from automated tests. -->

## Permanent Invariants Checklist

- [ ] **Version independence:** No vendor version/build allowlists, minimums, or version comparisons that gate operations.
- [ ] **Open always available:** Open / New Session are never disabled by errors, stale state, or usage monitoring.
- [ ] **Safety & privacy:** No credential extraction, no bundle modification, no inference requests for usage monitoring, no real personal data/paths/screenshots committed.
- [ ] **Localization:** Any new user-facing strings use `L10n.text(...)` with EN, RU, and UZ-Latn entries regenerated via `python3 scripts/generate-localization.py`.
