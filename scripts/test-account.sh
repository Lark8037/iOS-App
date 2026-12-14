#!/bin/bash
# Test accounts for manual and agent-run testing, kept in the login Keychain.
# The repo is public, so accounts are only ever referred to by label.
#
#   scripts/test-account.sh add pro-prod        store (or replace) an account; prompts for both values
#   scripts/test-account.sh list                labels on this Mac
#   scripts/test-account.sh username pro-prod   print the username
#   scripts/test-account.sh type pro-prod [element_token]
#                                               type the password into Simulator's focused field
#                                               (or the Cua Driver element given), via Cua Driver
#
# There is deliberately no command that prints a password. `type` passes it from
# the Keychain to Cua Driver on stdin, so it never lands in a command line,
# transcript or log. (`simctl pbcopy` would be simpler, but it silently leaves
# the pasteboard empty on the iOS 26.5 runtime with Xcode 27.)

set -euo pipefail

SERVICE="windscribe-test"

usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 64
}

require_label() {
    [[ -n "${1:-}" ]] || usage
}

case "${1:-}" in
    add)
        require_label "${2:-}"
        read -r -p "Username for $2: " username
        # -w last with no value makes security prompt for the password without echoing it.
        security add-generic-password -U -s "$SERVICE" -a "$2" -j "$username" -w
        echo "Stored $2"
        ;;
    list)
        # Each item starts with a "keychain:" line; its attributes list acct before svce.
        security dump-keychain 2>/dev/null \
            | awk -v svc="\"$SERVICE\"" '
                /^keychain:/ { if (service == svc && account != "") print account; account = ""; service = "" }
                /"acct"<blob>=/ { account = $0; sub(/.*"acct"<blob>="/, "", account); sub(/"$/, "", account) }
                /"svce"<blob>=/ { service = $0; sub(/.*"svce"<blob>=/, "", service) }
                END { if (service == svc && account != "") print account }' \
            | sort -u
        ;;
    username)
        require_label "${2:-}"
        security find-generic-password -s "$SERVICE" -a "$2" 2>/dev/null \
            | sed -n 's/.*"icmt"<blob>="\(.*\)"$/\1/p'
        ;;
    type)
        require_label "${2:-}"
        driver="$(command -v cua-driver || echo "$HOME/.local/bin/cua-driver")"
        pid="$(pgrep -x Simulator | head -1)"
        [[ -n "$pid" ]] || { echo "Simulator is not running" >&2; exit 1; }
        # Only success or failure is printed: the driver's reply may echo what it typed.
        security find-generic-password -s "$SERVICE" -a "$2" -w \
            | python3 -I -c '
import json, sys
args = {"pid": int(sys.argv[1]), "text": sys.stdin.read().rstrip("\n")}
if len(sys.argv) > 2:
    args["element_token"] = sys.argv[2]
print(json.dumps(args))' "$pid" ${3:+"$3"} \
            | "$driver" call type_text >/dev/null 2>&1 \
            && echo "Typed the password for $2" \
            || { echo "Typing the password for $2 failed; check the field has focus" >&2; exit 1; }
        ;;
    *)
        usage
        ;;
esac
