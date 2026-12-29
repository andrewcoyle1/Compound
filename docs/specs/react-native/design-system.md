# Design system: iOS

How the React Native app looks on iPhone and iPad, and the rules a new screen follows. The look
is the SwiftUI app's, at tag `swift-final`. It is written from the code on `development` at
`1624248c` (28 Dec 2026).

- **The code is the source.** Values are in `mobile/src/design/tokens.ios.ts`, and are not repeated
  here. This file says when to use which.
- **Android never uses this look.** It uses Material 3's own controls and symbols, and its rules are
  written with its first screens.
- `docs/specs/flutter/design-language.md` describes the Flutter app and does not apply here.

The same system, with live values and a drawing of each component, is a page in the owner's Claude
project ("Compound" design system). Change this file and that page together.

## The five rules

1. **Use the system's control first.** Lists, bars, menus, switches, sheets and pickers are iOS's
   own. Build something only when iOS has no such thing.
2. **Black is the main action.** `Colors.accent` fills the one button a screen is for. Everything
   beside it is a gray `QuietButton`.
3. **Color means data.** Each metric has one hue, on its chart, bar, ring or symbol. Color never
   decorates, and never carries a meaning alone.
4. **Figures lead.** Numbers a person logs or reads at a glance are rounded, bold and larger than
   the words around them.
5. **Tokens only.** A screen uses names from `tokens.ios.ts`, never a raw size, color or font.

## Color

- Text is `Ink.primary`; details, units and captions are `Ink.secondary`. Cards of `Colors.surface`
  lie on `Colors.canvas`, with no shadow and no border.
- `Colors.accent` is the label color: black in light, white in dark. `Colors.onAccent` goes on it.
- `success` means done, always with a check. `warning` and `danger` always come with a symbol and
  words.
- Each `Colors.metric.*` hue belongs to one metric, on every screen.
- **Keep words in ink.** Many hues are close to 2:1 on white, so a small word in `success`,
  `warning` or `metric.workouts` is hard to read in light. Color the symbol beside it instead.
- `Tinted.*` is the only fill for a chip, badge or symbol's disc.
- The icon's volt green is on the app's icon (`AppMark`) and nowhere else.
- Colors are iOS's dynamic ones where it has one, so they follow light, dark and Increase Contrast.

## Type

SF Pro for words and SF Pro Rounded for figures, always as an iOS text style, so all of it follows
the person's text size. The exceptions are fixed sizes, already large: on Today's stage `Type.poster` for its title
and `Type.hero` for its figure, and on Nutrition `Type.figure` for calories, or `Type.ghostFigure` for a meal
that isn't logged.

- A tab's sections use `Type.tabSection`. A card's title is `sectionTitle`, or `title` when the card
  is the main thing on the screen.
- A row is `rowTitle` over `rowDetail`.
- A figure is `metric` in a card, `metricLarge` at the head of a page and `display` for one hero
  number. Its unit follows in `label`, in `Ink.secondary`.
- Use even-width digits wherever a number changes or lines up in a column.
- Nothing is smaller than `caption2`: 11 points by default, Apple's minimum.

## Layout

- Cards and the screen's margins are `Spacing.l`. Things that belong together are `Spacing.s` apart,
  and a symbol and its text `Spacing.xs`.
- A card drawn by the system's `List` keeps the system's corners. One the app draws has `Radius.xl`,
  and things inside it `Radius.m` or `Radius.s`.
- Every tap target is at least `ControlSize.row`, 44 points, even when what shows is smaller.
- The main action floats at the foot of the screen, in reach of a thumb. On Today it is at the foot of
  the stage, at one height for every moment. On Nutrition it is on a card that the tab bar sits on.
- On an iPad, content stops at `ContentWidth.readable`, a dashboard at `ContentWidth.dashboard`, and
  the tab bar becomes a sidebar.
- At the largest text sizes, cards go one across and text wraps. Don't shrink text to fit, except a
  figure in a fixed cell.

## Symbols

SF Symbols only, always through a name in `Symbol` (`mobile/src/design/symbols.ios.ts`). One idea has
one name: look for it there before adding another. Symbols are outlined unless they mark something
as done or on. No emoji.

## Motion and touch

