import { existsSync } from 'node:fs';

import type { ExpoConfig } from 'expo/config';

/**
 * The Firebase project's config, which is gitignored because the repo is public (README.md). A build
 * without it, such as CI's, runs on sample data and never starts Firebase.
 */
const googleServicesFile = './firebase/GoogleService-Info.plist';
const hasFirebase = existsSync(googleServicesFile);

/**
 * The sample build has its own bundle id, so it installs beside the Flutter and SwiftUI apps.
 * The app that ships keeps `com.andrewcoyle.compound` (docs/specs/react-native/plan.md).
 */
const config: ExpoConfig = {
  name: 'Compound RN',
  slug: 'compound',
  scheme: 'compound-rn',
  version: '0.1.0',
  orientation: 'default',
  userInterfaceStyle: 'automatic',
  icon: './assets/AppIcon-dev.icon',
  platforms: ['ios', 'android'],
  ios: {
    bundleIdentifier: 'com.andrewcoyle.compound.rn.dev',
    supportsTablet: true,
    icon: './assets/AppIcon-dev.icon',
    config: { usesNonExemptEncryption: false },
    usesAppleSignIn: true,
    // The end of a rest breaks through a Focus.
    entitlements: { 'com.apple.developer.usernotifications.time-sensitive': true },
    ...(hasFirebase ? { googleServicesFile } : {}),
  },
  android: { package: 'com.andrewcoyle.compound.rn.dev' },
  // RevenueCat's public SDK key and Strava's client id, from the gitignored `.env.local`.
  extra: { hasFirebase, revenueCatKey: process.env['REVENUECAT_APPLE_API_KEY'] || undefined, stravaClientId: process.env['STRAVA_CLIENT_ID'] || undefined },
  plugins: [
    'expo-router',
    ['expo-localization', { supportedLocales: ['en', 'es'] }],
    'expo-apple-authentication',
    'expo-notifications',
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
    ...(hasFirebase ? ['@react-native-firebase/app', '@react-native-firebase/auth', '@react-native-firebase/app-check'] : []),
  ],
  experiments: { typedRoutes: true },
};

export default config;
