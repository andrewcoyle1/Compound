#!/usr/bin/env bash
# Writes a made-up production config through swift-release-config.mjs, so that the release's build can be tried
# without the secrets. Only the Google client id is real, because the project must match it, and it is public.
set -euo pipefail
cd "$(dirname "$0")/.."
folder="$(mktemp -d)"
trap 'rm -rf "$folder"' EXIT

client="$(sed -nE 's/.*com\.googleusercontent\.apps\.(94958324260-[a-z0-9]+).*/\1/p' Compound/Info.plist.example)"
cat > "$folder/GoogleService-Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>API_KEY</key><string>made-up</string>
    <key>BUNDLE_ID</key><string>com.andrewcoyle.compound</string>
    <key>CLIENT_ID</key><string>$client.apps.googleusercontent.com</string>
    <key>GCM_SENDER_ID</key><string>1</string>
    <key>GOOGLE_APP_ID</key><string>1:1:ios:1</string>
    <key>PROJECT_ID</key><string>dialed-c3cb5</string>
    <key>REVERSED_CLIENT_ID</key><string>com.googleusercontent.apps.$client</string>
    <key>STORAGE_BUCKET</key><string>made-up</string>
</dict>
</plist>
PLIST
echo '{"REVENUECAT_APPLE_API_KEY_PROD":"made-up","STRAVA_CLIENT_ID_PROD":"1","MIXPANEL_TOKEN_PROD":"made-up"}' > "$folder/dart_defines.json"
node scripts/swift-release-config.mjs "$folder/dart_defines.json" "$folder/GoogleService-Info.plist"
