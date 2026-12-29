import { Button, ContentUnavailableView, Divider, Menu, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { background, labelStyle, navigationTitle, padding, shapes, toolbarTitleDisplayMode } from '@expo/ui/swift-ui/modifiers';
import { router, useIsFocused } from 'expo-router';
import { type ReactNode, useMemo, useState } from 'react';

import { planDayTarget } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Radius, Spacing, Travel } from '@/design/tokens';
import { CalendarStrip, type DayMarker, Entrance, PlateGrid, PlatesScreen, TopBar } from '@/design/views';
import * as format from '@/format';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { useHealthImport } from '@/features/health/useHealth';
import { useReminderOffer } from '@/features/notifications/useReminderOffer';
import { ProfileButton } from '@/features/social/ProfileButton';
import { mealMacros } from '@/features/today/day';
import { mealNames } from '@/features/today/momentText';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { scenarioDay, scenarioTime } from '@/sample/scenario';
import { useTour } from '@/sample/useTour';
import { useNow } from '@/useNow';

import { DayFoot } from './DayFoot';
import { justLogged, useJustLogged } from './justLogged';
import { copied, timeOnDay } from './logMeal';
import { type CalorieDay, calorieDays, mealToRepeat, mealsOnDay, totalsOf } from './mealDay';
import { useMealDraft } from './mealDraft';
import { GhostPlate, MealPlate } from './Plates';
import { dayTitle, foodNames, lastWeekTitle } from './text';
import { useFoodLog } from './useFoodLog';
import { useLogMeal } from './useLogMeal';
import { useMealActions } from './useMealActions';

/** The Nutrition tab: a day's meals as cards, over what the day has left and the ways to log. */
export function NutritionScreen() {
  const now = scenarioTime(useNow());
  const today = dayKeyOf(now);
  // Nothing picked is today, so a tab left open overnight moves on with it.
  const [picked, setPicked] = useState<string | undefined>(() => scenarioDay(today));
  /** Which side the day's cards come in from. At first they rise. */
  const [from, setFrom] = useState<number>();
  const [isCalendarOpen, setIsCalendarOpen] = useState(false);
  const { push, present } = useNavigation();
  const day = picked ?? today;
  const isHere = useIsFocused();
  // One question at a time: the system's about Apple Health comes first.
  const isImported = useHealthImport('nutrition', isHere);
  useReminderOffer('meal', { isHere: isHere && isImported });
  const pick = (next: string) => {
    if (next === day) return;
    setFrom(next > day ? Travel.plate : -Travel.plate);
    setPicked(next === today ? undefined : next);
  };
  return (
    <Toolbar modifiers={[navigationTitle(dayTitle(day, today)), toolbarTitleDisplayMode('inlineLarge')]}>
      <NutritionContent now={now} today={today} day={day} from={from} onDayChange={pick} isCalendarOpen={isCalendarOpen} onCalendarOpenChange={setIsCalendarOpen} />
      <Toolbar.Content>
        {/* Trailing first: Expo adds each item to the left of the one before. */}
        <ProfileButton />
        <ToolbarItem placement="topBarTrailing">
          <Menu label={t('programMore')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
            <Button label={t('nutritionOverviewTitle')} systemImage={Symbol.nutrition} onPress={() => push({ screen: 'nutritionOverview', day })} />
            <Button label={t('nutritionTimelineActions')} systemImage={Symbol.duplicate} onPress={() => present({ sheet: 'timelineActions', day })} />
            <Button label={t('nutritionCustomizeFoodLog')} systemImage={Symbol.settings} onPress={() => push({ screen: 'settings', page: 'foodLog' })} />
          </Menu>
        </ToolbarItem>
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('calendarShow')} systemImage={Symbol.calendar} onPress={() => setIsCalendarOpen(true)} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
        <AskCoachItem about={{ kind: 'nutrition_day', date: day, title: format.date(startOfDay(day)) }} />
      </Toolbar.Content>
    </Toolbar>
  );
}

type NutritionContentProps = {
  now: Date;
  today: string;
  day: string;
  from?: number;
  onDayChange: (day: string) => void;
  isCalendarOpen: boolean;
  onCalendarOpenChange: (isOpen: boolean) => void;
};

