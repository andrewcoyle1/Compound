# The training habit loop

Approved by the owner as drawn, 1 Jan 2027. Training only: calories and weight are never on a streak.

## The rules

- **Nothing asks before the first workout is done.** After one, the offer to pick days is shown once.
- **The days say when, the plan says what.** The plan is a queue, so a missed day leaves its workout next. A picked day
  outranks the plan's own rest day. The number of days becomes the weekly goal.
- **Missed** means a picked day is over and nothing was done since. A workout on another day counts, and lets go of the
  earliest day that week no longer needs (`TrainingHabitAgenda`).
- **Ten minutes** is the warm-ups and first working set of the first four exercises (`keepShortSets`), stored as
  `is_short`. It counts as one workout. Progression, usual times and usual sets leave it out. "Short" is what was
  picked, never what the clock said.
- **Lighter** is an easy round's cut for one workout on one day: half the working sets, 90% of the weight, warm-ups
  kept. "Not Feeling It?" on Today offers it first. It doesn't start the workout, and "Do All of It" undoes it. The
  workout is stored as `is_deload`, so it counts toward the week and progression reads past it. Why it is light is kept
  on the phone and never sent. `LightDay` is the one answer to whether a workout is light, for Today, every Start
  button, Siri, the widgets and the reminders. A new reason is a case there. The training plan's light lifts are one
  (`docs/specs/training-plan-saved.md`).
- **A short night** is one line over the workout on Today: under 6 hours asleep and an hour under the usual, the middle of
  the last 28 nights with at least 14. It changes nothing in the workout. It doesn't show on a rest day, after training,
  before 4 am, over a workout already made lighter, or when no sleep was found, which is never said. Under 2 hours is read
  as a watch that wasn't worn all night.
- **Sleep is asked for once,** on Today, for the day of the first workout made lighter. The switch is in Settings,
  Connections. The answer stays on the phone. What is read is never saved or sent, and nothing about sleep is tracked, so
  no event says that the line was shown.
- **Spare weeks:** one for every fourth met week in a row, two at most. A week that was started and came up short uses
  one once it is over. An empty week uses none. They are worked out from the workouts and never stored.
- **Reminders** are local, one a day at most, and stop after three with no workout. After two missed days Today asks
  whether the moment still fits. While they are on, the evening streak reminder stands down. All of
  the app's notifications are in [notifications.md](notifications.md).
- **On a break** nothing asks.
- No words tell someone that they missed a day, or that a streak is in danger. The pages that explain how the days and
  the plan fit together may say what happens when a day is missed.

## Where things are

| What | Where |
|---|---|
| The plan, and what it waits for | `Managers/Training/Habit/` |
| Picking days, the moment and who | `Core/Training/TrainingHabit/SetUp/` |
| After a workout: bar, week, spare, milestone | `Core/Training/TrainingHabit/AfterWorkout/` |
| A short week, told once in the next | `Core/Training/TrainingHabit/WeekNote/` |
| Lighter, and why a workout is | `Managers/Training/Progression/LightDay.swift` |
| Lighter, ten minutes, tomorrow or skip | `Core/Training/TrainingHabit/Shorter/` |
| How a short night is told | `maths/src/shortNight.ts`, and its Swift copy in `Managers/HealthKitManager/Sleep/` |
| The line, its sheet and the one question | `Core/Today/ShortNight/` |
| The week as plates on a bar | `Components/DesignSystem/Plates/WeekPlateBar.swift` |
| Screens for screenshots | `STARTSCREEN_HABIT_*` in `Root/EntryPoints/HabitMomentScreen.swift` |

## Stored

Private settings: `training_days` (1 is Monday), `training_cue`, `training_cue_minutes`, `training_identity`,
`push_training_reminders`. Workout: `is_short`. All optional. A saved plan that is given up leaves an empty list,
because saves merge. What was moved, offered or told stays on the phone (`ReminderStore`).

## Why

The sources, and what is Compound's own choice, are in the method notes `habits.trainingHabit`, `habits.shortWorkout`, `training.lighterDay`,
`training.shortNight` and `habits.weeklyGoal`, and under *Weekly streak* in `docs/research/algorithms-evidence.md`.
