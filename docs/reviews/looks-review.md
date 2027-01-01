# Looks review: iPad, large text and dark

Every screen in the Mock build that has a start screen, looked at from pictures on iOS 27.3
simulators. A screen counts as checked only where its picture was looked at, never from its code.

- **iPad**: light, default text, held upright.
- **iPhone, large text**: light, accessibility extra large.
- **iPhone, dark**: default text.
- **iPad, large text** and **iPad, dark**: the main screens.
- **iPad, on its side**: light, default text, 1376 by 1032 points.
- **iPad, narrow**: light, default text, in a window 375 points wide and again at about 525.
- **iPhone, largest text** (accessibility extra extra extra large): the 18 screens marked "largest" below.

Pictures come from `scripts/screenshots.sh`, which can now take one list of screens (`ONLY`), one
appearance (`APPEARANCES`), a text size (`TEXT_SIZE`) and the end of each scroll view (`SCROLLED`).

The 20 screens on an iPad on its side and in a narrow window come from a UI test, `LooksShots`, because
neither can be set from outside the simulator. It turns the device, or drags the window's own corner, so
these show the real sidebar, tab bar and sheets. `SCALE_WEIGHT`'s ruler for changing a weigh-in is
pictured the same way, as `PROGRESS_WEIGH_INS`.

Not checked: the other screens on an iPad on its side or in a narrow window, and either of those in dark
or at large text. `TAB_ACCESSORY_COMES_AND_GOES` on iPad came out blank. The pictures show the top of
each screen; the ends of 45 long ones were looked at too, on an iPhone at large text only. The simulators
were not otherwise worked by hand.

## The faults that were shared, and their fixes

| Fault | Fix |
|---|---|
| iPad: a ruler or chart that touched the side of the reading column took the column's margin for its own. Rulers opened off their value and charts hung outside the column. | `reachesEdges()` in `Spacing.swift`: these reach the screen's sides on an iPhone and stay in the column on an iPad. |
| iPad: a row of plates left one alone on the last line, or two beside an empty third place. | `PlateLayout.evened` in `PlateGrid.swift`, with tests. |
| iPad: a confirmation floated with its arrow on nothing. | `GlobalRouter` shows it as an alert on iPad. |
| Large text: names cut with "…". | `plateLines(_:)`, which lifts the limit at the accessibility sizes. |
| Large text: two buttons side by side, both cut. | `PlateButtonPair`, which stacks them. |
| Large text: icons ran into their words or out of their circles. | `symbolColumn()`, and a cap on the growth of glyphs inside a fixed shape. |
| Large text: a date's name broke beside its picker. | `DateRow` in `PlateRows.swift`, which puts the name above it. |
| Large text: a detail page with a chart ran off both sides of the screen, because the QuickCharts header keeps its dates on one line. | `MetricChart` holds the chart's own words at xxxLarge and the chart to its column. |
| Large text: one of a few choices cut. | `PickStyle` wraps its words, and the pairs stack. |
| Large text: the range pills spilled over their capsule. | `SegmentPills` wraps its words and grows with them. |
| Large text: a half-height sheet was all title and buttons, its choices hidden. | `SheetFrame` opens full height at the accessibility sizes. |
| iPad, in a window: its own controls sat on the tracker's close and back buttons and on the welcome title, the two pages with no navigation bar. | `clearsWindowControls()` in `Spacing.swift` for the tracker. The welcome title moves down by the controls' height. |

## Every screen

`yes` means its picture was looked at, and `largest` that it was looked at in the largest size too. `–` means it was not.

