import type { ExpoConfig } from 'expo/config';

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
  },
  android: { package: 'com.andrewcoyle.compound.rn.dev' },
  plugins: ['expo-router', ['expo-localization', { supportedLocales: ['en', 'es'] }]],
  experiments: { typedRoutes: true },
};

export default config;
