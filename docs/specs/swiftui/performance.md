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
when the Mac is busy. The screens share their data, so a later one gains from what an earlier one worked out.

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

## Keeping it fast

- Never make a formatter inside a loop or a property that is read per row.
- Work that goes through all the logs belongs in a `Remembered` (`Compound/Utilities/Remembered.swift`), which keeps
  the answer until something it read changes. Everything the work reads must be observable or in its key, or it will
  show an old figure.
- For a range of days, group the logs by day once. Don't filter all of them for each day.
- Time a new screen that reads the logs by adding it to `ScreenSpeedTests`.

## Not done

- Nothing was timed on an iPhone, and the app's launch was not measured.
- Where the clocks change at midnight, the expenditure replay's days can drift off the start of the day and miss
  logs. It did so before this work too. A fix starts in `maths/`.
