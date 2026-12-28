# React Native: decisions

Judgement calls made while building [the plan](plan.md). "Owner" marks the owner's own.

| Date | Area | Decision | Why | Revisit when |
|---|---|---|---|---|
| 26 Dec 2026 | Platform (owner) | Rebuild the client in React Native, replacing Flutter | A better UI | — |
| 26 Dec 2026 | Look (owner) | Match the SwiftUI app at `swift-final` exactly. On iOS this drops the volt accent and Barlow Condensed of `design-language.md` | The owner prefers how it looks | — |
| 26 Dec 2026 | Expo version | SDK 58 | SDK 59 is npm's `next` tag, still in beta | SDK 59 is npm's `latest` |
| 26 Dec 2026 | Xcode | 27.1 or later; CI and the release use 27.2 | `expo-dev-launcher` uses an API that the iOS 27.0 SDK lacks | — |
| 26 Dec 2026 | iOS UI | Screens are SwiftUI views through `@expo/ui`, not React Native views styled to look like them | The SwiftUI look comes from the system's own controls | A screen needs something `@expo/ui` cannot draw |
| 26 Dec 2026 | Navigation bars | Each screen's bar is a SwiftUI `NavigationStack` toolbar; Expo Router owns the tabs and full-screen covers | Large titles, glass buttons and the two-line workout title behave as in the SwiftUI app | — |
| 26 Dec 2026 | Android | Android uses Material 3 controls and Material symbols, never the SwiftUI look (Andrew). Each view is `X.ios.tsx` (SwiftUI) and `X.android.tsx` (Jetpack Compose, `@expo/ui/jetpack-compose`) over the same hooks, rules, strings and data. `src/platforms.test.ts` keeps each kit in its own files, and a screen with no Android view fails the Android build | Each platform should feel native, and a missing view must not fall back to iOS's. Android's views are written after the switch | — |
| 27 Dec 2026 | Bundle id (owner) | Development builds take the Flutter app's `com.andrewcoyle.compound.dev`, its `compound` scheme and a higher version, 1.2.0. The app that ships keeps `com.andrewcoyle.compound` | "Can we not just carry over the bundle id from the flutter app for a smooth replacement" | The production build is set up |
| 26 Dec 2026 | Strings | `scripts/mobile-strings.mjs` copies the Flutter ARB files into `mobile/src/l10n/`; strings only this app has are in `own.{en,es}.json`. A small ICU formatter fills them in | One source until the switch. Hermes has no `Intl.PluralRules`, and the catalogs use few ICU features | Flutter is removed, and the catalogs move here |
| 26 Dec 2026 | Models | One table of fields per document (`mobile/src/models/`), which both decodes and encodes it. All 55 pass `contracts/firestore/` | One declaration cannot read a field and forget to write it | — |
| 26 Dec 2026 | Whole numbers | React Native Firebase stores a whole JavaScript number as an integer, where Swift and Dart store a double. Accepted | Firestore's Swift and Dart decoders read either as a double | A client is found that does not |
| 26 Dec 2026 | Firestore writes | `writeLocally` ports `firestore_writes.dart`: a save is done once Firestore has queued it, and a later refusal goes to the error reporter. The reporter is the console until crash reporting is ported | The project's offline rule | Crash reporting is ported |
| 26 Dec 2026 | Firebase config | A build without `mobile/firebase/GoogleService-Info.plist` runs on samples and never starts Firebase | CI and the look trial need no config, and none can leak | — |
| 28 Dec 2026 | Which project | `mobile/src/flavor.ts`: the bundle id decides. `com.andrewcoyle.compound` runs only on `dialed-c3cb5`, with App Attest and DeviceCheck, Remote Config's tests and a RevenueCat key it can't start without. Every other id is a development build, only on `compound-development` | A build that mixes the two would write test data to production, or give everyone a subscription | Android's production build is set up |
| 26 Dec 2026 | iOS libraries | Pods link as dynamic frameworks | Firebase's iOS libraries come through Swift Package Manager, which needs it | — |
| 26 Dec 2026 | Maths (owner) | One TypeScript copy in `maths/`, shared with the functions through a generated `functions/coach-maths.js` ([shared-maths.md](shared-maths.md)) | A third separate port would be one more to keep in step | Flutter is removed, and the Dart copy with it |
| 26 Dec 2026 | Maths tooling | esbuild writes the functions' file, and the tests run the TypeScript directly in Node 22 | One small build dependency. Neither the app nor the functions ship it | — |
| 26 Dec 2026 | Training rules | `maths/` also holds what `training_rules` needs from the training models: sets, sides, load kinds and rounding to equipment | The rules cannot be checked against `progression-parity.json` without them | — |
| 26 Dec 2026 | Method notes | `mobile/src/science/` holds the 31 methods and 100 sources of `method_info.dart`. Tests check that each has its text in both languages. NICE's guideline is `nice2025`; Dart calls it `niddk2025`, which is another body | The project's rule that every figure cites its source | — |
| 26 Dec 2026 | Three references | Corrected here and in Flutter. The two Ribeiro warm-up papers showed "title to confirm" to users, and Ebben 2011 named a conference beside the journal version's DOI. The other DOIs match Crossref on title, year and volume | Users read these | — |
| 26 Dec 2026 | Expo UI patch | `mobile/patches/` adds SwiftUI's fixed spacer after each trailing toolbar item, applied by `patch-package` on install | Without it Today's three buttons share one glass capsule, where the SwiftUI app has three | `@expo/ui` offers `ToolbarSpacer` |
| 26 Dec 2026 | Live data | `mobile/src/data/live.ts` follows each document or query once for every screen that shows it, until sign-out. Screens read it with `useLive(sources.…)` | It replaces the Dart repositories' streams and the Blocs that joined them. Moving between tabs shows no wait | Listeners cost too much on a large account |
| 26 Dec 2026 | Device storage | `expo-sqlite`'s key-value store, under Flutter's key names | Replaces `shared_preferences`. It reads at once, so nothing dismissed flashes back. Expo maintains it | — |
| 26 Dec 2026 | Sample account | `mobile/src/sample/documents.ts` builds six months of one person's logs as Firestore documents | The sample build runs the same code as a real account, and tests can use it | — |
| 26 Dec 2026 | Repairs (owner) | Bugs and bad UX are repaired here as each screen is ported, and listed in [parity.md](parity.md) | "Spot bugs/ bad ux as you go and repair in the same pass" | — |
| 26 Dec 2026 | Pushed screens | Each tab has one SwiftUI `NavigationStack`, driven by `mobile/src/navigation.ios.tsx`. A screen is pushed as `push({ screen: 'workoutDetail', sessionId })` | The system's own Back button, swipe and title animation. Expo Router would put a second bar over SwiftUI's | A link must open a pushed screen |
| 26 Dec 2026 | Expo UI build | `ExpoUI` is compiled from source on iOS (`expo.autolinking` in `mobile/package.json`) | Expo installs a prebuilt binary by default, which silently ignores our patch in `mobile/patches/` | The patch is no longer needed |
| 26 Dec 2026 | Charts | The charts are QuickCharts 0.7.0, the owner's Swift package that the SwiftUI app used, through a local Expo module in `mobile/modules/charts/` | The same charts, not a copy. Some of its header words are in English only | QuickCharts takes its words from the app |
| 26 Dec 2026 | Lowest iOS | iOS 18, which is newer than the Flutter app needs | QuickCharts needs it. The SwiftUI app needed iOS 26 | Users on older versions matter more than the charts |
| 26 Dec 2026 | Own SwiftUI views | `mobile/modules/views/` holds the few views Expo UI has none for: the calendar strip, a bar pinned under the title, wrapping rows, card grids, rings and the week's target grid | They are ported from `swift-final` | `@expo/ui` offers one |
| 26 Dec 2026 | Settings | `mobile/src/features/settings/documents.ts` holds the defaults. A change writes one field, or the whole document when there is none | A document missing a required field can't be read by the older apps | — |
| 26 Dec 2026 | Meal logger | A full-screen cover (`/meal`) with the food picker as a sheet over it. The meal's time is a row, not a sheet of its own. The plate is kept on the device as JSON under Flutter's key, `draft_meal_log_<uid>`, until it is logged | One tap fewer to change the time. A plate Flutter left is not carried over: the two apps' storage differs | — |
| 26 Dec 2026 | First writes | Weights, measurements, meals and settings are written through models that pass `contracts/firestore/`. A deleted meal is a deleted document, as in Flutter | The project's rule on writes | — |
| 26 Dec 2026 | Creating foods and recipes | Each is a sheet over the screen that opened it (`CreateFoodSheet`, `CreateRecipeSheet`), not a route, so the meal logger's own sheet can open one. `SheetLock` in `modules/views/` stops a swipe from closing a form with something in it. The barcode is typed until the scanner is ported | Photos wait for Firebase Storage and an image picker | — |
| 26 Dec 2026 | Deleting a reading | `DocumentStore.update` removes the one field and never makes a document, so an entry deleted on another device isn't brought back empty | As Flutter's `clearMeasurementFields` | — |
| 26 Dec 2026 | Workout under way | `mobile/src/features/workout/model.ts` is one pure reducer over the session. The workout is kept on the device after each change, and a finished one until the server confirms it. A refused one is offered again when no other is under way. `expo-keep-awake` replaces `wakelock_plus` | A workout must survive a restart and a day offline | — |
| 26 Dec 2026 | Workout editor | One sheet with its own stack (`mobile/src/features/workoutEditor/`), where the SwiftUI app put sheets over sheets. Each change is made at once in the workout being edited, and only its Save writes. `ExercisesStep` and `ExerciseSteps` are shared with a mesocycle's days | One Save, and one thing to discard | — |
| 26 Dec 2026 | Editing a finished workout | A sheet over the workout (`mobile/src/features/history/EditWorkout.ios.tsx`), where the SwiftUI app edited in place. It runs the tracker's reducer on a copy, and saves only the exercises, notes and times | The app's tab bar would cover the keypad, and `@expo/ui` can't hide the Back button. The other editors are sheets too | — |
| 26 Dec 2026 | Editing a gym | There is no Save: the screens share one copy of the gym (`mobile/src/features/gyms/gymEdits.ts`), saved a second after the last change. A new gym is written with its first change. While it is being edited, a change to the same gym on another device waits, and the last save wins | It is a page of switches, as in both older apps, and each should stick | — |
| 27 Dec 2026 | Design | Secondary buttons are gray with the text color (`QuietButton`), and black is kept for the one main action. Section headers on the tabs are large, figures are rounded and bold, and the ⓘ is small and gray | With a black accent, iOS draws a bordered button and a tinted fill in gray on gray, which read as disabled. Still the system's own controls and colors | The accent changes |
| 27 Dec 2026 | Design | The sign-in screen shows the app's icon, green as it is on the Home Screen | It is the app's identity, not its accent, and the screen was otherwise bare | The icon changes |

