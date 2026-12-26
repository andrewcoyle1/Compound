# React Native: decisions

Judgement calls made while building [the plan](plan.md). "Owner" marks the owner's own.

| Date | Area | Decision | Why | Revisit when |
|---|---|---|---|---|
| 26 Dec 2026 | Platform (owner) | Rebuild the client in React Native, replacing Flutter | A better UI | — |
| 26 Dec 2026 | Look (owner) | Match the SwiftUI app at `swift-final` exactly. On iOS this drops the volt accent and Barlow Condensed of `design-language.md` | The owner prefers how it looks | — |
| 26 Dec 2026 | Expo version | SDK 58 | SDK 59 is npm's `next` tag, still in beta | SDK 59 is npm's `latest` |
| 26 Dec 2026 | iOS UI | Screens are SwiftUI views through `@expo/ui`, not React Native views styled to look like them | The SwiftUI look comes from the system's own controls | A screen needs something `@expo/ui` cannot draw |
| 26 Dec 2026 | Navigation bars | Each screen's bar is a SwiftUI `NavigationStack` toolbar; Expo Router owns the tabs and full-screen covers | Large titles, glass buttons and the two-line workout title behave as in the SwiftUI app | Deep pushes inside a tab are built |
| 26 Dec 2026 | Android | The sample is iOS only. `@expo/ui/swift-ui` does not run on Android, so screens there need their own views over the same rules | The look being judged is iOS's; Android follows the switch | The Android look is chosen |
| 26 Dec 2026 | Bundle id | The sample is `com.andrewcoyle.compound.rn.dev` | It installs beside the Flutter and SwiftUI builds. The shipping id does not change | The Firebase development app is wired up |
| 26 Dec 2026 | Strings | The sample's text is in the code, in English | The catalog comes with step 1.2, after the look is agreed | Step 1.2 |

## What the sample leaves out

- **Today:** the check-in, protein, weekly review and Get Started cards, the ⓘ buttons, the step
  goal menu, and what the rows other than Train open.
- **Active workout:** supersets, drop sets, set types, the other tracking modes, Auto targets,
  units, plates, notes, equipment, reordering, adding exercises, pausing, the notes sheet before
  finishing and the summary after it.
- **Everywhere:** iPad's two columns, and layouts for the accessibility text sizes.

These are gaps in the sample, not decisions to drop anything.
