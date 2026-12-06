#!/bin/bash
# Fast development check (about a minute): formatting, localization, project consistency, security scans
# and the XCTest cases you name. It does not replace scripts/check.sh, which is the release verification.
#   scripts/check-fast.sh                      all AgentSwoopCoreTests (providers, usage, alerts, launch policy)
#   scripts/check-fast.sh 'UsageAlert|Menu'    only test classes or methods matching the regular expression
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/cache/clang build/cache/swiftpm
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang"
./scripts/lint.sh
python3 scripts/check-localization.py
python3 scripts/check-project.py
python3 scripts/audit-baseline.py
filter="${1:-AgentSwoopCoreTests}"
swift test --cache-path "$PWD/build/cache/swiftpm" --filter "$filter"
echo "PASS fast checks (filter: $filter). Run scripts/check.sh --require-xctest once before a release build."
