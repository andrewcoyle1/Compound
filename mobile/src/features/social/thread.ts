/** A comment thread: its order, who is hidden, and mentions (`comment_thread.dart`). */
import type { SessionComment } from '@/models/social';
import type { User } from '@/models/user';

import { hasBlocked } from './circle';
import { fullName } from './profile';

/** Leaves out anyone `me` has blocked and what was hidden after reports, unless it is their own, with the replies under them. */
export function visibleComments(comments: readonly SessionComment[], me: User): SessionComment[] {
  const hidden = new Set(comments.filter(({ authorId, hidden: isHidden }) => hasBlocked(me, authorId) || (isHidden && authorId !== me.userId)).map(({ id }) => id));
  return comments.filter(({ id, parentId }) => !hidden.has(id) && !(parentId && hidden.has(parentId)));
}

export type ThreadEntry = { comment: SessionComment; isReply: boolean };

/** Oldest first, each with its replies under it. A reply whose parent is gone stands on its own. */
export function threaded(comments: readonly SessionComment[]): ThreadEntry[] {
  const byDate = [...comments].sort((a, b) => a.dateCreated.getTime() - b.dateCreated.getTime());
  const ids = new Set(byDate.map(({ id }) => id));
  return byDate
    .filter(({ parentId }) => !parentId || !ids.has(parentId))
    .flatMap((root) => [{ comment: root, isReply: false }, ...byDate.filter(({ parentId }) => parentId === root.id).map((comment) => ({ comment, isReply: true }))]);
}

/** Someone who can be mentioned. `handle` is what follows the @: their username, or their first name without one. */
export type Mentionable = { id: string; name: string; handle: string; username?: string };

/** Everyone in reach, each once. A profile comes first, so its name beats the one an old comment kept. */
export function mentionables(people: readonly User[], comments: readonly SessionComment[]): Mentionable[] {
  const found = new Map<string, Mentionable>();
  const add = (id: string, name: string | null | undefined, username?: string) => {
    if (name && !found.has(id)) found.set(id, { id, name, handle: username || name.split(' ')[0]!, ...(username ? { username } : {}) });
  };
  people.forEach((person) => add(person.userId, fullName(person), person.username));
  comments.forEach(({ authorId, authorName }) => add(authorId, authorName));
  return [...found.values()];
}

/** What follows an @ at the end of the draft. */
const mentionQuery = (draft: string) => /(?:^|\s)@([\p{L}0-9_.]+)$/u.exec(draft)?.[1];

/** Up to five people whose first name, whole name or username starts with it. */
export function mentionSuggestions(draft: string, known: readonly Mentionable[], myId: string): Mentionable[] {
  const query = mentionQuery(draft)?.toLowerCase();
  if (!query) return [];
  return known
    .filter(({ id, name, username }) => id !== myId && [name.replace(/\s/g, ''), username].some((text) => text?.toLowerCase().startsWith(query)))
    .slice(0, 5);
}

export function insertMention(draft: string, { handle }: Mentionable): string {
  const query = mentionQuery(draft);
  return query === undefined ? draft : `${draft.slice(0, draft.length - query.length)}${handle} `;
}

/** Whether `text` has `@handle` with nothing of a longer name after it. */
const endsName = (text: string, end: number) => !/^\.?[\p{L}0-9_]/u.test(text.slice(end));

function mentionsOf(text: string, handle: string): [start: number, end: number][] {
  const needle = `@${handle}`;
  const found: [number, number][] = [];
  for (let start = text.indexOf(needle); start >= 0; start = text.indexOf(needle, start + needle.length)) {
    if (endsName(text, start + needle.length)) found.push([start, start + needle.length]);
  }
  return found;
}

/** Whom the text still mentions, of those picked while it was written. */
export const mentionedIds = (text: string, picked: readonly Mentionable[]) => [...new Set(picked.filter(({ handle }) => mentionsOf(text, handle).length > 0).map(({ id }) => id))];

/** The text in pieces, so its mentions can stand out. Comments from before usernames mention by first name. */
export function textParts({ text, mentionedUserIds }: SessionComment, known: readonly Mentionable[]): { text: string; isMention: boolean }[] {
  const names = known.filter(({ id }) => mentionedUserIds.includes(id)).flatMap(({ name, handle }) => [name.split(' ')[0]!, handle]);
  const ranges = [...new Set(names)].flatMap((name) => mentionsOf(text, name)).sort((a, b) => a[0] - b[0]);
  const parts: { text: string; isMention: boolean }[] = [];
  let at = 0;
  for (const [start, end] of ranges) {
    if (start < at) continue;
    if (start > at) parts.push({ text: text.slice(at, start), isMention: false });
    parts.push({ text: text.slice(start, end), isMention: true });
    at = end;
  }
  if (at < text.length) parts.push({ text: text.slice(at), isMention: false });
  return parts;
}
