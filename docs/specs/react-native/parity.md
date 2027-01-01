# React Native parity

Every screen and platform feature of the Flutter app, in the order they are ported. The names are
those of [the Flutter table](../flutter/parity.md), which says where each one lives in `app/lib/`.
A screen is **done** when it does what Flutter's does, passes its tests and works offline.
**Partial** names what is missing.

As of 27 Dec 2026, of 198 screens: 186 done, 5 partial, 7 dropped.

## Repairs

Where this app differs from Flutter on purpose, because Flutter's behavior was a bug or got in the
user's way (owner, 26 Dec 2026: "spot bugs/ bad ux as you go and repair in the same pass"). The
Flutter app keeps its behavior.

| Screen | In Flutter | Here |
|---|---|---|
| Today | Left open overnight, it stayed on yesterday until something was logged | The day follows the clock, and is checked when the app comes back to the front (`useNow`) |
| Today | A new account was told "Weekly Check-In Ready" with nothing to review | The check-in waits until a diet plan has run into a second week (`dueCheckIn`) |
| Today | The weigh-in row said "this week" about a change that could be months old | The change shows only when the latest weigh-in is less than a week old (`weighIn`) |
| Today | A failed load was a dead end | It has a Try Again button (`live.retry`) |
| Today | The workout card said "No Active Mesocycle" for a moment before the programs arrived | The screen waits for everything the day needs |
| Today | The step goal could only be changed by a long press that nothing pointed to | The line under the steps is a menu |
| Today | A week of only rest days or deleted workouts counted as ready to review | It needs a finished workout or a meal (`hasWeekToReview`) |
| Logging break | Once started, nothing could end it: the check-in is the only place to, and a break stops the check-ins | A circle on Today and a card on the Nutrition Overview end it (`LoggingBreakCard`) |
| Weekly check-in | The weight trend was in kilograms whatever the user's unit | It is in theirs (`trendText`) |
| Weekly check-in | Continue wrote every day of the week again, changed or not | Only the days whose answer changed (`markChanges`) |
| Weekly check-in | Put off to Wednesday, it went over the last seven days, which were not the week Last Week names | It goes over the seven days before it was due (`checkInFlow`), as in the SwiftUI app |
| Weekly check-in | A failed load said "Unable to Save Your Answer" | It says the check-in couldn't be loaded, with Try Again |
| Target suggestions | Accepting one worked protein out as if there were no goal, which moves it at a BMI of 30 or more | The goal's weight still counts, as when the plan was made (`acceptedPlan`) |
| Weight goal | Editing a goal past the weight it began at, such as from losing to gaining, turned the calorie target the wrong way: the direction is read from the goal's two weights | A new goal begins at today's weight instead (`goalSet`) |
| Weight goal | The rate screen worked its calories out from the formula, though the plan then used what the logs say | Both use the same expenditure (`planExpenditure`) |
| Weight goal | The wheel offered today's own weight, on which Continue did nothing, and no target above 200 kg | It offers only weights on the goal's side of today's, up to 300 kg (`targetsOffered`) |
| Weight goal | Editing a goal set in pounds could open one pound under it | It opens on the nearest (`nearestTarget`) |
| Weight goal | Going back a question and on again lost the target and rate | They are kept |
| Weight goal | A month was four weeks, one week read "1 week (1 month)", and the summary cut 0.45 kg a week to one decimal | A month is a month, months show from nine weeks, and rates have two decimals |
| Diet plan | Changing one answer in Settings built the plan on the formula again, throwing away what the app had learned about the user's expenditure | It keeps the learned figure (`planExpenditure`) |
| Diet plan | It asked which calorie floor to use, with one to choose from | It doesn't ask |
| Diet plan | The week was listed as Day 1 to Day 7 | By weekday |
| Weekly review | "Your weekly review is ready" opened the week under way, except on its first day | It opens the week that is ready |
| Weekly review | Midweek it said "2 more sessions would have hit your goal" | Until the week is over it says "2 more sessions to hit your goal" (`takeaway`) |
| Weekly review | A meal logged for a day counted toward the day it was saved, if that was in another week | It counts toward the day it was logged for |
| Workout history | Deleted workouts still showed | They don't (`finishedWorkouts`) |
| Workout history | Every workout was built at once | Fifteen at a time as the list is scrolled |
| Workout detail | A set that was planned but never done looked like one that was | Only finished sets are listed, as the set count already did |
| Workout detail | A bodyweight set read "0 kg × 12 reps", and a timed exercise "3 sets · 0 kg volume" | "12 reps" and "3 sets" |
| Today | People the user had blocked took up places among the 30 followed live | They are left out first (`followedIds`) |
| Exercise | A first-ever session was marked as a new record | A record needs something before it to beat |
| Edit a finished workout | A set logged while editing was stamped with today | It is stamped when the workout ended (`momentOf`) |
| Edit a finished workout | Logging a set could change the weights of the sets after it | Nothing but what is touched changes (`whileEditing`) |
| Edit a finished workout | The Last column was always empty | It shows the workout before, and a tap fills the set from it |
| Edit a finished workout | Changing the start time or duration also saved every other change made so far | They are changed outside the editor, so only its Save saves its changes |
| Edit a finished workout | Superset opened a dialog of names | A menu under the chip lists them |
| Workout start time | It could be set so late that the workout ended in the future | The latest offered ends now (`latestStart`) |
| A workout that ends past midnight | It counted for the day it ended, so that day's own workout wasn't offered until the day after | It counts for the day it began (`beganAt` in `schedule.ts`), as in the SwiftUI app |
| Workout duration | One left running past 12 hours opened at 12, and Save cut it short | The wheel goes as high as it took |
| Exercise | The history was a dead end | Each row opens its workout |
| Exercise | The top set chart showed 0 kg for a session with no load | That session is left out |
| Nutrition | Left open overnight, it stayed on the day before | It moves on with the clock, as Today does |
| Nutrition | With the week strip hidden, the calendar button did nothing | It opens the month |
| Nutrition | The day was a list of hours, most of them empty, and lunch could be off the screen | Each meal is a card, two across, with its calories, macros and foods. There are no hours (`Plates.ios.tsx`, owner, 29 Dec 2026) |
| Nutrition | What the day had left took a swipe on its totals, at the top | It is the large figure on a card at the foot, with Log, the barcode and the camera beside it and the macros under it (`DayFoot.ios.tsx`) |
| Nutrition | Eating the same as last week meant finding that day and that meal | An outlined card offers the next meal of the same day last week, and logs it with one tap (`mealToRepeat`) |
| Nutrition | The week strip showed full days and empty ones much alike | Each day is a ring that fills with its calories. The last seven days show at first, not the calendar's week (`CalendarStrip` with `showsRings`) |
| Food log settings | Nine switches set up the list of hours: overages, start and end hour, timestamp side, Add Foods to Hour, hourly totals, auto-set current time, food images and hiding empty hours | They are gone with the hours. Their fields stay in the document, and what an older app saved in them is kept |
| Workout | A running stopwatch was lost when its set was scrolled away, the workout minimized or the app closed, and logging the set didn't stop it | It runs on with the workout, and logging the set writes the time held |
| Everywhere | A failure reached the crash reports as its event's name | The error itself does, with what was being done |
| Account | Signing out kept the analytics visitor, so two people on one phone became one | Signing out starts a new one |
| Nutrition | "units" and "serving" were always in English | They are translated |
| Recipe | Its preparation times and steps were not shown | They are |
| Food | Every nutrient was listed, recorded or not | Only those recorded, and always the macros. The brand is shown |
| Nutrition overview | The switch for top contributors showed on a day with no food | It shows once there is food |
| Progress | A day with nothing logged pulled the average macros down | Only logged days count |
| Progress | The habits counted entries, so two weigh-ins in a day were two | They count days |
| Progress | With no training, the muscle card named muscles anyway | It says there is nothing yet |
| Training | A mesocycle in the default color, black, had an invisible icon and calendar marks in dark mode | The default color is the accent: black in light mode, white in dark |
| Training | Searching left out the days of your own mesocycles | They are found with the other workouts |
| Training | A day in two mesocycles always opened from the first one | It opens from the one you picked it in |
| Training | A day opened from a deload week didn't say so | It names its microcycle, and marks a deload with its method note |
| Training | A day in your saved mesocycles, or in a template, listed its exercises but opened nothing | It opens the workout |
| Training | Every exercise listed each set's reps, even when they were all the same | It lists them only when they differ |
| Progress | The exercise list held exercises with no estimate to show | Only those with one |
| Progress | A finished logging break could still hold the expenditure still | Only an open break does (`isPaused`) |
| Progress | Some calculated cards had no ⓘ | All of them have it |
| Settings | Each change rewrote the whole document, undoing one just made on another device | Only the changed field is written (`settingsWrite`) |
| Settings | If the settings could not be read, the defaults showed as if they were the user's, and the next change saved them | It says so, with a Try Again button |
| Food log | The end hour could be set before the start hour, which emptied the timeline | Each offers only the hours that make sense |
| Log a measurement | The wheels stopped at figures such as a 120 cm waist, and saved a larger one as 120 | They reach any adult's (`siteSpan`) |
| Log a weight | Logging an older weigh-in set the profile's weight back to it | The profile keeps the latest (`weighInWrites`) |
| Log a weight or a measurement | Switching units and back rounded the figure | It is kept as it was until a wheel is turned |
| Log a measurement | A second reading that day rewrote the whole entry, undoing a change from another device | Only the reading is written (`measurementWrite`) |
| Log a meal | + logged "2 slices" as 2 g once the food no longer had a slice | It logs the food's portion (`usualAmount`) |
| Log a meal | Without a diet plan, the plate was shown against a made-up target of 2,000 kcal | No target is shown |
| Log a meal | A failed Log from an amount left the food on the plate, so trying again added it twice | A food is on the plate once, whatever is tapped (`onceEach`, `put`) |
| Log a meal | Logging a usual meal took a sheet, a search and an amount screen for each of its foods | It is one screen. The meals eaten most often at that time of day go on the plate whole with one tap, that of the same day last week first (`usualMeals`), then the foods eaten most often (`usualFoods`) and lately (`MealLoggerScreen.ios.tsx`, owner, 29 Dec 2026) |
| Log a meal | Correcting an amount meant opening the food's own page | A tile on the plate has − and + (`nudged`), and its amount opens a keypad at the screen's foot |
| Log a meal | What the day would have left was not shown while picking foods | It is on the card at the foot, and the bars show what the plate would add in a fainter color (`TrayFoot.ios.tsx`) |
| Log a meal | Searching, describing, scanning and photographing were tabs of one sheet | One field searches and describes, with the barcode and camera beside it. The library and Quick Add are in the menu at the top |
| Meal photo, description | Each food the AI found had to be added | They go straight on the plate, said to be estimates, to correct or take off. Another photo takes the first one's off again |
| Meal photo | Where the photo is sent was said on a page before every photo | It is said before the first one, and the camera opens at once after that (`useTrayEstimates`) |
| Log a meal | A failed save, which is only ever on the device, said to check the internet connection | It says to try again |
| Log a meal | Amounts opened with a decimal point in every language | They use the language's own |
| Food search | "No Results" showed until typing had stopped long enough to search | It says it is searching from the first letter (`useOnlineFoods`) |
| Food search | A search that failed couldn't be tried again without retyping it | It has Try Again |
| Barcode | A scanned product went into the library even when it was the wrong one | It is kept once it is added or logged, as a searched one is (`useKeepFood`) |
| Barcode | A 12-digit American code saved by one client wasn't found when scanned as 13 | The zero in front doesn't matter (`withBarcode`) |
| Barcode | The camera took any code, so a web link in a QR code was looked up as a product | It reads only the codes printed on products |
| Meal photo | Only a new photo could be taken | One already taken can be chosen |
| Photos of foods, recipes, gyms and profiles | Only the library was offered, and a profile's photo could not be taken away again | The camera is offered too, and a photo can be removed, but for a gym's (`PhotoMenu`) |
| Photos of foods, recipes, gyms and profiles | An upload that failed for want of a connection said only to try again | It says to check the connection, and nothing typed is lost (`failureAdvice`) |
| Progress photos | Adding one offline held the screen for 15 seconds before it failed | It fails at once, and says why |
| Progress photos | A page of the app's own cropped each to 3:4 | The photo is kept whole and shown filling 3:4, which is a camera's own shape. Profiles and foods use the system's square crop |
| Weight trend | Deleting a row of the trend deleted a weigh-in, which the row never said | Only what was logged can be deleted, from Scale Weight (`loggedField`) |
| Create a food | The serving's name started as the English "portion" in Spanish | It is translated |
| Create a food | Create & Add put 100 g on the plate, whatever the serving | It adds the serving just described |
| Create a recipe | "BBQ ribs" was saved as "Bbq Ribs" | The name is kept as typed |
| Create a recipe | An ingredient could be counted in "units" of 100 g each, so one egg was 100 g of egg | It is counted in the food's own units and kept in grams or milliliters (`ingredientOf`) |
| Create a recipe | Adding a food again put its amount back to a portion | It opens the amount it has |
| Create a recipe | Closing threw away the method and times without asking | It asks when anything was entered |
| Recipe | A recipe's link was saved but never shown | It opens from the recipe (`webLink`) |
| Timeline Actions | Copy Day and Clear Day could be tapped on an empty day, only to be told so | They are off, and the sheet says why |
| Timer duration | A stored rest between the wheels' stops, such as 1:40, was cut to 1:30 on saving | The wheel shows the stored value too |
| Timer duration | Finding an exercise to time meant scrolling through all of them | The list can be searched, and shows pictures |
| Timer duration | Reset was offered with nothing to reset | It shows once a time has been changed |
| Settings | Support gave an address to copy | It starts an email, and gives the address only where there is no mail app |
| Profile | The streak was the one saved with the last workout, however long ago | It is worked out now, so a broken streak is gone |
| Workout | Logging a set left the earlier rest running beside the new one | It ends the earlier rest |
| Workout | +15 s started the countdown bar again from full | It moves the end, and the bar carries on |
| Workout | A deleted set or exercise was gone | An Undo bar brings back the last one |
| Workout | The Log button gave a distance in meters whatever the unit | It uses the unit on the card |
| Workout | Tapping Log on a set with something missing did nothing | It says what is missing |
| Workout | A superset of a lift and a run shared one set of column names | Each field shows its own unit |
| Workout | Finishing a second workout offline could replace the first | Each is kept on the device until the server has it |
| Workout | Swiping the notes away lost what was typed | The sheet stays until Save or Cancel |
| Workout | Exercises were added one at a time | Several can be picked at once |
| Plate calculator | A bar in a landmine was worked out with plates on both ends, though the keypad behind it loaded one | It loads one end, as the keypad does (`plateSetup`) |
| Plate calculator | A swipe lost the bar and plates chosen | The sheet stays until Done or Close once something is changed |
| Workout equipment | Choosing a variation did nothing for a workout saved without any | It takes the library's variations with the one chosen (`variationsOf`) |
| Exercise settings | The unit chosen there did not reach the workout it was opened from | It does, and asks whether to convert the weights, as the table's own unit menu does |
| Exercise settings | The default rest shown was the general one, though the rest that ran was the exercise type's | It shows the rest that runs |
| Exercise settings | The rest picker opened at 0:00 | It opens at the rest in use, and a swipe removes one of the exercise's own |
| Exercise settings | A weight unit was offered for a run, and a distance unit for a bench press | Only the unit the exercise uses is |
| Workout editor | A workout could not be made without a gym, and a gym can't always be made from there | It is saved without one, and starting it uses the favorite gym |
| Workout editor | A typed 0 stayed in the reps field though 1 was saved | The field shows what is saved when it is left |
| Create exercise | Going back from the last steps and on again cleared the ratings, share of body weight, other names and description | All five steps share one form, which keeps them |
| Create exercise | A load on a bodyweight exercise was refused two steps after the switch that caused it | The equipment step says so under the switch |
| Create exercise | The same metric could be picked twice | Each menu leaves out what the other has |
| Mesocycle editor | Removing a day threw its exercises away at once | It asks first when the day has any |
| Mesocycle editor | A day the user named "Workout Push A" was renamed when the days changed | Only names the app made are |
| Mesocycle editor | Workouts kept their letters when the days were put in another order | They are lettered again |
| Mesocycle editor | Settings offered Activate for the mesocycle already followed | Activate is on the days, and only when it isn't followed |
| Program | Skipping a day was not confirmed on the Training tab, though it was on Today | Both ask first |
| Program | A skip did nothing when the macrocycle followed was on another mesocycle | The mesocycle gets a macrocycle of its own, and the skip counts |
| Macrocycle | Leaving the editor lost the changes without a word | It is a sheet that asks first |
| Macrocycle | Reordering one under way brought its skipped workouts back | What was skipped moves with its mesocycle (`laidOut`) |
| Macrocycle | With the same mesocycle in twice, saving could send the user back to the first | It stays on the one being done |
| Macrocycle | A deleted mesocycle was hidden but still counted, so moving and removing hit the wrong one | It is left out when the editor opens |
| Macrocycle | Moving the mesocycles left Start At on whatever took its place | The start stays with its mesocycle |
| Program | A second copy of a day got the same name as the first | Each copy has a name of its own |
| Gym profiles | Changes to a gym were saved only on leaving its screen, so closing the app there lost them | They are saved a second after the last one, and when the app goes to the background (`gymEdits`) |
| Gym profiles | Deleting the favorite gym left the account pointing at it | It is cleared with it |
| Gym profile | The name was a text field that looked like a title | It is a named field at the top of the list |
| Gym profile | Selected with nothing switched on showed an empty screen | It says so, and what to do |
| Gym profile | A machine or range left half edited was put right only on leaving | What is saved can always be used, whatever is half typed (`repairedStack`) |
| Gym profile | An Add form opened already showing an error | It says what is wrong once something is typed |
| Gym profile | A range could be added without a name | It needs one |
| Edit profile | Closing it lost the changes without a word | It asks first |
| Edit profile | An answer set back to Not Specified was kept as it was | It is cleared |
| Edit profile | Saving rewrote every answer, undoing one just changed on another device | Only what was changed is written (`profileSaved`) |
| Edit profile | Height was typed as a number of inches | Feet and inches on wheels, as in onboarding |
| Username | With the connection lost while saving, it waited for ever | It gives up after 15 seconds and says so |
| Save account | A sign-in that already had an account opened that one, and what was logged without an account was lost without a word | It asks first |
| Delete account | An account with no sign-in was deleted at one tap | It asks first |
| Onboarding | The bar at the top stood still through the eight questions about you | It moves with every question (`questionsBefore`) |
| Social | Only the first 30 people followed had their workouts and faces shown | Everyone followed is, in groups of 30 (`joinedSource`) |
| Search for people | Typing a first and last name found nobody | The first name is looked up, and the rest narrows it (`rankPeople`) |
| Someone's profile | Unfollowing a private account happened at once, though following again needs their approval | It asks first |
| Someone's profile | Blocking someone left a request to follow them waiting | The request goes with it |
| Someone's profile | Their streak was the one saved with their last workout, however long ago | It shows only while it can still be going (`currentStreak`) |
| Follow and block | The whole list was written back, undoing a change made on another device | Only the one person is added or taken away |
| Comments | Mentioning @dan also marked @dana | A name counts only when it ends there |
| Comments | New comments appeared only on opening the screen again | They come in while it is open |
| Notifications | Opening them took away the marks of what was new before it could be seen | The marks stay until the screen closes |
| Notifications | Load more failed with a message, and the list was read again by hand | The list follows what is new, and the button tries again |
| Apple Health | Connecting said nothing when access was refused, and the button did nothing from then on | With no steps to show for it, the app says where to allow them |
| Apple Health | A day's steps or weigh-in deleted in Compound was written again on every import | A deleted day stays deleted, and is left alone |
| Apple Health | A workout asked for heart rate and active energy, which were never read or saved | It asks only to save workouts |
| Nutrition | The first visit could show the meal reminder offer and Apple Health's sheet at once | The offer waits for the sheet |
| Strava | A workout finished while others were going up was not sent until the next launch | It joins the queue being sent |
| Strava | Uploads that failed waited for the next launch, or the next workout | They are tried on each return to the app |
| Strava | A workout deleted while it waited to upload stayed "waiting" for good | It leaves the queue |
| Strava | An edit made offline, or while Strava was busy, never reached the activity | It waits in the same queue |
| Notifications | Signing out left the meal and come-back reminders running for whoever used the phone next | Signing out takes them back, with the push token |
| Notifications | A push about a comment on the user's own workout opened the workout alone | It opens the comments over it, as for others' |
| Invite code | A code that was refused had to be typed again | It stays in the field, and a pasted link works too (`inviteCode`) |
| Onboarding | "How Much Do You Burn?" doesn't fit a large title | "Your Daily Burn" |
| Shared pictures | The Swift app's card took the accent for its background, which is white in dark mode, under white text | The card is always graphite and black (`ShareCard.swift`) |
| Challenge | Two members level on workouts had different places, and members had a place before training | A tie shares its place, as in the circle, and a place comes with the first workout |
| New challenge | With no one to invite, the whole form was there and could never be sent | It says who can be invited, and nothing else |
| Switches | In the dark, one that was on was a white pill: its knob is white, and so is the accent | They are the system's green (`Switch` in `design/rows.ios.tsx`) |
| Import program | A date cell without a time zone could be read as the day before | Only the day it is written as counts (`isoDate`) |
| Import program | A sheet's rest day was always "Rest", in English | It is named in the user's language |
| Import program | From the mesocycles, saving went back without a sign of what was made | The new macrocycle opens, ready to start |
| Import program | Closing threw the matches made away at once | It asks first |
| Shared item | An exercise's alternatives still named the sender's own exercises, which the user doesn't have | They name the copies (`accepting`) |
| Onboarding | The questions opened blank for an account that had already answered some | They open on what the profile holds (`openingAnswers`) |
| Onboarding | Someone signed in to the wrong account had to finish setting it up before leaving | The first question has Sign Out |
| Onboarding | The gym was named on one screen and set up on the next | It is one screen, as on Profile |
| Onboarding | A date of birth was stored at midnight, so it could move a day in another time zone | It is stored at noon (`birthday`) |
| Coach | "Messages left" could show yesterday's count on a new day | The count belongs to the day it was given on (`messagesLeft`) |
| Coach | Asking for another answer was hidden behind a long press | It is a button under the answer |
| Coach | Coach was a tab-wide home with the day's checklist and weigh-in on top | It opens from the screen the question is about, as in the SwiftUI app. The checklist is Today |
| Subscription | Offline when it asked the store about the user, it didn't ask again until the next sign-in | It asks on coming back to the front (`useSubscription`) |
| Paywall | A second tap on Subscribe asked the store twice | One at a time (`usePlans`) |
| Coach | With the coach switched off, nothing led to the saved chats, or to withdrawing permission | Settings keeps the way in |
| Exercise detail | An exercise done in its own unit was shown in the user's usual one | It keeps its own (`useWeightUnits`) |
| Live Activity | Swiped away, it came back at the next set | It stays away until the next workout (`WorkoutActivityHost`) |
| Live Activity | An exercise with a picture of the user's own showed a blank | It shows the symbol: the extension has only the bundled pictures (`bundledPicture`) |
| Live Activity | After Finish on it, the app reopened on an empty tracker | It opens on the finished workout |
| Siri | The phrases listed in Spanish were ones Siri knew only in English | It knows them in Spanish (`targets/app/es.lproj`) |
| Permission prompts | They were in English on a Spanish phone | They are in Spanish (`locales/es.json`) |
| Today | The day's workout sat under the checklist, and the checklist showed only done or not | The day is a row of circles, in the order things happen, and the one that matters now fills the screen (`moments.ts`, `MomentStage`) |
| Today | A new account was given a card of steps to take, above a list saying much the same | Its circles are those steps: a workout, a meal, a weigh-in and Apple Health |
| Today | Nothing said when the day's workout or next meal was due | A circle still to come shows when it was done on the same day last week, marked "~" (`plannedTime`) |
| Nutrition | Each food was a card of its own, with its calories in among its other figures | A meal is one card, and each food's calories stand at its end (`MealPlate`) |
| Workout | The Smart Progression note was dismissed by tapping anywhere on it | It has a close button |
| Charts | A metric opened on the calendar's week, almost empty early in it | It opens on the month until the week has three readings (`initialScale`) |
| Weight goal | Each choice said its own name again under it | A symbol instead |
| Paywall | Every plan repeated the same description | It shows only where plans differ, or there is one |
| Social | Someone without a photo was a blank figure | Their initials (`Avatar`) |
| Delete account | An account made with Apple was deleted, but Apple still listed the app as signed in to | Its sign-in is taken back too, as App Review asks (`firebaseAuth.ts`) |
| Everywhere | Some failures were said without a haptic, and some with an impact | All have the system's error haptic (`tellFailure`) |
| Everywhere | An error while a screen was drawn left a blank or broken screen, with no way on | That tab, workout or meal logger says so and has Try Again, the others carry on, and the error is reported (`ScreenError`) |
| Today | Getting Started's "log your first workout" and "log your first meal" did nothing when tapped | They are circles: the first starts today's workout or offers a mesocycle and an empty workout, the second opens the meal logger |
| Today | On a rest day the training row had nowhere to go | The rest day has a Training button, and can start the next workout |
| Nutrition | A food or recipe opened from the tab could only be read: logging it meant leaving, tapping + and finding it again | Its page has a Log button that opens the logger on it (`useLogMeal`), a recipe at the servings chosen there |
| Add food | A row showed the figures for one portion while + added the amount last logged, and opening the food went back to a portion | The row, + and the amount screen all use the amount last logged (`usualAmounts`) |
| Quick add | Log stayed off, without saying why, until a name was typed | Energy comes first and the name is optional: without one it is logged as "Quick Add" (`quickAddItem`) |
| Meal | The page of a logged meal could only be read or deleted, and a meal's time could not be changed at all | Its foods open to correct or swipe to delete, its time can be changed, and it can be logged again |
| Nutrition | Eating the same as yesterday meant going back a day and scrolling to Timeline Actions at the foot of it | An empty day offers all of the day before's meals as one outlined card |
| Nutrition | The Nutrition Overview was only reached from the foot of the timeline | Tapping the day's macros opens it, and it is in the menu at the top |
| Weekly check-in | Every week had a page asking whether to take a break from logging | Start a Break is a button on the last page. The page is kept for someone on a break, who is asked whether to end it (`checkInFlow`) |
| Workout | The button that adds a set was a bare + | It says Add Set, or Add Round in a superset |
| Workout | Finish Workout always opened a notes sheet with a second Finish | With every working set logged it finishes at once. Otherwise the sheet says how many sets aren't logged (`setsLeft`). Notes stay in the menu |
| Training | Mesocycle, macrocycle and microcycle were never explained | Each has a line where it first appears on the tab. The names stay (owner, 28 Dec 2026) |

