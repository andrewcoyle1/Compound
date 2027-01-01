# The plates style

How the SwiftUI app's new screens are built. The drawings are the owner's approved artboards; this page says which
part to use and what was decided in code. Screens not yet redrawn keep the older parts and tokens described in
`docs/specs/ui-framework/CONTRACT.md`, and the two sets live side by side until the last screen is moved.

Everything is in `Compound/Components/DesignSystem/Plates/`. To look at it all, open the previews in
`PlateGallery.swift`, or launch the Mock scheme with `UI_TESTING STARTSCREEN_PLATES_CARDS` (also `_CHOICES`,
`_FIGURES`, `_CHARTS`, `_RULER`, `_KEYPAD`, `_STATES`).

## Rules

- **Plates, not lists.** Things that are alike are plates in a `PlateGrid`, never rows.
- **One figure leads.** It is rounded and heavy; everything else on the plate is small.
- **Orange is the one main action.** One `.platePrimary` button on a screen. Soft orange is done, black is now or
  picked, and the rest is gray.
- **Color is data.** A hue belongs to one metric and is never decoration.
- **Dashed means not there yet.** Never dash something that exists.
- **Every screen moves**, through the parts below. Nothing waits for a motion, and nothing loops except loading plates
  and the mark while something is worked out.
- **Empty, loading, offline and error** are built with the screen.
- **Every calculated figure has its ⓘ** (`method:` on the parts that show one).

## Parts

| For | Use |
|---|---|
| A figure and what it means | `PlateCard`, with `surface: .hue(_:)` when the figure is a metric's own |
| Something not there yet | `AddPlate`; `PouringPlate` when logging fills it in place; `EmptyPlate` for the first step |
| Choosing | `ChoicePlate`, `SwitchPlate`, `FoodPlate` (can be left out), `SegmentPills` |
| An amount | `StepperPlate` for a step either way, `Ruler` for the exact number, `Keypad` for typing it |
| Going somewhere | `LinkPlate`, four across |
| Words a person wrote | `NotePlate` |
| The foot of a tab | `.footCard { FootFigure(…) }`, with `foldsBesideTab: true` on every screen with the tab bar under it, `.leftOutWhenFolded()` on what doesn't fit beside the tab, and `staysWhole:` for while it holds a choice or a keypad; `.footAction(_:)` for a form |
| Buttons | `.platePrimary`, `.plateQuiet`, `.plateRound`, and their `Stage` and `Wide` sizes |
| Progress | `GrowBar`, `SweepRing`, `MacroBars`, `DayRings`, `RoundRings`, `GoalPath` |
| Charts | `TrendPlate` and `TrendLine`, `WeekBars`, `BandBars`, `BandScale` |
| States | `LoadingPlates`, `OfflineNote`, `ErrorPlate` |
| A long wait | `MarkLoader` with words beside it: `.turn` for the coach, signing in and saving, `.eaten` for food being recognized. `LoadBar` where the parts are counted. Apple's `ProgressView` in a button, a search field and pull to refresh |
| One big thing at the top of a screen | `StageScreen`, holding a `Stage` with a `StageTitle` or `StageFigure`, then `StageMessage`, `StageRows` or `StageMeter`. Every stage is the same height, so its button stays put |
| The parts of a day, or of a story | `Ribbon` of `RibbonStop`s, with `.entersStage(from:)` on the stage under it |
| An exercise's drawing | `ExerciseArt`, or `LoggedExerciseArt` for one in a workout, which is found by its id. With no picture, its muscles are drawn close up. With no muscles saved either, a tile shows the dumbbell (`ExerciseArtSpace`) and anything else leaves the room out. `ExerciseMove` where it does three reps, then stands still: a tap plays them again, and Reduce Motion never starts them |
| Text | `.plateFont(_:)`, and `Figure` for a number with its unit |

`Plate` is already a weight plate in the plate calculator, so the card is `PlateCard`.

## Motion

`PlateMotion.swift` lists the twelve motions and what each becomes with Reduce Motion. The parts already use the ones
they need. A screen adds two things: `.settles(index)` on its plates, and `.plateZoom` in the environment with
`opensFromPlate(_:in:)` on the screens its plates open.

## The mark and the opening

`Compound/Components/DesignSystem/Mark/` draws the icon's mark in code, from the numbers in `scripts/app-icon.py`.
`MarkShapeTests` fails if the two part.

