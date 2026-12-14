#!/usr/bin/env bash
#
# Claude Code SessionStart hook: checks the per-machine settings listed in machine-settings.tsv against
# .claude/settings.local.json. What it prints becomes context for the agent, which then proposes the values, asks the
# user to confirm them and writes the file (see "Per-machine setup" in AGENTS.md). Never blocks.

set -u

root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}
[ -n "$root" ] || exit 0
local_settings="$root/.claude/settings.local.json"
registry="$root/scripts/agent-hooks/machine-settings.tsv"
[ -f "$registry" ] || exit 0

present=$(python3 -c '
import json, sys
try:
    print(" ".join(json.load(open(sys.argv[1])).get("env", {}).keys()))
except Exception:
    print("")' "$local_settings" 2>/dev/null)

missing=""
while IFS=$'\t' read -r key required suggest description; do
    case "$key" in ''|\#*) continue ;; esac
    [ "$required" = yes ] || continue
    case " $present " in *" $key "*) continue ;; esac
    value=$(bash -c "$suggest" 2>/dev/null)
    missing+="  $key = \"$value\"  ($description)"$'\n'
done <"$registry"
[ -n "$missing" ] || exit 0

cat <<MSG
Machine setup needed: $local_settings is missing required per-machine settings. Suggested values for this machine:
$missing
Ask the user to confirm or change them, then create or merge them into the "env" object of that file, keeping any keys
already there (format: .claude/settings.local.json.example; all keys: scripts/agent-hooks/machine-settings.tsv).
The file is gitignored. See "Per-machine setup" in AGENTS.md.
MSG
exit 0
