#!/bin/bash
# Photographs the sample app's screens on an iOS simulator, in dark or light.
#
#   scripts/screenshots.sh <path to CompoundRN.app> <out-dir> <dark|light>
#
# Each scenario is a state the app can be launched in (src/sample/scenario.ts).
set -euo pipefail

app=${1:?usage: $0 <CompoundRN.app> <out-dir> <dark|light>}
out=${2:?usage: $0 <CompoundRN.app> <out-dir> <dark|light>}
appearance=${3:?usage: $0 <CompoundRN.app> <out-dir> <dark|light>}
bundle=com.andrewcoyle.compound.rn.dev
mkdir -p "$out"

# A Pro iPhone on the newest iOS that has one. The iPhone Duo has two displays, and a newer iOS than
# the others may offer nothing else.
udid=$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
version = lambda runtime: [int(part) for part in re.findall(r"\d+", runtime)]
found = [(re.fullmatch(r"iPhone \d+ Pro", d["name"]) is not None, "Duo" not in d["name"], version(runtime), d["name"], d["udid"])
         for runtime, group in devices.items() if "iOS" in runtime for d in group if d["name"].startswith("iPhone")]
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
for scenario in today workout rest keypad plateCalculator exerciseEquipmentSheet exerciseSettings minimized methodInfo signIn checkIn checkInSheet weightGoal goalTarget goalRate goalSummary dietPlan dietPlanReview newAccount onboardingName onboardingBirth onboardingHeight onboardingBurn onboardingDisclaimer onboardingGoal onboardingGym onboardingProgram onboardingDiet weeklyReview history workoutDetail correctWorkout startTime workoutLength training workouts workoutPlan customWorkout createWorkout editWorkout editTargets mesocycles createMesocycle editMesocycle prebuiltMesocycle macrocycles createMacrocycle editMacrocycle exercises createExercise exerciseMuscles exerciseEquipment exerciseDetails exercise exerciseCharts exerciseRecords nutrition meal nutritionOverview foods food recipe progress nutritionAnalytics expenditure energyBalance weightTrend goalProgress weighInHabit muscle muscleBalance ratio profile editProfile username weeklyGoal deleteAccount saveAccount settings units foodLogSettings expenditureSettings workoutSettings restTimer timerDuration gymProfiles gym plates stacks logWeight logMeasurement timelineActions itemAmount createFood createRecipe logMeal addFood; do
  xcrun simctl launch --terminate-running-process "$udid" "$bundle" -scenario "$scenario"
  sleep 6
  # A busy machine can still be starting the app or opening a sheet, so it is photographed until two
  # pictures are the same. One this small is blank. A clock never settles, hence the limit.
  picture="$out/$scenario-$appearance.png"
  before=
  for _ in 1 2 3 4 5 6; do
    sleep 3
    xcrun simctl io "$udid" screenshot "$picture"
    now=$(md5 -q "$picture")
    [[ $now == "$before" ]] && (($(stat -f %z "$picture") > 130000)) && break
    before=$now
  done
done

# A crash leaves a picture of the Home Screen, which would otherwise pass.
# The list is read whole first: `grep -q` closes the pipe on a match, which `pipefail` would count as a failure.
running=$(xcrun simctl spawn "$udid" launchctl list)
if [[ $running != *"$bundle"* ]]; then
  echo "The app is no longer running: it crashed." >&2
  find ~/Library/Logs/DiagnosticReports -name 'CompoundRN*' -exec head -c 6000 {} \; >&2 || true
  exit 1
fi
