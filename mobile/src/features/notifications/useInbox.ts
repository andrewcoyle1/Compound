import { useMemo } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { type ReceivedNotification, sources } from '@/data/sources';
import type { FollowRequest } from '@/models/social';

import { bellBadge, tabBadge, visibleNotifications } from './inbox';

const noNotifications: readonly ReceivedNotification[] = [];
const noRequests: readonly FollowRequest[] = [];

/** What others have done lately, who asks to follow the user, and what the badges say of it. */
export function useInbox() {
  const { uid, profile } = useUserData();
  const live = useLive(sources.notifications(uid));
  const all = valueOf(live) ?? noNotifications;
  const requests = valueOf(useLive(sources.followRequests(profile))) ?? noRequests;
  return useMemo(() => {
    const visible = visibleNotifications(all, profile);
    return { live, visible, requests, bell: bellBadge(visible, requests.length), tab: tabBadge(visible, requests.length) };
  }, [live, all, requests, profile]);
}
