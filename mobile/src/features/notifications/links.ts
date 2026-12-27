/** Where the app can be sent from outside it: a `compound://` link, or what a notification carries (`deep_link.dart`). */
import { inviteCode } from '@/features/social/invite';
import { readWebLink } from '@/features/sharing/shareCard';
import type { Route, Sheet } from '@/routes';

const tabs = ['today', 'training', 'nutrition', 'progress', 'social'] as const;
export type TabName = (typeof tabs)[number];

export type Link =
  | { to: 'tab'; tab: TabName }
  | { to: 'session'; sessionId: string; authorId: string; opensComments: boolean }
  | { to: 'notifications' }
  | { to: 'join'; code: string }
  | { to: 'workout' | 'recipes' | 'logWeight' | 'logMeal' };

/** Names from before the tabs were what they are still lead somewhere. */
const formerly: Record<string, TabName> = { dashboard: 'today', search: 'today', add: 'today', analytics: 'progress' };
function tabLink(name: string | null | undefined): Link | undefined {
  const lower = name?.toLowerCase() ?? '';
  const tab = tabs.find((tab) => tab === lower) ?? (Object.hasOwn(formerly, lower) ? formerly[lower] : undefined);
  return tab && { to: 'tab', tab };
}

const plain = { workout: 'workout', recipes: 'recipes', 'log-weight': 'logWeight', 'log-meal': 'logMeal' } as const;

/** Reads `compound://tab/nutrition`, `compound://join/<code>` and the like. An unknown one goes nowhere rather than somewhere arbitrary. A workout's web page leads to the workout. */
export function parseLink(url: string): Link | undefined {
  const workout = readWebLink(url);
  if (workout) return { to: 'session', ...workout, opensComments: false };
  const [, host = '', rest = ''] = /^[a-z][a-z\d+.-]*:\/\/([^/?#]*)([^#]*)/i.exec(url) ?? [];
  const [path = '', query = ''] = rest.split('?');
  const first = path.split('/').find((part) => part !== '');
  const name = host.toLowerCase();
  if (name === 'join') {
    const code = first && inviteCode(first);
    return code ? { to: 'join', code } : undefined;
  }
  if (name === 'tab') {
    const asked = query.split('&').map((pair) => pair.split('=')).find(([key]) => key?.toLowerCase() === 'name' || key?.toLowerCase() === 'tab')?.[1];
    return tabLink(first ?? asked);
  }
  return Object.hasOwn(plain, name) ? { to: plain[name as keyof typeof plain] } : undefined;
}

const text = (value: unknown) => (typeof value === 'string' && value !== '' ? value : undefined);

/** The same from a notification's data, with the keys `functions/lib.js` gives it. */
export function linkFromData(data: Record<string, unknown>): Link | undefined {
  const url = text(data['deep_link']);
  if (url) return parseLink(url);
  const type = data['type'];
  if (type === 'follow_request') return { to: 'notifications' };
  const sessionId = text(data['session_id']);
  const authorId = text(data['session_author_id']);
  if (sessionId && authorId) return { to: 'session', sessionId, authorId, opensComments: type === 'comment' || type === 'mention' };
  return tabLink(text(data['tab']));
}

export type Place = { tab: TabName; routes?: Route[]; sheet?: Sheet };

/** The tab a link opens, and what on it. The workout under way and the meal logger are over the tabs, and aren't its to open. */
export function placeOf(link: Link, uid: string): Place {
  switch (link.to) {
    case 'tab':
      return { tab: link.tab };
    case 'session': {
      const { sessionId, authorId, opensComments } = link;
      const isMine = authorId === uid;
      const comments: Route[] = opensComments ? [{ screen: 'comments', sessionId, authorId }] : [];
      return { tab: isMine ? 'training' : 'social', routes: [{ screen: 'workoutDetail', sessionId, ...(isMine ? {} : { authorId }) }, ...comments] };
    }
    case 'notifications':
      return { tab: 'social', routes: [{ screen: 'notifications' }] };
    case 'join':
      return { tab: 'social', sheet: { sheet: 'inviteCode', code: link.code } };
    case 'recipes':
      return { tab: 'nutrition', routes: [{ screen: 'recipes' }] };
    case 'logWeight':
      return { tab: 'today', sheet: { sheet: 'logWeight' } };
    case 'workout':
    case 'logMeal':
      return { tab: 'today' };
  }
}

/**
 * Holds a link until the app can follow it. A tap that opens the app arrives before anyone is signed in or
 * anything is on the screen. Only the newest is kept.
 */
function linkInbox() {
  let waiting: Link | undefined;
  let listener: (() => void) | undefined;
  return {
    hold(link: Link | undefined) {
      if (!link) return;
      waiting = link;
      listener?.();
    },
    /** Hands the link over, once. */
    take() {
      const link = waiting;
      waiting = undefined;
      return link;
    },
    /** Dropped with whoever signs out: it was meant for them. */
    clear: () => void (waiting = undefined),
    watch(onLink: () => void) {
      listener = onLink;
      return () => {
        if (listener === onLink) listener = undefined;
      };
    },
  };
}
export const links = linkInbox();

/** What a tab has been asked to open, by whoever isn't on it. */
function placeRequests() {
  const waiting = new Map<TabName, Place>();
  const listeners = new Map<TabName, () => void>();
  return {
    ask(place: Place) {
      if (!place.routes && !place.sheet) return;
      waiting.set(place.tab, place);
      listeners.get(place.tab)?.();
    },
    take(tab: TabName) {
      const place = waiting.get(tab);
      waiting.delete(tab);
      return place;
    },
    watch(tab: TabName, listener: () => void) {
      listeners.set(tab, listener);
      return () => void listeners.delete(tab);
    },
  };
}
export const places = placeRequests();
