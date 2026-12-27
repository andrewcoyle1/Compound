// Signs in to the App Store Connect API with a team key, for the scripts beside it.
import { createSign } from 'node:crypto';

const b64u = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');

/** The headers of a request, good for ten minutes. `privateKey` is the text of the .p8 file. */
export function appStoreConnectHeaders({ privateKey, keyId, issuerId }) {
  const now = Math.floor(Date.now() / 1000);
  const claims = `${b64u({ alg: 'ES256', kid: keyId, typ: 'JWT' })}.${b64u({ iss: issuerId, iat: now, exp: now + 600, aud: 'appstoreconnect-v1' })}`;
  const signature = createSign('SHA256').update(claims).sign({ key: privateKey, dsaEncoding: 'ieee-p1363' }).toString('base64url');
  return { Authorization: `Bearer ${claims}.${signature}` };
}
