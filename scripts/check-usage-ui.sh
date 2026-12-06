#!/bin/bash
# Offscreen renders of the per-profile usage block with synthetic data. No app, window, process or user storage.
set -euo pipefail
cd "$(dirname "$0")/.."
output="$PWD/build/usage-ui"
rm -rf "$output"
mkdir -p "$output/module" build/cache/clang
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang"
swiftc -swift-version 6 -parse-as-library -whole-module-optimization -emit-library -emit-module -module-name CodexSwoopCore \
  Sources/CodexSwoopCore/*.swift -o "$output/module/libCodexSwoopCore.dylib" \
  -emit-module-path "$output/module/CodexSwoopCore.swiftmodule"
swiftc -swift-version 6 -parse-as-library -whole-module-optimization -emit-library -emit-module -module-name AgentSwoopCore \
  -I "$output/module" -L "$output/module" -lCodexSwoopCore -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoopCore/*.swift Sources/AgentSwoopCore/Usage/*.swift -o "$output/module/libAgentSwoopCore.dylib" \
  -emit-module-path "$output/module/AgentSwoopCore.swiftmodule"
swiftc -parse-as-library -swift-version 6 -I "$output/module" -L "$output/module" -lCodexSwoopCore -lAgentSwoopCore \
  -Xlinker -rpath -Xlinker "$output/module" \
  Sources/AgentSwoop/UsageModelView.swift Tests/UI/UsageRenderingChecks.swift -o "$output/usage-ui-checks"
"$output/usage-ui-checks" "$output"
