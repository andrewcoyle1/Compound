# Compound in SwiftUI: plan and decisions

The owner decided on 29 Dec 2026 to return to SwiftUI. The app starts from the saved SwiftUI code, is brought up to
date, and gets the new designs. The backend, the Firestore contract and the product stay as they are. The React Native
app gets fixes only, and stays on the owner's phone until this one replaces it.

## Order

1. **Repository.** Restore the app, build and test it on the owner's Mac mini, and lint it on Linux.
2. **Data safety and figures.** Faults that lose data or show a wrong number.
3. **What the saved app lacks**, against the React Native app and the faults listed in
   `docs/specs/react-native/parity.md`.
4. **The new design's shared parts:** colors, cards, rulers and motion. This can run beside 2 and 3.
5. **The new screens:** Today, Nutrition and meal logging, the active workout, then the rest. A screen is done when it
   matches its artboard and the React Native app's behavior, passes its tests and works offline.
6. **The release.** `release.yml` ships this app instead of the React Native one, from the next merge into `main`.

Loading services by where the user is (signed out, onboarding, signed in) comes after the catch-up, as its own piece
of work, and is measured first.

## Decisions

"Owner" marks the owner's own.

| Date | Area | Decision | Why |
|---|---|---|---|
| 29 Dec 2026 | Platform (owner) | Return to SwiftUI for iPhone and iPad | The owner knows SwiftUI best, and the saved app is a full codebase |
| 30 Dec 2026 | Maths (owner) | Swift keeps its own copy, tested against `contracts/fixtures/`. `maths/` stays the reference, and a change starts there | Running the TypeScript inside the app adds complexity for little gain |
| 30 Dec 2026 | Models (owner) | Keep `CodingKeys` for snake_case field names | The documents already stored use them |
| 30 Dec 2026 | Builds (owner) | The Mac mini builds and tests. GitHub's Macs run only for a label or a release. No self-hosted runner | Waiting for GitHub's Macs cost hours, and a public repository must not run strangers' code on the owner's Mac |
| 30 Dec 2026 | Parallel work (owner) | Two or three pieces at once | Strings, `CoreInteractor.swift` and `Dependencies.swift` are where branches collide |
| 30 Dec 2026 | Codebase map (owner) | `docs/codebase-map.md` is written on demand and gitignored | Almost every branch changed it, so almost every merge conflicted |
| 30 Dec 2026 | Starting commit | `30692e1d`, not tag `swift-final` | The same app code, plus the Firestore contract and parity tests |
| 30 Dec 2026 | Test fixtures | The Swift tests read `contracts/fixtures/`. The app's own copies were identical and were not restored | One copy cannot drift from itself |
| 30 Dec 2026 | Two missing fields | `coach_enabled` (private settings) and `day` (coach chat) added to the Swift models, both optional | The other apps and the functions write them, and the contract tests check them |
| 30 Dec 2026 | Not restored | `AppIcons/`, `Dialed.icon`, the committed screenshots and the scripts that served them | 90 MB that the project does not build. They stay in tag `swift-final` |
| 30 Dec 2026 | Today | One stage instead of cards. Its workout stage replaces `TodaysWorkoutCard`, and the checklist and getting-started cards are gone: their items are circles on the ribbon | The owner's approved design, and the rules are the React Native app's `moments.ts` |
| 30 Dec 2026 | Today's check-in | Offered only when the diet plan is older than the week, as in the React Native app | A plan made this week has nothing to look back on |
| 30 Dec 2026 | Week story (owner) | It replaces the weekly check-in and the weekly review: the check-in's questions are asked inside it. Average RPE is no longer shown, and past weeks are a grid in Progress | The owner agreed to one story in place of two screens about the same week |
| 30 Dec 2026 | After ten days off | Today says "Good to See You" and offers the first set of each exercise, or the whole workout. The planned weights stay. "Not Today" ends the greeting for the day | The approved board. Ten days is a choice: someone who trains once a week is never greeted this way |
| 30 Dec 2026 | Log first, then sign up | The two boards for the first day (log before an account, one question after the first set) are not built with Today | They change sign-in and onboarding, whose boards are not settled |
| 30 Dec 2026 | Nutrition tab | The hours are gone: each meal is a plate named by its time, with last week's meal or all of yesterday offered in a dashed one. What is left and the macros sit in the foot card, with the scanner and the camera beside Log. The tab's search is gone: Your Foods and Your Recipes each have one | The owner's approved design (E, The Plates), and the rules are the React Native app's `mealDay.ts` |
| 30 Dec 2026 | Food log switches | Nine that only shaped the hours or the old rings are gone from Settings. Their fields stay in `FoodLogSettings`, read and written as before | A switch that does nothing misleads. The stored shape is frozen |
| 30 Dec 2026 | A meal's foods | Correcting an amount and deleting a food moved from the timeline's rows to the meal's own screen, which keeps its old look for now | A plate has no rows to swipe, and that screen's boards are not settled |
| 30 Dec 2026 | Meal logger | One screen in place of a plate and a picker with six tabs: usual meals and foods to tap, one field to search or describe, and amounts changed in the foot card. The rules are the React Native app's `tray.ts`. The picker keeps Barcode, Library and Quick Add | The owner's approved design (The Tray) |
| 30 Dec 2026 | Meal logger's controls | The time, More and Close are in Apple's toolbar, not a drawn header, and photos use Apple's camera | Native controls, and one less thing to keep working |
| 30 Dec 2026 | Orange (owner) | Solid orange with black words is only a screen's one main button. Soft orange is done, black is now or picked, gray is the rest, and warnings are a black triangle on yellow | The owner's choice, "Orange leads" |
| 30 Dec 2026 | Orange in code | The orange is its own token, `Color.action`. `AccentColor` stays the label color | The accent is the app's tint: made orange, it would color every tab, toolbar symbol, text button and alert |
| 30 Dec 2026 | Starter project's rules | Its rules, skills and agents are adapted in `.claude/`. Left out: its bans on plain `Button` and `Spacer`, every model field optional, committing only when told, and the script that copies package rules at each start | Compound uses native controls, its models are frozen, and pull requests open without asking |
| 30 Dec 2026 | Xcode tools | `.mcp.json` pins XcodeBuildMCP at 2.7.0 and turns its error reports off. Each person approves the servers themselves | `@latest` would run whatever is published next on the owner's Mac |
| 30 Dec 2026 | App icon (owner) | A black weight plate with an orange middle and a bite out of its right side, so both read as a C. White ground, dark gray in dark | It says training and food at once, and its black and orange are the app's own |
| 30 Dec 2026 | Development icon | The same mark on orange, for the Development and Mock schemes | It can sit beside the released app on one phone and not be mistaken for it |
| 30 Dec 2026 | Paywall (owner) | Off for now, by one switch: `PremiumAccess.isPaywallOn`. Turn it on before an App Store release | The app is not on the App Store yet. `coachChat` still asks RevenueCat for a subscription in production |
| 30 Dec 2026 | Coach | One chat a day, with drawings, Stop, Retry, Regenerate and an off switch, by the React Native app's rules (`CoachConversation`, `CoachDrawing`). "New Chat" is gone, and an earlier day's chat is only for reading | The server keeps one chat a day and refuses an old day |
| 30 Dec 2026 | Coach without a subscription | While `PremiumAccess.isPaywallOn` is off, a premium refusal shows "The coach isn't available on this account yet." under the question, with no Retry and no paywall | Production refuses the account until it has a subscription, and the app has none to sell |
| 30 Dec 2026 | Coach's buttons | Log Meal and Start Workout open over the coach's sheet. The React Native app closes the sheet first | Closing the meal or the workout returns to the answer |
| 30 Dec 2026 | Leaving the coach | An answer under way goes on after the sheet closes, and only Stop ends it | The server saves the finished answer, and saves nothing of a stopped one |
| 30 Dec 2026 | Strava (owner) | Post only. The app asks Strava for `activity:write` alone, and imported runs and rides are gone from Past Workouts, the week's story and the profile. `strava_activities` is not read, and nothing stored was deleted | "The strava api should only be for posting info, not downloading" |
| 30 Dec 2026 | Foods and recipes | Your Foods, Your Recipes, a new food, a new recipe and the scanner are redrawn. Left out until their data exists: "added it twice", finding a food later, weighing one serving once, and cups for a solid without its own cup | The approved boards. Each of the four needs a new stored field or a new source |
| 30 Dec 2026 | Quick add | Your own usual sizes first (Snack, Light, Usual, Big, from the last 90 days), no name needed, and macros never change calories that were typed | The owner's approved design (E, Roughly). The percentiles are Compound's choice and the method note says so |
| 30 Dec 2026 | Food units | Each food remembers its own unit. The favorite measurements screen is gone and its field, `favourite_measurements`, stays | It was saved and read nowhere. The stored shape is frozen |
| 30 Dec 2026 | Coach out of messages | A question asked with none left is kept on the phone, for the account, and only the person sends it. The board's "It didn't use a question" is left out | The server counts a question before the model answers, so the line would be false |
| 30 Dec 2026 | Urgent words to the coach | A question that names chest pain, fainting, self-harm and the like is held, not sent, and the main button calls 112. It is never reported to analytics | The coach can't judge it. A phone sends 112 to the local emergency service in most countries |
| 30 Dec 2026 | Notifications | New ones stay new until they are opened or marked as read. Opening the list no longer reads them all | The approved board has a Mark as Read button, which would have nothing to do |
| 30 Dec 2026 | Library in the meal logger | Foods, Recipes and Favorites as the plates of Your Foods and Your Recipes, with the search above Log. The + puts a food on the meal and turns into a check that takes it off again, as the logger's own tiles do | No board shows this screen, so it reuses approved parts. Claude's choice, for the owner to judge. A meal holds each food once, so a second + could add nothing |
| 30 Dec 2026 | Start on the wide widget | A link, `compound://workout/start`, that begins today's workout as Today's card does. A workout under way is opened, never replaced, and with nothing to begin Today shows | The app has to come forward to log sets, and the start needs the plan and the past sessions, which only the app has |
| 30 Dec 2026 | Lock Screen and island | White on black in both appearances, with a mark for each set. The island's expanded content starts below the camera, not beside it as drawn | The camera covers the middle of that row |
| 31 Dec 2026 | Speed | What a screen works out from all the logs is kept in memory until a log it read changes (`Remembered`), and never stored | Everything You Track took 3.5 s to draw on two years of logs, and Energy Balance 13 s. See [performance.md](performance.md) |
| 31 Dec 2026 | Release config | Made from the two secrets the release already uses and `Keys.swift.example`, not from the older `KEYS_SWIFT` secret | Those two uploaded a build on 28 Dec. A copy of the whole file goes stale whenever a constant is added |
| 31 Dec 2026 | Firestore indexes | The release deploys them with the rules, and never deletes one | They were left to a hand deploy, and the friends' feed fails without its index |
| 31 Dec 2026 | Version | 1.3.0 | TestFlight's newest build is React Native's 1.2.0, and a lower version isn't offered as an update |
| 31 Dec 2026 | Google client id | The project's `GID_CLIENT_ID` is now the client of the app's current bundle id, in each configuration | It still named the clients from before the app was renamed, so Google sign-in would prove itself as another app |
| 31 Dec 2026 | Scanned product with no calories | It isn't saved. The scanner asks for its label or its figures, with its name and brand filled in, and "Use Without Calories" keeps it as it is | Open Food Facts lists some products by name alone. Saved on the scan, they logged as nothing, and every later scan found the empty copy. Search has left them out since 4 Oct |
| 31 Dec 2026 | A new food's amount (owner) | "These figures are for" is above the figures, not in the foot, and the keypad says it too ("Fat in 100 g") | The owner couldn't find it: it was below the figures, and the keypad covered it while they were typed. What is stored is still per 100 g or 100 ml |
| 31 Dec 2026 | Food pictures (owner) | Foods, recipes and meals are shown with the app's own drawings, never a photo. A new food's drawing can be picked, and is stored by name in a new optional field, `picture`, which wins over the one its name would get. New Food and New Recipe no longer take a photo. Photographing a meal or a label to log it stays | A poor photo makes the app look unfinished, and "I dont want to be storing extra user photographs on the server where we could just have an icon name". The app uploads no food or recipe photo, and a photo sent to the AI is not saved |
| 31 Dec 2026 | Food photos already stored | Nothing is deleted, and `image_url` is read and written as before but not shown, Open Food Facts' product photos included | The shape is frozen, and the other apps still show it. A field of its own for the drawing, because they would load its name as a web address |
| 31 Dec 2026 | A drawing for every food (owner) | 172 food drawings, up from 22, in the same style. A name is matched in English and Spanish by its phrases and words (`FoodPicture+Words.swift`), and gets an empty plate when nothing fits. Packaged foods get a plain tub, can, jar, bottle, box, pouch or packet, with no brand. The picker sorts them into nine groups | No food should be blank beside ones that have art. The names are stored in `picture`, so none is ever renamed or removed |
| 31 Dec 2026 | Finished dishes (owner) | 28 drawings of dishes, such as bolognese and risotto, so 200 in all. `FoodPicture.isDish` says which drawings show something made. "Chicken rice bowl" is no dish: only a plain "rice bowl" gets the bowl | A finished dish says more about a recipe than its foods do, but a plate of separate foods says more than a general bowl |
| 31 Dec 2026 | A photographed label's figures (owner) | `nutritionLabelAnalyze` always answers per 100 g or 100 ml. The model copies the figures and says what they are for, and `labelPer100` in `functions/lib.js` does the sum. For a serving of no printed size the figures come back empty | The apps store them as per 100, but the server never asked for that, so a label with only a serving column saved wrong figures. The answer's fields are the same, so older builds keep working |
| 31 Dec 2026 | A food saved without calories (owner) | Its plate in Your Foods says "Add Calories" in place of "?", and opens its figures instead of its amount. It has no + until they are in. Meals already logged with it are unchanged | New Food let one be saved by name alone until 28 Sep, and it could only be put right from a meal it was in |
