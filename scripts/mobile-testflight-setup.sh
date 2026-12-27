#!/usr/bin/env bash
# Gives GitHub what .github/workflows/mobile-testflight.yml needs to put the React Native app on TestFlight.
# Run it once, on the Mac that builds the Flutter app, signed in to GitHub with `gh auth login`. Run it again
# whenever the config or the API key changes.
#
#   scripts/mobile-testflight-setup.sh <AuthKey_….p8> <Key ID> <Issuer ID>
#
# The key is an App Store Connect API key with the Admin role, which signing for distribution needs. The script
# makes the `testflight` environment, which only `development` can use, and stores five secrets in it. It prints
# none of them.
set -euo pipefail

if [ $# -ne 3 ] || [ ! -f "$1" ]; then
  echo "Usage: scripts/mobile-testflight-setup.sh <AuthKey_….p8> <Key ID> <Issuer ID>" >&2
  exit 1
fi
if ! grep -q 'BEGIN PRIVATE KEY' "$1"; then
  echo "$1 is not an App Store Connect API key (.p8)." >&2
  exit 1
fi
key="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
key_id="$2"
issuer_id="$3"
repo=andrewcoyle1/Compound

cd "$(dirname "$0")/.."
node scripts/mobile-config.mjs
if [ ! -s mobile/.env.local ]; then
  echo "mobile/.env.local is missing or empty: app/dart_defines.json has none of the keys it is made from." >&2
  exit 1
fi

gh api --silent -X PUT "repos/$repo/environments/testflight" --input - <<'JSON'
{ "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true } }
JSON
branches="repos/$repo/environments/testflight/deployment-branch-policies"
if ! gh api "$branches" -q '.branch_policies[].name' | grep -qx development; then
  gh api --silent -X POST "$branches" -f name=development
fi

secret() { gh secret set "$1" --repo "$repo" --env testflight; }
base64 < mobile/firebase/GoogleService-Info.plist | tr -d '\n' | secret MOBILE_GOOGLE_SERVICE_INFO_DEV
base64 < mobile/.env.local | tr -d '\n' | secret MOBILE_ENV_DEV
secret ASC_API_KEY_P8 < "$key"
printf '%s' "$key_id" | secret ASC_API_KEY_ID
printf '%s' "$issuer_id" | secret ASC_API_ISSUER_ID
echo "Done. The next merge into development that changes mobile/ goes to TestFlight."
