# Dual Spark 02 — user-selected reference

The current icon recreates the Dual Spark 02 image supplied by the user: two solid four-point pixel sparks at bottom-left and top-right, with two separate opposing stepped arc segments. The app tile has a warm charcoal gradient, a subtle edge and soft coral bloom behind a sharply painted silhouette. Small sizes retain flat charcoal and exact coral `#FF5A36` cells. No poster text, grid or caption is part of the icon.

The Menu Bar composition follows the reference's rotated layout, with sparks at top-left and bottom-right. It is a monochrome template with transparent background, separately redrawn for native 18pt/36px usage. macOS supplies light, dark and selected tints. A reusable 24px master is also included.

`scripts/generate-icon.swift` is the editable master. `scripts/generate-icons.sh` reproduces four SVG masters in `Resources/Branding`, ten AppIcon PNG slots (16–1024px), `Resources/AppIcon.icns` and the Menu Bar masks. Integer coordinates and an independent foreground paint pass keep pixel cells crisp over the bloom. The 16px app glyph has an optical redraw.

The existing asset catalog, `CFBundleIconFile=AppIcon` and NSStatusItem template loader are retained. SwiftPM bundles contain ICNS and both Menu Bar PNGs; native Xcode uses the same catalog. No account, authorization or lifecycle code changes are needed.

Previews under `build/branding/dual-spark/`:

- `AppIcon-512.png`: the app tile.
- `Preview.png`: actual and enlarged small sizes, plus illustrative Menu Bar tint states.
- `MenuBar-24.png`: transparent monochrome reference-size export.
- `Dock-Finder-Mockup.png`: illustrative Dock/Finder context.

`scripts/check-icons.swift` decodes all PNG/ICNS representations, verifies slots, exact foreground color and area, transparent margins and binary template alpha. At small sizes it asserts exactly four eight-connected shapes with the expected component areas and filled spark centers. This replaces the previous connected, hollow-node design check because the user's new reference intentionally has two sparks and two separate arcs. `--bundle PATH` compares bundled resources byte for byte and checks icon references and absence of fixture flags. Repeated generation is checked using resource hashes.

The installed app is checked against Release after a verified backup and scoped replacement. No Finder/Dock caches are cleared or system processes forcibly restarted. Bundle-resource verification confirms the installed payload; any stale system thumbnail remains a manual UI observation.
