import { StravaError, athleteName, codeIn, multipartBody, remoteStrava } from './strava';

const failure = (work: Promise<unknown>) => work.then(() => 'worked', (error: unknown) => (error instanceof StravaError ? error.failure : error));
const redirect = 'compoundstrava://localhost/exchange_token?state=&code=abc&scope=read,activity:write';
const connected = { access_token: 'first', expires_at: 1000, athlete: { id: 7, firstname: 'Alice', lastname: '' } };
const upload = { name: 'Push', externalId: 'compound-1', file: { sets: [] } };

function made({ answers = {}, status = 200, body = {}, address = redirect as string | undefined }: { answers?: Record<string, unknown>; status?: number; body?: unknown; address?: string } = {}) {
  const call = jest.fn(async (name: string, _data?: object) => {
    if (answers[name] instanceof Error) throw answers[name];
    return answers[name];
  });
  const open = jest.fn(async () => address);
  const request = jest.fn(async (_url: string, _init: { method: string; headers: Record<string, string>; body?: string }) => ({ status, text: async () => (typeof body === 'string' ? body : JSON.stringify(body)) }));
  return { call, open, request, api: remoteStrava({ clientId: '42', call, open, request, newId: () => 'B' }) };
}
const refusal = (code: string) => Object.assign(new Error(code), { code: `functions/${code}` });

describe('codeIn', () => {
  it('reads the code', () => expect(codeIn(redirect)).toBe('abc'));
  it('reads scopes between commas or spaces, encoded or not', () => {
    expect(codeIn('compoundstrava://localhost/exchange_token?code=a&scope=read%2Cactivity%3Awrite')).toBe('a');
    expect(codeIn('compoundstrava://localhost/exchange_token?code=a&scope=read+activity:write#top')).toBe('a');
  });
  it('turns away a refusal, and a yes without the upload permission', () => {
    expect(() => codeIn('compoundstrava://localhost/exchange_token?error=access_denied')).toThrow('cancelled');
    expect(() => codeIn('compoundstrava://localhost/exchange_token?code=a&scope=read')).toThrow('missingUploadPermission');
  });
});

describe('connecting', () => {
  it('asks for the scopes and exchanges the code', async () => {
    const { api, call, open } = made({ answers: { stravaConnect: connected } });
    expect(await api.connect()).toEqual({ token: { accessToken: 'first', expiresAt: 1000 }, athlete: { id: 7, firstname: 'Alice', lastname: undefined } });
    expect(call).toHaveBeenCalledWith('stravaConnect', { clientId: '42', code: 'abc' });
    expect(open).toHaveBeenCalledWith(expect.stringContaining('client_id=42&redirect_uri=compoundstrava%3A%2F%2Flocalhost%2Fexchange_token&response_type=code'), 'compoundstrava://localhost/exchange_token');
    expect(open).toHaveBeenCalledWith(expect.stringContaining('scope=activity%3Awrite%2Cactivity%3Aread_all'), expect.anything());
  });
  it('is cancelled when the page is closed', async () => {
    const strava = remoteStrava({ clientId: '42', call: jest.fn(), open: async () => undefined, request: jest.fn(), newId: () => 'B' });
    expect(await failure(strava.connect())).toBe('cancelled');
  });
  it.each([['permission-denied', 'revoked'], ['not-found', 'notConnected'], ['failed-precondition', 'missingUploadPermission'], ['internal', 'unavailable']])('reads %s as %s', async (code, expected) => {
    expect(await failure(made({ answers: { stravaAccessToken: refusal(code) } }).api.token())).toBe(expected);
  });
  it('tells who is connected, or nobody', async () => {
    expect(await made({ answers: { stravaConnection: { connected: true, athlete: connected.athlete } } }).api.connection()).toMatchObject({ id: 7 });
    expect(await made({ answers: { stravaConnection: { connected: false } } }).api.connection()).toBeUndefined();
    expect(await failure(made({ answers: { stravaConnection: null } }).api.connection())).toBe('unavailable');
  });
  it('never puts a token in an error', async () => {
    const error: unknown = await made({ answers: { stravaAccessToken: { access_token: 'secret' } } }).api.token().catch((one: unknown) => one);
    expect(JSON.stringify([String(error), String((error as Error).cause)])).not.toContain('secret');
  });
  it('is unavailable without a client id', () => expect(remoteStrava({ clientId: undefined, call: jest.fn(), open: jest.fn(), request: jest.fn(), newId: () => 'B' }).isAvailable).toBe(false));
});

describe('uploading', () => {
  it('sends a form with the workout as its file', async () => {
    const { api, request } = made({ body: { id: 5, id_str: '5', status: 'processing', activity_id: null, error: null } });
    expect(await api.upload(upload, 'T')).toEqual({ id: 5, error: undefined, activityId: undefined });
    const [url, init] = request.mock.calls[0]!;
    expect(url).toBe('https://www.strava.com/api/v3/uploads');
    expect(init).toMatchObject({ method: 'POST', headers: { Authorization: 'Bearer T', 'Content-Type': 'multipart/form-data; boundary=Compound-B' } });
    expect(init.body).toBe(multipartBody(upload, 'Compound-B'));
  });
  it('writes the form as Strava reads it', () => {
    const body = multipartBody({ ...upload, description: 'Bench: 100 kg × 8' }, 'B');
    expect(body.startsWith('--B\r\nContent-Disposition: form-data; name="data_type"\r\n\r\njson\r\n--B\r\n')).toBe(true);
    expect(body).toContain('name="description"\r\n\r\nBench: 100 kg × 8\r\n');
    expect(body.endsWith('Content-Type: application/json\r\n\r\n{"sets":[]}\r\n--B--\r\n')).toBe(true);
    expect(multipartBody(upload, 'B')).not.toContain('description');
  });
  it('answers a duplicate, which is a 400, with what it says', async () =>
    expect(await made({ status: 400, body: { id: 5, error: 'compound-1 duplicate of activity 21' } }).api.upload(upload, 'T')).toMatchObject({ error: 'compound-1 duplicate of activity 21' }));
  it.each([[401, 'revoked'], [429, 'busy'], [400, 'refused'], [403, 'refused'], [500, 'unavailable']])('reads %i as %s', async (status, expected) => {
    expect(await failure(made({ status, body: '<html>' }).api.upload(upload, 'T'))).toBe(expected);
    expect(await failure(made({ status, body: '<html>' }).api.uploadStatus(5, 'T'))).toBe(expected);
    expect(await failure(made({ status, body: '<html>' }).api.updateActivity(5, { name: 'Push' }, 'T'))).toBe(expected);
  });
  it('clears a description that is gone', async () => {
    const { api, request } = made();
    await api.updateActivity(21, { name: 'Push' }, 'T');
    expect(request).toHaveBeenCalledWith('https://www.strava.com/api/v3/activities/21', expect.objectContaining({ method: 'PUT', body: '{"name":"Push","description":""}' }));
  });
  it('reads no connection as unavailable', async () => {
    const strava = remoteStrava({ clientId: '42', call: jest.fn(), open: jest.fn(), request: async () => Promise.reject(new Error('offline')), newId: () => 'B' });
    expect(await failure(strava.uploadStatus(5, 'T'))).toBe('unavailable');
  });
});

it('names an athlete by what there is', () => {
  expect(athleteName({ id: 1, firstname: 'Alice', lastname: 'Cooper' })).toBe('Alice Cooper');
  expect(athleteName({ id: 1 })).toBeUndefined();
});
