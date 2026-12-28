import {
  Button, ContentUnavailableView, DisclosureGroup, Group, HStack, Image, List, Menu, Section, Spacer, Text, Toolbar, ToolbarItem, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHint, accessibilityLabel, badge, buttonStyle, contentShape, foregroundStyle, frame, headerProminence, labelStyle, lineLimit, monospacedDigit, navigationTitle, scrollIndicators,
  searchable, shapes,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useMemo, useState } from 'react';

import { track } from '@/data/analytics';
import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { useKept } from '@/data/useKept';
import { dayKeyOf, firstWeekday } from '@/day';
import { Glyph, ListRow, LoadingView, type SymbolName, bareRow, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { SearchFocus, TopBar } from '@/design/views';
import { Challenges } from '@/features/challenges/Challenges';
import { useInbox } from '@/features/notifications/useInbox';
import { formatNumber, t } from '@/l10n';
import type { WorkoutSession } from '@/models/training';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';
import { launchScenario } from '@/sample/scenario';
import { useNow } from '@/useNow';

import { Avatar } from './Avatar';
import { CircleStrip } from './CircleStrip';
import { FeedCard } from './FeedCard';
import { FollowRow, useOpenPerson } from './People';
import { ProfileButton } from './ProfileButton';
import { NextPage } from './ProfileParts';
import { type Member, type Standing, circleMembers, commonName, feed, hasTrainedEnoughToInvite, keepNudges, lastWeek, nudgedToday, standings } from './circle';
import { isSearching } from './people';
import { fullName, profilePicture } from './profile';
import { useFollowing, usePeopleSearch, useSocialSave, useSuggestions } from './usePeople';
import { useShareInvite } from './useInvite';
import { nudge } from './writes';

/** Brings a friend in, or joins one. */
function InviteMenu() {
  const { present } = useNavigation();
  const shareInvite = useShareInvite();
  return (
    <ToolbarItem placement="topBarTrailing">
      <Menu label={t('inviteFriendRow')} systemImage={Symbol.invite} modifiers={[labelStyle('iconOnly')]}>
        <Button label={t('inviteFriendRow')} systemImage={Symbol.share} onPress={() => void shareInvite()} />
        <Button label={t('inviteEnterCode')} systemImage={Symbol.username} onPress={() => present({ sheet: 'inviteCode' })} />
      </Menu>
    </ToolbarItem>
  );
}

/** Opens the notifications, with how many wait. */
function Bell() {
  const { push } = useNavigation();
  const { bell } = useInbox();
  return (
    <ToolbarItem placement="topBarTrailing">
      <Button
        label={t('socialNotificationsButton')}
        systemImage={Symbol.notifications}
        onPress={() => push({ screen: 'notifications' })}
        modifiers={[labelStyle('iconOnly'), badge(bell > 0 ? formatNumber(bell) : undefined)]}
      />
    </ToolbarItem>
  );
}

/** How many workouts of the feed are drawn at a time. */
const pageSize = 10;

/** The user's circle: who has trained, how the week stands, and everyone's workouts. The search field finds people to follow. */
export function SocialScreen() {
  const text = useNativeState(launchScenario() === 'peopleSearch' ? 'a' : '');
  const [typed, setTyped] = useState(() => (launchScenario() === 'peopleSearch' ? 'a' : ''));
  const [requests, setRequests] = useState(0);
  const circle = useCircle();
  const query = typed.trim();
  return (
    <Toolbar modifiers={[navigationTitle(t('tabSocial'))]}>
      <TopBar bar={<Group>{query ? null : <Faces circle={circle} />}</Group>}>
        <SearchFocus requests={requests}>
          <List modifiers={[scrollIndicators('hidden'), headerProminence('increased'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('socialSearchPrompt'), onChange: setTyped })]}>
            {query ? <Results query={query} social={circle.social} /> : <Dashboard circle={circle} onFindPeople={() => setRequests((count) => count + 1)} />}
          </List>
        </SearchFocus>
      </TopBar>
      <Toolbar.Content>
        <ProfileButton />
        <Bell />
        <InviteMenu />
      </Toolbar.Content>
    </Toolbar>
  );
}

const noSessions: readonly WorkoutSession[] = [];
type Circle = ReturnType<typeof useCircle>;

/** The people the user follows, and everything the tab says of them. */
function useCircle() {
  const { uid, profile } = useUserData();
  const social = useFollowing();
  const { following } = social;
  const theirs = useLive(sources.followingSessions(profile));
  const own = valueOf(useLive(sources.sessions(uid))) ?? noSessions;
  const others = valueOf(theirs) ?? noSessions;
  const sessions = useMemo(() => [...own, ...others], [own, others]);
  const today = dayKeyOf(useNow());
  const [kept, keep] = useKept('nudged_user_ids_today');
  const nudged = useMemo(() => nudgedToday(kept, today), [kept, today]);
  const shown = useMemo(() => {
    const week = { today, firstWeekday: firstWeekday() };
    const members = circleMembers(profile, following, sessions, nudged, week);
    return {
      members,
      standings: standings(members.map(({ user }) => user), sessions, week),
      lastWeek: members.length > 0 ? lastWeek(profile, following, sessions, week) : undefined,
      feed: feed(profile, following, sessions),
    };
  }, [profile, following, sessions, nudged, today]);
  return { ...shown, own, social, theirs, today, nudged, keepNudged: (ids: readonly string[]) => keep(keepNudges(today, ids)) };
}

