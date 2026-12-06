#!/bin/bash
# Reproducible, read-only idle measurement of a running AgentSwoop: CPU, memory, threads, descriptors,
# child processes, cache and log size. Sends no signal and touches nothing.
#   scripts/measure-idle.sh [seconds=60] [interval=10]
set -euo pipefail
duration="${1:-60}"; interval="${2:-10}"
pid="$(pgrep -x AgentSwoop | head -1 || true)"
[ -n "$pid" ] || { echo 'AgentSwoop is not running' >&2; exit 1; }
bundle="$(ps -o comm= -p "$pid")"
echo "AgentSwoop pid=$pid $(defaults read "$(dirname "$bundle")/../Info" CFBundleShortVersionString 2>/dev/null || echo '?') uptime=$(ps -o etime= -p "$pid" | xargs)"
echo "host: $(sysctl -n hw.model), load average: $(sysctl -n vm.loadavg | tr -d '{}' | xargs)"
samples=$((duration / interval))
top -pid "$pid" -l "$((samples + 1))" -s "$interval" -stats pid,cpu,mem,threads,ports,idlew 2>/dev/null |
  awk -v pid="$pid" '$1 == pid { n++; if (n > 1) { cpu += $2; if ($2 > peak) peak = $2; idle += $NF; threads = $4; mem = $3; k++ } }
    END { if (k) printf "samples=%d  cpu mean=%.2f%% peak=%.1f%%  idle wakeups/interval mean=%.1f  threads=%s  mem=%s\n", k, cpu / k, peak, idle / k, threads, mem }'
echo "resident: $(( $(ps -o rss= -p "$pid") / 1024 )) MB  descriptors: $(lsof -p "$pid" 2>/dev/null | wc -l | xargs)  children: $(pgrep -P "$pid" | wc -l | xargs)"
support="$HOME/Library/Application Support/AgentSwoop"
echo "support folder: $(du -sh "$support" 2>/dev/null | cut -f1)  usage cache: $(du -sh "$support/Usage" 2>/dev/null | cut -f1 || echo 0)"
echo "own log lines (last 2 min): $(log show --last 2m --predicate "process == 'AgentSwoop'" --style compact 2>/dev/null | wc -l | xargs)"
