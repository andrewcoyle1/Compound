/** Finding people: by name or username, and whom to suggest (`social_repository.dart`, `people_search_bloc.dart`). */
import { type DocumentStore, type Query, reportError } from '@/data/store';
import { paths } from '@/data/sources';
import { type User, user } from '@/models/user';
import { normalized, search } from '@/search';

import { hasBlocked } from './circle';
import { firstName, fullName } from './profile';

async function readPeople(store: DocumentStore, query: Omit<Query, 'collection'>, me: User): Promise<User[]> {
  const found = await store.readAll({ collection: paths.publicProfiles, ...query });
  return found.flatMap(({ path, data }) => {
    try {
      const person = user.decode(data);
      return person.userId === me.userId || hasBlocked(me, person.userId) ? [] : [person];
    } catch (error) {
      reportError(`Could not read ${path}`, error);
      return [];
    }
  });
}

const once = (people: readonly User[]) => [...new Map(people.map((person) => [person.userId, person])).values()];

/** The prefixes to look for: a username's, and a first name's unless an @ says it is a username. A surname typed after it only ranks what is found. */
export function searchPrefixes(query: string): { username?: string; name?: string } {
  const text = query.trim();
  const first = text.split(/\s/)[0]!;
  const username = text.replace(/^@/, '').toLowerCase();
  return {
    ...(/^[a-z0-9_.]{1,20}$/.test(username) ? { username } : {}),
    ...(text && !text.startsWith('@') ? { name: first[0]!.toUpperCase() + first.slice(1) } : {}),
  };
}

/** Asks the server for people whose first name or username starts with the query. */
export async function searchPeople(store: DocumentStore, query: string, me: User): Promise<User[]> {
  const { username, name } = searchPrefixes(query);
  const startingWith = (field: string, prefix: string | undefined) => (prefix ? readPeople(store, { where: [[field, 'starts-with', prefix]], limit: 20 }, me) : []);
  const found = await Promise.all([startingWith(user.keys.username, username), startingWith(user.keys.submittedFirstName, name)]);
  return once(found.flat());
}

export const isSearching = (query: string) => normalized(query) !== '';

/** The people followed, then those the server found, the best match first. */
export const rankPeople = (following: readonly User[], found: readonly User[], query: string) =>
  search(once([...following, ...found]), query, (person) => [[firstName(person), fullName(person), person.username]]);

const suggested = 10;

/** The newest accounts that aren't private, for someone who follows nobody yet. */
export async function suggestPeople(store: DocumentStore, me: User): Promise<User[]> {
  const { followingIds = [], blockedUserIds = [] } = me;
  const newest = await readPeople(store, { newestFirstBy: user.keys.creationDate, limit: suggested + 1 + followingIds.length + blockedUserIds.length }, me);
  return newest.filter(({ userId, isPrivate }) => !isPrivate && !followingIds.includes(userId)).slice(0, suggested);
}
