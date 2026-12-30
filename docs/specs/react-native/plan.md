# Compound in React Native: plan

Agreed with the owner on 26 Dec 2026. The React Native app replaces the Flutter app on both
platforms. The backend, the Firestore contract and the product stay as they are. Flutter gets
fixes only until the switch.

**29 Dec 2026, later that day:** the owner chose to return to SwiftUI ([plan](../swiftui/plan.md)). This app gets fixes
only, and stays the reference for behavior.

**29 Dec 2026:** the release from `main` builds this app, and the owner has marked the Flutter app
deprecated. Its code stays as the reference. Android is still to come.

**The look is the SwiftUI app's** (tag `swift-final`), matched exactly: Apple's own controls, the
black and white accent, and rounded system numbers. Judgement calls are in
[decisions.md](decisions.md).

## Steps

1. **Foundations.**
   1. `mobile/`, the design tokens, and Today and the active workout on sample data. The owner
      judges the look on an iPhone. **No other screen copies it until they are happy with it.**
   2. Strings (English and Spanish carried over from the ARB files), the contract tests against
      `contracts/firestore/`, sign-in, App Check and the Firestore layer, on
      `compound-development`. None of this depends on the look, so it goes ahead alongside 1.1
      (owner, 26 Dec 2026).
2. **Read-only screens.** Today, history, nutrition and progress, checked against Flutter on the
   same account. Their figures come from the
   [one TypeScript copy of the maths](shared-maths.md) shared with `functions/`.
3. **First writes.** Workouts, food and weigh-ins, working offline. No collection is written until
   its model passes the contract tests.
4. **Everything else, then the switch.** The remaining features by a parity table built from
   `app/lib/`, the existing Swift Live Activity, widgets and App Intents behind an Expo module,
   Apple Health, TestFlight, and the App Store update under `com.andrewcoyle.compound`. Then
   Android.

## Stack

| Part | Choice |
|---|---|
| Framework | Expo SDK 58, React Native 0.88, development builds, strict TypeScript |
| iOS screens | SwiftUI through `@expo/ui`: real `List`, `Section`, toolbars, menus and glass |
| Navigation | Expo Router with native tabs; the bars inside a screen are SwiftUI's |
| Firebase | React Native Firebase, behind `DocumentStore` and `Auth` interfaces with in-memory versions |
| Maths | `maths/` at the repository root, shared with `functions/` |
| Tests | Jest for the rules; simulator screenshots on every pull request |
