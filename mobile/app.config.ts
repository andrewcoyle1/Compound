import { existsSync } from 'node:fs';

import type { ExpoConfig } from 'expo/config';

/**
 * The Firebase project's config, which is gitignored because the repo is public (README.md). A build
 * without it, such as CI's, runs on sample data and never starts Firebase.
 */
const googleServicesFile = './firebase/GoogleService-Info.plist';
const hasFirebase = existsSync(googleServicesFile);

const appGroup = 'group.com.compound.app';

/**
 * The Flutter app's development id, so this installs over it and finds who is signed in, what isn't sent yet and
 * the workout under way (src/services/olderApp.ts). The app that ships keeps `com.andrewcoyle.compound`.
 */
const developmentId = 'com.andrewcoyle.compound.dev';

const config: ExpoConfig = {
  name: 'Compound',
  slug: 'compound',
  scheme: 'compound',
  // Above the Flutter app's 1.1.0, which it replaces.
  version: '1.2.0',
  orientation: 'default',
  userInterfaceStyle: 'automatic',
  icon: './assets/AppIcon-dev.icon',
  platforms: ['ios', 'android'],
  // Siri's words and the permission prompts. The rest of the app's are in src/l10n.
  locales: { es: './locales/es.json' },
  ios: {
    bundleIdentifier: developmentId,
    // The team that signs it, as in the Flutter app's project.
    appleTeamId: 'VRNWC32C76',
    supportsTablet: true,
    icon: './assets/AppIcon-dev.icon',
    config: { usesNonExemptEncryption: false },
    usesAppleSignIn: true,
    // The end of a rest breaks through a Focus.
    // The widgets read what the app leaves in the group. The older apps' own, which the app that ships keeps.
    entitlements: { 'com.apple.developer.usernotifications.time-sensitive': true, 'com.apple.security.application-groups': [appGroup] },
    infoPlist: { CFBundleDisplayName: '[DEV] Compound', NSSupportsLiveActivities: true, AppGroupIdentifier: appGroup },
    // For the app's own Swift, which reads and writes the group. The libraries declare theirs.
    privacyManifests: {
      NSPrivacyAccessedAPITypes: [{ NSPrivacyAccessedAPIType: 'NSPrivacyAccessedAPICategoryUserDefaults', NSPrivacyAccessedAPITypeReasons: ['CA92.1', '1C8F.1'] }],
    },
    ...(hasFirebase ? { googleServicesFile } : {}),
  },
  android: { package: developmentId },
  // RevenueCat's public SDK key, Strava's client id and Mixpanel's token, from the gitignored `.env.local`.
  extra: { hasFirebase, revenueCatKey: process.env['REVENUECAT_APPLE_API_KEY'] || undefined, stravaClientId: process.env['STRAVA_CLIENT_ID'] || undefined, mixpanelToken: process.env['MIXPANEL_TOKEN'] || undefined },
  plugins: [
    'expo-router',
    ['expo-localization', { supportedLocales: ['en', 'es'] }],
    'expo-apple-authentication',
    'expo-notifications',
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
