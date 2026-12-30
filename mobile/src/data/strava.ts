import { refusalOf } from './callables';

/** Strava, for the signed-in account. The connection and its tokens live on the server; the app only holds a short-lived token, to talk to Strava directly. */

export type StravaAthlete = { id: number; firstname?: string; lastname?: string };
/** `expiresAt` is in seconds. */
export type StravaToken = { accessToken: string; expiresAt: number };
/** `externalId` is what Strava knows a workout by: a second upload with it is refused as a duplicate. */
export type StravaUpload = { name: string; description?: string; externalId: string; file: object };
/** Strava makes the activity after it has answered: it has an id by then, or `error` says why there is none. */
export type StravaUploadStatus = { id: number; error?: string; activityId?: number };

export type StravaFailure =
  /** The user closed Strava's page, or refused. */
  | 'cancelled'
  /** The user left out the permission to upload. */
  | 'missingUploadPermission'
  | 'notConnected'
  /** Strava no longer takes the token. */
  | 'revoked'
  /** Strava will never take this upload. */
  | 'refused'
  /** Over Strava's limit, which every user of the app shares. */
  | 'busy'
  /** Strava could make no activity of the upload. */
  | 'processingFailed'
  /** Anything else, such as no connection. Worth another try later. */
  | 'unavailable';

export class StravaError extends Error {
  constructor(
    readonly failure: StravaFailure,
    cause?: unknown,
  ) {
    super(`Strava: ${failure}`, { cause });
  }
}

/** Everything it does can throw a `StravaError`, and nothing else. */
export interface StravaApi {
  /** False in a build without Strava's client id. */
  isAvailable: boolean;
  /** Shows Strava's own page, and connects once the user agrees there. */
  connect(): Promise<{ token: StravaToken; athlete: StravaAthlete }>;
  /** Who the account is connected as. */
  connection(): Promise<StravaAthlete | undefined>;
  token(): Promise<StravaToken>;
  /** Also deletes everything imported. */
  disconnect(): Promise<void>;
  upload(upload: StravaUpload, accessToken: string): Promise<StravaUploadStatus>;
  uploadStatus(id: number, accessToken: string): Promise<StravaUploadStatus>;
  updateActivity(id: number, details: { name: string; description?: string }, accessToken: string): Promise<void>;
}

export const athleteName = ({ firstname, lastname }: StravaAthlete) => [firstname, lastname].filter(Boolean).join(' ') || undefined;

/** An upload as Strava takes it: a form, with the workout as its file. */
export function multipartBody({ name, description, externalId, file }: StravaUpload, boundary: string): string {
  const fields = { data_type: 'json', sport_type: 'WeightTraining', external_id: externalId, name, ...(description ? { description } : {}) };
  return [
    ...Object.entries(fields).map(([key, value]) => `--${boundary}\r\nContent-Disposition: form-data; name="${key}"\r\n\r\n${value}\r\n`),
    `--${boundary}\r\nContent-Disposition: form-data; name="file"; filename="workout.json"\r\nContent-Type: application/json\r\n\r\n${JSON.stringify(file)}`,
    `\r\n--${boundary}--\r\n`,
  ].join('');
}

const callback = 'compoundstrava://localhost/exchange_token';

/** Reading activities is asked for but not needed: without it nothing is imported. */
const consentUrl = (clientId: string) =>
  `https://www.strava.com/oauth/mobile/authorize?${Object.entries({
    client_id: clientId, redirect_uri: callback, response_type: 'code', approval_prompt: 'auto', scope: 'activity:write,activity:read_all',
  })
    .map(([key, value]) => `${key}=${encodeURIComponent(value)}`)
    .join('&')}`;

/** The code in the address Strava comes back to. */
export function codeIn(address: string): string {
  const query = Object.fromEntries(
    (address.split('?')[1] ?? '')
      .split('#')[0]!
      .split('&')
      .map((pair) => pair.split('=').map((part) => decodeURIComponent(part.replace(/\+/g, ' ')))),
  ) as Record<string, string | undefined>;
  if (!query.code) throw new StravaError('cancelled');
  // Strava still gives a code to someone who left this out, and then refuses every upload.
  if (!(query.scope ?? '').split(/[, ]/).includes('activity:write')) throw new StravaError('missingUploadPermission');
  return query.code;
}

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null;
const text = (value: unknown) => (typeof value === 'string' && value ? value : undefined);
const unreadable = (what: unknown) => new StravaError('unavailable', new Error(`Unreadable answer: ${JSON.stringify(what)}`));

function athleteIn(value: unknown): StravaAthlete {
  if (!isRecord(value) || typeof value.id !== 'number') throw unreadable(value);
  return { id: value.id, firstname: text(value.firstname), lastname: text(value.lastname) };
}
function tokenIn(value: unknown): StravaToken {
  // The token itself stays out of any report.
  if (!isRecord(value) || typeof value.access_token !== 'string' || typeof value.expires_at !== 'number') throw new StravaError('unavailable');
  return { accessToken: value.access_token, expiresAt: value.expires_at };
}
const statusIn = (value: unknown): StravaUploadStatus | undefined =>
  isRecord(value) && typeof value.id === 'number'
    ? { id: value.id, error: text(value.error), activityId: typeof value.activity_id === 'number' ? value.activity_id : undefined }
    : undefined;