function Faces({ circle: { members, nudged, keepNudged } }: { circle: Circle }) {
  const { profile } = useUserData();
  const { present } = useNavigation();
  const save = useSocialSave();
  if (members.length === 0) return null;
  const press = async ({ user }: Member) => {
    void Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light);
    keepNudged([...nudged, user.userId]);
    // One that couldn't be sent can be tried again.
    if (!(await save(nudge(profile, user.userId, new Date()), t('socialNudgeFailed', { name: commonName(user) ?? t('socialThisPerson') }), 'SocialView_Nudge'))) keepNudged(nudged);
  };
  return <CircleStrip members={members} onNudge={(member) => void press(member)} onSetGoal={profile.weeklySessionGoal === undefined ? () => present({ sheet: 'weeklyGoal' }) : undefined} />;
}

function Dashboard({ circle, onFindPeople }: { circle: Circle; onFindPeople: () => void }) {
  const { profile, live } = useUserData();
  const { present } = useNavigation();
  const [hidesUsername, hideUsername] = useKept('hasDismissedUsernameBanner');
  const [hiddenWeek, hideWeek] = useKept('circleWeeklySummaryDismissedWeekId');
  const [hidesInvite, hideInvite] = useKept('review_prompt_invite_card_dismissed');
  const shareInvite = useShareInvite();
  const showsInvite = !hidesInvite && hasTrainedEnoughToInvite(circle.own);
  const [shown, setShown] = useState(pageSize);
  const { members, feed: entries, standings: table, lastWeek: summary, theirs, today, social } = circle;
  const isLoading = theirs.status === 'loading';
  const suggestions = useSuggestions(!isLoading && entries.length === 0).filter(({ userId }) => social.stateOf(userId) !== 'following');
  const histories = useMemo(() => byAuthor(entries.map(({ session }) => session)), [entries]);
  return (
    <>
      {!profile.username && !hidesUsername ? (
        <Section>
          <Notice text={t('socialPickUsername')} systemImage={Symbol.username} onPress={() => present({ sheet: 'editProfile', opensOn: 'username' })} onDismiss={() => hideUsername('true')} />
        </Section>
      ) : null}
      {summary && hiddenWeek !== today ? (
        <Section>
          <Notice text={t('socialWeeklySummary', summary)} systemImage={Symbol.streak} onDismiss={() => {
              hideWeek(today);
              track('SocialView_WeeklySummary_Dismiss');
            }}
          />
        </Section>
      ) : null}
      {table.length > 0 ? <Leaderboard table={table} /> : null}
      {showsInvite ? (
        <Section>
          <Notice
            text={t('inviteCardTitle')}
            detail={t('inviteCardMessage')}
            systemImage={Symbol.invite}
            onPress={() => {
              hideInvite('true');
              void shareInvite();
            }}
            onDismiss={() => hideInvite('true')}
          />
        </Section>
      ) : null}
      {members.length > 0 ? <Challenges following={social.following} /> : null}
      {entries.slice(0, shown).map(({ session, author }, index) => (
        <FeedCard
          key={`${author.userId}/${session.id}`}
          session={session}
          author={author}
          history={histories.get(author.userId) ?? noSessions}
          title={index === 0 ? t('socialWorkoutFeed') : undefined}
        />
      ))}
      {entries.length > shown ? <NextPage key={shown} onReached={() => setShown((count) => count + pageSize)} /> : null}
      {theirs.status === 'failed' ? (
        <LoadFailure title={t('socialSessionsLoadFailed')} onRetry={live.retry} />
      ) : isLoading ? (
        <LoadingView />
      ) : entries.length === 0 ? (
        <>
          <Section>
            <ContentUnavailableView
              title={t('socialNoActivityTitle')}
              systemImage={Symbol.friends}
              description={t('socialNoActivityMessage')}
              actions={<Button label={t('socialFindPeople')} onPress={onFindPeople} modifiers={[buttonStyle('borderedProminent')]} />}
            />
          </Section>
          {suggestions.length > 0 ? <PeopleSection people={suggestions} social={social} /> : null}
        </>
      ) : null}
    </>
  );
}

/** Each author's workouts in the feed, to tell a record by. */
function byAuthor(sessions: readonly WorkoutSession[]): Map<string, WorkoutSession[]> {
  const found = new Map<string, WorkoutSession[]>();
  for (const session of sessions) found.set(session.authorId, [...(found.get(session.authorId) ?? []), session]);
  return found;
}

