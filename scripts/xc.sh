#!/usr/bin/env bash
#
# One way for agents (and people) to build and test from the command line, following the machine rules in AGENTS.md:
# arm64 only, one DerivedData per checkout, one simulator, no parallel testing, a result bundle and a short summary.
#
#   scripts/xc.sh build [scheme]                  # default Windscribe-Debug; WindscribeTV-* builds for tvOS
#   scripts/xc.sh test [--only Target/Suite ...]  # WindscribeTests on one iOS simulator
#
# Options (before or after the command):
#   --only <identifier>   passed to -only-testing; repeatable
#   --timeout <seconds>   stop xcodebuild after this long (exit 124)
#   --simulator <udid>    run on this simulator instead of picking one
#
# Environment: WS_DERIVED_DATA (default ~/Library/Developer/Xcode/DerivedData/agent-<checkout name>),
# WS_SIMULATOR_NAME (default "iPhone 17 Pro"). Logs and result bundles go to $TMPDIR/xc/<checkout name>/.

set -euo pipefail

root=$(git rev-parse --show-toplevel)
cd "$root"
checkout=$(basename "$root")
derived=${WS_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/agent-$checkout}
out="${TMPDIR:-/tmp}/xc/$checkout"
mkdir -p "$out"

action=""
scheme=""
timeout=0
simulator=""
only=()
while [ $# -gt 0 ]; do
    case "$1" in
        build|test) action=$1 ;;
        --only) only+=("-only-testing:$2"); shift ;;
        --timeout) timeout=$2; shift ;;
        --simulator) simulator=$2; shift ;;
        -h|--help) sed -n '3,16p' "$0"; exit 0 ;;
        *) scheme=$1 ;;
    esac
    shift
done
[ -n "$action" ] || { sed -n '3,16p' "$0"; exit 64; }

# Runs xcodebuild into a log, with an optional time limit (macOS has no timeout command).
run() {
    local log=$1; shift
    echo "xcodebuild $* (log: $log)"
    xcodebuild "$@" >"$log" 2>&1 &
    local pid=$! expired="$log.expired"
    rm -f "$expired"
    if [ "$timeout" -gt 0 ]; then
        # The watchdog's output is detached, so its sleep doesn't hold a caller's pipe (`xc.sh … | tail`) open.
        ( sleep "$timeout" && kill -TERM "$pid" 2>/dev/null && touch "$expired" ) >/dev/null 2>&1 &
        local watchdog=$!
    fi
    local status=0
    wait "$pid" || status=$?
    if [ "$timeout" -gt 0 ]; then
        pkill -P "$watchdog" sleep 2>/dev/null || true
        kill "$watchdog" 2>/dev/null || true
    fi
    if [ -e "$expired" ]; then
        rm -f "$expired"
        echo "Stopped after ${timeout}s (--timeout)."
        status=124
    fi
    return "$status"
}

# A booted simulator of the wanted model, else one of that model to boot (the guard hook caps how many are booted).
pick_simulator() {
    local name=${WS_SIMULATOR_NAME:-iPhone 17 Pro}
    xcrun simctl list devices available -j | NAME="$name" python3 -c '
import json, os, sys
devices = [d for runtime, ds in json.load(sys.stdin)["devices"].items() if "iOS" in runtime for d in ds]
named = [d for d in devices if d["name"] == os.environ["NAME"]] or [d for d in devices if d["name"].startswith("iPhone")]
booted = [d for d in named if d["state"] == "Booted"]
print((booted or named)[0]["udid"] if named else "")'
}

stamp=$(date +%Y%m%d-%H%M%S)
common=(-project Windscribe.xcodeproj -derivedDataPath "$derived" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES)

case "$action" in
build)
    scheme=${scheme:-Windscribe-Debug}
    platform="iOS Simulator"
    [[ "$scheme" == WindscribeTV* ]] && platform="tvOS Simulator"
    log="$out/build-$scheme-$stamp.log"
    status=0
    run "$log" build "${common[@]}" -scheme "$scheme" -destination "generic/platform=$platform" CODE_SIGNING_ALLOWED=NO || status=$?
    grep -E '^/.*: error:' "$log" | sort -u | head -30 || true
    [ "$status" -eq 0 ] && echo "BUILD SUCCEEDED: $scheme" || echo "BUILD FAILED ($status): $scheme, see $log"
    exit "$status"
    ;;
test)
    scheme=${scheme:-WindscribeTests}
    simulator=${simulator:-$(pick_simulator)}
    [ -n "$simulator" ] || { echo "No iOS simulator found; set --simulator or WS_SIMULATOR_NAME." >&2; exit 69; }
    if ! xcrun simctl list devices booted | grep -q "$simulator"; then
        echo "Booting $simulator (shut it down when done: xcrun simctl shutdown $simulator)"
        xcrun simctl boot "$simulator"
    fi
    log="$out/test-$stamp.log"
    bundle="$out/test-$stamp.xcresult"
    status=0
    run "$log" test "${common[@]}" -scheme "$scheme" -destination "id=$simulator" \
        -parallel-testing-enabled NO -resultBundlePath "$bundle" ${only[@]+"${only[@]}"} || status=$?
    if [ -f "$bundle/Info.plist" ]; then
        xcrun xcresulttool get test-results summary --path "$bundle" | python3 -c '
import json, sys
s = json.load(sys.stdin)
result, passed, failed, skipped = (s.get(k, 0) for k in ("result", "passedTests", "failedTests", "skippedTests"))
print(f"{result}: {passed} passed, {failed} failed, {skipped} skipped")
for f in s.get("testFailures", []):
    test, text = f.get("testIdentifierString"), f.get("failureText", "").splitlines()[0]
    print(f"  FAILED {test}: {text}")'
    else
        grep -E '^/.*: error:' "$log" | sort -u | head -30 || true
    fi
    echo "log: $log"
    [ -f "$bundle/Info.plist" ] && echo "result bundle: $bundle"
    exit "$status"
    ;;
esac