type Remote = {
  clientId: string | undefined;
  /** Calls a Cloud Function by name. */
  call: (name: string, data?: object) => Promise<unknown>;
  /** Opens a page over the app until it comes back to an address of the app's; undefined when the user closes it. */
  open: (url: string, callback: string) => Promise<string | undefined>;
  request: (url: string, init: { method: string; headers: Record<string, string>; body?: string }) => Promise<{ status: number; text(): Promise<string> }>;
  newId: () => string;
};

/** What a function's refusal means (`functions/lib.js`, `stravaTokenErrorCode`). */
const refusals: Record<string, StravaFailure> = { 'permission-denied': 'revoked', 'not-found': 'notConnected', 'failed-precondition': 'missingUploadPermission' };

export function remoteStrava({ clientId, call, open, request, newId }: Remote): StravaApi {
  const ask = async (name: string, data?: object) => {
    try {
      return await call(name, data);
    } catch (error) {
      throw new StravaError(refusals[refusalOf(error) ?? ''] ?? 'unavailable', error);
    }
  };

  const send = async (method: string, path: string, accessToken: string, { type, body }: { type?: string; body?: string } = {}) => {
    let status: number;
    let answer: string;
    try {
      const headers = { Authorization: `Bearer ${accessToken}`, ...(type ? { 'Content-Type': type } : {}) };
      const response = await request(`https://www.strava.com/api/v3/${path}`, { method, headers, body });
      status = response.status;
      answer = await response.text();
    } catch (error) {
      throw new StravaError('unavailable', error);
    }
    if (status === 401) throw new StravaError('revoked');
    if (status === 429) throw new StravaError('busy');
    let read: unknown;
    try {
      read = JSON.parse(answer);
    } catch {
      read = undefined;
    }
    return { status, answer: read };
  };
  const failed = (status: number) => new StravaError(status >= 400 && status < 500 ? 'refused' : 'unavailable', new Error(`Strava answered ${status}`));
  const isGood = (status: number) => status >= 200 && status < 300;

  return {
    isAvailable: !!clientId,
    async connect() {
      let address: string | undefined;
      try {
        address = await open(consentUrl(clientId!), callback);
      } catch (error) {
        throw new StravaError('unavailable', error);
      }
      if (!address) throw new StravaError('cancelled');
      const answer = await ask('stravaConnect', { clientId, code: codeIn(address) });
      return { token: tokenIn(answer), athlete: athleteIn(isRecord(answer) ? answer.athlete : undefined) };
    },
    async connection() {
      const answer = await ask('stravaConnection');
      if (!isRecord(answer)) throw unreadable(answer);
      return answer.athlete ? athleteIn(answer.athlete) : undefined;
    },
    token: async () => tokenIn(await ask('stravaAccessToken')),
    disconnect: async () => void (await ask('stravaDisconnect')),
    async upload(upload, accessToken) {
      const boundary = `Compound-${newId()}`;
      const { status, answer } = await send('POST', 'uploads', accessToken, { type: `multipart/form-data; boundary=${boundary}`, body: multipartBody(upload, boundary) });
      // A file it refuses, a duplicate too, is a 400 that says why.
      const read = isGood(status) || status === 400 ? statusIn(answer) : undefined;
      if (!read) throw failed(status);
      return read;
    },
    async uploadStatus(id, accessToken) {
      const { status, answer } = await send('GET', `uploads/${id}`, accessToken);
      const read = isGood(status) ? statusIn(answer) : undefined;
      if (!read) throw failed(status);
      return read;
    },
    async updateActivity(id, { name, description = '' }, accessToken) {
      // Sent even when it is empty: left out, the old one would stay.
      const { status } = await send('PUT', `activities/${id}`, accessToken, { type: 'application/json', body: JSON.stringify({ name, description }) });
      if (!isGood(status)) throw failed(status);
    },
  };
}

/** Strava in memory, for samples and tests. It makes an activity of every upload at once. */
export function memoryStrava(connected?: StravaAthlete) {
  let athlete = connected;
  const uploads: StravaUpload[] = [];
  const updates: { id: number; name: string; description?: string }[] = [];
  const token: StravaToken = { accessToken: 'sample', expiresAt: Number.MAX_SAFE_INTEGER };
  return {
    uploads,
    updates,
    isAvailable: true,
    connect: async () => ({ token, athlete: (athlete = { id: 1, firstname: 'Alice', lastname: 'Cooper' }) }),
    connection: async () => athlete,
    token: async () => token,
    disconnect: async () => void (athlete = undefined),
    upload: async (upload) => ({ id: uploads.push(upload), activityId: 1000 + uploads.length }),
    uploadStatus: async (id) => ({ id, activityId: 1000 + id }),
    updateActivity: async (id, details) => void updates.push({ id, ...details }),
  } satisfies StravaApi & { uploads: StravaUpload[]; updates: typeof updates };
}