/** A line the user can put away. */
const Notice = ({ text, detail, systemImage, onPress, onDismiss }: { text: string; detail?: string; systemImage: SymbolName; onPress?: () => void; onDismiss: () => void }) => (
  <HStack spacing={Spacing.m}>
    {onPress ? (
      <Button onPress={onPress} modifiers={[buttonStyle('plain')]}>
        <HStack modifiers={[contentShape(shapes.rectangle())]}>
          <ListRow title={text} subtitle={detail} systemImage={systemImage} />
        </HStack>
      </Button>
    ) : (
      <ListRow title={text} systemImage={systemImage} />
    )}
    <Button
      label={t('socialDismiss')}
      systemImage={Symbol.close}
      onPress={onDismiss}
      modifiers={[labelStyle('iconOnly'), buttonStyle('plain'), foregroundStyle(Ink.secondary), frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}
    />
  </HStack>
);

/** The week's table, folded under the user's own place. */
function Leaderboard({ table }: { table: readonly Standing[] }) {
  const { uid } = useUserData();
  const [isOpen, setIsOpen] = useState(true);
  const place = table.find(({ user }) => user.userId === uid)?.place;
  const isUnplaced = table.every((row) => row.place === undefined);
  return (
    <Section>
      <DisclosureGroup isExpanded={isOpen} onIsExpandedChange={setIsOpen}>
        <DisclosureGroup.Label>
          <HStack modifiers={[accessibilityElement('combine')]}>
            <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary)]}>{t('socialThisWeek')}</Text>
            <Spacer />
            {place ? <Text modifiers={[Type.rowDetailStrong, monospacedDigit(), foregroundStyle(Ink.secondary)]}>{t('socialRankValue', { rank: place })}</Text> : null}
          </HStack>
        </DisclosureGroup.Label>
        {isUnplaced ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('socialNoOneTrained')}</Text> : table.map((row) => <StandingRow key={row.user.userId} row={row} />)}
      </DisclosureGroup>
    </Section>
  );
}

function StandingRow({ row: { user, sessions, goal, place } }: { row: Standing }) {
  const { uid } = useUserData();
  const open = useOpenPerson();
  const name = user.userId === uid ? t('socialYou') : (commonName(user) ?? t('socialUnknown'));
  const figure = [Type.rowDetailStrong, monospacedDigit(), foregroundStyle(Ink.secondary)];
  return (
    <Button
      onPress={() => open(user.userId)}
      modifiers={[
        buttonStyle('plain'), accessibilityElement('ignore'), accessibilityHint(t('socialOpensProfile')),
        accessibilityLabel(place ? t('socialStandingLabel', { rank: place, name, sessions, goal }) : `${name}, ${formatNumber(sessions)}/${formatNumber(goal)}`),
      ]}>
      <HStack spacing={Spacing.m} modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        <Text modifiers={[...figure, frame({ minWidth: Spacing.xl })]}>{place ? formatNumber(place) : ' '}</Text>
        <Avatar url={profilePicture(user)} name={fullName(user) ?? user.displayName} size={ControlSize.thumbnail} />
        <Text modifiers={[Type.rowTitle, lineLimit(1)]}>{name}</Text>
        {place === 1 ? <Glyph name={Symbol.leader} size={IconSize.small} style={Colors.metric.workouts} /> : null}
        <Spacer />
        <Text modifiers={figure}>{`${formatNumber(sessions)}/${formatNumber(goal)}`}</Text>
      </HStack>
    </Button>
  );
}

type Social = ReturnType<typeof useFollowing>;

const PeopleSection = ({ people, social }: { people: readonly User[]; social: Social }) => (
  <Section title={t('socialPeople')}>
    {people.map((person) => (
      <FollowRow key={person.userId} person={person} social={social} />
    ))}
  </Section>
);

function Results({ query, social }: { query: string; social: Social }) {
  const shareInvite = useShareInvite();
  const { people, isLoading, hasFailed } = usePeopleSearch(query, social.following);
  // An @ alone asks for nothing yet.
  if (!isSearching(query)) return <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), ...bareRow]}>{t('socialSearchHint')}</Text>;
  return (
    <>
      {hasFailed ? (
        <Section>
          <HStack spacing={Spacing.m}>
            <Image systemName={Symbol.warning} modifiers={[Type.rowTitle, foregroundStyle(Colors.warning)]} />
            <Text modifiers={[Type.rowDetail]}>{t('socialSearchFailed')}</Text>
          </HStack>
        </Section>
      ) : null}
      {people.length > 0 ? (
        <PeopleSection people={people} social={social} />
      ) : isLoading ? (
        <LoadingView />
      ) : hasFailed ? null : (
        <ContentUnavailableView
          title={t('searchNoResults', { query })}
          systemImage={Symbol.search}
          actions={<QuietButton label={t('inviteFriendRow')} onPress={() => void shareInvite()} />}
        />
      )}
    </>
  );
}