## Step 2: read-only screens

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| TabBar | TabBar | done | Five native tabs, each with its own stack |
| Today | Today | done | `features/today/`, live: "The Stage" ([decisions.md](decisions.md)), with the cards under it in two columns on an iPad |
| Today | WeeklyReview | done | `features/today/WeeklyReviewScreen.ios.tsx`, shared as a picture by `sharing/shareCard.ts` |
| Training | Training | done | `features/programs/TrainingScreen.ios.tsx` |
| Training | TodaysWorkoutCard | done | The workout's stage on Today (`features/today/MomentStage.ios.tsx`), its opening weight what the tracker would fill in (`useStartingFigures.ts`) |
| Training | WorkoutStreak | done | `features/today/WeekCard.ios.tsx`, on Today |
| Training | ExerciseModelDetail | done | `features/library/ExerciseDetailScreen.ios.tsx`: about, history, charts and records, and deleting the user's own |
| Training | Exercises | done | `features/library/ExercisesScreen.ios.tsx` |
| Training | ActiveMesocycle | done | `features/programs/ActiveMesocycle.ios.tsx` |
| Training | MesocycleIcon | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | Macrocycles | done | `features/programs/MacrocyclesScreen.ios.tsx` |
| Training | MacrocycleDetail | done | `features/programs/MacrocycleEditorSheet.ios.tsx`, with its rules in `macrocycleDesign.ts` |
| Training | MesocycleLibrary | done | `features/programs/MesocyclesScreen.ios.tsx` |
| Training | InactiveMesocycle | done | in `MesocyclesScreen.ios.tsx` |
| Training | MesocycleDisclosureGroup | done | in `MesocyclesScreen.ios.tsx` |
| Training | PrebuiltMesocycleDetail | done | `features/programs/PrebuiltMesocycleScreen.ios.tsx` |
| Training | WorkoutHistory | done | `features/history/WorkoutHistoryScreen.ios.tsx` |
| Training | WorkoutSessionDetail | done | `features/history/WorkoutDetailScreen.ios.tsx`, with `EditWorkout.ios.tsx` and `TimingSheets.ios.tsx`. Shared by `sharing/ShareWorkout.ios.tsx` |
| Training | WeeklyTargets | done | `features/workoutEditor/WeeksStep.ios.tsx` |
| Training | WorkoutTemplateDetail | done | `features/library/WorkoutPlanScreen.ios.tsx` |
| Training | Workouts | done | `features/library/WorkoutsScreen.ios.tsx` |
| Nutrition | Nutrition | done | `features/nutrition/NutritionScreen.ios.tsx`, redesigned as cards (see Repairs). The tab has no search of its own: Your Foods, Your Recipes and the meal logger each have one |
| Nutrition | MealHourHeader | dropped | There are no hours (see Repairs) |
| Nutrition | Foods | done | `features/nutrition/FoodLibraryScreens.ios.tsx` |
| Nutrition | FoodDetail | done | `features/nutrition/FoodDetailScreen.ios.tsx` |
| Nutrition | MealDetail | done | `features/nutrition/MealDetailScreen.ios.tsx`. Its foods, time and Log Meal Again are on the page (see Repairs) |
| Nutrition | FoodLibrary | done | `features/nutrition/FoodLibraryScreens.ios.tsx` |
| Nutrition | NutritionOverview | done | `features/nutrition/NutritionOverviewScreen.ios.tsx`, with the cards in `features/checkIn/Cards.ios.tsx` |
| Nutrition | Recipes | done | `features/nutrition/FoodLibraryScreens.ios.tsx` |
| Nutrition | RecipeDetail | done | `features/nutrition/RecipeDetailScreen.ios.tsx` |
| Analytics | Analytics | done | `features/progress/ProgressScreen.ios.tsx` |
| Analytics | BodyMetrics | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | ScaleWeight | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | ExerciseAnalytics | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | ExerciseDetail | done | `features/progress/MetricScreen.ios.tsx`, an exercise in its own unit |
| Analytics | FoodLoggingConsistency | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | Habits | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | InsightsAndAnalytics | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | EnergyBalance | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | ExpenditureDetail | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | GoalProgress | done | `features/progress/MetricScreen.ios.tsx`. Set Goal and Change Goal open `features/goal/WeightGoalSheet.ios.tsx` |
| Analytics | MuscleGroupDetail | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | Steps | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | WeightTrend | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | Workout | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | MuscleBalance | done | `features/progress/MuscleBalanceScreen.ios.tsx` |
| Analytics | MuscleGroups | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | NutritionAnalytics | done | `features/progress/ProgressSectionScreen.ios.tsx` |
| Analytics | NutritionMetricDetail | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | NutritionTargetChart | done | `features/progress/ProgressCarousel.ios.tsx` |
| Analytics | ProgressCarousel | done | `features/progress/ProgressCarousel.ios.tsx` |
| Analytics | WeighInConsistency | done | `features/progress/MetricScreen.ios.tsx` |
| Analytics | WorkoutConsistency | done | `features/progress/MetricScreen.ios.tsx` |
| Profile | Settings | done | `features/settings/SettingsScreen.ios.tsx` |
| Profile | About | done | `features/settings/InformationPages.ios.tsx` |
| Profile | Licences | done | `features/settings/InformationPages.ios.tsx`, listing what `scripts/mobile-licences.mjs` finds in the bundle |
| Profile | Legal | done | `features/settings/InformationPages.ios.tsx` |
| Profile | MethodsAndSources | done | `features/settings/InformationPages.ios.tsx` |
| Components | CalendarHeader | done | as Calendar |
| Components | Calendar | done | `CalendarStrip` in `design/views.ios.tsx`, the SwiftUI app's own |
| Components | AuthorHeader | done | The header of `features/social/FeedCard.ios.tsx` |

