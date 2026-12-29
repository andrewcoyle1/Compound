#!/bin/bash
# Photographs the sample app's screens on an iOS simulator, in dark or light.
#
#   scripts/screenshots.sh <path to Compound.app> <out-dir> <dark|light> [part of 2: 1|2, or iPad, or a list of scenarios]
#
# Each scenario is a state the app can be launched in, listed in src/sample/scenario.ts. Given a part,
# it takes every other one, so two machines can share them. On an iPad it takes the few whose layout differs.
# A list, such as 'today workout', takes only those, on an iPhone.
set -euo pipefail

app=${1:?usage: $0 <Compound.app> <out-dir> <dark|light>}
out=${2:?usage: $0 <Compound.app> <out-dir> <dark|light>}
appearance=${3:?usage: $0 <Compound.app> <out-dir> <dark|light>}
part=${4:-}
bundle=com.andrewcoyle.compound.dev
mkdir -p "$out"

# A Pro iPhone, or an 11-inch iPad Pro, on the newest iOS that has one. The iPhone Duo has two displays, and a newer iOS than
# the others may offer nothing else.
udid=$(xcrun simctl list devices available --json | FAMILY="$([[ $part == iPad ]] && echo iPad || echo iPhone)" python3 -c '
import json, os, re, sys
family = os.environ["FAMILY"]
devices = json.load(sys.stdin)["devices"]
version = lambda runtime: [int(part) for part in re.findall(r"\d+", runtime)]
found = [(re.match(r"iPhone \d+ Pro$|iPad Pro 11", d["name"]) is not None, "Duo" not in d["name"], version(runtime), d["name"], d["udid"])
         for runtime, group in devices.items() if "iOS" in runtime for d in group if d["name"].startswith(family)]
best = max(found)
print(best[3], "on iOS", ".".join(map(str, best[2])), file=sys.stderr)
print(best[4])')

xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$app"
xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100

xcrun simctl ui "$udid" appearance "$appearance"
# The first launch after installing or a change of appearance is slow, and would be photographed blank.
xcrun simctl launch --terminate-running-process "$udid" "$bundle"
sleep 30
scenarios=$(sed -n '/^const scenarios = \[/,/^\]/p' "$(dirname "$0")/../src/sample/scenario.ts" | grep -o "'[^']*'" | tr -d "'")
[[ -n $scenarios ]] || { echo "No scenarios found." >&2; exit 1; }
if [[ $part == iPad ]]; then
  scenarios='today training nutrition progress workout workoutDetail createWorkout logMeal settings onboardingName signIn coachChat'
elif [[ -n $part && $part != [12] ]]; then
  for scenario in $part; do
    grep -qx "$scenario" <<< "$scenarios" || { echo "No scenario is called $scenario." >&2; exit 1; }
  done
  scenarios=$part
elif [[ -n $part ]]; then
  scenarios=$(awk -v part="$part" 'NR % 2 == part % 2' <<< "$scenarios")
fi
for scenario in $scenarios; do
  xcrun simctl launch --terminate-running-process "$udid" "$bundle" -scenario "$scenario"
  # The banner comes ten seconds in and is up for four.
  if [[ $scenario == activityBanner ]]; then
    for second in {1..12}; do
      sleep 1
      xcrun simctl io "$udid" screenshot "$out/$scenario-$appearance-$second.png"
    done
  fi
  # Today moving from one circle to the next, which a picture can't show.
  if [[ $scenario == todayMotion ]]; then
    xcrun simctl io "$udid" recordVideo --codec h264 --force "$out/$scenario-$appearance.mov" &
    recording=$!
    sleep 34
    kill -INT "$recording"
    wait "$recording" || true
  fi
  sleep 6
  # A busy machine can still be starting the app or opening a sheet, so it is photographed until two
  # pictures are the same. One this small is blank. A clock never settles, hence the limit.
  picture="$out/$scenario-$appearance.png"
  # The Live Activity shows once the app is behind another.
  [[ $scenario == liveActivity ]] && xcrun simctl launch "$udid" com.apple.Preferences
  before=
  for _ in 1 2 3 4 5 6; do
    sleep 3
    xcrun simctl io "$udid" screenshot "$picture"
    now=$(md5 -q "$picture")
    [[ $now == "$before" ]] && (($(stat -f %z "$picture") > 130000)) && break
    before=$now
  done
  # A picture the app drew to share, at its own size.
  find "$(xcrun simctl get_app_container "$udid" "$bundle" data)/tmp" -maxdepth 1 -name 'Compound*.png' -exec mv {} "$out/$scenario-$appearance-card.png" \;
done

# A crash leaves a picture of the Home Screen, which would otherwise pass.
# The list is read whole first: `grep -q` closes the pipe on a match, which `pipefail` would count as a failure.
running=$(xcrun simctl spawn "$udid" launchctl list)
if [[ $running != *"$bundle"* ]]; then
  echo "The app is no longer running: it crashed." >&2
  find ~/Library/Logs/DiagnosticReports -name 'Compound*' -exec head -c 6000 {} \; >&2 || true
  exit 1
fi
