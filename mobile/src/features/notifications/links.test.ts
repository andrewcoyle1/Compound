import { linkFromData, links, parseLink, placeOf, places } from './links';

describe('parseLink', () => {
  it.each([
    ['compound://tab/nutrition', { to: 'tab', tab: 'nutrition' }],
    ['compound://tab?name=Social', { to: 'tab', tab: 'social' }],
    ['compound://tab?tab=analytics', { to: 'tab', tab: 'progress' }],
    ['compound-rn://tab/dashboard', { to: 'tab', tab: 'today' }],
    ['compound://workout', { to: 'workout' }],
    ['compound://log-weight', { to: 'logWeight' }],
    ['compound://log-meal/', { to: 'logMeal' }],
    ['compound://recipes', { to: 'recipes' }],
    ['https://compound-development.web.app/s/ana/w%201?x=1', { to: 'session', authorId: 'ana', sessionId: 'w 1', opensComments: false }],
  ])('%s', (url, link) => expect(parseLink(url)).toEqual(link));

  it.each(['compound://tab/constructor', 'compound://tab', 'compound://toString', 'compound://join/', 'https://example.com/tab/nutrition', 'https://example.com/s/ana/w1', 'https://compound-development.web.app/s/ana', 'https://compound-development.web.app/s/ana/%E0', 'nonsense', ''])('%s goes nowhere', (url) => expect(parseLink(url)).toBeUndefined());
});

describe('linkFromData', () => {
  it('opens the workout a push is about, and its comments for one', () => {
    const about = { session_id: 's', session_author_id: 'bob' };
    expect(linkFromData({ type: 'like', ...about })).toEqual({ to: 'session', sessionId: 's', authorId: 'bob', opensComments: false });
    expect(linkFromData({ type: 'mention', ...about })).toMatchObject({ opensComments: true });
    expect(linkFromData({ type: 'like', session_id: 's' })).toBeUndefined();
  });
  it('reads the rest', () => {
    expect(linkFromData({ type: 'follow_request' })).toEqual({ to: 'notifications' });
    expect(linkFromData({ tab: 'nutrition' })).toEqual({ to: 'tab', tab: 'nutrition' });
    expect(linkFromData({ deep_link: 'compound://workout', tab: 'nutrition' })).toEqual({ to: 'workout' });
    expect(linkFromData({ tab: 3 })).toBeUndefined();
  });
});

describe('placeOf', () => {
  const session = (authorId: string, opensComments = false) => placeOf({ to: 'session', sessionId: 's', authorId, opensComments }, 'me');
  it('opens the user’s own workout in Training and others’ in Social', () => {
    expect(session('me')).toEqual({ tab: 'training', routes: [{ screen: 'workoutDetail', sessionId: 's' }] });
    expect(session('bob')).toEqual({ tab: 'social', routes: [{ screen: 'workoutDetail', sessionId: 's', authorId: 'bob' }] });
  });
  it('opens the comments over either', () =>
    expect(session('me', true).routes?.at(-1)).toEqual({ screen: 'comments', sessionId: 's', authorId: 'me' }));
  it('fills in the code of an invite', () => expect(placeOf({ to: 'join', code: 'ABC' }, 'me')).toEqual({ tab: 'social', sheet: { sheet: 'inviteCode', code: 'ABC' } }));
});

describe('what waits', () => {
  it('is the newest link, handed over once', () => {
    links.hold({ to: 'recipes' });
    links.hold(undefined);
    links.hold({ to: 'workout' });
    expect(links.take()).toEqual({ to: 'workout' });
    expect(links.take()).toBeUndefined();
  });
  it('is told of, and goes with whoever signs out', () => {
    const onLink = jest.fn();
    const stop = links.watch(onLink);
    links.hold({ to: 'recipes' });
    stop();
    expect(onLink).toHaveBeenCalledTimes(1);
    links.clear();
    expect(links.take()).toBeUndefined();
  });
  it('is kept for its own tab, and only when there is something to open', () => {
    places.ask({ tab: 'today' });
    expect(places.take('today')).toBeUndefined();
    places.ask({ tab: 'social', routes: [{ screen: 'notifications' }] });
    expect(places.take('training')).toBeUndefined();
    expect(places.take('social')).toBeDefined();
  });
});
