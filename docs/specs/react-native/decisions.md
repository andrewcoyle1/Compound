# React Native: decisions

Judgement calls made while building [the plan](plan.md). "Owner" marks the owner's own.

| Date | Area | Decision | Why | Revisit when |
|---|---|---|---|---|
| 26 Dec 2026 | Platform (owner) | Rebuild the client in React Native, replacing Flutter | A better UI | — |
| 26 Dec 2026 | Look (owner) | Match the SwiftUI app at `swift-final` exactly. On iOS this drops the volt accent and Barlow Condensed of `design-language.md` | The owner prefers how it looks | — |
| 26 Dec 2026 | Expo version | SDK 58 | SDK 59 is npm's `next` tag, still in beta | SDK 59 is npm's `latest` |
| 26 Dec 2026 | Xcode | 27.1 or later; CI uses 27.2. `release.yml` still selects 27.0 for the Flutter build | `expo-dev-launcher` uses an API that the iOS 27.0 SDK lacks | The release switches to this app |
| 26 Dec 2026 | iOS UI | Screens are SwiftUI views through `@expo/ui`, not React Native views styled to look like them | The SwiftUI look comes from the system's own controls | A screen needs something `@expo/ui` cannot draw |
| 26 Dec 2026 | Navigation bars | Each screen's bar is a SwiftUI `NavigationStack` toolbar; Expo Router owns the tabs and full-screen covers | Large titles, glass buttons and the two-line workout title behave as in the SwiftUI app | Deep pushes inside a tab are built |
| 26 Dec 2026 | Android | The sample is iOS only. `@expo/ui/swift-ui` does not run on Android, so screens there need their own views over the same rules | The look being judged is iOS's; Android follows the switch | The Android look is chosen |
| 26 Dec 2026 | Bundle id | The sample is `com.andrewcoyle.compound.rn.dev` | It installs beside the Flutter and SwiftUI builds. The shipping id does not change | The app replaces the Flutter one |
| 26 Dec 2026 | Strings | `scripts/mobile-strings.mjs` copies the Flutter ARB files into `mobile/src/l10n/`; strings only this app has are in `own.{en,es}.json`. A small ICU formatter fills them in | One source until the switch. Hermes has no `Intl.PluralRules`, and the catalogs use few ICU features | Flutter is removed, and the catalogs move here |
| 26 Dec 2026 | Models | One table of fields per document (`mobile/src/models/`), which both decodes and encodes it. All 55 pass `contracts/firestore/` | One declaration cannot read a field and forget to write it | — |
| 26 Dec 2026 | Whole numbers | React Native Firebase stores a whole JavaScript number as an integer, where Swift and Dart store a double. Accepted | Firestore's Swift and Dart decoders read either as a double | A client is found that does not |
| 26 Dec 2026 | Firestore writes | `writeLocally` ports `firestore_writes.dart`: a save is done once Firestore has queued it, and a later refusal goes to the error reporter. The reporter is the console until crash reporting is ported | The project's offline rule | Crash reporting is ported |
| 26 Dec 2026 | Firebase config | A build without `mobile/firebase/GoogleService-Info.plist` runs on samples and never starts Firebase | CI and the look trial need no config, and none can leak | — |
| 26 Dec 2026 | Which project | The app stops at launch on any project but `compound-development` | Only debug App Check providers are wired up, and production is not to be touched | The production flavor is built, with App Attest and Play Integrity |
| 26 Dec 2026 | iOS libraries | Pods link as dynamic frameworks | Firebase's iOS libraries come through Swift Package Manager, which needs it | — |

## What the sample leaves out

- **Today:** the check-in, protein, weekly review and Get Started cards, the ⓘ buttons, the step
  goal menu, and what the rows other than Train open.
- **Active workout:** supersets, drop sets, set types, the other tracking modes, Auto targets,
  units, plates, notes, equipment, reordering, adding exercises, pausing, the notes sheet before
  finishing and the summary after it.
- **Everywhere:** iPad's two columns, and layouts for the accessibility text sizes.

These are gaps in the sample, not decisions to drop anything.