## Step 3: first writes

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| Training | TrainingAccessory | done | `features/workout/WorkoutAccessory.ios.tsx`, over the tab bar |
| Training | ExerciseTracker | done | `features/workout/ExerciseCard.ios.tsx` and `ExerciseStrip.ios.tsx`, whose long press reorders |
| Training | ExerciseSettings | done | `features/workout/ExerciseSettingsSheet.ios.tsx` |
| Training | SetTrackerRow | done | `features/workout/SetTable.ios.tsx` |
| Training | PlateCalculator | done | `features/workout/PlateCalculator.ios.tsx`; the plates over the keypad are `PlateLoading.ios.tsx` |
| Training | SetKeyboard | done | `features/workout/SetKeypad.ios.tsx` |
| Training | SwapExercisePicker | done | `ExercisePicker` in `features/workout/WorkoutSheets.ios.tsx` |
| Training | WorkoutExerciseEquipmentSheet | done | `features/workout/EquipmentSheet.ios.tsx` |
| Training | WorkoutNotes | done | `features/workout/WorkoutSheets.ios.tsx` |
| Training | WorkoutTracker | done | `features/workout/WorkoutScreen.ios.tsx`. Started, kept on the device through a restart, and saved. The stopwatch is in `SetTable.ios.tsx` |
| Training | ExercisesPicker | done | `ExerciseChoice` in `features/workout/WorkoutSheets.ios.tsx` |
| Nutrition | CheckIn | done | `features/checkIn/CheckInSheet.ios.tsx` |
| Nutrition | MealAccessory | done | A row at the top of `NutritionScreen.ios.tsx`. The bar over the tabs is the workout's, and there is room for one |
| Nutrition | AddMeal | done | `features/nutrition/MealLoggerScreen.ios.tsx`, `useTray.ts`, redesigned as one screen (see Repairs). Taking a food off is a tap on its tile, where the plate's rows had a swipe |
| Nutrition | IngredientAmount | done | `features/nutrition/AmountForm.ios.tsx` |
| Nutrition | MealItemAmountView | done | `features/nutrition/MealItemAmountScreen.ios.tsx` |
| Nutrition | NutritionLibraryPicker | done | `features/nutrition/AddItemSheet.ios.tsx` |
| Nutrition | FoodItemQuickAdd | done | `features/nutrition/QuickAddForm.ios.tsx` |
| Nutrition | FoodItemSearch | done | `features/nutrition/TraySearch.ios.tsx`, `useOnlineFoods.ts` |
| Nutrition | RecipeAmount | done | `features/nutrition/AmountForm.ios.tsx` |
| Nutrition | TimelineActions | done | `features/nutrition/TimelineActionsSheet.ios.tsx` |
| Analytics | LogMeasurement | done | `features/body/LogBodySheet.ios.tsx` |
| Analytics | LogWeight | done | `features/body/LogBodySheet.ios.tsx` |

