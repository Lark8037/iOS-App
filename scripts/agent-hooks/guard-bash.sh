#!/usr/bin/env bash
#
# Claude Code PreToolUse hook for Bash: stops commands that break the agent rules in AGENTS.md.
# Reads the tool call as JSON on stdin; exit 2 blocks the command and shows the reason to the agent.
# Per-machine override: WS_AGENT_MAX_SIMULATORS (default 3).

set -u

command=$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input", {}).get("command", ""))' 2>/dev/null) || exit 0
[ -n "$command" ] || exit 0

block() {
    echo "Blocked by scripts/agent-hooks/guard-bash.sh: $1" >&2
    exit 2
}

# Parallel testing clones the simulator once per worker; interrupted runs leak the clones.
if printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])xcodebuild[[:space:]]([^;&|]*[[:space:]])?test(-without-building)?([[:space:]]|$)' &&
    ! printf '%s' "$command" | grep -Eq -- '-parallel-testing-enabled[[:space:]]+NO'; then
    block "xcodebuild test needs -parallel-testing-enabled NO (or use scripts/xc.sh test)."
fi

# Each booted simulator costs 1-2 GB.
if printf '%s' "$command" | grep -Eq 'simctl[[:space:]]+boot([[:space:]]|$)'; then
    limit=${WS_AGENT_MAX_SIMULATORS:-3}
    booted=$(xcrun simctl list devices booted 2>/dev/null | grep -c '(Booted)')
    if [ "$booted" -ge "$limit" ]; then
        block "$booted simulators are already booted (limit $limit, WS_AGENT_MAX_SIMULATORS). Reuse a booted one or wait."
    fi
fi

# Shared branches only change through merge requests. Without a refspec, git pushes the current branch.
if printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])git[[:space:]]+([^;&|]*[[:space:]])?push([[:space:]]|$)'; then
    current=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
    target=$(PUSH_COMMAND="$command" CURRENT="$current" python3 - <<'PY'
import os, re, shlex
protected = re.compile(r'^(main|neo-[^:]*|release-[^:]*)$')
for segment in re.split(r'&&|\|\||;|\|', os.environ["PUSH_COMMAND"]):
    try:
        words = shlex.split(segment)
    except ValueError:
        words = segment.split()
    if "git" not in words or "push" not in words[words.index("git"):]:
        continue
    args = [w for w in words[words.index("push") + 1:] if not w.startswith("-")]
    refspecs = args[1:] or [os.environ["CURRENT"]]
    for refspec in refspecs:
        branch = refspec.lstrip("+").split(":")[-1].removeprefix("refs/heads/")
        if branch == "HEAD":
            branch = os.environ["CURRENT"]
        if protected.match(branch):
            print(branch)
            raise SystemExit
PY
)
    if [ -n "$target" ]; then
        block "pushes to $target go through a merge request (main, neo-* and release-* are shared)."
    fi
fi

# Merging and approving are the reviewer's call.
if printf '%s' "$command" | grep -Eq '(^|[;&|[:space:]])glab[[:space:]]+mr[[:space:]]+(merge|approve)([[:space:]]|$)' ||
    printf '%s' "$command" | grep -Eq 'glab[[:space:]]+api[^;&|]*merge_requests/[0-9]+/(merge|approve)([^a-z_]|$)'; then
    block "agents don't merge or approve merge requests."
fi

exit 0
