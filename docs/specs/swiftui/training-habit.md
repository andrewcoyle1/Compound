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
| Ten minutes, tomorrow or skip | `Core/Training/TrainingHabit/Shorter/` |
| The week as plates on a bar | `Components/DesignSystem/Plates/WeekPlateBar.swift` |
| Screens for screenshots | `STARTSCREEN_HABIT_*` in `Root/EntryPoints/HabitMomentScreen.swift` |

## Stored

Private settings: `training_days` (1 is Monday), `training_cue`, `training_cue_minutes`, `training_identity`,
`push_training_reminders`. Workout: `is_short`. All optional. A saved plan that is given up leaves an empty list,
because saves merge. What was moved, offered or told stays on the phone (`ReminderStore`).

## Why

The sources, and what is Compound's own choice, are in the method notes `habits.trainingHabit`, `habits.shortWorkout`
and `habits.weeklyGoal`, and under *Weekly streak* in `docs/research/algorithms-evidence.md`.
