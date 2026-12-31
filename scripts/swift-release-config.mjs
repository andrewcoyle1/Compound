#!/usr/bin/env node
// Puts the production config in place for the SwiftUI app's release build:
//
//   node scripts/swift-release-config.mjs <dart_defines.json> <GoogleService-Info.plist>
//
// The two files are the ones the release has always kept as secrets (release.yml). It writes the four gitignored
// files the project needs: Keys.swift from its example, with the three production keys filled in, the production
// Firebase plist, and the examples of the other two. So a new constant in Keys.swift.example needs no new secret.
//
// It replaces what is there, so it refuses to run anywhere but on GitHub.
import { copyFileSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = process.env.COMPOUND_ROOT ?? fileURLToPath(new URL('../', import.meta.url));
const [definesPath, plistPath] = process.argv.slice(2);

const stop = (why) => {
  console.error(why);
  process.exit(1);
};
if (!process.env.GITHUB_ACTIONS) stop('Only the release writes the production config: it would replace your own Keys.swift.');
if (!definesPath || !plistPath) stop('Usage: node scripts/swift-release-config.mjs <dart_defines.json> <GoogleService-Info.plist>');

const plist = readFileSync(plistPath, 'utf8');
const valueOf = (key) => new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(plist)?.[1];
for (const [key, expected] of [['PROJECT_ID', 'dialed-c3cb5'], ['BUNDLE_ID', 'com.andrewcoyle.compound']]) {
  if (valueOf(key) !== expected) stop(`The plist's ${key} is ${valueOf(key)}, not ${expected}.`);
}

// Google sign-in opens the app again through a URL scheme, and proves which app it is through the project's own copy
// of the client id. Either one left on an old client breaks sign-in only once the app is on a phone.
const infoExample = `${root}/Compound/Info.plist.example`;
if (!readFileSync(infoExample, 'utf8').includes(`<string>${valueOf('REVERSED_CLIENT_ID')}</string>`)) {
  stop("Compound/Info.plist.example has no URL scheme for the plist's REVERSED_CLIENT_ID.");
}
const project = readFileSync(`${root}/Compound.xcodeproj/project.pbxproj`, 'utf8');
const release = project.split('isa = XCBuildConfiguration;').find((block) => block.includes('PRODUCT_BUNDLE_IDENTIFIER = com.andrewcoyle.compound;'));
if (!release?.includes(`GID_CLIENT_ID = "${valueOf('CLIENT_ID')}";`)) {
  stop("GID_CLIENT_ID in the project's Release settings is not the plist's CLIENT_ID.");
}

const defines = JSON.parse(readFileSync(definesPath, 'utf8'));
let keys = readFileSync(`${root}/Compound/Utilities/Keys.swift.example`, 'utf8');
for (const [constant, name] of [
  ['mixpanelToken', 'MIXPANEL_TOKEN_PROD'],
  ['revenueCatProdAPIKey', 'REVENUECAT_APPLE_API_KEY_PROD'],
  ['stravaClientId', 'STRAVA_CLIENT_ID_PROD'],
]) {
  const value = String(defines[name] ?? '');
  if (!/^[\w-]+$/.test(value)) stop(`${name} is missing from dart_defines.json, or isn't a key.`);
  const empty = `static let ${constant} = ""`;
  if (!keys.includes(empty)) stop(`Keys.swift.example has no empty ${constant} to fill in.`);
  keys = keys.replace(empty, `static let ${constant} = "${value}"`);
}

const plists = `${root}/Compound/SupportingFiles/GoogleServicePLists`;
writeFileSync(`${root}/Compound/Utilities/Keys.swift`, keys);
copyFileSync(infoExample, `${root}/Compound/Info.plist`);
copyFileSync(plistPath, `${plists}/GoogleService-Info-Prod.plist`);
// Only Debug builds read this one.
copyFileSync(`${plists}/GoogleService-Info-Example.plist`, `${plists}/GoogleService-Info-Dev.plist`);
console.log('Wrote the production config.');
