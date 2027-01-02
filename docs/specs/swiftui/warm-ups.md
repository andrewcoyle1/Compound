# Warm-ups

Approved by Andrew on 2 Jan 2027, from the [Smarter warm-ups artboards](https://claude.ai/artifact/UXs8ifBCM8mtfZhyQCfMH2).

## Muscles that are already warm

- **The rule** is `maths/src/warmUps.ts` (`warmedBy`, `warmUpCountWhenWarm`), and `WarmMuscles` in Swift, held together by
  `contracts/fixtures/warm-ups-parity.json`. An exercise is warm once every one of its main muscles has had a working
  set earlier in the workout. Muscles that only helped don't count.
- Then the heaviest warm-up stays; two for sets of 6 reps or fewer; none for isolation and core.
- It is Compound's own choice, and `MethodInfo.warmupSets` says so.
- **A plan's own number of warm-ups is never cut**, and neither is a warm-up somebody added, changed or started.
- A superset's partners don't warm each other: all their warm-ups come before the first round.

## In the workout

- A workout is built with the rule (`WorkoutSessionModel.init`), counting the exercises planned before each one.
- The tracker then follows what was really done (`WorkoutTrackerPresenter+Warmups`): when an exercise is moved,
  skipped, swapped, deleted or opened early, the exercises not started yet are worked out again. An exercise that is
  open counts only logged sets, because it is being done now.
- It knows its own warm-ups from a person's by `AutoWarmups`, kept in `ActiveWorkoutScreenState` on the phone. Nothing new
  is written to Firestore.
- With Add Smart Warm-Ups off, in a ten-minute workout, or where the plan can't be found, nothing changes by itself.
- An exercise added or swapped in during a workout gets no warm-ups by itself, as before.

## Adding one: the Warm Up sheet

"+", then Warm-Up. The whole ramp is shown, lightest first, each with its plates, and can be left out or changed before it
goes in. Once the muscles are warm only the heaviest is checked. Ones already in the exercise are not checked; when all of
them are, one more between them is offered. Empty Warm-Up adds one with nothing in it. With no weight on the next
working set, the sheet asks for that first. At the accessibility text sizes, where there is no row of sets, it is reached
from "…", then Add a Set.

To see them: `STARTSCREEN_TRACKER_WARM_UP_SHEET`, `…_WARM_UP_CHANGE`, `…_WARM_UP_WARM`, `…_WARM_UP_NO_WEIGHT` and
`STARTSCREEN_TRACKER_WARM_NOTE`.