| Screen | iPad | iPhone, large text | iPhone, dark | iPad, large text | iPad, dark | iPad, on its side | iPad, narrow | What was wrong, and what became of it |
|---|---|---|---|---|---|---|---|---|
| `ACTIVE_PROGRAM` | yes | yes | yes | – | – | – | – |  |
| `ADD_EXERCISES` | yes | yes | yes | – | – | – | – |  |
| `ADD_MEAL` | yes | yes | yes | yes | yes | yes | yes | Large text: usual meal names cut, and plus signs larger than their circles. The foot took about half the screen, as on NUTRITION. Fixed. |
| `ADD_MEAL_SEARCH` | yes | yes | yes | yes | yes | – | – |  |
| `ANALYTICS` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_BESIDE_PLAN` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_DAY` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_EVEN` | yes | yes | yes | – | – | – | – | A hairline shows over the top plate when a side is exactly the usual height, at every size. Left: it is in the normal look too. |
| `BALANCE_HALF_LOGGED` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_LEARNING` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_SCALE` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_TOO_FEW` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_UNDER` | yes | yes | yes | – | – | – | – |  |
| `BALANCE_WEEKS` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_DONE` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_EASY` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_FEW` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_FINISHED` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_NEXT` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_PLAN_DONE` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_PLAN_NEXT` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_SKIPPED` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_STARTED` | yes | yes | yes | – | – | – | – |  |
| `BLOCK_WAITING` | yes | yes | yes | – | – | – | – | Dark: the bar was all but white on the white card. Fixed: it keeps its light colors there. |
| `BODY_METRICS` | yes | yes | yes | – | – | – | – | iPad: two plates left the third place empty. Fixed. |
| `CALORIES` | yes | yes | yes | – | – | – | – |  |
| `CAMERA_AMOUNT` | yes | yes | yes | yes | yes | – | – | Large text: "Scan Anot…". Fixed: the two buttons stack. |
| `CAMERA_BARCODE` | yes | yes | yes | – | – | – | – |  |
| `CAMERA_LABEL` | yes | yes | yes | – | – | – | – | iPad: four figures sat three and one. Fixed. |
| `CAMERA_MEAL` | yes | yes | yes | yes | yes | – | – |  |
| `CAMERA_NONE` | yes | yes | yes | – | – | – | – |  |
| `CAMERA_TYPE` | yes | yes | yes | – | – | – | – |  |
| `CAMERA_UNKNOWN` | yes | yes | yes | – | – | – | – |  |
| `CHALLENGES` | yes | yes | yes | – | – | – | – | iPad: the ruler opened at 4 while the figure said 8. Fixed: `reachesEdges()`. |
| `CHALLENGE_BLOCKS` | yes | yes | yes | – | – | – | – |  |
| `CHALLENGE_DETAIL` | yes | yes | yes | – | – | – | – | Large text: "Charlie Ngu…". Fixed. |
| `CHALLENGE_NEW` | yes | yes | yes | – | – | – | – | iPad: as CHALLENGES. Fixed. |
| `CHALLENGE_WON` | yes | yes | yes | – | – | – | – |  |
| `CHOOSE_PROGRAM` | yes | yes | yes | – | – | – | – |  |
| `COACH` | yes | yes | yes | – | – | – | – | iPad: four plates sat three and one. Fixed. |
| `COACH_CHAT` | yes | yes | yes | – | – | – | – | As COACH. |
| `COACH_CHATS` | yes | yes | yes | – | – | – | – |  |
| `COACH_CONSENT` | yes | yes | yes | – | – | – | – | As COACH. |
| `COACH_SETTINGS` | yes | yes | yes | – | – | – | – | As COACH. |
| `COMMENTS` | yes | yes | yes | – | – | – | – |  |
| `CREATE_EXERCISE` | yes | yes | yes | – | – | – | – |  |
| `CREATE_FOOD` | yes | yes | yes | – | – | – | – | iPad: four plates sat three and one. Fixed. |
| `CREATE_FOOD_LABEL` | yes | yes | yes | – | – | – | – | As CREATE_FOOD. |
| `CREATE_PROGRAM` | yes | yes | yes | – | – | – | – |  |
| `CREATE_RECIPE` | yes | yes | yes | – | – | – | – | iPad: the servings ruler opened off its value. Large text: a long name was cut. Fixed: the name wraps. |
| `CREATE_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `DELETE_ACCOUNT` | yes | yes | yes | – | – | – | – |  |
| `EDIT_PROFILE` | yes | yes | yes | – | – | – | – | Large text: "Date/of/birth" beside its picker. Fixed: `DateRow`. |
| `EDIT_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `ENTER_CODE` | yes | yes | yes | – | – | – | – |  |
| `EVERYTHING_YOU_TRACK` | yes | yes | yes | – | – | – | – |  |
| `EXERCISES` | yes | yes | yes | – | – | – | – |  |
| `EXERCISE_DETAIL` | yes | yes | yes | – | – | – | – | iPad: two plates left the third place empty. Fixed. Large text: each fact's answer sat on the far side, under its question. Fixed: both start on the left. |
| `EXERCISE_NOTES` | yes | yes | yes | – | – | – | – |  |
| `FIND_PEOPLE` | yes | yes | yes | – | – | – | – | iPad: as FOOD_UNITS. Fixed. |
| `FINISHED` | yes | yes | yes | yes | yes | yes | yes | iPad: "Barbell Romanian Dea…". Fixed: three lines there. An iPhone at the default size still cuts a long name at two, as designed. |
| `FINISHED_DELETE` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_EXERCISE` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_FIXED` | yes | yes | yes | – | – | – | – | As FINISHED. |
| `FINISHED_FORGOTTEN` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_HISTORY` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_LEFT_RUNNING` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_MISSED` | yes | yes | yes | – | – | – | – | iPad: the date was cut, "31/12/20…". Fixed: only the label takes the plate's font. Large text: "Starte/d at". Fixed: `DateRow`. iPad: the year of its date was cut. Fixed: the day and the time have a picker each. |
| `FINISHED_NOTE` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_SET` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_SLIP` | yes | yes | yes | – | – | – | – |  |
| `FINISHED_TIME` | yes | yes | yes | – | – | yes | yes | Large text: "Star/ted". Fixed: `DateRow`. |
| `FIRST_ABOUT` | yes | yes | yes | yes | yes | – | – |  |
| `FIRST_ABOUT_HEIGHT` | yes | yes | yes | – | – | – | – |  |
| `FIRST_GYM` | yes | largest | yes | – | – | – | – | Large text: row icons touched their words. Fixed: `symbolColumn()`. |
| `FIRST_HALF` | yes | yes | yes | – | – | – | – |  |
| `FIRST_KEEP` | yes | yes | yes | – | – | – | – | Says "only on this phone" on an iPad. Left: wording. |
| `FIRST_LOADED` | yes | yes | yes | – | – | – | – |  |
| `FIRST_NOTICE` | yes | yes | yes | – | – | – | – |  |
| `FIRST_NUMBER` | yes | yes | yes | yes | yes | – | – |  |
| `FIRST_SIGN_IN` | yes | largest | yes | – | – | – | – | Large text: "Welcom/e". Fixed: the title stops growing at xxLarge. Largest text: the buttons and terms take the screen, and the line under the title shows only by scrolling. Left: every button is in reach. |
| `FIRST_TODAY` | yes | yes | yes | yes | yes | yes | yes | iPad, 375 points wide: the title is cut, "Your First…", by the system. Left. |
| `FIRST_TRAINING_ONLY` | yes | yes | yes | – | – | – | – |  |
| `FIRST_WELCOME` | yes | largest | yes | yes | yes | yes | yes | iPad: four plates sat three and one. Fixed. Large text: the title broke inside a word in Spanish. Fixed. iPad, narrow: the window's controls covered the title. Fixed. |
| `FOLLOWERS` | yes | yes | yes | – | – | – | – |  |
| `FOODS` | yes | yes | yes | – | – | – | – |  |
| `FOODS_ADD_FIGURES` | yes | yes | yes | – | – | – | – |  |
| `FOODS_NO_FIGURES` | yes | yes | yes | – | – | – | – |  |
| `FOOD_AMOUNT` | yes | largest | yes | yes | yes | yes | yes | iPad: the same ruler fault. Fixed. Large text: "Goes in S…" cut. Fixed: it wraps. The foot takes about half the screen: left, the page scrolls behind it. Largest text: the foot takes most of the screen and the amount shows by scrolling. Left: Log It is in reach. |
| `FOOD_UNITS` | yes | yes | yes | – | – | – | – | iPad: two plates left the third place empty. Fixed. |
| `GOAL_REACHED` | yes | yes | yes | – | – | – | – | iPad: the chart hung outside the column. Fixed. |
| `GOAL_REACHED_HIDDEN` | yes | yes | yes | – | – | – | – |  |
| `GOAL_REACHED_LOWER` | yes | yes | yes | – | – | – | – | As GOAL_REACHED. |
| `GOAL_REACHED_SET` | yes | yes | yes | – | – | – | – | As GOAL_REACHED. |
| `GYM_PROFILES` | yes | yes | yes | – | – | – | – |  |
| `GYM_RACK` | yes | yes | yes | – | – | – | – | iPad, and an iPhone once scrolled: plates in the gym's other unit were cut off at the top. Fixed: every plate has its caption, or none. Machine names are cut to two lines: left, the whole name is one tap away. |
| `HABITS` | yes | yes | yes | – | – | – | – |  |
| `INVITE` | yes | yes | yes | – | – | – | – | Large text: "0 follo…". Fixed: the counts stack. |
| `LOAD_COUNTS` | yes | yes | yes | – | – | – | – |  |
| `LOAD_EASY` | yes | yes | yes | – | – | – | – |  |
| `LOAD_FIRST` | yes | yes | yes | – | – | – | – |  |
| `LOAD_KILOS` | yes | yes | yes | – | – | – | – |  |
| `LOAD_MINUTES` | yes | yes | yes | – | – | – | – |  |
| `LOAD_NO_PLAN` | yes | yes | yes | – | – | – | – |  |
| `LOAD_PICKED` | yes | yes | yes | – | – | – | – |  |
| `LOAD_ROUND` | yes | yes | yes | – | – | – | – |  |
| `LOAD_YEAR` | yes | yes | yes | – | – | – | – |  |
| `LOCKED_PROFILE` | yes | yes | yes | – | – | – | – |  |
| `LOG_MEASUREMENT` | yes | yes | yes | – | – | – | – | iPad: the ruler opened at 78.5 while the figure said 80. Fixed: `reachesEdges()`. |
| `LOG_WEIGHT` | yes | yes | yes | yes | yes | yes | yes | iPad: the ruler opened at 69 while the figure said 72. Fixed: a ruler stays inside the column (`reachesEdges()`). |
| `MACROCYCLES` | yes | yes | yes | – | – | – | – |  |
| `MACROCYCLE_DETAIL` | yes | yes | yes | – | – | – | – |  |
| `MEAL_AGAIN` | yes | yes | yes | – | – | – | – |  |
| `MEAL_CHANGED` | yes | yes | yes | – | – | – | – | Large text: a button that grew to two lines pushed the foot up and the food showed under it. Fixed: the foot takes the height it needs. |
| `MEAL_DELETED` | yes | yes | yes | – | – | – | – | iPad: the day strip opened between two weeks. Fixed. |
| `MEAL_DETAIL` | yes | yes | yes | yes | yes | – | – |  |
| `MEAL_FIGURES` | yes | yes | yes | – | – | – | – |  |
| `MEAL_FOOD` | yes | yes | yes | – | – | – | – | iPad: the ruler opened off its value. Fixed: `reachesEdges()`. |
| `MEAL_KEYPAD` | yes | yes | yes | – | – | – | – |  |
| `MEAL_MORE` | yes | yes | yes | – | – | – | – |  |
| `MEAL_MOVE` | yes | yes | yes | – | – | – | – |  |
| `MEAL_PART` | yes | yes | yes | – | – | – | – |  |
| `MEAL_PHOTO` | yes | yes | yes | – | – | – | – |  |
| `MEAL_PHOTO_FOOD` | yes | yes | yes | – | – | – | – | iPad: the ruler opened off its value. Fixed: `reachesEdges()`. Large text: "Grilled Chicken Bre…". Fixed. |
| `MEAL_RECIPE` | yes | yes | yes | – | – | – | – | Large text: a long name runs past its field. Left: a text field scrolls. |
| `MEASURE` | yes | yes | yes | – | – | – | – |  |
| `MEASUREMENT_DETAIL` | yes | yes | yes | – | – | – | – | Large text: the page ran off both sides, because the chart package keeps its dates on one line. Fixed: the chart's own words stop growing at xxxLarge. |
| `MOVED_ABOUT` | yes | yes | yes | – | – | – | – |  |
| `MOVED_ACCESSORY` | yes | yes | yes | – | – | – | – | As MOVED_ADD_STACK. |
| `MOVED_ADD_BAND` | yes | yes | yes | – | – | – | – |  |
| `MOVED_ADD_MACHINE` | yes | yes | yes | – | – | – | – |  |
| `MOVED_ADD_STACK` | yes | yes | yes | – | – | – | – | Large text: figures set in from their names. Fixed: `NumberRow`. |
| `MOVED_BAND` | yes | yes | yes | – | – | – | – |  |
| `MOVED_BANNER` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `MOVED_BODY_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `MOVED_CALENDAR` | yes | yes | yes | – | – | – | – |  |
| `MOVED_DAY_ACTIONS` | yes | yes | yes | – | – | – | – |  |
| `MOVED_EDIT_FINISHED` | yes | yes | yes | – | – | – | – |  |
| `MOVED_EQUIPMENT` | yes | yes | yes | – | – | – | – |  |
| `MOVED_EVERY_ENTRY` | yes | yes | yes | – | – | – | – |  |
| `MOVED_EXERCISE_ANALYTICS` | yes | yes | yes | – | – | – | – |  |
| `MOVED_EXERCISE_SETTINGS` | yes | yes | yes | – | – | – | – |  |
| `MOVED_FIXED_BAR` | yes | yes | yes | – | – | – | – |  |
| `MOVED_FOLLOWERS` | yes | yes | yes | – | – | – | – |  |
| `MOVED_FOOD_TILES` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `MOVED_FREE_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `MOVED_GYM` | yes | yes | yes | – | – | – | – | Large text: the list of weights under each plate is cut. Left: Weights opens the whole list. |
| `MOVED_IMPORT_PICKER` | yes | yes | yes | – | – | – | – |  |
| `MOVED_LEGAL` | yes | yes | yes | – | – | – | – |  |
| `MOVED_LIBRARY` | yes | yes | yes | – | – | – | – |  |
| `MOVED_LICENCES` | yes | yes | yes | – | – | – | – |  |
| `MOVED_LOADABLE_BAR` | yes | yes | yes | – | – | – | – | As MOVED_ADD_STACK. |
| `MOVED_MACHINE` | yes | yes | yes | – | – | – | – |  |
| `MOVED_MEAL_TIME` | yes | yes | yes | – | – | – | – |  |
| `MOVED_MESSAGES` | yes | yes | yes | – | – | – | – |  |
| `MOVED_METHOD` | yes | yes | yes | – | – | – | – |  |
| `MOVED_MORE_NUTRIENTS` | yes | yes | yes | – | – | – | – | As MOVED_ADD_STACK. |
| `MOVED_NEW_GYM` | yes | yes | yes | – | – | – | – |  |
| `MOVED_NUTRIENTS` | yes | yes | yes | – | – | – | – |  |
| `MOVED_NUTRITION_OVERVIEW` | yes | yes | yes | – | – | – | – |  |
| `MOVED_RATIO` | yes | yes | yes | – | – | – | – | As MEASUREMENT_DETAIL. |
| `MOVED_RENAME` | yes | yes | yes | – | – | – | – |  |
| `MOVED_SET_PLAN` | yes | yes | yes | – | – | – | – |  |
| `MOVED_SET_REST` | yes | yes | yes | – | – | – | – |  |
| `MOVED_SET_TARGET` | yes | yes | yes | – | – | – | – |  |
| `MOVED_START_TIME` | yes | yes | yes | – | – | – | – |  |
| `MOVED_TIMELINE_TILES` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `MOVED_VARIATION` | yes | yes | yes | – | – | – | – |  |
| `MOVED_WEEKLY_GOAL` | yes | yes | yes | – | – | – | – |  |
| `MOVED_WEEKLY_TARGETS` | yes | yes | yes | – | – | – | – |  |
| `MUSCLE_BALANCE` | yes | yes | yes | – | – | – | – |  |
| `MUSCLE_GROUPS` | yes | yes | yes | – | – | – | – |  |
| `MUSCLE_PICKER` | yes | yes | yes | – | – | – | – |  |
| `MY_CODE` | yes | yes | yes | – | – | – | – |  |
| `NOTIFICATIONS` | yes | yes | yes | – | – | – | – |  |
| `NOTIFICATION_SETTINGS` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `NUTRITION` | yes | yes | yes | yes | yes | – | – | iPad: the day strip opened between two weeks, and four meals sat three and one. Fixed. Large text: the foot took about half the screen. Fixed: the three macro bars move onto the page. |
| `NUTRITION_ANALYTICS` | yes | yes | yes | – | – | – | – | iPad: four plates sat three and one. Fixed in `PlateLayout.evened`. |
| `NUTRITION_LIBRARY_PICKER` | yes | yes | yes | – | – | – | – |  |
| `ON_YOUR_BAR` | yes | yes | yes | – | – | – | – |  |
| `OWN_PROFILE` | yes | yes | yes | – | – | – | – |  |
| `PAYWALL` | yes | yes | yes | – | – | – | – |  |
| `PERSON_MORE` | yes | yes | yes | – | – | – | – |  |
| `PHOTOS_COMPARED` | yes | yes | yes | – | – | – | – |  |
| `PLAN` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `PLAN_ADD_DAY` | yes | yes | yes | – | – | – | – |  |
| `PLAN_CHANGED` | yes | yes | yes | – | – | – | – |  |
| `PLAN_CHANGES` | yes | yes | yes | – | – | – | – |  |
| `PLAN_EXERCISE` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `PLAN_GAPS` | yes | yes | yes | – | – | – | – |  |
| `PLAN_GYM` | yes | yes | yes | – | – | – | – |  |
| `PLAN_LENGTH` | yes | yes | yes | – | – | – | – |  |
| `PLAN_MOVING` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `PLAN_NAME` | yes | yes | yes | – | – | – | – |  |
| `PLAN_NEW` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `PLAN_ROUNDS` | yes | yes | yes | – | – | – | – | Large text: "Just This Ro…". Fixed: the choices stack. |
| `PLAN_SAVED` | yes | yes | yes | – | – | – | – | Large text: a column of single words. Fixed: Undo goes under the words. |
| `PLAN_SWAP` | yes | yes | yes | – | – | – | – |  |
| `PLAN_TIME` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. Large text: "10 over" sat beside "min". Fixed: it goes under. |
| `PLAN_WAITING` | yes | yes | yes | – | – | – | – |  |
| `PLAN_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `PLATE_CALCULATOR` | yes | yes | yes | – | – | – | – | Large text: the bar's weight broke over its caption. Fixed. |
| `PROGRAM_LIBRARY` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `PROGRESS_BACK` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_BENCH` | yes | yes | yes | – | – | – | – | Large text: "Bench…", "Expend…" in the strip. Fixed: whole names. iPad: the chart hung outside the column. Fixed. |
| `PROGRESS_BESIDE` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_EATEN` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_EXPENDITURE` | yes | yes | yes | – | – | – | – | As PROGRESS_BENCH. |
| `PROGRESS_FIRST_DAY` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_HIDDEN` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_JUMP` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_LEARNING` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_LIFTS` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_LOSING` | yes | yes | yes | yes | yes | – | – | iPad: the chart hung outside the column and two plates left a gap. Large text: the range pills spilled over their capsule. Fixed. |
| `PROGRESS_PAUSED` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_PHOTOS` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_REACHED` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_STEPS` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_WAIST` | yes | yes | yes | – | – | – | – |  |
| `PROGRESS_WEIGHT` | yes | yes | yes | yes | yes | yes | yes |  |
| `PROGRESS_WEIGH_INS` | yes | yes | yes | – | – | yes | yes | iPad: the ruler for changing a weigh-in was laid out like the one on CREATE_RECIPE. Given the same fix, and it opens on its value. |
| `PROGRESS_WRONG_WAY` | yes | yes | yes | – | – | – | – |  |
| `QUICK_ADD` | yes | yes | yes | yes | yes | – | – | iPad: the ruler opened off its value. Fixed: `reachesEdges()`. |
| `RACK_ADD` | yes | yes | yes | – | – | – | – | iPad: the ruler opened off its value. Fixed: `reachesEdges()`. |
| `RACK_ADD_DUMBBELLS` | yes | yes | yes | – | – | – | – |  |
| `RACK_ITEM` | yes | yes | yes | – | – | – | – |  |
| `RACK_MACHINES` | yes | yes | yes | – | – | – | – |  |
| `READY_MADE_PLAN` | yes | yes | yes | – | – | – | – |  |
| `READY_MADE_PLANS` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `RECIPES` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `RECIPE_AMOUNT` | yes | yes | yes | – | – | – | – | iPad: the ruler opened off its value. Fixed: `reachesEdges()`. |
| `RECIPE_DETAIL` | yes | yes | yes | – | – | – | – | Large text: a three-figure macro puts its "g" under it. Left: all of it reads. |
| `RECIPE_PLATES` | yes | yes | yes | – | – | – | – | Its start screen saves six recipes first, so the picture was taken too soon; taken again after a longer wait. |
| `RECIPE_PLATE_PAGE` | yes | yes | yes | – | – | – | – | iPad: a plate alone on the last line, or an empty third place. Fixed in `PlateLayout.evened` where the plates are a `PlateGrid`. |
| `RUNS_CONNECT` | yes | yes | yes | – | – | – | – |  |
| `RUNS_LIFT` | yes | yes | yes | – | – | – | – |  |
| `RUNS_LIST` | yes | yes | yes | – | – | – | – |  |
| `RUNS_NONE` | yes | yes | yes | – | – | – | – |  |
| `RUNS_STOPPED` | yes | yes | yes | – | – | – | – |  |
| `RUNS_TWICE` | yes | yes | yes | – | – | – | – |  |
| `RUNS_WHO_SEES` | yes | yes | yes | – | – | – | – |  |
| `SCALE_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `SESSION_DETAIL` | yes | yes | yes | – | – | – | – | Large text: the muscles were squeezed beside the body. Fixed: one under the other. |
| `SETTINGS` | yes | yes | yes | yes | yes | yes | yes | Large text: the six groups filled the screen one under another. Fixed: three across. |
| `SET_ALERTS` | yes | yes | yes | – | – | – | – |  |
| `SET_ALL` | yes | yes | yes | – | – | – | – | Large text: a setting's icon ran out of its tile. Fixed. |
| `SET_AS_FRIEND` | yes | yes | yes | – | – | – | – |  |
| `SET_BELL_OFF` | yes | yes | yes | – | – | – | – | As SET_ALL. |
| `SET_BURN` | yes | yes | yes | – | – | – | – |  |
| `SET_CLOSEST` | yes | yes | yes | – | – | – | – |  |
| `SET_CONNECTIONS` | yes | yes | yes | – | – | – | – |  |
| `SET_ELSEWHERE` | yes | yes | yes | – | – | – | – | Large text: "Chan/ge It…". Fixed: the two buttons stack. |
| `SET_FOOD_LOG` | yes | yes | yes | – | – | – | – | iPad: two plates left the third place empty. Fixed: two fill the row. |
| `SET_FOOD_OFF` | yes | yes | yes | – | – | – | – |  |
| `SET_GONE` | yes | yes | yes | – | – | – | – | Large text: a two-line button's words sat to the left. Fixed: centered. |
| `SET_HEALTH_SILENT` | yes | yes | yes | – | – | – | – |  |
| `SET_JUST_NOW` | yes | yes | yes | – | – | – | – |  |
| `SET_LEVELS` | yes | yes | yes | – | – | – | – | Large text: twelve levels one under another. Fixed: three across. |
| `SET_METHODS` | yes | yes | yes | – | – | – | – |  |
| `SET_NONE` | yes | yes | yes | – | – | – | – | As SETTINGS. |
| `SET_POINT` | yes | yes | yes | – | – | – | – |  |
| `SET_PROGRESS` | yes | yes | yes | – | – | – | – |  |
| `SET_PROGRESSION` | yes | yes | yes | – | – | – | – |  |
| `SET_REST` | yes | yes | yes | – | – | – | – |  |
| `SET_REST_LENGTHS` | yes | yes | yes | – | – | – | – |  |
| `SET_REST_MORE` | yes | yes | yes | – | – | – | – |  |
| `SET_STRAVA_LET_GO` | yes | yes | yes | – | – | – | – |  |
| `SET_TAKE_OUT` | yes | yes | yes | – | – | – | – |  |
| `SET_TRAIN` | yes | yes | yes | – | – | – | – | As SETTINGS. |
| `SET_UNITS` | yes | yes | yes | – | – | – | – | As SET_ALL. |
| `SET_UNREADABLE` | yes | yes | yes | – | – | – | – | As SETTINGS. |
| `SET_UNSENT` | yes | yes | yes | – | – | – | – |  |
| `SET_WHO_SEES` | yes | yes | yes | – | – | – | – | iPad: as SET_FOOD_LOG. Fixed. |
| `SET_WORDS` | yes | yes | yes | – | – | – | – |  |
| `SET_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `SET_YOU` | yes | yes | yes | – | – | – | – |  |
| `SET_YOURS` | yes | yes | yes | – | – | – | – |  |
| `SHARED_ITEM` | yes | yes | yes | – | – | – | – |  |
| `SHARE_CARD` | yes | yes | yes | – | – | – | – | Large text: "DURA-TION", "VOL-UME" on a card of a fixed size. Fixed: the card keeps the size it is shared at. |
| `SHEET_ADD_BODY_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `SHEET_ADD_FIXED_BAR` | yes | yes | yes | – | – | – | – |  |
| `SHEET_ADD_FREE_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `SHEET_ADD_LOADABLE_BAR` | yes | yes | yes | – | – | – | – |  |
| `SHEET_ASSESSMENT` | yes | yes | yes | – | – | – | – |  |
| `SHEET_COPY_DAY` | yes | yes | yes | – | – | – | – |  |
| `SHEET_DELETED` | yes | yes | yes | – | – | – | – |  |
| `SHEET_DURATION` | yes | yes | yes | – | – | – | – |  |
| `SHEET_EXPENDITURE_START` | yes | yes | yes | – | – | – | – |  |
| `SHEET_IMPORT` | yes | yes | yes | – | – | – | – |  |
| `SHEET_IMPORT_CHECK` | yes | yes | yes | – | – | – | – |  |
| `SHEET_MEAL_NOTE` | yes | yes | yes | – | – | – | – |  |
| `SHEET_MEAL_SEARCH` | yes | yes | yes | – | – | – | – |  |
| `SHEET_PAIR` | yes | yes | yes | – | – | – | – |  |
| `SHEET_PARTS` | yes | yes | yes | – | – | – | – |  |
| `SHEET_RECIPE_METHOD` | yes | yes | yes | – | – | – | – |  |
| `SHEET_REMINDER_HOUR` | yes | yes | yes | – | – | – | – |  |
| `SHEET_REPORT` | yes | yes | yes | – | – | – | – |  |
| `SHEET_SETTING` | yes | yes | yes | – | – | – | – |  |
| `SHEET_SHARE_TO` | yes | yes | yes | – | – | – | – |  |
| `SHEET_STEP_GOAL` | yes | yes | yes | – | – | – | – |  |
| `SHEET_SWAP_ANY` | yes | yes | yes | – | – | – | – |  |
| `SHEET_TIMER_EXERCISE` | yes | yes | yes | – | – | – | – |  |
| `SHEET_TIMER_LENGTH` | yes | yes | yes | – | – | – | – |  |
| `SHEET_WHY_PROTEIN` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL` | yes | yes | yes | yes | yes | – | – | Large text: the system's badge covers the bell. Left: it is the system's own. |
| `SOCIAL_ALONE` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL_FULL` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL_NEW_WEEK` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL_PROFILE` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL_QUIET` | yes | yes | yes | – | – | – | – |  |
| `SOCIAL_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `STEPS` | yes | yes | yes | – | – | – | – |  |
| `SWAP_EXERCISE` | yes | yes | yes | – | – | – | – |  |
| `TAB_ACCESSORY_COMES_AND_GOES` | – | yes | yes | – | – | – | – |  |
| `TAB_ACCESSORY_MEAL` | yes | yes | yes | yes | yes | – | – |  |
| `TAB_ACCESSORY_REST` | yes | yes | yes | – | – | – | – |  |
| `TAB_ACCESSORY_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `TAB_BAR` | yes | largest | yes | yes | yes | yes | yes | Large text: Start Workout opens behind the tab bar and scrolls clear of it. Left. iPad, 375 points wide: the barbell touches the end of "Day A". Left. |
| `TAB_NUTRITION` | yes | largest | yes | – | – | yes | yes |  |
| `TAB_PROGRESS` | yes | largest | yes | – | – | yes | yes |  |
| `TAB_SOCIAL` | yes | largest | yes | – | – | yes | yes |  |
| `TAB_TRAINING` | yes | largest | yes | – | – | yes | yes |  |
| `TEMPLATE_DETAIL` | yes | yes | yes | – | – | – | – |  |
| `TODAY` | yes | yes | yes | yes | yes | – | – |  |
| `TODAY_BACK` | yes | yes | yes | – | – | – | – |  |
| `TODAY_FOOD` | yes | yes | yes | – | – | – | – |  |
| `TODAY_MEAL` | yes | yes | yes | yes | yes | – | – | Large text: food names cut. Fixed. |
| `TODAY_STEPS` | yes | yes | yes | – | – | – | – |  |
| `TODAY_WEIGH_IN` | yes | yes | yes | yes | yes | – | – |  |
| `TODAY_WORKOUT` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_ADD_SHEET` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_ADJUSTING` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_ALL_DONE` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_DELETED` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_DROP` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_EMPTY` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_FINISH_SHEET` | yes | largest | yes | – | – | – | – | As TRACKER_SWAP_SHEET. |
| `TRACKER_FIXING` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_HOLDING` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_KEYPAD` | yes | largest | yes | yes | yes | yes | yes | iPad, narrow: the window's controls covered the top left button. Fixed. The ring round the figure being typed touches its first digit, at every width. Left: any further out, the scroll view would cut it off. |
| `TRACKER_LEVELS` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_LIST` | yes | largest | yes | yes | yes | yes | yes | iPad, narrow: the window's controls covered the top left button. Fixed. |
| `TRACKER_MORE_SHEET` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_MOVE_SHEET` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_NEXT_EXERCISE` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_PAUSED` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_READY` | yes | largest | yes | yes | yes | yes | yes | iPad, narrow: the window's controls covered the top left button. Fixed. |
| `TRACKER_RESTING` | yes | largest | yes | yes | yes | yes | yes | Large text: the next set's figure broke over three lines beside the bar. Fixed: the bar goes under it. iPad, narrow: the window's controls covered the top left button. Fixed. |
| `TRACKER_SET` | yes | largest | yes | – | – | – | – |  |
| `TRACKER_STILL_TRAINING` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_SUPERSET` | yes | yes | yes | – | – | – | – |  |
| `TRACKER_SWAP_SHEET` | yes | yes | yes | – | – | – | – | Large text: the sheet opened at half height, all title and buttons, its choices hidden. Fixed: `SheetFrame` opens full height at the accessibility sizes. |
| `TRACKER_WARMUP` | yes | yes | yes | – | – | – | – |  |
| `TRAINING` | yes | yes | yes | yes | yes | – | – |  |
| `TRAINING_EASY_ROUND` | yes | yes | yes | – | – | – | – |  |
| `TRAINING_FIRST_DAY` | yes | yes | yes | – | – | – | – | Large text: the library's icons touched the plates' top edge. Fixed. |
| `TRAINING_LONG_ROUND` | yes | yes | yes | – | – | – | – | iPad: four workouts sit three and one, as on an iPhone. Left: three across is the design's. |
| `TRAINING_MANY_ROUNDS` | yes | yes | yes | – | – | – | – |  |
| `TRAINING_NO_PLAN` | yes | yes | yes | – | – | – | – |  |
| `TRAINING_SHORT_ROUND` | yes | yes | yes | – | – | – | – |  |
| `TRAINING_UNDER_WAY` | yes | yes | yes | – | – | – | – |  |
| `USERNAME` | yes | yes | yes | – | – | – | – |  |
| `WEEK_STORY` | yes | yes | yes | – | – | – | – |  |
| `WEIGHT_STACK` | yes | yes | yes | – | – | – | – |  |
| `WHY_SUBSCRIBE` | yes | yes | yes | – | – | – | – | Large text: the title is cut and Sign Out lies over the list. Left: the paywall has its own thread. |
| `WORKOUTS` | yes | yes | yes | – | – | – | – |  |
| `WORKOUT_HISTORY` | yes | yes | yes | – | – | – | – |  |
| `WORKOUT_TRACKER` | yes | largest | yes | yes | yes | – | – |  |
| `YOUR_PEOPLE` | yes | yes | yes | – | – | – | – | Large text: the icon ran out of its plate and the range pills out of their capsule. Fixed. |
| `YOUR_PLAN` | yes | largest | yes | yes | yes | yes | yes |  |
| `YOUR_PLAN_BIGGER_DAY` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_BREAK` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_BY_DATE` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_CALORIES_ONLY` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_CHANGED` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_DAYS` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_FIRST` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_GAIN` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_GOAL` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_HIDDEN` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_HIDDEN_GOAL` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_LEARNING` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_LIMIT` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_LONG_WAY` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_NO_WEIGHT` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_ON_BREAK` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_OWN` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_PROPOSAL` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_SAVED` | yes | yes | yes | – | – | – | – | Large text: "tomorro/w". Fixed: Undo goes under the words. |
| `YOUR_PLAN_SPLIT` | yes | yes | yes | – | – | – | – |  |
| `YOUR_PLAN_STAY` | yes | yes | yes | – | – | – | – |  |
| `YOUR_WEEKS` | yes | yes | yes | – | – | – | – |  |
