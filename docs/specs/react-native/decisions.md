# React Native: decisions

Judgement calls made while building [the plan](plan.md). "Owner" marks the owner's own.

| Date | Area | Decision | Why | Revisit when |
|---|---|---|---|---|
| 26 Dec 2026 | Platform (owner) | Rebuild the client in React Native, replacing Flutter | A better UI | — |
| 26 Dec 2026 | Look (owner) | Match the SwiftUI app at `swift-final` exactly. On iOS this drops the volt accent and Barlow Condensed of `design-language.md` | The owner prefers how it looks | — |
| 26 Dec 2026 | Expo version | SDK 58 | SDK 59 is npm's `next` tag, still in beta | SDK 59 is npm's `latest` |
| 26 Dec 2026 | Xcode | 27.1 or later; CI uses 27.2. `release.yml` still selects 27.0 for the Flutter build | `expo-dev-launcher` uses an API that the iOS 27.0 SDK lacks | The release switches to this app |
| 26 Dec 2026 | iOS UI | Screens are SwiftUI views through `@expo/ui`, not React Native views styled to look like them | The SwiftUI look comes from the system's own controls | A screen needs something `@expo/ui` cannot draw |
| 26 Dec 2026 | Navigation bars | Each screen's bar is a SwiftUI `NavigationStack` toolbar; Expo Router owns the tabs and full-screen covers | Large titles, glass buttons and the two-line workout title behave as in the SwiftUI app | — |
| 26 Dec 2026 | Android | Android uses Material 3 controls and Material symbols, never the SwiftUI look (Andrew). Each view is `X.ios.tsx` (SwiftUI) and `X.android.tsx` (Jetpack Compose, `@expo/ui/jetpack-compose`) over the same hooks, rules, strings and data. `src/platforms.test.ts` keeps each kit in its own files, and a screen with no Android view fails the Android build | Each platform should feel native, and a missing view must not fall back to iOS's. Android's views are written after the switch | — |
| 26 Dec 2026 | Bundle id | The sample is `com.andrewcoyle.compound.rn.dev` | It installs beside the Flutter and SwiftUI builds. The shipping id does not change | The app replaces the Flutter one |
| 26 Dec 2026 | Strings | `scripts/mobile-strings.mjs` copies the Flutter ARB files into `mobile/src/l10n/`; strings only this app has are in `own.{en,es}.json`. A small ICU formatter fills them in | One source until the switch. Hermes has no `Intl.PluralRules`, and the catalogs use few ICU features | Flutter is removed, and the catalogs move here |
| 26 Dec 2026 | Models | One table of fields per document (`mobile/src/models/`), which both decodes and encodes it. All 55 pass `contracts/firestore/` | One declaration cannot read a field and forget to write it | — |
| 26 Dec 2026 | Whole numbers | React Native Firebase stores a whole JavaScript number as an integer, where Swift and Dart store a double. Accepted | Firestore's Swift and Dart decoders read either as a double | A client is found that does not |
| 26 Dec 2026 | Firestore writes | `writeLocally` ports `firestore_writes.dart`: a save is done once Firestore has queued it, and a later refusal goes to the error reporter. The reporter is the console until crash reporting is ported | The project's offline rule | Crash reporting is ported |
| 26 Dec 2026 | Firebase config | A build without `mobile/firebase/GoogleService-Info.plist` runs on samples and never starts Firebase | CI and the look trial need no config, and none can leak | — |
| 26 Dec 2026 | Which project | The app stops at launch on any project but `compound-development` | Only debug App Check providers are wired up, and production is not to be touched | The production flavor is built, with App Attest and Play Integrity |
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
| 26 Dec 2026 | Pushed screens | Each tab has one SwiftUI `NavigationStack`, driven by `mobile/src/navigation.tsx`. A screen is pushed as `push({ screen: 'workoutDetail', sessionId })` | The system's own Back button, swipe and title animation. Expo Router would put a second bar over SwiftUI's | A link must open a pushed screen |
| 26 Dec 2026 | Expo UI build | `ExpoUI` is compiled from source on iOS (`expo.autolinking` in `mobile/package.json`) | Expo installs a prebuilt binary by default, which silently ignores our patch in `mobile/patches/` | The patch is no longer needed |
| 26 Dec 2026 | Charts | The charts are QuickCharts 0.7.0, the owner's Swift package that the SwiftUI app used, through a local Expo module in `mobile/modules/charts/` | The same charts, not a copy. Some of its header words are in English only | QuickCharts takes its words from the app |
| 26 Dec 2026 | Lowest iOS | iOS 18, which is newer than the Flutter app needs | QuickCharts needs it. The SwiftUI app needed iOS 26 | Users on older versions matter more than the charts |
| 26 Dec 2026 | Own SwiftUI views | `mobile/modules/views/` holds the few views Expo UI has none for: the calendar strip, a bar pinned under the title, wrapping rows, card grids, rings and the week's target grid | They are ported from `swift-final` | `@expo/ui` offers one |
| 26 Dec 2026 | Settings | `mobile/src/features/settings/documents.ts` holds the defaults. A change writes one field, or the whole document when there is none | A document missing a required field can't be read by the older apps | — |

What is not built yet is in [parity.md](parity.md). iPad's two columns and layouts for the
accessibility text sizes are missing everywhere.
