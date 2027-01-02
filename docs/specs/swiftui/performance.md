# Speed of the SwiftUI app

How the slow screens were found and fixed (31 Dec 2026), how to time them again, and what keeps them fast.

## Timing the screens

`CompoundUnitTests/Core/ScreenSpeedTests.swift` draws the main screens on two years of made-up logs and prints a
`SPEED |` line for each. It is off in ordinary runs. The Mock scheme's own data is too small to show a slow screen.
Time an optimised build, on the Mac mini:

```bash
TEST_RUNNER_COMPOUND_SPEED=1 scripts/with-build-lock.sh xcodebuild test -project Compound.xcodeproj \
  -scheme 'Compound - Mock' -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <your own folder> \
  -only-testing:CompoundUnitTests/ScreenSpeedTests -parallel-testing-enabled NO -enableCodeCoverage NO \
  SWIFT_OPTIMIZATION_LEVEL=-O GCC_OPTIMIZATION_LEVEL=s SWIFT_COMPILATION_MODE=wholemodule
```

Use the times to compare one commit with another. They are a simulator's, not an iPhone's, and move by 50 to 100 ms
when the Mac is busy. The first screen drawn also pays for setting the process up. The screens share their data, so a later one gains from what an earlier one worked out.

To see what grows with the log, add `TEST_RUNNER_COMPOUND_SPEED_YEARS=10`; without it there are two years of logs.

## Timing a launch

- `CompoundUnitTests/Core/LaunchSpeedTests.swift` times opening the saved logs, making the managers and what they are
  asked. Run it as above, with `-only-testing:CompoundUnitTests/LaunchSpeedTests`.
- `LaunchClock` writes a `LAUNCH |` line to the device's log as each stage of a launch is reached, counted from the
  start of the process. Read them from a simulator after a cold launch with
  `xcrun simctl spawn <udid> log show --last 1m --predicate 'category == "Launch"'`. In the Mock scheme, "data
  listening" and "signed in" are mostly the mock services' own waits.

## What was slow

Milliseconds to draw the screen again, iPhone 17 Pro simulator, iOS 27.3, Xcode 27.3:

| Screen | Before (`29730001`) | After (`c1a41081`) |
|---|---|---|
| Energy Balance | 12,837 | 61 |
| Habits | 6,284 | 77 |
| Nutrition analytics | 5,971 | 60 |
| Progress | 3,517 | 218 |
| Everything You Track | 3,464 | 160 |
| Today | 3,397 (first 4,556) | 246 (first 864) |
| One metric | 3,270 | 181 |
| Your Plan | 3,159 | 93 |

The other fourteen took 0.3 s or less before and after. Working out Everything You Track from nothing went from
about 1,800 ms to 35. The causes:

- `Date.dayKey` and `Date(dayKey:)` made a `DateFormatter` each time, and were asked for once per meal.
- The expenditure history was replayed from the first log each time anything read it, often several times a drawing.
- Screens went through every log in a computed property that the view's body read, so on every drawing.

## With years of logs, and at launch

1 Jan 2027, the same simulator. A made-up year is 1,460 meals, 182 workouts, and a weigh-in and steps every day.
Milliseconds, with ten years of logs unless it says otherwise:

| | Before (`3416ede4`) | After (`d5eb1246`) |
|---|---|---|
| Longest the main thread is held while the logs are opened | 698 for the meals alone (79 with one year) | 0.6 |
| Making every manager, Mock samples | 168 | 56 |
| Today, first drawing | 1,186 | 655 |
| Today, drawn again | 715 | 238 |
| Every weigh-in, drawn again | 227 | 97 |
| Writing the built-in exercises | 253 | 7 |
| Cold launch to the first screen, Mock samples, median of five | 1,112 | 926 |

Opening four stores together still takes 767 ms with ten years of logs, and 83 ms with one. The screen waits for it under
the launch opening. About 770 ms of a cold launch pass before any of the app's code runs. With one year of logs, Today's
first drawing was not seen to improve (489, then 856, one reading each, and it is the first screen drawn); drawing it
again went from 163 to 99. The causes:

- Every manager read its whole store on the main thread as the app was made, signed in or not.
- The built-in exercises were read from disk each time anything asked for one.
- Today asked the calendar about every log, and ran the weight trend over every weigh-in several times a drawing.

What an account costs to keep up to date also grows: each listener reads its whole collection again when it has been away
for more than 30 minutes ([Firestore pricing](https://firebase.google.com/docs/firestore/pricing)), which is about 2,350
documents for each made-up year. That was worked out, not measured, and nothing was changed about it.

## Keeping it fast

- Never make a formatter inside a loop or a property that is read per row.
- Work that goes through all the logs belongs in a `Remembered` (`Compound/Utilities/Remembered.swift`), which keeps
  the answer until something it read changes. Everything the work reads must be observable or in its key, or it will
  show an old figure.
- For a range of days, group the logs by day once. Don't filter all of them for each day.
- To find one day's or one week's logs, compare their dates with `Calendar.dayRange(of:)` or `weekRange(of:)`. Don't ask
  the calendar about each log.
- Never read a collection in a manager's `init`. Nothing is opened until somebody is signed in (`KeptLogs`).
- Time a new screen that reads the logs by adding it to `ScreenSpeedTests`.

## Not done

- Nothing was timed on an iPhone.
- Where the clocks change at midnight, the expenditure replay's days can drift off the start of the day and miss
  logs. It did so before this work too. A fix starts in `maths/`.
