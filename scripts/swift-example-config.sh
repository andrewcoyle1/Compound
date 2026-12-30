#!/usr/bin/env bash
# Copies the SwiftUI app's example config into place, so that it builds with no keys: enough for the
# `Compound - Mock` scheme and the unit tests. Never replaces a file that is already there.
set -euo pipefail
cd "$(dirname "$0")/.."

plists=Compound/SupportingFiles/GoogleServicePLists
copy() {
    if [[ -e "$2" ]]; then echo "kept    $2"; else cp "$1" "$2"; echo "created $2"; fi
}
copy Compound/Utilities/Keys.swift.example Compound/Utilities/Keys.swift
copy Compound/Info.plist.example Compound/Info.plist
copy "$plists/GoogleService-Info-Example.plist" "$plists/GoogleService-Info-Dev.plist"
copy "$plists/GoogleService-Info-Example.plist" "$plists/GoogleService-Info-Prod.plist"
