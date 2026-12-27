import { Button, HStack, Image, Menu, Section, ShareLink, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHint, accessibilityLabel, accessibilityValue, buttonStyle, contentShape, foregroundStyle, frame, listRowSeparator, monospacedDigit, shapes,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { type ReactNode, memo } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { firstWeekday } from '@/day';
import type { SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { WorkoutSummary } from '@/features/history/WorkoutSummary';
import { prebuiltWorkouts } from '@/features/library/prebuilt';
import { ShareImageItems } from '@/features/sharing/ShareWorkout';
import { webLink } from '@/features/sharing/shareCard';
import { useSaveAsWorkout } from '@/features/workoutEditor/useSaveAsWorkout';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';

import { Avatar } from './Avatar';
import { useOpenPerson } from './People';
import { fullName, profilePicture } from './profile';
import { shareSummary } from './share';
import { useSocialSave } from './usePeople';
import { likeSession } from './writes';

type FeedCardProps = {
  session: WorkoutSession;
  author: User;
  /** Its author's other workouts, to tell a record by. */
  history: readonly WorkoutSession[];
  title?: string;
};

/** A workout as other people see it: whose it is, what was done, and what can be said of it. */
export const FeedCard = memo(function FeedCard({ session, author, history, title }: FeedCardProps) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const open = useOpenPerson();
  const isMine = session.authorId === uid;
  return (
    <Section title={title}>
      <Button onPress={() => open(author.userId)} modifiers={[buttonStyle('plain'), accessibilityHint(t('socialOpensProfile')), listRowSeparator('hidden')]}>
        <HStack spacing={Spacing.m} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' }), contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
          <Avatar url={profilePicture(author)} name={fullName(author) ?? author.displayName} size={ControlSize.thumbnail} />
          <VStack alignment="leading" spacing={Spacing.xxs}>
            <Text modifiers={[Type.rowDetailStrong]}>{fullName(author) ?? author.displayName ?? t('socialUnknown')}</Text>
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{format.shortDateTime(session.dateCreated)}</Text>
          </VStack>
        </HStack>
      </Button>
      <Button
        onPress={() => push({ screen: 'workoutDetail', sessionId: session.id, ...(isMine ? {} : { authorId: session.authorId }) })}
        modifiers={[buttonStyle('plain'), accessibilityHint(t('socialOpensWorkout'))]}>
        <WorkoutSummary session={session} history={history} firstWeekday={firstWeekday()} isInFeed hidesNote={!isMine} />
      </Button>
      <Actions session={session} author={author} history={history} isMine={isMine} />
    </Section>
  );
});

const Action = ({ systemImage, text, isOn = false }: { systemImage: SymbolName; text?: string; isOn?: boolean }) => (
  <HStack
    spacing={Spacing.xs}
    modifiers={[Type.rowDetail, foregroundStyle(isOn ? Colors.accent : Ink.secondary), frame({ maxWidth: Infinity, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
    <Image systemName={systemImage} modifiers={[Type.rowTitle]} />
    {text ? <Text modifiers={[monospacedDigit()]}>{text}</Text> : null}
  </HStack>
);

function Actions({ session, author, history, isMine }: Omit<FeedCardProps, 'title'> & { isMine: boolean }) {
  const { uid, profile } = useUserData();
  const { push, present } = useNavigation();
  const save = useSocialSave();
  const saveAsWorkout = useSaveAsWorkout();
  const own = valueOf(useLive(sources.workouts(uid)));
  // Someone else's own plan can't be read, so it isn't offered.
  const plan = [...(own ?? []), ...prebuiltWorkouts()].find(({ workoutId }) => workoutId === session.workoutTemplateId);
  const summary = shareSummary(session);
  const link = webLink(session, author);
  const likes = session.likedByUserIds.length;
  const isLiked = session.likedByUserIds.includes(uid);
  const like = () => {
    if (!isLiked) void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    void save(likeSession(profile, session, !isLiked, new Date()), t('likeFailed'), isLiked ? 'WorkoutSessionRow_Unlike' : 'WorkoutSessionRow_Like');
  };
  const button = (label: string) => [buttonStyle('plain'), accessibilityLabel(label)];
  const more: ReactNode = <Action systemImage={Symbol.more} />;
  return (
    <HStack spacing={0}>
      <Button onPress={like} modifiers={[...button(t(isLiked ? 'socialUnlike' : 'socialLike')), accessibilityValue(t('socialLikes', { count: likes }))]}>
        <Action systemImage={isLiked ? Symbol.isLiked : Symbol.like} text={formatNumber(likes)} isOn={isLiked} />
      </Button>
      <Button onPress={() => push({ screen: 'comments', sessionId: session.id, authorId: session.authorId })} modifiers={button(t('socialComments'))}>
        <Action systemImage={Symbol.comment} />
      </Button>
      <ShareLink item={link ?? summary} message={link && summary} modifiers={button(t('shareWorkout'))}>
        <Action systemImage={Symbol.share} />
      </ShareLink>
      <Menu label={more} modifiers={button(t('socialMoreActions'))}>
        <Button label={t('saveAsTemplate')} systemImage={Symbol.importFile} onPress={() => void saveAsWorkout(session)} />
        {plan ? <Button label={t('shareWithFriends')} systemImage={Symbol.send} onPress={() => present({ sheet: 'sendToFriends', plan: { kind: 'template', payload: plan } })} /> : null}
        <Menu label={t('shareImage')} systemImage={Symbol.photo}>
          <ShareImageItems session={session} author={author} history={history} />
        </Menu>
        {isMine ? null : (
          <Button label={t('reportWorkoutMenu')} systemImage={Symbol.report} onPress={() => present({ sheet: 'report', type: 'session', id: session.id, authorId: session.authorId })} />
        )}
      </Menu>
    </HStack>
  );
}
