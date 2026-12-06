#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in ''|--with-menu-bar|--with-accessibility) ;; *) echo 'Usage: scripts/check-account-setup-ui.sh [--with-menu-bar|--with-accessibility]' >&2; exit 2;; esac
mkdir -p build/account-setup-ui/module build/cache/clang
output="$PWD/build/account-setup-ui"
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang"
swiftc -swift-version 6 -parse-as-library -whole-module-optimization -emit-library -emit-module -module-name CodexSwoopCore \
  Sources/CodexSwoopCore/*.swift -o "$output/module/libCodexSwoopCore.dylib" \
  -emit-module-path "$output/module/CodexSwoopCore.swiftmodule"
swiftc -swift-version 6 -parse-as-library -whole-module-optimization -emit-library -emit-module -module-name AgentSwoopCore \
  -I "$output/module" -L "$output/module" -lCodexSwoopCore -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoopCore/*.swift Sources/AgentSwoopCore/Usage/*.swift -o "$output/module/libAgentSwoopCore.dylib" \
  -emit-module-path "$output/module/AgentSwoopCore.swiftmodule"
swiftc -swift-version 6 -D DEBUG -D SETUP_UI_CHECKS -parse-as-library \
  -I "$output/module" -L "$output/module" -lCodexSwoopCore -lAgentSwoopCore -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoop/*.swift Tests/UI/AccountSetupRenderingChecks.swift -o "$output/account-setup-ui-checks"
fixture="$(mktemp -d /private/tmp/agentswoop-setup-ui-XXXXXX)"
trap 'rm -rf "$fixture"' EXIT
# macOS Bash 3.2 treats an empty array as unbound under nounset.
if [ "${1:-}" = --with-accessibility ]; then
  "$output/account-setup-ui-checks" "$output" --test-storage-root "$fixture" --with-accessibility
else
  "$output/account-setup-ui-checks" "$output" --test-storage-root "$fixture"
fi
# AS-005: six-provider synthetic layout fixtures built from the production row components.
swiftc -swift-version 6 -D DEBUG -D SETUP_UI_CHECKS -parse-as-library \
  -I "$output/module" -L "$output/module" -lCodexSwoopCore -lAgentSwoopCore -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoop/*.swift Tests/UI/LayoutFixtureChecks.swift -o "$output/layout-fixture-checks"
mkdir -p "$output/layout"
"$output/layout-fixture-checks" "$output/layout" -AppleShowScrollBars WhenScrolling
"$output/layout-fixture-checks" "$output/layout" --scrollbar-only -AppleShowScrollBars Always
if [ "${1:-}" = --with-menu-bar ]; then
swiftc -swift-version 6 -D DEBUG -D SETUP_UI_CHECKS -parse-as-library \
  -I "$output/module" -L "$output/module" -lCodexSwoopCore -lAgentSwoopCore -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoop/*.swift Tests/UI/PopoverAnchorChecks.swift -o "$output/popover-anchor-checks"
"$output/popover-anchor-checks"
else
  echo 'SKIP live AppKit anchor checks: use --with-menu-bar in a logged-in macOS desktop session'
fi
