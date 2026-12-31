#!/usr/bin/env bash
# Archives the SwiftUI app for iPhone and iPad as it ships, and uploads it to App Store Connect. release.yml does both.
#
#   scripts/swift-archive.sh archive [--unsigned]
#   scripts/swift-archive.sh upload
#
# Signing is automatic, through the App Store Connect API key in ASC_API_KEY_PATH, ASC_API_KEY_ID and
# ASC_API_ISSUER_ID, so the machine needs no certificates: Xcode makes what the archive needs, and the export
# signs for distribution with a certificate that Apple keeps. `--unsigned` needs no key, for trying the build.
set -euo pipefail

cd "$(dirname "$0")/.."
archive="$RUNNER_TEMP/Compound.xcarchive"
log="$RUNNER_TEMP/xcodebuild.log"
command="${1:-}"

if [ "${2:-}" = --unsigned ]; then
  signing=(CODE_SIGNING_ALLOWED=NO)
else
  signing=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_API_KEY_PATH"
    -authenticationKeyID "$ASC_API_KEY_ID" -authenticationKeyIssuerID "$ASC_API_ISSUER_ID")
fi

case "$command" in
  archive)
    # The packages stay in the derived data, because the Crashlytics build phase looks for its script there.
    # DERIVED_DATA moves it, for a Mac that other builds share.
    xcodebuild archive \
      -project Compound.xcodeproj \
      -scheme Compound \
      -configuration Release \
      -destination 'generic/platform=iOS' \
      -archivePath "$archive" \
      ${DERIVED_DATA:+-derivedDataPath "$DERIVED_DATA"} \
      COMPILER_INDEX_STORE_ENABLE=NO \
      "${signing[@]}" \
      > "$log" 2>&1 \
      || { grep -E 'error:|ARCHIVE FAILED' "$log" | sort -u | head -50; tail -30 "$log"; exit 1; }
    # What was built, so a log shows which app it was.
    plutil -extract ApplicationProperties xml1 -o - "$archive/Info.plist"
    ;;
  upload)
    # App Store Connect gives the next free build number, as for an upload from Xcode. Not internal-only: a release
    # must be able to reach external testers and App Review.
    cat > "$RUNNER_TEMP/ExportOptions.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key><string>app-store-connect</string>
    <key>destination</key><string>upload</string>
    <key>teamID</key><string>VRNWC32C76</string>
    <key>signingStyle</key><string>automatic</string>
    <key>manageAppVersionAndBuildNumber</key><true/>
    <key>uploadSymbols</key><true/>
</dict>
</plist>
PLIST
    xcodebuild -exportArchive \
      -archivePath "$archive" \
      -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" \
      -exportPath "$RUNNER_TEMP/export" \
      "${signing[@]}"
    ;;
  *)
    echo "Usage: scripts/swift-archive.sh archive [--unsigned] | upload" >&2
    exit 1
    ;;
esac
