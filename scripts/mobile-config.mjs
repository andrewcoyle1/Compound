#!/usr/bin/env node
// Gives the React Native app the Flutter app's config, on the machine that has it. Both files it writes are
// gitignored, as the ones it reads are: the repo is public.
//
//   node scripts/mobile-config.mjs
//
//   app/ios/flavors/development/GoogleService-Info.plist -> mobile/firebase/GoogleService-Info.plist
//   app/dart_defines.json (the development keys)         -> mobile/.env.local
//
// With `production` it does the same for the App Store app, from flavors/production and the keys that end in _PROD.
// Only the release does that (.github/workflows/release.yml), so it refuses to run anywhere but on GitHub.
import { copyFileSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = process.env.COMPOUND_ROOT ?? fileURLToPath(new URL('../', import.meta.url));
const isProduction = process.argv[2] === 'production';
const flavor = isProduction
  ? { name: 'production', projectId: 'dialed-c3cb5', bundleId: 'com.andrewcoyle.compound', copy: 'GoogleService-Info-production.plist' }
  : { name: 'development', projectId: 'compound-development', bundleId: 'com.andrewcoyle.compound.dev', copy: 'GoogleService-Info.plist' };
const plist = `${root}/app/ios/flavors/${flavor.name}/GoogleService-Info.plist`;
const defines = `${root}/app/dart_defines.json`;
const env = `${root}/mobile/.env.local`;
const names = ['REVENUECAT_APPLE_API_KEY', 'STRAVA_CLIENT_ID', 'MIXPANEL_TOKEN'];

const stop = (why) => {
  console.error(why);
  process.exit(1);
};
if (isProduction && !process.env.GITHUB_ACTIONS) stop('Only the release builds the production app.');
if (!existsSync(plist)) stop(`app/ios/flavors/${flavor.name}/GoogleService-Info.plist is missing. docs/specs/flutter/decisions.md has the flutterfire command that makes it.`);
const text = readFileSync(plist, 'utf8');
const valueOf = (key) => new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(text)?.[1];
for (const [key, expected] of [['PROJECT_ID', flavor.projectId], ['BUNDLE_ID', flavor.bundleId]]) {
  if (valueOf(key) !== expected) stop(`The plist's ${key} is ${valueOf(key)}, not ${expected}. Nothing was copied.`);
}
copyFileSync(plist, `${root}/mobile/firebase/${flavor.copy}`);
console.log('Copied the Firebase config.');

const keys = existsSync(defines) ? JSON.parse(readFileSync(defines, 'utf8')) : {};
if (isProduction) {
  // Without RevenueCat's key the config refuses to build. The app runs without the other two, so those are said aloud.
  for (const name of names) if (!keys[`${name}_PROD`]) console.log(`::warning::${name}_PROD is not in app/dart_defines.json.`);
  writeFileSync(env, `${['APP_FLAVOR=production', ...names.map((name) => `${name}=${keys[`${name}_PROD`] ?? ''}`)].join('\n')}\n`);
  console.log('Copied the keys.');
  process.exit(0);
}
const before = existsSync(env) ? readFileSync(env, 'utf8') : '';
// What is set there already stays.
const added = names.filter((name) => keys[name] && !new RegExp(`^${name}=.+`, 'm').test(before));
if (added.length > 0) {
  const kept = before.split('\n').filter((line) => line && !added.some((name) => line === `${name}=`));
  writeFileSync(env, `${[...kept, ...added.map((name) => `${name}=${keys[name]}`)].join('\n')}\n`);
}
for (const name of names) {
  console.log(added.includes(name) ? `Copied ${name}.` : new RegExp(`^${name}=.+`, 'm').test(before) ? `${name} was already set.` : `${name} is not in app/dart_defines.json.`);
}
