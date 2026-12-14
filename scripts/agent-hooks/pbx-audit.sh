#!/usr/bin/env bash
#
# Claude Code PostToolUse hook for Edit/Write: after a change to project.pbxproj, runs scripts/pbx_audit.py on the
# edited file and on the committed one, and reports only what the edit added (missing files, duplicate membership,
# IDs without an object). Exit 2 shows the report to the agent.

set -u

file=$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input", {}).get("file_path", ""))' 2>/dev/null) || exit 0
case "$file" in
    *.xcodeproj/project.pbxproj) ;;
    *) exit 0 ;;
esac

root=$(git -C "$(dirname "$file")" rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
relative=${file#"$root"/}
targets=(Windscribe WindscribeTV WindscribeTests)

after=$(python3 scripts/pbx_audit.py "$relative" --targets "${targets[@]}" 2>&1)
committed=$(mktemp)
trap 'rm -f "$committed"' EXIT
if git show "HEAD:$relative" >"$committed" 2>/dev/null; then
    before=$(python3 scripts/pbx_audit.py "$committed" --targets "${targets[@]}" 2>&1)
else
    before=""
fi

# File counts change with every addition; compare only the problem lists.
problems() {
    sed -E 's/: [0-9]+ files, /: /'
}
added=$(comm -13 <(printf '%s\n' "$before" | problems | sort) <(printf '%s\n' "$after" | problems | sort) |
    grep -E "missing=\[.+\]|duplicates=\[.+\]|IDs without object definition: \[.+\]")
[ -z "$added" ] && exit 0

echo "project.pbxproj audit after this edit (compared with HEAD):" >&2
echo "$added" >&2
exit 2
