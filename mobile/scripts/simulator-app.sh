#!/bin/bash
# Builds the sample app for the iOS simulator in two halves, so that the native one can be kept and used again
# (.github/workflows/mobile.yml). Run in `mobile/`.
#
#   scripts/simulator-app.sh javascript <out.tar>                              any machine, after `npm ci`
#   scripts/simulator-app.sh native <out.tar>                                  a Mac, after `npm ci`: about 25 minutes
#   scripts/simulator-app.sh join <native.tar> <javascript.tar> <out-dir>      a Mac: leaves Compound.app in out-dir
#
# The native half has no JavaScript in it, so an old one can never show old screens: without the other half it doesn't
# start. It carries the Hermes compiler it was built with, as another version's bytecode would not run.
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

case "${1:-}" in
  javascript)
    out=${2:?}
    # What the "Bundle React Native code and images" phase of the Xcode project runs.
    entry=$(node -e "require('expo/scripts/resolveAppEntry')" "$PWD" ios absolute | tail -n 1)
    NODE_ENV=production npx expo export:embed --entry-file "$entry" --platform ios --dev false --minify false --reset-cache \
      --bundle-output "$work/main.js" --assets-dest "$work"
    tar -cf "$out" -C "$work" .
    ;;
  native)
    out=${2:?}
    log="$work/xcodebuild.log"
    npx expo prebuild --platform ios --no-install
    (cd ios && pod install)
    xcodebuild build \
      -workspace ios/Compound.xcworkspace \
      -scheme Compound \
      -configuration Release \
      -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$work/build" \
      ARCHS=arm64 CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO SKIP_BUNDLING=1 \
      > "$log" 2>&1 \
      || { grep -E 'error:|BUILD FAILED' "$log" | sort -u | head -50; tail -30 "$log"; exit 1; }
    products="$work/build/Build/Products/Release-iphonesimulator"
    [[ ! -e $products/Compound.app/main.jsbundle ]] || { echo "The native half has JavaScript in it." >&2; exit 1; }
    # A tar keeps the executable bits.
    tar -cf "$out" -C "$products" Compound.app -C "$PWD/ios/Pods/hermes-engine/destroot/bin" hermesc
    ;;
  join)
    native=${2:?} javascript=${3:?} out=${4:?}
    mkdir -p "$out" "$work/javascript"
    tar -xf "$native" -C "$out"
    tar -xf "$javascript" -C "$work/javascript"
    "$out/hermesc" -emit-binary -max-diagnostic-width=80 -O -out "$out/Compound.app/main.jsbundle" "$work/javascript/main.js"
    rm "$work/javascript/main.js"
    cp -R "$work/javascript/." "$out/Compound.app/"
    ;;
  *)
    sed -n '2,/^set/p' "$0" >&2
    exit 1
    ;;
esac
