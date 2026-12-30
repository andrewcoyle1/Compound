Put the development project's `GoogleService-Info.plist` here, for the iOS app
`com.andrewcoyle.compound.dev` in `compound-development`. It is gitignored: the repo is public.
Run `npx expo prebuild --platform ios --clean` after adding it. Without it the app runs on sample
data and never starts Firebase.
`node scripts/mobile-config.mjs` copies the Flutter app's, which is for the same app.

The production app's is `GoogleService-Info-production.plist`, which only the release writes.
