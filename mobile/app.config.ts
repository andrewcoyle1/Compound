import { existsSync, readFileSync } from 'node:fs';

import type { ExpoConfig } from 'expo/config';

/**
 * `production` is the App Store app, on the production Firebase project, and only `.github/workflows/release.yml`
 * builds it. The rest is the development app, which takes the Flutter app's development id: it installs over that
 * and finds who is signed in, what isn't sent yet and the workout under way (src/services/olderApp.ts).
 *
 * It is set in `.env.local`, because Expo reads this file again inside the Xcode build, with only that file's values.
 */
const flavors = {
  development: { id: 'com.andrewcoyle.compound.dev', projectId: 'compound-development', displayName: '[DEV] Compound', icon: './assets/AppIcon-dev.icon', googleServicesFile: './firebase/GoogleService-Info.plist' },
  production: { id: 'com.andrewcoyle.compound', projectId: 'dialed-c3cb5', displayName: 'Compound', icon: './assets/AppIcon.icon', googleServicesFile: './firebase/GoogleService-Info-production.plist' },
};
const flavorName: string = process.env['APP_FLAVOR'] || 'development';
if (flavorName !== 'development' && flavorName !== 'production') throw new Error(`APP_FLAVOR is ${flavorName}. It is development or production.`);
const isProduction = flavorName === 'production';
const { id, projectId, displayName, icon, googleServicesFile } = flavors[flavorName];

/**
 * The Firebase project's config, which is gitignored because the repo is public (README.md). A development build
 * without it, such as CI's, runs on sample data and never starts Firebase.
 */
const hasFirebase = existsSync(googleServicesFile);
if (hasFirebase) {
  const plist = readFileSync(googleServicesFile, 'utf8');
  for (const [key, expected] of [['PROJECT_ID', projectId], ['BUNDLE_ID', id]] as const) {
    const value = new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(plist)?.[1];
    if (value !== expected) throw new Error(`${key} in ${googleServicesFile} is ${value}. The ${flavorName} app needs ${expected}.`);
  }
}

const revenueCatKey = process.env['REVENUECAT_APPLE_API_KEY'] || undefined;
// Without either, production would ship the sample account, or give everyone the subscription.
if (isProduction && !hasFirebase) throw new Error(`The production app needs ${googleServicesFile}.`);
if (isProduction && !revenueCatKey) throw new Error('The production app needs REVENUECAT_APPLE_API_KEY.');

const appGroup = 'group.com.compound.app';

const config: ExpoConfig = {
  name: 'Compound',
  slug: 'compound',
  scheme: 'compound',
  // Above the Flutter app's 1.1.0, which it replaces.
  version: '1.2.0',
  orientation: 'default',
  userInterfaceStyle: 'automatic',
  icon,
  platforms: ['ios', 'android'],
  // Siri's words and the permission prompts. The rest of the app's are in src/l10n.
  locales: { es: './locales/es.json' },
  ios: {
    bundleIdentifier: id,
    // The team that signs it, as in the Flutter app's project.
    appleTeamId: 'VRNWC32C76',
    supportsTablet: true,
    icon,
    config: { usesNonExemptEncryption: false },
    usesAppleSignIn: true,
    // The end of a rest breaks through a Focus.
    // The widgets read what the app leaves in the group. The older apps' own, which the app that ships keeps.
    entitlements: {
      'com.apple.developer.usernotifications.time-sensitive': true,
      'com.apple.security.application-groups': [appGroup],
      // App Check asks App Attest whether this is the real app. The development app has a debug token instead.
      ...(isProduction && { 'com.apple.developer.devicecheck.appattest-environment': 'production' }),
    },
    infoPlist: { CFBundleDisplayName: displayName, NSSupportsLiveActivities: true, AppGroupIdentifier: appGroup },
    // For the app's own Swift, which reads and writes the group. The libraries declare theirs.
    privacyManifests: {
      NSPrivacyAccessedAPITypes: [{ NSPrivacyAccessedAPIType: 'NSPrivacyAccessedAPICategoryUserDefaults', NSPrivacyAccessedAPITypeReasons: ['CA92.1', '1C8F.1'] }],
    },
    ...(hasFirebase ? { googleServicesFile } : {}),
  },
  android: { package: id },
  // RevenueCat's public SDK key, Strava's client id and Mixpanel's token, from the gitignored `.env.local`.
  extra: { hasFirebase, revenueCatKey, stravaClientId: process.env['STRAVA_CLIENT_ID'] || undefined, mixpanelToken: process.env['MIXPANEL_TOKEN'] || undefined },
  plugins: [
    'expo-router',
    ['expo-localization', { supportedLocales: ['en', 'es'] }],
    'expo-apple-authentication',
    ['expo-notifications', { mode: flavorName }],
    // Links that open the development client, which a release build leaves out.
    ['expo-dev-client', { addGeneratedScheme: !isProduction }],
    // The widget extension in targets/widgets, and the app's own Swift in targets/app.
    '@bacons/apple-targets',
    './plugins/withAppSources.js',
    [
      '@kingstinct/react-native-healthkit',
      {
        NSHealthShareUsageDescription:
          'Compound reads your steps, weight and body fat to track your progress, the calories and macros other apps log to track your nutrition, and your date of birth, sex, height or weight when you tap Fill from Apple Health.',
        NSHealthUpdateUsageDescription: 'Compound saves your workouts and the weight you log to Apple Health.',
        background: false,
      },
    ],
    [
      'expo-image-picker',
      {
        cameraPermission: 'Compound uses the camera to scan barcodes and nutrition labels, to photograph meals for analysis, and to take progress photos.',
        photosPermission: 'Compound uses your photo library to add the progress photos and profile picture you choose.',
        microphonePermission: false,
      },
    ],
    // QuickCharts needs iOS 18. Firebase and Google ship their iOS libraries through Swift Package Manager, which needs dynamic frameworks.
    ['expo-build-properties', { ios: { useFrameworks: 'dynamic', deploymentTarget: '18.0' } }],
    ['@react-native-google-signin/google-signin', { iosDependencyManager: 'spm' }],
    // App Check before the app itself: its provider has to be in place when Firebase starts.
    ...(hasFirebase ? ['@react-native-firebase/app', '@react-native-firebase/auth', '@react-native-firebase/app-check', '@react-native-firebase/crashlytics'] : []),
    // Compound shows no ads, so it asks for no advertising id.
    ['@react-native-firebase/analytics', { ios: { withoutAdIdSupport: true } }],
  ],
  experiments: { typedRoutes: true },
};

export default config;
