#!/usr/bin/env bash
# Runs a command once no other one started this way is running, so that several sessions can share one Mac:
#
#     scripts/with-build-lock.sh xcodebuild test -project Compound.xcodeproj …
#
# It waits its turn, passes the command's exit status on, and lets go if the command is killed.
set -euo pipefail
[[ $# -gt 0 ]] || { echo "usage: $0 <command> [arguments]" >&2; exit 64; }
exec /usr/bin/lockf -k "$HOME/.compound-build.lock" "$@"