## Step 4: everything else

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| Training | CreateExercise | done | `features/createExercise/CreateExerciseSheet.ios.tsx` |
| Training | EquipmentPicker | done | `features/createExercise/CreateExerciseSteps.ios.tsx` |
| Training | ExerciseEquipment | done | `features/createExercise/CreateExerciseSteps.ios.tsx` |
| Training | ExerciseSave | done | `features/createExercise/CreateExerciseSteps.ios.tsx` |
| Training | FinalExerciseDetails | done | `features/createExercise/CreateExerciseSteps.ios.tsx` |
| Training | MuscleGroupPicker | done | `features/createExercise/CreateExerciseSteps.ios.tsx` |
| Training | ExerciseListBuilder | done | `ExerciseList` in `features/library/ExercisesScreen.ios.tsx` |
| Training | CreateMesocycle | done | `features/programs/MesocycleEditorSheet.ios.tsx` |
| Training | EditDayOrder | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | EditDeload | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | EditMesocycleColourIcon | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | MesocycleDesign | done | `features/programs/MesocycleEditorSheet.ios.tsx` |
| Training | MesocycleSettings | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | NameMesocycle | done | `features/programs/MesocycleSteps.ios.tsx` |
| Training | RenameWorkoutTemplateModel | done | the name step in `features/programs/MesocycleSteps.ios.tsx` |
| Training | ImportProgram | done | `features/importProgram/`: `grid.ts` reads the file, `programSheet.ts` its layout and `nameMatcher.ts` its names |
| Training | ChooseGymProfile | done | in `features/workoutEditor/WorkoutEditorSheet.ios.tsx`. A gym is made in Settings |
| Training | DefineWorkout | done | `features/workoutEditor/ExercisesStep.ios.tsx` |
| Training | DefineWorkoutWrapper | done | `features/workoutEditor/WorkoutEditorSheet.ios.tsx` |
| Training | NameWorkout | done | in `WorkoutEditorSheet.ios.tsx` |
| Training | SetTarget | done | `features/workoutEditor/TargetsStep.ios.tsx` and `SetPlanStep.ios.tsx`; in a workout, `features/workout/TargetsSheet.ios.tsx` |
| Nutrition | IngredientListBuilder | done | The ingredient steps of `features/nutrition/CreateRecipeSheet.ios.tsx` |
| Nutrition | RecipeListBuilder | done | the library in `features/nutrition/AddItemSheet.ios.tsx` |
| Nutrition | CreateFood | done | `features/nutrition/CreateFoodSheet.ios.tsx` |
| Nutrition | FoodDefinition | done | `features/nutrition/CreateFoodSheet.ios.tsx` |
| Nutrition | FoodPackaging | dropped | Nothing opens it in Flutter |
| Nutrition | PortionDefinition | done | `ServingStep` in `features/nutrition/CreateFoodSheet.ios.tsx` |
| Nutrition | BarcodeScanner | done | `features/nutrition/FoodScanner.ios.tsx`, over the system's own scanner in `modules/views/ios/FoodScannerView.swift` |
| Nutrition | FoodPhotoScanner | done | On the logger: `features/nutrition/useTrayEstimates.ts` |
| Nutrition | MealDescribe | done | The logger's search field: `features/nutrition/TraySearch.ios.tsx` |
| Nutrition | CreateRecipe | done | `features/nutrition/CreateRecipeSheet.ios.tsx` |
| Nutrition | RecipeIngredientAmount | done | `features/nutrition/AmountForm.ios.tsx` |
| Nutrition | RecipePreparation | done | `features/nutrition/CreateRecipeSheet.ios.tsx` |
| Nutrition | RecipeStart | dropped | It only listed the ingredients again, not scaled to the servings chosen. `RecipeDetailScreen.ios.tsx` lists them scaled, with the steps |
| Analytics | ProgressPhotos | done | `features/progressPhotos/`, with its compare screen |
| Profile | AppIcon | done | The icon alone, as in Flutter; there is no other to choose |
| Profile | EditProfile | done | `features/account/EditProfileSheet.ios.tsx` |
| Profile | DeleteAccount | partial | `features/account/AccountPages.ios.tsx`. Not tried against a real project |
| Profile | EditUsername | done | `features/account/UsernameScreen.ios.tsx`, with its rules in `username.ts` |
| Profile | CustomiseAnalytics | done | `features/settings/GeneralPages.ios.tsx` |
| Profile | Integrations | done | `features/strava/IntegrationsPage.ios.tsx`. Not tried against Strava |
| Profile | Siri | done | `SiriPage` in `features/settings/GeneralPages.ios.tsx` |
| Profile | Units | done | `features/settings/GeneralPages.ios.tsx` |
| Profile | ExpenditureSettings | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | FoodLogSettings | done | `features/settings/NutritionPages.ios.tsx`, without the switches for hours (see Repairs) |
| Profile | FavouriteMeasurements | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | LoggerBanner | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | LoggerFoodTiles | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | TimelineFoodTiles | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | StrategySettings | done | `features/settings/NutritionPages.ios.tsx` |
| Profile | ExerciseAssessment | dropped | As in Flutter |
| Profile | GymProfiles | done | `features/gyms/GymProfilesScreen.ios.tsx` |
| Profile | GymProfile | done | `features/gyms/GymScreen.ios.tsx` |
| Profile | AddGymMachine | done | `features/gyms/MachineSheets.ios.tsx` |
| Profile | CreateGymProfile | done | `features/gyms/GymScreen.ios.tsx`. A new gym is named on its own screen |
| Profile | EditBand | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | AddBand | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | EditBodyWeight | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | AddBodyWeight | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | EditFixedWeightBar | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | AddFixedWeightBar | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | EditFreeWeight | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | AddFreeWeight | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | EditLoadableAccessory | done | `features/gyms/MachineSheets.ios.tsx` |
| Profile | EditLoadableBar | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | AddLoadableBar | done | `features/gyms/WeightsScreen.ios.tsx` |
| Profile | EditPlateLoadedMachine | done | `features/gyms/MachineSheets.ios.tsx` |
| Profile | EditStackMachine | done | `features/gyms/StacksScreen.ios.tsx` |
| Profile | AddWeightStack | done | `features/gyms/StacksScreen.ios.tsx` |
| Profile | EditWeightRange | done | `features/gyms/StacksScreen.ios.tsx` |
| Profile | WorkoutSettings | done | `features/settings/WorkoutPages.ios.tsx` |
| Profile | RestTimerSettings | done | `features/settings/WorkoutPages.ios.tsx` |
| Profile | TimerDuration | done | `features/settings/WorkoutPages.ios.tsx` |
| Profile | SmartProgressionSettings | done | `features/settings/WorkoutPages.ios.tsx` |
| Profile | Tutorials | dropped | As in Flutter |
| AppView | App | partial | Sign-in and the profile gate (`features/auth/SessionProvider.tsx`) |
| Onboarding | Welcome | done | `features/auth/SignInScreen.ios.tsx`, as in Flutter |
| Onboarding | Auth | partial | `features/auth/SignInScreen.ios.tsx`: Apple and Google. Not tried against a real project |
| Onboarding | Subscription | done | `features/paywall/SubscribeScreen.ios.tsx`, on the rules in `premium.ts` |
| Onboarding | NamePhoto | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | Gender | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | DateOfBirth | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | Height | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | Weight | done | `features/onboarding/AccountStep.ios.tsx`, with `features/health/HealthFill.ios.tsx` |
| Onboarding | ExerciseFrequency | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | Activity | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | Expenditure | done | `features/onboarding/AccountStep.ios.tsx` |
| Onboarding | HealthDisclaimer | done | `features/onboarding/OnboardingSteps.ios.tsx` |
| Onboarding | OverarchingObjective | done | `features/goal/WeightGoalSheet.ios.tsx` |
| Onboarding | TargetWeight | done | `features/goal/WeightGoalSheet.ios.tsx` |
| Onboarding | WeightRate | done | `features/goal/WeightGoalSheet.ios.tsx` |
| Onboarding | GoalSummary | done | `features/goal/WeightGoalSheet.ios.tsx` |
| Onboarding | CustomisingDietProgram | done | `features/nutrition/DietPlanSheet.ios.tsx` |
| Onboarding | PreferredDiet | done | `features/nutrition/DietPlanSheet.ios.tsx` |
| Onboarding | CalorieFloor | dropped | It asked a question with one answer. The floor is on the plan, with its method |
| Onboarding | CalorieDistribution | done | `features/nutrition/DietPlanSheet.ios.tsx` |
| Onboarding | ProteinIntake | done | `features/nutrition/DietPlanSheet.ios.tsx` |
| Onboarding | DietPlan | done | `features/nutrition/DietPlanSheet.ios.tsx` |
| Onboarding | OnboardingCompleted | dropped | As in Flutter |
| Paywalls | Paywall | partial | `features/paywall/PaywallScreen.ios.tsx`, the paywall test's three: Compound's own, the App Store's (`StorePlansView.swift`) and RevenueCat's. Not tried against a real store |
| Social | Social | done | `features/social/SocialScreen.ios.tsx`, on the rules in `circle.ts` and `people.ts`. A `compound://join` link fills in the code |
| Social | WeeklyGoal | done | `features/account/WeeklyGoalSheet.ios.tsx` |
| Social | SocialProfile | done | `features/social/ProfileScreen.ios.tsx` for the user's own and `PersonScreen.ios.tsx` for anyone else's |
| Social | FollowersList | done | `features/social/PeopleScreen.ios.tsx`. Removing a follower is not tried against a real project |
| Social | WorkoutSessionRow | done | `features/social/FeedCard.ios.tsx` |
| Social | Comments | done | `features/social/CommentsScreen.ios.tsx`, on the rules in `thread.ts` |
| Sharing | ShareToFollower | done | `features/sharing/SendToFriends.ios.tsx` |
| Sharing | SharedItem | done | `features/sharing/SharedItemScreen.ios.tsx`, on the rules in `sharing.ts` |
| Challenges | ChallengeDetail | done | `features/challenges/ChallengeScreen.ios.tsx` |
| Challenges | CreateChallenge | done | `features/challenges/NewChallengeSheet.ios.tsx` |
| Coach | Coach | partial | `features/coach/CoachScreen.ios.tsx`, `CoachBlocks.ios.tsx` and `CoachChatsScreen.ios.tsx`, on the rules in `conversation.ts` and `blocks.ts`. Not tried against a real project |
| Notifications | Notifications | done | `features/notifications/NotificationsScreen.ios.tsx`, on the rules in `inbox.ts`, with `ActivityBanner.ios.tsx` over the tabs |
| Notifications | NotificationSettings | done | `features/notifications/NotificationsPage.ios.tsx` |
| DevSettings | DevSettings | dropped | A developer page, not in the shipped app. The sample build and its scenarios do its work |