What is not built yet is in [parity.md](parity.md).
| 27 Dec 2026 | Purchases library | `react-native-purchases` 11, not 12 | Version 12 installs only through Swift Package Manager, which needs every other library off CocoaPods | The rest of the libraries have left CocoaPods |
| 27 Dec 2026 | Outside the app | The Live Activity and widgets are the SwiftUI app's own extension, added by `@bacons/apple-targets`. `mobile/modules/companion/` carries what they, Siri and the icon's quick actions ask to JavaScript | The native code stays native, and one path answers all of them | — |
| 27 Dec 2026 | Analytics | Events keep the older apps' names, and go to Firebase and Mixpanel. No advertising id is read | The figures carry on across the switch, and Apple's tracking prompt isn't needed | — |
| 28 Dec 2026 | A/B tests | All three paywalls are built. Everyone gets Compound's own until another is chosen under Settings, in development builds only. Flutter drew one at random there | Production's groups come from Remote Config (`remoteAbTests.ts`). A random paywall on a test phone confuses more than it tells | — |
| 28 Dec 2026 | App Store's paywall | StoreKit's own `SubscriptionStoreView`, as in the SwiftUI app. StoreKit sells the plan, and the app then has RevenueCat sync it. Restoring goes through RevenueCat | Flutter could only draw something like it | — |
| 28 Dec 2026 | Deleting an account made with Apple | Apple's sign-in is revoked before the account is deleted. If that fails it is reported, and the account still goes | App Review asks for it. It needs the Apple provider's key in the Firebase console | — |
| 27 Dec 2026 | iPad | The system's sidebar, content no wider than 700 points, and Today in two columns | What the SwiftUI app does | — |
| 27 Dec 2026 | Screens left out | RecipeStart, FoodPackaging and DevSettings. The reasons are in [parity.md](parity.md) | The first repeats what its page shows, nothing opens the second, and the sample build does the third's work | The owner misses one |
| 27 Dec 2026 | Replacing Flutter | The first launch takes over what the Flutter app kept on the phone (`mobile/src/services/olderApp.ts`), and leaves the originals. Firebase's own storage needs nothing, as the app id, the project and the default app are the same | A workout under way and a meal half logged are only on the phone | The switch: the SwiftUI app on the App Store keeps some of these in other forms, which are not read |
| 27 Dec 2026 | Test builds (owner) | Each merge into `development` that changes the app uploads it to TestFlight as `com.andrewcoyle.compound.dev` (`.github/workflows/mobile-testflight.yml`). Its `testflight` environment asks for no approval, and the builds are for internal testers only | "Can I not get the app via CD?" It is kept apart from `release.yml` and production | The production build is set up |
| 28 Dec 2026 | Release (owner) | `release.yml` uploads this app as `com.andrewcoyle.compound` in place of the Flutter one, after the functions as before and with both approvals. It reads the secrets the Flutter release did. The production app is the same code with `APP_FLAVOR=production`, and its config fails the build rather than ship samples or the wrong project | "I want to get the main release onto the react native build" | Android ships |
| 28 Dec 2026 | Design system | [design-system.md](design-system.md) holds the rules, and the code keeps the values. Small colored words, raw sizes and parts kept in feature folders are listed there, not changed | One place to look before building a screen. Fixing the strays touches many screens, so it is a change of its own | Android's first screens, which need their own rules |

