import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { type Change, applyChanges } from '@/data/changes';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { t } from '@/l10n';
import type { User } from '@/models/user';

import { type FollowState, followState } from './circle';
import { isSearching, rankPeople, searchPeople, suggestPeople } from './people';
import { fullName } from './profile';
import { block, cancelRequest, follow, unblock, unfollow } from './writes';

const noIds: readonly string[] = [];
const nobody: readonly User[] = [];

/** Saves what people do with one another. `failure` is shown if it can't even be kept on the device, and `event` is its name in analytics. */
export function useSocialSave() {
  const { store } = useUserData();
  return async (changes: readonly Change[], failure: string, event?: string): Promise<boolean> => {
    try {
      await applyChanges(store, changes);
      if (event) track(`${event}_Success`);
      return true;
    } catch (error) {
      reportError('Could not save a social change', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      Alert.alert(failure, t('socialTryAgain'));
      return false;
    }
  };
}

/** A save made once: another press while it runs, or while the screen closes after it, does nothing. */
export function useSocialSaveOnce() {
  const save = useSocialSave();
  const isDone = useRef(false);
  return async (changes: readonly Change[], failure: string, event: string): Promise<boolean> => {
    if (isDone.current) return false;
    isDone.current = true;
    isDone.current = await save(changes, failure, event);
    return isDone.current;
  };
}

/** Whom the user follows, and what the button beside a person does. */
export function useFollowing() {
  const { uid, profile } = useUserData();
  const save = useSocialSave();
  const following = useLive(sources.following(profile));
  const requested = valueOf(useLive(sources.sentFollowRequests(uid))) ?? noIds;
  const stateOf = (userId: string): FollowState => followState(profile, requested, userId);
  return {
    following: valueOf(following) ?? nobody,
    isLoading: following.status === 'loading',
    stateOf,
    async pressFollow(person: User) {
      const id = person.userId;
      switch (stateOf(id)) {
        case 'follow':
          void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
          return save(follow(profile, person, new Date()), t('socialFollowFailed'), 'FollowFlow_Follow');
        case 'requested':
          return save(cancelRequest(profile, id), t('socialCancelRequestFailed'), 'FollowFlow_CancelRequest');
        case 'following':
          // Someone private would have to be asked again.
          if (person.isPrivate && !(await confirmed(t('unfollowTitle', { name: fullName(person) ?? t('socialThisPerson') }), t('unfollowPrivateMessage'), t('unfollowButton')))) return false;
          return save(unfollow(profile, id), t('socialUnfollowFailed'), 'FollowFlow_Unfollow');
      }
    },
    async pressBlock(person: User) {
      const name = fullName(person) ?? t('socialUser');
      if (!(await confirmed(t('socialBlockTitle', { name }), t('socialBlockMessage'), t('socialBlock')))) return false;
      return save(block(profile, person.userId, requested.includes(person.userId)), t('socialBlockFailed'), 'SocialProfileView_Block');
    },
    pressUnblock: (person: User) => save(unblock(profile, person.userId), t('socialUnblockFailed'), 'SocialProfileView_Unblock'),
  };
}

export type PeopleSearch = { people: User[]; isLoading: boolean; hasFailed: boolean };

/** How long typing must pause before the server is asked, in milliseconds. */
const pause = 350;

/** Those followed at once, then whoever the server finds. */
export function usePeopleSearch(query: string, following: readonly User[]): PeopleSearch {
  const { profile, store } = useUserData();
  const [answer, setAnswer] = useState<{ query: string; found?: User[] }>();
  // The last answer stays up while the next is on its way.
  const [found, setFound] = useState<User[]>([]);
  useEffect(() => {
    if (!isSearching(query)) return setFound([]);
    let isStale = false;
    const timer = setTimeout(() => {
      searchPeople(store, query, profile).then(
        (people) => {
          if (isStale) return;
          setFound(people);
          setAnswer({ query, found: people });
        },
        (error: unknown) => {
          reportError('Could not search people', error);
          if (!isStale) setAnswer({ query });
        },
      );
    }, pause);
    return () => {
      isStale = true;
      clearTimeout(timer);
    };
    // A profile that changes while searching, as when following someone found, needs no new search.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store, query, profile.userId]);
  const people = useMemo(() => rankPeople(following, found, query), [following, found, query]);
  const isAnswered = answer?.query === query;
  return { people, isLoading: !isAnswered, hasFailed: isAnswered && !answer.found };
}

/** People to follow, asked for once when `isWanted`. None if they can't be read: the rest of the screen does without. */
export function useSuggestions(isWanted: boolean): User[] {
  const { profile, store } = useUserData();
  const [suggested, setSuggested] = useState<User[]>();
  const isAsked = isWanted && !suggested;
  useEffect(() => {
    if (!isAsked) return;
    let isStale = false;
    suggestPeople(store, profile).then(
      (people) => !isStale && setSuggested(people),
      (error: unknown) => {
        reportError('Could not suggest people', error);
        if (!isStale) setSuggested([]);
      },
    );
    return () => {
      isStale = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isAsked, store, profile.userId]);
  return suggested ?? [];
}