function NutritionContent({ now, today, day, from, onDayChange, isCalendarOpen, onCalendarOpenChange }: NutritionContentProps) {
  const { uid } = useUserData();
  const { push, pop } = useNavigation();
  const logMeal = useLogMeal();
  const { copyDay, log } = useMealActions();
  const draft = useMealDraft();
  const logged = useLive(sources.meals(uid));
  const plan = useLive(sources.dietPlan(uid));
  const settings = useFoodLog();
  /** The meal logged from a ghost, which its card takes the place of. */
  const [poured, setPoured] = useState<string>();
  const arrived = useJustLogged();
  const meals = valueOf(logged);
  const dietPlan = valueOf(plan);
  const markers = useMemo(() => calorieDays(meals ?? [], dietPlan).map(markerOf), [meals, dietPlan]);

  const change = (next: string) => {
    // It has poured in once: coming back to its day, it comes in with the rest.
    setPoured(undefined);
    justLogged.set(undefined);
    onDayChange(next);
  };
  const onDay = mealsOnDay(meals ?? [], day);
  const again = day === today ? mealToRepeat(meals ?? [], now) : undefined;
  const repeat = () => {
    if (!again) return;
    const mealId = newId();
    setPoured(mealId);
    void log(copied(again.meal, mealId, again.at));
  };
  useTour('nutritionMotion', [
    [9000, () => change(addDays(today, -1))],
    [11_500, () => change(today)],
    [14_000, repeat],
    [17_000, () => onDay[1] && push({ screen: 'mealDetail', mealId: onDay[1].mealId, opensFrom: 'plate' })],
    [20_000, pop],
  ]);
  useTour('logMealMotion', [[9000, () => logMeal(timeOnDay(day, scenarioTime(new Date())))]]);

  const status = statusOf(logged, plan);
  if (status === 'failed') return <LoadFailure title={t('nutritionDayLoadFailed')} />;
  if (!meals || status === 'loading' || !settings) return <LoadingView />;

  const target = dietPlan && planDayTarget(dietPlan.days, day);
  const dayBefore = addDays(day, -1);
  const eatenBefore = onDay.length === 0 ? mealsOnDay(meals, dayBefore) : [];
  const isEmpty = onDay.length === 0 && !again && eatenBefore.length === 0;
  /** Each card comes in just after the one before it. */
  const arriving = (place: number) => ({ ...(from === undefined ? { rise: Travel.rise } : { from }), delay: place * Travel.stagger });
  const ghosts = [
    ...(again ? [{ key: `${again.meal.mealId}-again`, title: lastWeekTitle(t(mealNames[again.name]), again.meal.date), calories: mealMacros(again.meal).calories, detail: foodNames(again.meal), onPress: repeat }] : []),
    ...(eatenBefore.length > 0
      ? [{
          key: 'day-before',
          title: t(day === today ? 'nutritionAllOfYesterday' : 'nutritionCopyPreviousDay'),
          calories: totalsOf(eatenBefore).calories,
          detail: t('todayMomentMeals', { count: eatenBefore.length }),
          onPress: () => void copyDay(eatenBefore, day),
        }]
      : []),
  ];
  return (
    <TopBar
      bar={
        <CalendarStrip
          day={day}
          markers={markers}
          onDayChange={change}
          isExpanded={isCalendarOpen}
          onExpandedChange={onCalendarOpenChange}
          showsStrip={settings.showCalendarWeekBanner}
          showsRings
        />
      }>
      <PlatesScreen
        page={day}
        foot={<DayFoot day={day} eaten={totalsOf(onDay)} target={target?.calories ? target : undefined} settings={settings} onLog={(adds) => logMeal(timeOnDay(day, scenarioTime(new Date())), undefined, adds)} />}>
        {draft ? (
          <Rows>
            <ListRowButton
              title={t('mealDraftTitle')}
              subtitle={t('mealDraftDetail', { count: draft.items.length, calories: format.kcal(totalsOf([draft]).calories) })}
              systemImage={Symbol.meal}
              onPress={() => router.push('/meal')}
            />
          </Rows>
        ) : null}
        {isEmpty ? (
          <ContentUnavailableView title={t('nutritionNothingLoggedTitle')} systemImage={Symbol.meal} description={t('nutritionNothingLoggedMessage')} />
        ) : (
          <PlateGrid key={day}>
            {onDay.map((meal, place) =>
              meal.mealId === poured || meal.mealId === arrived ? (
                <MealPlate key={meal.mealId} meal={meal} settings={settings} pours pourDelay={meal.mealId === arrived ? Travel.away : 0} delay={Travel.stagger + (meal.mealId === arrived ? Travel.away : 0)} />
              ) : (
                <Entrance key={meal.mealId} {...arriving(place)}>
                  <MealPlate meal={meal} settings={settings} pours={false} delay={place * Travel.stagger} />
                </Entrance>
              ),
            )}
            {ghosts.map(({ key, ...ghost }, place) => (
              <Entrance key={key} {...arriving(onDay.length + place)}>
                <GhostPlate {...ghost} />
              </Entrance>
            ))}
          </PlateGrid>
        )}
        <Rows>
          <ListRowButton title={t('nutritionYourFoods')} systemImage={Symbol.food} onPress={() => push({ screen: 'foods' })} />
          <Divider />
          <ListRowButton title={t('nutritionYourRecipes')} systemImage={Symbol.recipe} onPress={() => push({ screen: 'recipes' })} />
        </Rows>
      </PlatesScreen>
    </TopBar>
  );
}

/** Rows on a card of their own. */
const Rows = ({ children }: { children: ReactNode }) => (
  <VStack spacing={Spacing.m} modifiers={[padding({ all: Spacing.l }), background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl }))]}>
    {children}
  </VStack>
);

const spoken: Record<CalorieDay['state'], (fraction: number) => string> = {
  logged: () => t('calendarLogged'),
  progress: (fraction) => t('calendarProgress', { percent: format.percent(fraction) }),
  met: () => t('calendarGoalMet'),
  over: () => t('calendarOverGoal'),
};
const markerOf = ({ day, fraction, state }: CalorieDay): DayMarker => ({ day, fraction, state, spoken: spoken[state](fraction) });
