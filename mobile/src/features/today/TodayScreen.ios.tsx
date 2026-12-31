import { Button, HStack, Menu, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { background, buttonStyle, contentShape, foregroundStyle, frame, labelStyle, navigationTitle, padding, shapes, toolbarTitleDisplayMode } from '@expo/ui/swift-ui/modifiers';
import { router, useIsFocused } from 'expo-router';
import { type ReactNode, useMemo, useState } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { addDays } from '@/day';
import { Chevron, ListRowButton, LoadingView, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, StageSize, Travel, Type } from '@/design/tokens';
import { Entrance, Ribbon, StageScreen } from '@/design/views';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { useReminderOffer } from '@/features/notifications/useReminderOffer';
import { useLogMeal } from '@/features/nutrition/useLogMeal';
import { Avatar } from '@/features/social/Avatar';
import { ProfileButton } from '@/features/social/ProfileButton';
import { profilePicture } from '@/features/social/profile';
import { useStartWorkout } from '@/features/workout/useStartWorkout';
import { locale, t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { scenarioMoment } from '@/sample/scenario';
import { useTour } from '@/sample/useTour';

import type { Logs, trainedToday } from './day';
import { MomentStage } from './MomentStage';
import { ribbonMoment } from './momentText';
import { type Moment, momentsBehind, opensOn } from './moments';
import { useToday } from './useToday';
import { WeekCard } from './WeekCard';
import { weeklyReview } from './weeklyReview';

const symbols: Record<Moment['kind'], SymbolName> = {
  checkIn: Symbol.weeklyReview,
  weighIn: Symbol.scaleWeight,
  meals: Symbol.meal,
  nextMeal: Symbol.meal,
  workout: Symbol.workout,
  program: Symbol.workout,
  rest: Symbol.restDay,
  break: Symbol.pause,
  health: Symbol.health,
  steps: Symbol.steps,
};

/** The user's own day: its moments along the top, the one that matters now filling the stage, then friends and the week. */
export function TodayScreen() {
  const { present } = useNavigation();
  const logMeal = useLogMeal();
  const { startEmpty } = useStartWorkout();
  const today = useToday();
  const title = today.shown?.isNew ? t('todayFirstDay') : new Date(`${today.today}T12:00`).toLocaleDateString(locale, { weekday: 'long' });
  return (
    <Toolbar modifiers={[navigationTitle(title.charAt(0).toLocaleUpperCase(locale) + title.slice(1)), toolbarTitleDisplayMode('inlineLarge')]}>
      <TodayContent today={today} />
      <Toolbar.Content>
        {/* Trailing first: Expo adds each item to the left of the one before. */}
        <ProfileButton />
        <ToolbarItem placement="topBarTrailing">
          <Menu label={t('todayLogMenu')} systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
            <Button label={t('nutritionLogMeal')} systemImage={Symbol.meal} onPress={() => logMeal(new Date())} />
            <Button label={t('logWeightTitle')} systemImage={Symbol.scaleWeight} onPress={() => present({ sheet: 'logWeight' })} />
            <Button label={t('startEmptyWorkout')} systemImage={Symbol.workout} onPress={startEmpty} />
          </Menu>
        </ToolbarItem>
        <AskCoachItem about={{ kind: 'today' }} />
      </Toolbar.Content>
    </Toolbar>
  );
}

function TodayContent({ today }: { today: ReturnType<typeof useToday> }) {
  const { push } = useNavigation();
  const { isUnderWay } = useStartWorkout();
  /** What was tapped, for as long as it is that day. */
  const [picked, setPicked] = useState<{ day: string; id: string; /** Whether it is later in the day than the one before it. */ isLater: boolean }>();
  const { shown } = today;
  useReminderOffer('streak', { isHere: useIsFocused(), weeks: shown?.streak.weeks });

  if (today.status === 'failed') return <LoadFailure title={t('todayLoadFailure')} />;
  if (!shown) return <LoadingView />;
  const { moments, workout } = shown;
  const isTraining = workout.kind === 'planned' && isUnderWay(workout.plan);
  const moment =
    moments.find(({ id }) => picked?.day === today.today && id === picked.id) ??
    (picked ? undefined : moments.find(({ kind }) => kind === scenarioMoment())) ??
    opensOn(moments, { ...shown, isUnderWay: isTraining }, shown.now);
  if (!moment) return <LoadingView />;

  const pick = (id: string, isLater: boolean) => setPicked({ day: today.today, id, isLater });
  // It comes from the side its circle is on.
  const from = !picked ? 0 : picked.isLater ? Travel.stage : -Travel.stage;
  const stage = (
    <Day moments={moments} moment={moment} from={from} onPick={pick}>
      <MomentStage moment={moment} today={{ ...shown, setStepGoal: today.setStepGoal, dismissStarter: today.dismissStarter }} />
    </Day>
  );
  return (
    <StageScreen stage={stage}>
      {today.showsReview ? <LastWeek logs={shown.logs} week={addDays(shown.thisWeek, -7)} onOpen={today.openReview} /> : null}
      {today.pulse ? <FriendsRow friends={today.friends} line={today.pulse} /> : null}
      {today.showsStrava ? (
        <Section
          header={
            <HStack>
              <Text>{t('todayGetStartedShort')}</Text>
              <Spacer />
              <Button label={t('todayStarterHide')} onPress={today.dismissStarter} modifiers={[Type.rowDetail, buttonStyle('borderless')]} />
            </HStack>
          }>
          <ListRowButton title={t('stravaOfferConnect')} systemImage={Symbol.cardio} onPress={() => push({ screen: 'settings', page: 'integrations' })} />
        </Section>
      ) : null}
      {shown.isNew && today.followsNobody ? (
        <Section>
          <ListRowButton title={t('todayFindPeople')} systemImage={Symbol.friends} onPress={() => router.navigate('/social')} />
        </Section>
      ) : null}
      {shown.isNew ? null : <WeekCard streak={shown.streak} today={today.today} />}
    </StageScreen>
  );
}

type DayProps = { moments: readonly Moment[]; moment: Moment; /** How far from its place the stage comes in. */ from: number; onPick: (id: string, isLater: boolean) => void; children: ReactNode };

/** The day's circles, over the picked one's stage. */
function Day({ moments, moment, from, onPick, children }: DayProps) {
  const place = (one: string) => moments.findIndex(({ id }) => id === one);
  const pick = (id: string) => onPick(id, place(id) > place(moment.id));
  // The first stop leaves time for the screen to load.
  useTour('todayMotion', (['nextMeal', 'steps', 'weighIn', 'meals', 'workout'] as const).map((kind, stop) => [
    9000 + stop * 2000,
    () => {
      const next = moments.find((one) => one.kind === kind);
      if (next) pick(next.id);
    },
  ]));
  return (
    <VStack spacing={0} modifiers={[padding({ top: Spacing.m }), frame({ maxWidth: StageSize.maxWidth })]}>
      <HStack modifiers={[padding({ horizontal: Spacing.m })]}>
        <Ribbon moments={moments.map((one) => ribbonMoment(one, symbols))} selected={moment.id} behind={momentsBehind(moments)} onPick={pick} />
      </HStack>
      <Entrance key={moment.id} from={from}>
        {children}
      </Entrance>
    </VStack>
  );
}

/** What last week came to, while its review hasn't been opened. */
function LastWeek({ logs, week, onOpen }: { logs: Logs; week: string; onOpen: () => void }) {
  const { push } = useNavigation();
  const { sessionCount, goal, personalRecords } = useMemo(() => weeklyReview({ ...logs, exercises: [] }, week, new Date()), [logs, week]);
  const figures = [t('todayWorkoutsOfGoal', { sessions: sessionCount, goal }), ...(personalRecords.length > 0 ? [t('programPrCount', { count: personalRecords.length })] : [])];
  return (
    <Section title={t('todayLastWeek')}>
      <ListRowButton
        title={figures.join(' · ')}
        subtitle={t('weeklyReviewReady')}
        systemImage={Symbol.weeklyReview}
        onPress={() => {
          onOpen();
          push({ screen: 'weeklyReview', week });
        }}
      />
    </Section>
  );
}

const facesShown = 3;

/** Who trained today, by their faces. */
function FriendsRow({ friends, line }: { friends: ReturnType<typeof trainedToday>; line: string }) {
  return (
    <Section>
      <Button onPress={() => router.navigate('/social')} modifiers={[buttonStyle('plain')]}>
        <HStack spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
          <HStack spacing={-Spacing.s}>
            {friends.slice(0, facesShown).map(({ user, name }) => (
              // A ring of the card's own color, so one face stands clear of the next.
              <HStack key={user.userId} modifiers={[padding({ all: Spacing.xxs }), background(Colors.surface, shapes.circle())]}>
                <Avatar url={profilePicture(user)} name={name} size={ControlSize.thumbnail} />
              </HStack>
            ))}
          </HStack>
          <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
            <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Ink.primary)]}>{line}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('todaySayWellDone')}</Text>
          </VStack>
          <Chevron />
        </HStack>
      </Button>
    </Section>
  );
}