## Libraries

What each replaces from the Flutter app. None is a paid service it didn't already use.

| Library | Replaces |
|---|---|
| `@react-native-firebase/*` | The FlutterFire packages of the same names |
| `react-native-purchases`, `react-native-purchases-ui` | `purchases_flutter`, `purchases_ui_flutter` |
| `mixpanel-react-native` | `mixpanel_flutter` |
| `@react-native-google-signin/google-signin`, `expo-apple-authentication` | `google_sign_in`, and Firebase's own Sign in with Apple |
| `@kingstinct/react-native-healthkit`, with `react-native-nitro-modules` | `health`, on iOS |
| `expo-notifications` | `flutter_local_notifications` |
| `expo-store-review` | `in_app_review` |
| `expo-web-browser` | `flutter_web_auth_2` |
| `expo-image-picker`, `expo-image-manipulator` | `image_picker`, `flutter_image_compress` |
| `expo-file-system`, `fflate`, `@xmldom/xmldom` | `file_selector`, `archive`, `xml` |
| `expo-network` | `connectivity_plus` |
| `expo-sqlite` | `shared_preferences` |
| `@bacons/apple-targets`, `mobile/modules/companion/` | The hand-made extension target, `home_widget`, `quick_actions` and the Live Activity's channel |
| The system's scanner and text reader, in `mobile/modules/views/` | `mobile_scanner` and the label reader |