- Things move with iOS's own spring, and stay put with Reduce Motion.
- On Today's stage, motion says where a thing came from or that it changed, and never loops: the ring slides
  to the circle that was tapped, the stage fades in from that circle's side (`Entrance`), its art from the edge
  it runs off, and bars fill (`FillBar`). Numbers roll only when they change. It settles within about a second,
  and nothing waits for it. With Reduce Motion the stage only fades.
- Nutrition keeps the same rule. A day's cards come in one after another, from the side of the day that was
  tapped, and rise when the screen opens. Tapping a dashed card's + fills the card from there. A meal's page
  opens out of its card and closes back into it. The dot under the days slides to the one picked, and a check
  pops beside protein when its target is met.
- The meal logger takes on the card at Nutrition's foot, which stays while the logger's page rises behind it. A whole
  meal's foods are outlined one after another. An amount lifts off its tile to be changed and goes back there (`Lift`),
  a photo shrinks into its place, and the meal pours into its card once it is logged. A bar's fainter part is only
  what the plate would add.
- Choosing something ticks, like the system's pickers. Saving, logging or deleting gives the success
  tap, and a refusal the error one. A small step gives a light tap. Nothing else vibrates.

## Words

Short, plain and factual, like a training log. Say "you", never "we". No exclamation marks.

- Buttons, titles and headers are in title case ("Start Workout"). Sentences and rows of settings
  are in sentence case.
- A button says what it does, with its figures: "Log warm-up · 36 kg × 5".
- Join facts with a middle dot. Use × for sets, an en dash for ranges and a true minus: "8–12",
  "−0.4 kg".
- An empty screen says what is missing, then how to start.
- US spelling, and every string in Spanish too.
- Every calculated figure has a `MethodInfoButton`. Never call one of Compound's own choices a
  research finding.

## Accessibility

- VoiceOver reads a figure and its label as one, and a chart says its latest value.
- Decorative pictures and symbols are skipped, because their name is beside them.
- A color always has a partner: a check, a symbol, a dash or a word.

## Components

Paths are under `mobile/src/`. Look here before building one. A new shared component goes in
`mobile/src/design/`, with a line in this table.

| Component | What it is | Where |
|---|---|---|
| `AppMark` | The app's icon, as it is on the Home Screen, on the sign-in screen and the paywall. | `design/AppMark.ios.tsx` |
| `Avatar` | A person's round picture: their photo, their initials, or a figure when they have no name. | `features/social/Avatar.ios.tsx` |
| `BarChip` | A filter in the bar over a list, or the label of its menu. Glass, and filled with `Colors.accent` while it is on. | `design/components.ios.tsx` |
| `CalendarStrip` | A week of days to pick from, which opens into a month calendar. With `showsRings` each day is a ring that fills toward its goal. | `design/views.ios.tsx` |
| `CallToActionButton` | The full-width button at the foot of a screen: the one thing the screen is for. | `design/components.ios.tsx` |
| `CheckRow` | One option in a list of choices: the whole row picks it, with the tick of the system's pickers. | `design/rows.ios.tsx` |
| `Chip` | A small tinted capsule: a state, a kind or a tag. It takes no taps. | `design/components.ios.tsx` |
| `FoodTile`, `UsualMealCard` | A food, or a whole usual meal, to put on the plate with one tap. It is outlined while it is on, and a food's amount can then be changed there. | `features/nutrition/TrayTiles.ios.tsx` |
| `ChoiceChip` | One of a few choices, or a thing switched on. It is filled with `Colors.accent` while it is on. | `design/components.ios.tsx` |
| An empty state | What a screen or section says when it has nothing to show. It is the system's `ContentUnavailableView`, used as it is. | the system's own `ContentUnavailableView` |
| `ExerciseDisc` | An exercise's round picture, or its initials when it has none. | `design/components.ios.tsx` |
| `ListRow` | The standard row: a leading symbol, a title over a detail, and something trailing. Most of the app is made of it. | `design/components.ios.tsx` |
| `ListRowButton` | A `ListRow` that acts as one button and opens something. | `design/components.ios.tsx` |
| `DayFoot` | What the day has left to eat, the ways to log beside it and its macros under it. | `features/nutrition/DayFoot.ios.tsx` |
| `MealPlate`, `GhostPlate` | A logged meal as a card, and a dashed one for something eaten before that one tap logs again. | `features/nutrition/Plates.ios.tsx` |
| `MethodInfoButton` | The ⓘ beside a figure the app worked out. It opens how the figure is calculated, its limits and its sources. | `science/MethodInfoButton.ios.tsx` |
| `MetricCard` | A metric at a glance: its title and period, a small chart, and the latest figure. It opens the metric's own page. | `features/progress/MetricCard.ios.tsx` |
| `NumberField` | A named number in a form, with the unit it is in or a choice of units. | `design/fields.ios.tsx` |
| `PickerRow` | A row that picks one of a few options from a menu. | `design/rows.ios.tsx` |
| `QuestionScreen` | One question of a few in a row, with the button to the next at its foot. Onboarding, the diet plan and the goal are made of it. | `design/question.ios.tsx` |
| `QuietButton` | A button that isn't the main one: the system's bordered button, faintly gray, with its label in full ink. | `design/components.ios.tsx` |
| `Ring` | A ring over its track: one value on its way to one target. | `design/views.ios.tsx` |
| A section header | What a group of rows or cards is about. A pattern, not one component: a system `Section` title in most places, `CardsHeader` over cards. | `features/progress/ProgressScreen.ios.tsx` |
| `SegmentedChoice` | Two to four options side by side, no wider than they need. | `design/rows.ios.tsx` |
| `SeriesChart` | A chart to scroll and inspect, with its range picker. The same charts as the SwiftUI app: the QuickCharts package. | `design/charts.ios.tsx` |
| `SetKeypad` | The keypad docked at the foot of the workout, for weight, reps, distance and time. | `features/workout/SetKeypad.ios.tsx` |
| `SetTableHeadings`, `SetRow`, `AddSetRow` | An exercise's sets during a workout: what was done last time, what to do now, and the circle that logs it. | `features/workout/SetTable.ios.tsx` |
| `Stat` | A number over what it counts. VoiceOver reads them as one. | `design/components.ios.tsx` |
| `TargetGrid` | A week's eating against its targets, a column for each day. | `design/views.ios.tsx` |
| `TimerBar` | A line that fills between two times, such as a rest. | `design/views.ios.tsx` |
| `ToggleRow` | A row that is on or off, with the system's switch. | `design/rows.ios.tsx` |

