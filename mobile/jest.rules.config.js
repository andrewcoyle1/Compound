const preset = require('jest-expo/ios/jest-preset');

/** For src/data/firestore.rules.ts, which talks to the Firestore emulator. */
module.exports = {
  ...preset,
  // Node's own web classes, kept before the usual setup puts React Native's in their place.
  setupFiles: ['<rootDir>/jest.rules.setup.js', ...preset.setupFiles],
  testEnvironment: 'node',
  testEnvironmentOptions: { customExportConditions: ['node', 'require', 'default'] },
  testMatch: ['**/firestore.rules.ts'],
  modulePaths: ['<rootDir>/node_modules'],
  forceExit: true,
};
