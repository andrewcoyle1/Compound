Put the development project's `GoogleService-Info.plist` here, for the iOS app
`com.andrewcoyle.compound.rn.dev` in `compound-development`. It is gitignored: the repo is public.
Run `npx expo prebuild --platform ios --clean` after adding it. Without it the app runs on sample
data and never starts Firebase.