## Containers and layout

The parts that hold a screen together. They have no look of their own.

| Component | What it does | Use it for |
|---|---|---|
| `FootButton` | Floats the main button over the foot of a list, which scrolls clear of it. `isBar` blurs the list under two buttons or text | Every screen with one main action |
| `TopBar` | Pins one view under the navigation bar, and the content scrolls beneath | Filters, the calendar strip |
| `ReadableWidth` | Keeps content in the middle of an iPad, at `ContentWidth.readable`, or `ContentWidth.dashboard` with `isDashboard` | Every tab and pushed page |
| `StageScreen` | One big thing on a surface that fills the top of the screen, over a list's sections as cards, in two columns on an iPad | Today |
| `Entrance` | Its children fading in as they settle into place, once, when they are first put up | Today, Nutrition |
| `FillBar` | A bar like the system's, filling from empty when it is put up. With `base`, what is over it is fainter | Today, Nutrition, the meal logger |
| `MacroBar` | A part for each macro, drawn from the leading end when it is put up | A meal's card |
| `PopIn` | Something small that pops into place, once | The check beside protein, a tile's − and + |
| `PlatesScreen` | A scrolling screen over a card at its foot, which the tab bar sits on | Nutrition |
| `PlateGrid`, `Plate` | Cards two across, those in a row as tall as one another, more as the screen widens and one at the largest text sizes | Meals |
| `PlatePage` | A pushed page that opens out of its `Plate` (`plateOf` in `PathStack`) | A meal's page |
| `TrayScreen` | A page that rises behind the card at its foot, over a screen that has one there too | The meal logger |
| `Tile` | A card to pick, outlined while it is on | The meal logger |
| `Lift` | Something that moves into its place from where another was | An amount being changed, a meal's photo |
| `Ribbon` | A day's moments as circles on a line, one of them picked | Today |
| `CardGrid` | Cards two across, more as the screen widens, one at the largest text sizes | Metric cards |
| `PhotoGrid` | Photos in as many columns as fit, none under `PhotoSize.narrowest` | Progress photos |
| `Flow` | Children in rows that wrap like words | Chips |
| `SheetLock` | Stops a swipe from closing a form with something in it | Every form in a sheet |
| `SearchFocus` | Opens the search field from a button elsewhere | Search from a tab's bar |

