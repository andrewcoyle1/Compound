# Compound in React Native

The app. It replaced the Flutter one in `app/`, which is deprecated. The reading screens are in place, and it logs
workouts, meals, weights and measurements. What each screen still lacks is in
`docs/specs/react-native/parity.md`; the plan and the decisions are beside it. Without a Firebase
config it runs on a made-up account, and what you log there is not saved to a server.

It has the Flutter app's development id, `com.andrewcoyle.compound.dev`, so it installs **over** the Flutter
development app and takes over what that kept on the phone. The App Store app has another id and is not touched.

The App Store app is the same code with `APP_FLAVOR=production` (`app.config.ts`): `com.andrewcoyle.compound`, on the
production Firebase project. The release from `main` built it until 31 Dec 2026, when it changed to the SwiftUI app.

## Get it through TestFlight

`.github/workflows/mobile-testflight.yml` uploads `development` to TestFlight, for internal testers only. Start it on
GitHub: Actions, React Native TestFlight, Run workflow, `development`. Merges no longer start it: that is paused until
TestFlight installs the app again. Set it up once:

1. In App Store Connect, add an app (iOS) with the bundle id `com.andrewcoyle.compound.dev`. Its name must be free
   on the App Store, though it is never published.
2. In that app's TestFlight tab, make an internal group with automatic distribution and add yourself.
3. On the Mac that builds the Flutter app, run this with an App Store Connect API key that has the Admin role. The
   release's key works, if you still have its file: Apple lets you download it only once.

   ```bash
   scripts/mobile-testflight-setup.sh ~/Downloads/AuthKey_XXXXXXXXXX.p8 <Key ID> <Issuer ID>
   ```

   Without the Mac, make the `testflight` environment in the repository's settings on GitHub, let only the
   `development` branch use it, and add these secrets to it. Paste the text of each file as it is:

   | Secret | Value |
   |---|---|
   | `MOBILE_GOOGLE_SERVICE_INFO_DEV` | The text of `GoogleService-Info.plist`, from the Firebase console: `compound-development`, Project settings, the iOS app `com.andrewcoyle.compound.dev` |
   | `ASC_API_KEY_P8` | The text of the `.p8` file |
   | `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID` | From App Store Connect, Users and Access, Integrations |
   | `REVENUECAT_APPLE_API_KEY`, `STRAVA_CLIENT_ID`, `MIXPANEL_TOKEN` | Optional. See [What it connects to](#what-it-connects-to) |

Until then a run uploads nothing. The run's first job says what is missing or was pasted wrong. GitHub sometimes
has no Mac free and cancels the build: re-run it from the Actions tab.

## Build it from your Mac

You need a Mac with Xcode 27.1 or later and Node 22. Expo SDK 58 does not compile with Xcode 27.0.

```bash
cd mobile
npm ci
node ../scripts/mobile-config.mjs
npx expo run:ios --device --configuration Release
```

Choose your iPhone from the list. If signing fails, open `ios/Compound.xcworkspace`, look at Signing &
Capabilities for both `Compound` and `WorkoutSessionActivity`, and run the command again. Leave out
`--device --configuration Release` for a simulator with live reload.

`mobile-config.mjs` copies the Flutter app's development config, which is gitignored in both apps: its
`GoogleService-Info.plist`, and the RevenueCat, Strava and Mixpanel keys from `app/dart_defines.json`. Run it on the
machine you build the Flutter app on. After it adds a Firebase config to a project already generated, run
`npx expo prebuild --platform ios --clean`.

## What it connects to

With the config the development app signs in to **`compound-development`** and refuses to start on any other project. Without it, as in
CI, it starts signed in to a sample account and never starts Firebase.

- **App Check:** installed over the Flutter development app, it keeps that app's debug token. On a phone or simulator
  that never had it, the first launch prints a new token in the device log: register it under App Check in
  `compound-development`, and never in production.
- **Subscriptions:** without `REVENUECAT_APPLE_API_KEY` everyone counts as a subscriber.
- **Strava:** without `STRAVA_CLIENT_ID` it isn't offered.
- **Mixpanel:** without `MIXPANEL_TOKEN` events go to Firebase Analytics alone.
- **Pushes:** they need an iPhone, not a simulator. Reminders need neither.

## Replacing the Flutter app

The first launch takes over what the Flutter app left on the phone (`src/services/olderApp.ts`): the workout under way,
a finished one the server doesn't have yet, a meal not logged yet, each exercise's units, the workouts waiting for
Strava, and which cards were hidden. It drops the reminders the Flutter app had set, and sets its own. This happens once.
What was left is not deleted, so going back to Flutter shows it as it was, without what was done here offline.

Firebase keeps who is signed in and the changes not yet sent under the app's id, so those carry over too.

## Check a change

```bash
npm run typecheck
npm test
```

After changing what the app reads or writes, check it against `firestore.rules` too. It needs the Firebase CLI, Java
and `npm ci` in `functions/`, and runs from there:

```bash
firebase emulators:exec --only firestore --project demo-compound 'npm --prefix ../mobile run test:rules'
```

After changing a dependency, run `scripts/mobile-licences.mjs` (its header has the two commands), so the app lists its license.

After changing a string in `app/lib/l10n/arb/`, run `node scripts/mobile-strings.mjs` from the
repository root.

A pull request runs the type check and the tests on GitHub (`.github/workflows/mobile.yml`), and takes no Mac. Add the
label `on-a-mac` to run the app in a simulator and attach a `screenshots` artifact, in light and dark, of up to twelve
screens whose code changed. The run's summary names them and those left out. Add the label `all-screens` to photograph every state in `src/sample/scenario.ts`, on iPhone and
iPad. A new scenario also goes in the list in `scripts/screens.ts`.

The native half of the app is built once for a pull request, and again only when a file outside `src/` that could change
it did, or Xcode did (`scripts/native-key.ts`). Otherwise the last one built there is used, with the new JavaScript.

## Layout

A file ending in `.ios.tsx` is a SwiftUI view. Android gets its own `.android.tsx` with Material
controls, over the same hooks and rules; those are not written yet, so the app builds for iOS only.

```
src/app/        # routes only (Expo Router): the tabs and the workout
src/screens.tsx # the screens a tab can push (`navigation.ios.tsx` is the stack)
src/design/     # the SwiftUI app's tokens, symbols and shared components
src/data/       # the document store (Firestore, or memory for tests and the sample) and live reads
src/models/     # every Firestore document's codec, checked against contracts/firestore
src/l10n/       # the Flutter app's strings (generated) and this app's own
src/science/    # how each figure is worked out, with its sources
src/services/   # chooses Firebase or the sample
src/features/   # one folder per feature: pure rules, their tests, and the screens
src/sample/     # the made-up data and the launch scenarios
```

The maths is not here: it is in `maths/` at the repository root, imported as `@maths`.

`ios/` is generated by `npx expo prebuild` and never committed.
