# Compound

[![React Native](https://github.com/andrewcoyle1/Compound/actions/workflows/mobile.yml/badge.svg)](https://github.com/andrewcoyle1/Compound/actions/workflows/mobile.yml)
[![CI](https://github.com/andrewcoyle1/Compound/actions/workflows/ci.yml/badge.svg)](https://github.com/andrewcoyle1/Compound/actions/workflows/ci.yml)

A fitness app for training, nutrition and body composition, built with React Native for iOS (iPhone and
iPad), on a Firebase backend. Android comes next.

## Features

- **Workout tracking**: exercises, sets, reps and rest timers, with a Live Activity on the Dynamic
  Island and Lock Screen
- **Training plans**: mesocycles and macrocycles run as a queue, with smart progression
- **Nutrition logging**: meals and macros, recipes, adaptive calorie targets
- **AI**: food photo, description and label analysis, and an AI coach, via Cloud Functions
- **Health data**: Apple Health workouts, weight and steps
- **Body measurements**: weight trend, goals, circumference sites, progress photos
- **Social**: follows, a workout feed, comments and challenges
- **Strava**: finished workouts uploaded; tokens stay on the server
- **Firebase backend**: Firestore, Cloud Functions (Genkit + Vertex AI), App Check

## Repository

```
mobile/       # the app: React Native (Expo, strict TypeScript, SwiftUI views on iOS)
maths/        # the calculations in TypeScript, shared by the app and the functions
app/          # the Flutter app it replaced (deprecated)
contracts/    # data shared by the apps and the functions: Firestore contract, fixtures, catalogue
functions/    # Firebase Cloud Functions (Node 22, Genkit/Vertex AI)
hosting/      # Firebase Hosting
scripts/      # UI-contract and Spanish-strings checks, coach parity, screenshots
docs/         # specs, research, reviews, privacy
```

See [CLAUDE.md](CLAUDE.md) for the full reference and [mobile/README.md](mobile/README.md) for
running the app.

## Getting started

Requires a Mac with Xcode 27.1 or later, and Node 22.

```bash
git clone https://github.com/andrewcoyle1/Compound.git
cd Compound/mobile
npm ci
npx expo run:ios   # signed in to a sample account, no Firebase
```

Signing in to a real account needs a gitignored Firebase config; see
[mobile/README.md](mobile/README.md).

## Testing

- The app: `npm run typecheck` and `npm test` in `mobile/`.
- The calculations: `cd maths && npm ci && npm test`.
- Cloud Functions: `cd functions && npm ci && npm test`.
- Strings: `python3 scripts/arb-spanish.py --check`.

## CI and releases

- **CI** runs on pull requests: `mobile.yml` when the app changes, `ci.yml` for the Cloud Functions
  and the calculations, and `flutter.yml` for the deprecated Flutter app.
- **`main` is protected**: it only accepts a pull request whose checks passed on a branch up to
  date with it. Work happens on `development`, which is merged into `main` to release.
- **Release** (`release.yml`) runs on each merge to `main` and waits for the owner's approval. It
  deploys Cloud Functions to production, then uploads the app to TestFlight. Submitting to
  App Review stays manual.

## The older apps

The Flutter app in `app/` is deprecated since 29 Dec 2026. It gets fixes only, and its code stays as
the reference for what each screen does. [app/README.md](app/README.md) says how to run it.

The original SwiftUI app was removed from this branch on 20 Oct 2026. It is preserved at the
`swift-app-store` tag (the version on the App Store), the `swift-final` tag and the
`archive/swift` branch.

## License

Copyright (c) 2026 Andrew Coyle. All rights reserved.

This project is proprietary and confidential. Unauthorized copying, modification, distribution, or use of this project, via any medium, is strictly prohibited.

## Author

Andrew Coyle