### Smaller parts

| Component | What it is |
|---|---|
| `Glyph` | A symbol at a size that isn't a text style's |
| `IconLine` | A symbol and a line of text, `Spacing.xs` apart |
| `RowValue` | What a row is set to, at its trailing edge |
| `Chevron` | A row's "opens something" mark |
| `Switch` | The system's switch without a row |
| `RequiredHeader` | A section title that says it can't be left blank |
| `Choices` | A section of `CheckRow`s from a list of options |
| `QuestionIntro` | The progress bar and the reason for a question |
| `LoadingView` | A wait that fills the screen |
| `ExercisePicture` | An exercise's square picture |
| `HeroPicture` | A food's or recipe's picture across the top of its page, `ControlSize.hero` tall |
| `PhotoMenu`, `PhotoSection` | What sets a picture: a new photo, one from the library, or none |
| `ChartThumbnail`, `ProgressThumbnail`, `HabitThumbnail` | The small charts in a `MetricCard` |
| `ChartScreen` | A whole page about one chart |

`FoodScannerView` (the camera) and `StorePlans` (the App Store's own subscription screen) are system views with no styling to follow.

All of these are in `mobile/src/design/`.

## Where the app doesn't follow this yet

Found by reading the code at `1624248c`. None of it has been changed.

### Small colored words

These set small text in a hue that is 2.0–2.3:1 on the light backgrounds. WCAG AA asks for 4.5:1. They read well in dark. The fix is the one `Chip` already allows: color the symbol, keep the words in ink.

| Where | Words |
|---|---|
| `features/social/CircleStrip.ios.tsx` | Sessions to go, under a face |
| `features/social/PersonScreen.ios.tsx`, `ProfileScreen.ios.tsx` | The streak line |
| `features/coach/CoachScreen.ios.tsx` | A failed answer's message |
| `features/createExercise/CreateExerciseSteps.ios.tsx` | The bodyweight-load warning |
| `features/history/ExerciseEditor.ios.tsx` | Sets done, once all are |
| `features/history/WorkoutDetailScreen.ios.tsx` | The "Warm-up" chip |
| `features/progress/MetricScreen.ios.tsx` | The expenditure's medium and high confidence chips |
| `features/goal/WeightGoalSheet.ios.tsx`, `features/nutrition/DietPlanSheet.ios.tsx` | Warnings about a fast rate, or eating below resting energy |
| `features/account/UsernameScreen.ios.tsx` | A username that is available |

### Raw values

| Where | Value | Suggested |
|---|---|---|
| `features/library/ExerciseDetailScreen.ios.tsx` | A picture 220 wide | A new `ControlSize` |
| `features/library/WorkoutPlanScreen.ios.tsx` | A picture 60 wide | `strip`, or a new size |
| `features/workout/WorkoutAccessory.ios.tsx` | A symbol at 20 | `IconSize.small` or `medium` |
| `features/workout/SetTable.ios.tsx`, `ExerciseStrip.ios.tsx` | A 2-point outline | One shared outline token; three other screens borrow `Spacing.xxs` for it |
| `features/settings/DurationSheet.ios.tsx` | A sheet 320 tall | Leave it: it fits its wheels |
| `features/workout/SetKeypad.ios.tsx`, `PlateLoading.ios.tsx` | The keypad's and the bar's measurements | Leave them: they are named, and used once |

### Symbols outside the list

`features/programs/MesocycleSteps.ios.tsx` names three SF Symbols directly: `arrow.trianglehead.2.clockwise`, `cloud.fill` and `water.waves`. The first already has a name.

### Shared parts in feature folders

`Avatar`, `MetricCard`'s `CardFace`, and `CardsHeader` are used by, or useful to, more than one feature. They would be easier to find in `mobile/src/design/`.

### Two sets of colors to pick from

A mesocycle's colors (`features/programs/mesocycleDesign.ts`) are iOS's older reds and blues, and a gym's plates (`features/gyms/gymText.ts`) the newer ones. The values are saved in people's documents, so **leave the stored values alone**. Only how they are drawn could change.

## Still to decide

Both are the owner's, and neither holds anything up until Android has screens.

- **Android's accent color.** The black accent was chosen for iOS. Material can take its color from
  the phone's wallpaper, use a fixed brand color, or stay black and white.
- **Android's number font.** iOS uses SF Pro Rounded, which Apple doesn't license for Android.
