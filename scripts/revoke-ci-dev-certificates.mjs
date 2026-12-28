// Revokes the development certificates that release runs leave behind.
//
// `xcodebuild archive -allowProvisioningUpdates` on a fresh GitHub runner creates a new Apple
// Development certificate through the App Store Connect API ("Created via API") to sign the
// archive; the export then re-signs with a cloud-managed distribution certificate. The runner,
// and the certificate's private key, are thrown away afterwards, but the certificate stays on the
// account. At the account's limit (twelve) the next archive fails with "Your account has reached
// the maximum number of certificates" (20 Oct 2026). Releases never overlap (the workflow's
// concurrency group), so every "Created via API" development certificate is a leftover: this
// revokes them all. Certificates made in Xcode carry their owner's name and are never touched.
//
// With --this-machine it revokes only those in this runner's keychain, for a workflow that a release may
// overlap (mobile-testflight.yml).
//
//   ASC_API_KEY_PATH=… ASC_API_KEY_ID=… ASC_API_ISSUER_ID=… node scripts/revoke-ci-dev-certificates.mjs [--this-machine]
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { X509Certificate } from 'node:crypto';

import { appStoreConnectHeaders } from './app-store-connect.mjs';

const { ASC_API_KEY_PATH, ASC_API_KEY_ID, ASC_API_ISSUER_ID } = process.env;
if (!ASC_API_KEY_PATH || !ASC_API_KEY_ID || !ASC_API_ISSUER_ID) throw new Error('ASC_API_KEY_PATH, ASC_API_KEY_ID and ASC_API_ISSUER_ID are required');

const serial = (value) => value.toUpperCase().replace(/^0+/, '');
const onlyThisMachine = process.argv.includes('--this-machine');
const here = new Set();
if (onlyThisMachine) {
  const pems = execFileSync('security', ['find-certificate', '-a', '-p'], { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  for (const pem of pems.match(/-----BEGIN CERTIFICATE-----[^-]+-----END CERTIFICATE-----/g) ?? []) here.add(serial(new X509Certificate(pem).serialNumber));
}

const headers = appStoreConnectHeaders({ privateKey: readFileSync(ASC_API_KEY_PATH, 'utf8'), keyId: ASC_API_KEY_ID, issuerId: ASC_API_ISSUER_ID });
const api = 'https://api.appstoreconnect.apple.com/v1/certificates';

const listing = await fetch(`${api}?limit=200&filter[certificateType]=DEVELOPMENT&fields[certificates]=certificateType,displayName,expirationDate,serialNumber`, { headers });
if (!listing.ok) throw new Error(`listing certificates: HTTP ${listing.status}`);
const leftovers = (await listing.json()).data.filter(
  (c) => c.attributes.certificateType === 'DEVELOPMENT' && c.attributes.displayName === 'Created via API' && (!onlyThisMachine || here.has(serial(c.attributes.serialNumber))),
);
console.log(`Revoking ${leftovers.length} development certificate(s) created via API.`);
for (const certificate of leftovers) {
  const response = await fetch(`${api}/${certificate.id}`, { method: 'DELETE', headers });
  console.log(`  expiring ${certificate.attributes.expirationDate.slice(0, 10)}: HTTP ${response.status}`);
  if (!response.ok && response.status !== 404) process.exitCode = 1;
}
