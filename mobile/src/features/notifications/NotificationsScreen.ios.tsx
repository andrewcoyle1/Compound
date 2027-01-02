import { Button, ContentUnavailableView, HStack, List, Section, SwipeActions, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityValue, buttonStyle, contentShape, controlSize, disabled, foregroundStyle, frame, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, shapes, zIndex,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useEffect, useMemo, useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { nothing } from '@/data/live';
import { type ReceivedNotification, notificationPage, sources } from '@/data/sources';
import { bordered, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { Avatar } from '@/features/social/Avatar';
import { FollowButton } from '@/features/social/People';
import { useFollowing, useSocialSave } from '@/features/social/usePeople';
import { timeAgo } from '@/format';
import { t } from '@/l10n';
import type { FollowRequest } from '@/models/social';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { type NotificationGroup, actorsOf, answerRequest, deleteNotifications, groupNotifications, groupTitle, markRead, visibleNotifications } from './inbox';
import { useInbox } from './useInbox';

/** What others have done, and who asks to follow the user. */
export function NotificationsScreen() {
  const { uid, profile } = useUserData();
  const save = useSocialSave();
  const { live, requests } = useInbox();
  const [limit, setLimit] = useState(notificationPage);
  const more = useWhileShown(limit > notificationPage ? sources.notifications(uid, limit) : nothing<ReceivedNotification>('more'));
  const newest = valueOf(live);
  // The first page stays up while more are on their way.
  const [older, setOlder] = useState<ReceivedNotification[]>();
  const read = limit > notificationPage ? valueOf(more) : undefined;
  if (read && read !== older) setOlder(read);
  const all = (limit > notificationPage ? older : undefined) ?? newest;

  // Being here is reading them. What was new stays marked until the screen closes, or it would never be seen.
  const [fresh, setFresh] = useState<ReadonlySet<string>>(() => new Set());
  useEffect(() => {
    const unread = (all ?? []).filter(({ isRead }) => !isRead).map(({ id }) => id);
    if (unread.length === 0) return;
    setFresh((seen) => new Set([...seen, ...unread]));
    void save(markRead(uid, unread), t('inboxLoadFailedTitle'));
    // The save is made anew on each render.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [all, uid]);

  const groups = useMemo(() => groupNotifications(visibleNotifications(all ?? [], profile)), [all, profile]);
  const social = useFollowing();
  const followers = groups.filter(({ newest: one }) => one.type === 'follow' && one.actorId !== uid).map(({ newest: one }) => one.actorId);
  // Whether following back needs asking depends on their profile as it is now.
  const people = valueOf(useWhileShown(sources.people([...new Set(followers)].sort())));
  const isEmpty = groups.length === 0;
  return (
    <List modifiers={[navigationTitle(t('inboxTitle')), navigationBarTitleDisplayMode('inline'), scrollIndicators('hidden')]}>
      {requests.length > 0 ? (
        <Section title={t('inboxFollowRequests')}>
          {requests.map((request) => (
            <RequestRow key={request.requesterId} request={request} />
          ))}
        </Section>
      ) : null}
      {live.status === 'failed' ? (
        <LoadFailure title={t('inboxLoadFailedTitle')} />
      ) : !all ? (
        <LoadingView />
      ) : isEmpty && requests.length === 0 ? (
        <ContentUnavailableView title={t('inboxEmptyTitle')} systemImage={Symbol.notifications} description={t('inboxEmptyMessage')} />
      ) : (
        <Section>
          {groups.map((group) => (
            <GroupRow
              key={group.newest.id}
              group={group}
              isUnread={group.members.some(({ id, isRead }) => !isRead || fresh.has(id))}
              onOpened={() => setFresh((seen) => new Set([...seen].filter((id) => !group.members.some((member) => member.id === id))))}
              follower={group.newest.type === 'follow' ? people?.find(({ userId }) => userId === group.newest.actorId) : undefined}
              social={social}
            />
          ))}
          {all.length >= limit || more.status !== 'ready' ? (
            <Button label={t('inboxLoadMore')} onPress={() => (more.status === 'failed' ? more.retry() : setLimit(all.length + notificationPage))} modifiers={[disabled(more.status === 'loading')]} />
          ) : null}
        </Section>
      )}
    </List>
  );
}

function RequestRow({ request: { requesterId, requesterName, requesterImageUrl } }: { request: FollowRequest }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const save = useSocialSave();
  const answer = (accept: boolean) => {
    if (accept) void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium);
    void save([answerRequest(uid, requesterId, accept)], t('inboxAnswerFailed'), 'NotificationsView_RespondToFollowRequest');
  };
  return (
    <VStack alignment="leading" spacing={Spacing.s}>
      <Button onPress={() => push({ screen: 'person', userId: requesterId })} modifiers={[buttonStyle('plain')]}>
        <HStack spacing={Spacing.m} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' }), contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
          <Avatar url={requesterImageUrl} name={requesterName} size={ControlSize.thumbnail} />
          <VStack alignment="leading" spacing={Spacing.xxs}>
            <Text modifiers={[Type.rowTitle]}>{requesterName}</Text>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('inboxWantsToFollow')}</Text>
          </VStack>
        </HStack>
      </Button>
      <HStack spacing={Spacing.s}>
        <Answer title={t('inboxAccept')} isPrimary onPress={() => answer(true)} />
        <Answer title={t('inboxDecline')} onPress={() => answer(false)} />
      </HStack>
    </VStack>
  );
}

const Answer = ({ title, isPrimary, onPress }: { title: string; isPrimary?: boolean; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[...(isPrimary ? [buttonStyle('borderedProminent')] : bordered), controlSize('regular')]}>
    <Text modifiers={[Type.rowDetailStrong, frame({ maxWidth: Infinity }), foregroundStyle(isPrimary ? Colors.onAccent : Ink.primary)]}>{title}</Text>
  </Button>
);

type GroupRowProps = { group: NotificationGroup; isUnread: boolean; onOpened: () => void; follower?: User; social: ReturnType<typeof useFollowing> };

function GroupRow({ group, isUnread, onOpened, follower, social }: GroupRowProps) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const save = useSocialSave();
  const now = useNow();
  const { newest } = group;
  const open = () => {
    onOpened();
    const { type, actorId, sessionId, sessionAuthorId, challengeId, shareId } = newest;
    switch (type) {
      case 'follow':
      case 'followAccepted':
      case 'nudge':
        return push({ screen: 'person', userId: actorId });
      case 'like':
      case 'comment':
      case 'mention':
        push({ screen: 'workoutDetail', sessionId, ...(sessionAuthorId === uid ? {} : { authorId: sessionAuthorId }) });
        if (type !== 'like') push({ screen: 'comments', sessionId, authorId: sessionAuthorId });
        return undefined;
      case 'challenge_complete':
      case 'challenge_added':
        return challengeId ? push({ screen: 'challenge', challengeId }) : undefined;
      case 'share':
        return shareId ? push({ screen: 'sharedItem', shareId }) : undefined;
    }
  };
  return (
    <SwipeActions>
      <HStack spacing={Spacing.m}>
        <Button onPress={open} modifiers={[buttonStyle('plain'), ...(isUnread ? [accessibilityValue(t('inboxUnread'))] : [])]}>
          <HStack spacing={Spacing.m} modifiers={[frame({ maxWidth: Infinity, minHeight: ControlSize.row, alignment: 'leading' }), contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
            <Faces people={actorsOf(group).slice(0, 3)} />
            <VStack alignment="leading" spacing={Spacing.xxs}>
              <Text modifiers={[isUnread ? Type.rowDetailStrong : Type.rowDetail]}>{groupTitle(group)}</Text>
              <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{timeAgo(newest.dateCreated, now)}</Text>
            </VStack>
          </HStack>
        </Button>
        {follower ? <FollowButton state={social.stateOf(follower.userId)} onPress={() => void social.pressFollow(follower)} /> : null}
      </HStack>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe>
        <Button label={t('inboxDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => void save(deleteNotifications(uid, group), t('inboxDeleteFailed'), 'NotificationsView_DeleteNotification')} />
      </SwipeActions.Actions>
    </SwipeActions>
  );
}

/** Up to three overlapping, the latest on top. The title names them. */
const Faces = ({ people }: { people: readonly { actorName: string; actorImageUrl?: string }[] }) => (
  <HStack spacing={-Spacing.l}>
    {people.map(({ actorName, actorImageUrl }, index) => (
      <HStack key={index} modifiers={[zIndex(-index)]}>
        <Avatar url={actorImageUrl} name={actorName} size={ControlSize.thumbnail} />
      </HStack>
    ))}
  </HStack>
);
