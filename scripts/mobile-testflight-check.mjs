// Says what .github/workflows/mobile-testflight.yml still needs, before it waits for a Mac: a secret not set, a
// value pasted wrong, a key Apple refuses, or no app to upload to. It never prints a value.
// It reads the secrets from the environment, and writes `ready=true` to $GITHUB_OUTPUT when all is well.
import { createPrivateKey } from 'node:crypto';
import { appendFileSync } from 'node:fs';

import { appStoreConnectHeaders } from './app-store-connect.mjs';

const bundleId = 'com.andrewcoyle.compound.dev';
const { MOBILE_GOOGLE_SERVICE_INFO_DEV: plist = '', ASC_API_KEY_P8: privateKey = '', ASC_API_KEY_ID: keyId = '', ASC_API_ISSUER_ID: issuerId = '' } = process.env;
const required = { MOBILE_GOOGLE_SERVICE_INFO_DEV: plist, ASC_API_KEY_P8: privateKey, ASC_API_KEY_ID: keyId, ASC_API_ISSUER_ID: issuerId };

const missing = Object.keys(required).filter((name) => !required[name].trim());
if (missing.length > 0) {
  const isPullRequest = process.env.GITHUB_EVENT_NAME === 'pull_request';
  console.log(isPullRequest ? `::notice::Not shared by the whole repository: ${missing.join(', ')}. The testflight environment has to hold them.` : `::warning::Nothing was uploaded. Not set in the testflight environment: ${missing.join(', ')}.`);
  process.exit(0);
}

const problems = [];
const valueOf = (key) => new RegExp(`<key>${key}</key>\\s*<string>([^<]*)</string>`).exec(plist)?.[1];
if (!plist.includes('</plist>')) problems.push('MOBILE_GOOGLE_SERVICE_INFO_DEV is not the whole text of a GoogleService-Info.plist.');
else if (valueOf('PROJECT_ID') !== 'compound-development' || valueOf('BUNDLE_ID') !== bundleId) problems.push(`MOBILE_GOOGLE_SERVICE_INFO_DEV is not for ${bundleId} in compound-development.`);
if (!/^[A-Z0-9]+$/.test(keyId)) problems.push('ASC_API_KEY_ID should be capital letters and digits only, with no space or line after it.');
if (!/^[0-9a-f-]{36}$/i.test(issuerId)) problems.push('ASC_API_ISSUER_ID should be 36 characters with four hyphens, with no space or line after it.');
try {
  createPrivateKey(privateKey);
} catch {
  problems.push('ASC_API_KEY_P8 is not the whole text of the .p8 file, from its BEGIN line to its END line.');
}

if (problems.length === 0) {
  const response = await fetch(`https://api.appstoreconnect.apple.com/v1/apps?filter[bundleId]=${bundleId}&fields[apps]=bundleId`, { headers: appStoreConnectHeaders({ privateKey, keyId, issuerId }) });
  if (response.status === 401) problems.push('Apple refused the App Store Connect key: ASC_API_KEY_P8, ASC_API_KEY_ID and ASC_API_ISSUER_ID do not belong together, or the key was revoked.');
  else if (!response.ok) {
    // Apple's own reason, such as an agreement to accept or a role the key lacks.
    const { errors = [] } = await response.json().catch(() => ({}));
    const reasons = errors.map((error) => `${error.code}: ${error.detail ?? error.title}`).join(' ');
    problems.push(`App Store Connect answered HTTP ${response.status} when asked for the app. ${reasons || 'It gave no reason.'}`);
  }
  // The filter also matches ids that only begin the same.
  else if (!(await response.json()).data.some((app) => app.attributes.bundleId === bundleId)) problems.push(`App Store Connect has no app with the bundle id ${bundleId}. Add it under Apps.`);
}

if (problems.length > 0) {
  for (const problem of problems) console.log(`::error::${problem}`);
  process.exit(1);
}
appendFileSync(process.env.GITHUB_OUTPUT, 'ready=true\n');
console.log('Everything is set.');