- **The launch screen** (`LaunchScreen.storyboard`) is the whole plate, not yet bitten, on the surface color, light or
  dark. It has three hand holes, and the bite takes the third. iOS shows it until the app can draw, and it cannot move. `scripts/app-icon.py` draws its picture, `LaunchMark`.
- **The opening** (`LaunchOpening`) plays over the app on each cold launch, for 1.2 seconds, while the app loads
  underneath: it starts from that same plate, at the same size and place, which is bitten, and its hole opens onto the
  first screen. A tap skips to the opening. With Reduce Motion the plate fades. Coming back to the app doesn't play it.
- The plate's size is in two places, `OpeningTimeline.plateShare` and the storyboard. A test holds them together.
- A screen that asks something by itself waits for `isOpeningDone` in the environment, as Today and Nutrition do.
- UI tests don't play it, because they build their own root.

## Two things to judge on an iPhone

Each is one line to change.

| Question | Where | Now | The other choice |
|---|---|---|---|
| How the foot card meets the tab bar | `FootCardModifier` and `FoldedFoot` in `FootCard.swift` | The card runs on behind Apple's own bar. On every screen with the tab bar under it, it folds into the room beside the tab when the bar collapses, unless a workout or a draft meal is there | Leave out `foldsBesideTab: true` and the card stays whole. The system's slot above the bar, `tabViewBottomAccessory`, is one low capsule, so the figure would shrink, and the workout under way already uses it |
| Black equipment on dark cards | `ExerciseArt(isRimmed:)` | A thin light edge round equipment pictures, in dark only. Exercises have a picture of their own for dark | 0 for `darkRim` takes it away |

## Decisions

| Date | Decision | Why |
|---|---|---|
| 30 Dec 2026 | New tokens sit beside the old ones instead of replacing them | Changing a shared radius or font would change screens nobody has redrawn |
| 30 Dec 2026 | Figures use their own point sizes, scaled with Dynamic Type | The drawings' 42, 60 and 104 points have no text style of their own |
| 30 Dec 2026 | A stage's hero figure and poster title don't scale | They are already the largest thing on the screen and have to fit it |
| 30 Dec 2026 | The ruler is a system scroll view that draws only the marks in sight | It gets Apple's own scrolling, and a range of thousands costs no more than one of ten |
| 30 Dec 2026 | Trend lines use Swift Charts | Scrubbing works inside a scrolling page, and VoiceOver gets the system's audio graph |
| 30 Dec 2026 | The opening plays on every cold launch (owner) | Apple's guidance favors an instant launch and a splash only at onboarding. The owner prefers the brand moment, so the app loads underneath, and a tap skips it |
| 30 Dec 2026 | The launch screen shows the whole plate | Plain, it was a blank gray screen before the opening (owner). [Apple advises](https://developer.apple.com/design/human-interface-guidelines/launching) against a logo there, but the opening has to start from something |
| 30 Dec 2026 | `LoadBar` is used for sending past workouts to Strava, not for importing a program | Reading a program file has no count to show; the Strava upload is long and counted |
| 31 Dec 2026 | The small gray words are Apple's secondary label at 78% in light and 64% in dark, not its 60% | At 60% they were 3.4:1 on white and 3.1:1 on a gray fill, under the 4.5:1 [WCAG](https://www.w3.org/TR/WCAG22/#contrast-minimum) asks of small text. These are the faintest round figures that pass on every surface of the plates style |
| 31 Dec 2026 | The foot card folds beside the collapsed tab bar, and stays whole above a workout or a draft meal (Andrew) | Collapsed, the bar left a blank space with the card still stacked on top. One card changes size and place with `Animation.plate`, so nothing jumps. A page that would fit the screen once it has folded keeps the room it had, as Apple's bar only comes back on a scroll |
| 31 Dec 2026 | `TabBarWatcher` learns that the bar has collapsed by asking `UITabBar` what a touch would reach | SwiftUI says so only inside the bar's accessory, and the safe area and the bar's frame don't change (iOS 27.3). It uses public UIKit. If a later iOS answers differently, the card stays whole |
| 1 Jan 2027 | The foot folds on the screens a tab leads to as well, `footAction` included, not only on the tabs' own (Andrew) | In the Workouts library the search card stayed stacked over the blank space beside the collapsed tab. A search folds into the row as the field itself, and rises whole above the keyboard when it is tapped. In sheets and covers there is no tab bar and nothing changes |