## Platform features

| Feature | Status | React Native (`mobile/src/`) |
|---|---|---|
| Sign in: Apple, Google, anonymous, account linking | partial | `features/auth/firebaseAuth.ts`: Apple, Google and anonymous. Signing in from an anonymous account links it, as in Flutter, which links nothing else. Not tried against a real project |
| App Check | partial | `flavor.ts`: App Attest, with DeviceCheck where a device has none, in the app that ships, and the debug provider in development builds. App Attest is not tried on a device |
| Offline data and sync | partial | `data/`: live reads and `writeLocally`; not tried against a real project |
| Device-local preferences | partial | `data/deviceStore.ts`, on `expo-sqlite` |
| Per-exercise unit preferences | done | `features/workout/keptWorkout.ts`, under Flutter's key |
| Analytics events (Mixpanel, Firebase, Crashlytics) | partial | `data/analytics.ts` and `data/deviceAnalytics.ts`: every screen, what is done to a workout and each save, under the older names (`screenNames.ts`, `workout/trackerEvents.ts`). Not carried over on purpose: presses that only open a screen, which the screen's own event tells, and `_Start` and `_Disappear` events. A `_Fail` is an error in Crashlytics instead. Not tried against a real project |
| Push notifications and deep links | partial | `data/deviceNotifier.ts`, on `expo-notifications`; `data/firebasePushAddress.ts`, on `@react-native-firebase/messaging`; `features/notifications/links.ts`. No push has been received on a device |
| Local reminders | done | `features/notifications/reminders.ts`, set by `NotificationKeeper.ts` and `WorkoutKeeper.ts` |
| Purchases and paywall (RevenueCat) | partial | `data/purchases.ts`, on `react-native-purchases` 11: version 12 installs only through Swift Package Manager, which needs every other library off CocoaPods. Not tried against a real store |
| A/B tests (Remote Config) | partial | `data/abTests.ts`: the paywall test, chosen under Settings in a development build. Production's groups come from Remote Config (`data/remoteAbTests.ts`), not tried against the real project. Flutter's notifications test changes nothing, so it isn't here |
| App rating prompt | done | `features/review/`, on `expo-store-review` |
| HealthKit (iOS) and Health Connect (Android): steps, weight, workouts, meal import | partial | Apple Health: `data/appleHealth.ios.ts`, on `@kingstinct/react-native-healthkit`; the import rules are in `features/health/imports.ts`. Not tried on an iPhone. Health Connect comes with Android |
| Live Activity and Dynamic Island (iOS); ongoing notification (Android) | partial | `targets/widgets` is the SwiftUI app's extension, `features/workout/liveActivity.ts` what it shows and `useLiveActivity.ts` what its buttons do. Not tried on a device. Android's notification comes with Android |
| Home screen widgets | partial | `targets/widgets/HomeWidgets.swift` and `features/widgets/snapshot.ts`. Not tried on a device |
| Quick actions on the app's icon | partial | `modules/companion` and `quickActions` in `features/siri/siri.ts`. Not tried on a device |
| Siri and Shortcuts (App Intents) | partial | `targets/app/AppIntents.swift` and `features/siri/`. Not tried on a device |
| Strava upload and import | partial | `data/strava.ts`, with Strava's page in `expo-web-browser`; the queue is `features/strava/account.ts`. Not tried against Strava |
| AI: food photo, meal description, nutrition label, image generation | partial | Through `data/callables.ts`. No screen of the Flutter app generates an image, so nothing here does. Not tried against a real project |
| AI coach (streaming) | partial | `data/coach.ts`. Not tried against a real project |
| Image upload and progress photos | done | `data/images.ts` and `photos.ts` |
| Reporting and moderation | done | `features/social/ReportSheet.ios.tsx` and Block on a person's page |
| Haptics and sound effects | done | Success where something is saved, `tellFailure.ts` for what fails, `design/picked.ts` for choices drawn as buttons, and the chime at the end of a rest |
| Spanish localisation, 100% | done | `l10n/`; a test compares the two languages |
| iPad and wide layouts | partial | The system's sidebar, `ReadableWidth` round every screen, and Today's cards in two columns (`StageScreen`). Looked at upright on the simulator; not on its side, in Split View or on a device |
| Mac (Catalyst) | dropped | Dropped by the owner, 16 Oct 2026 |
| Methods & Sources (citations) | done | `science/`, and the ⓘ beside every figure |
