/** Which app a build is (`app.config.ts`): a mistake here would ship the sample account, or mix the two Firebase projects. */
import type { ExpoConfig } from 'expo/config';

const mockFiles: Record<string, string> = {};
jest.mock('node:fs', () => ({ existsSync: (path: string) => path in mockFiles, readFileSync: (path: string) => mockFiles[path] }));

const plist = (projectId: string, bundleId: string) => `<dict>\n<key>BUNDLE_ID</key>\n\t<string>${bundleId}</string><key>PROJECT_ID</key><string>${projectId}</string></dict>`;
const developmentFile = './firebase/GoogleService-Info.plist';
const productionFile = './firebase/GoogleService-Info-production.plist';

function read(env: Record<string, string> = {}, files: Record<string, string> = {}): ExpoConfig {
  for (const path of Object.keys(mockFiles)) delete mockFiles[path];
  for (const name of ['APP_FLAVOR', 'REVENUECAT_APPLE_API_KEY']) delete process.env[name];
  Object.assign(mockFiles, files);
  Object.assign(process.env, env);
  let config: ExpoConfig | undefined;
  jest.isolateModules(() => {
    config = (require('./app.config') as { default: ExpoConfig }).default;
  });
  return config!;
}
const production = { APP_FLAVOR: 'production', REVENUECAT_APPLE_API_KEY: 'key' };
const appAttest = 'com.apple.developer.devicecheck.appattest-environment';

test('nothing said is the development app, on samples without a Firebase config', () => {
  const config = read();
  expect(config.ios?.bundleIdentifier).toBe('com.andrewcoyle.compound.dev');
  expect(config.ios?.entitlements).not.toHaveProperty([appAttest]);
  expect(config.extra).toMatchObject({ hasFirebase: false });
});

test('production is the App Store app', () => {
  const config = read(production, { [productionFile]: plist('dialed-c3cb5', 'com.andrewcoyle.compound') });
  expect(config.ios).toMatchObject({ bundleIdentifier: 'com.andrewcoyle.compound', googleServicesFile: productionFile, infoPlist: { CFBundleDisplayName: 'Compound' } });
  expect(config.ios?.entitlements?.[appAttest]).toBe('production');
  expect(config.plugins).toContainEqual(['expo-notifications', { mode: 'production' }]);
  expect(config.extra).toMatchObject({ hasFirebase: true, revenueCatKey: 'key' });
});

test('production is never built on samples, nor without the store', () => {
  expect(() => read(production, { [developmentFile]: plist('compound-development', 'com.andrewcoyle.compound.dev') })).toThrow('GoogleService-Info-production.plist');
  expect(() => read({ APP_FLAVOR: 'production' }, { [productionFile]: plist('dialed-c3cb5', 'com.andrewcoyle.compound') })).toThrow('REVENUECAT_APPLE_API_KEY');
});

test("neither app is built with the other's Firebase config", () => {
  expect(() => read(production, { [productionFile]: plist('compound-development', 'com.andrewcoyle.compound') })).toThrow('PROJECT_ID');
  expect(() => read({}, { [developmentFile]: plist('dialed-c3cb5', 'com.andrewcoyle.compound') })).toThrow('PROJECT_ID');
});

test('a flavor spelled wrong stops the build', () => {
  expect(() => read({ APP_FLAVOR: 'prod' })).toThrow('APP_FLAVOR is prod');
});
