#!/usr/bin/env node
// Gives the React Native app the Flutter app's development config, on the machine that has it. Both files it
// writes are gitignored, as the ones it reads are: the repo is public.
//
//   node scripts/mobile-config.mjs
//
//   app/ios/flavors/development/GoogleService-Info.plist -> mobile/firebase/GoogleService-Info.plist
//   app/dart_defines.json (the development keys)         -> mobile/.env.local
import { copyFileSync, existsSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = process.env.COMPOUND_ROOT ?? fileURLToPath(new URL('../', import.meta.url));
const plist = `${root}/app/ios/flavors/development/GoogleService-Info.plist`;
const defines = `${root}/app/dart_defines.json`;
const env = `${root}/mobile/.env.local`;
const names = ['REVENUECAT_APPLE_API_KEY', 'STRAVA_CLIENT_ID', 'MIXPANEL_TOKEN'];

const stop = (why) => {
  console.error(why);
  process.exit(1);
};
if (!existsSync(plist)) stop('app/ios/flavors/development/GoogleService-Info.plist is missing. docs/specs/flutter/decisions.md has the flutterfire command that makes it.');
const text = readFileSync(plist, 'utf8');
const valueOf = (key) => new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(text)?.[1];
for (const [key, expected] of [['PROJECT_ID', 'compound-development'], ['BUNDLE_ID', 'com.andrewcoyle.compound.dev']]) {
  if (valueOf(key) !== expected) stop(`The plist's ${key} is ${valueOf(key)}, not ${expected}. Nothing was copied.`);
}
copyFileSync(plist, `${root}/mobile/firebase/GoogleService-Info.plist`);
console.log('Copied the Firebase config.');

const keys = existsSync(defines) ? JSON.parse(readFileSync(defines, 'utf8')) : {};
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
