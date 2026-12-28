import {
  Button, ContentUnavailableView, ContextMenu, HStack, Image, List, Section, Spacer, SwipeActions, Text, Toolbar, ToolbarItem, VStack, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityLabel, background, buttonStyle, fixedSize, foregroundStyle, frame, headerProminence, labelStyle, lineLimit, listRowBackground, listRowInsets, listRowSeparator, listSectionMargins,
  listSectionSpacing, monospacedDigit, navigationTitle, padding, scrollIndicators, searchable, shapes, tint,
} from '@expo/ui/swift-ui/modifiers';
import { router, useIsFocused } from 'expo-router';
import { useMemo, useState } from 'react';

import { planDayTarget } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import { ListRowButton, LoadingView, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { CalendarStrip, type DayMarker, TopBar } from '@/design/views';
import * as format from '@/format';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { useHealthImport } from '@/features/health/useHealth';
import { useReminderOffer } from '@/features/notifications/useReminderOffer';
import { ProfileButton } from '@/features/social/ProfileButton';
import { formatNumber, t } from '@/l10n';
import type { MealLog } from '@/models/nutrition';
import { useNavigation } from '@/navigation';
import { useNow } from '@/useNow';

import { findFoods, findRecipes } from './foodLibrary';
import { timeInHour, timeOnDay } from './logMeal';
import { MacroHeader } from './MacroHeader';
import { type CalorieDay, type FoodLog, type TimelineHour, calorieDays, macroOf, macros, mealsOnDay, timelineHours, totalsOf } from './mealDay';
import { useMealDraft } from './mealDraft';
import { MealItemRow } from './MealItemRow';
import { macroName } from './text';
import { useFoodLog } from './useFoodLog';
import { useLogMeal } from './useLogMeal';
import { useMealActions } from './useMealActions';

/** The Nutrition tab: a day's meals by the hour against its targets, and the user's own foods and recipes. */
export function NutritionScreen() {
  const now = useNow();
  // Nothing picked is today, so a tab left open overnight moves on with it.
  const [picked, setPicked] = useState<string>();
  const [isCalendarOpen, setIsCalendarOpen] = useState(false);
  const today = dayKeyOf(now);
  const day = picked ?? today;
  const logMeal = useLogMeal();
  const isHere = useIsFocused();
  // One question at a time: the system's about Apple Health comes first.
  const isImported = useHealthImport('nutrition', isHere);
  useReminderOffer('meal', { isHere: isHere && isImported });
  return (
    <Toolbar modifiers={[navigationTitle(t('tabNutrition'))]}>
      <NutritionContent
        day={day}
        onDayChange={(day) => setPicked(day === today ? undefined : day)}
        isCalendarOpen={isCalendarOpen}
        onCalendarOpenChange={setIsCalendarOpen}
      />
      <Toolbar.Content>
        <ProfileButton />
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('calendarShow')} systemImage={Symbol.calendar} onPress={() => setIsCalendarOpen(true)} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('nutritionLogMeal')} systemImage={Symbol.add} onPress={() => logMeal(timeOnDay(day, new Date()))} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
        <AskCoachItem about={{ kind: 'nutrition_day', date: day, title: format.date(startOfDay(day)) }} />
      </Toolbar.Content>
    </Toolbar>
  );
}

type NutritionContentProps = { day: string; onDayChange: (day: string) => void; isCalendarOpen: boolean; onCalendarOpenChange: (isOpen: boolean) => void };

function NutritionContent({ day, onDayChange, isCalendarOpen, onCalendarOpenChange }: NutritionContentProps) {
  const { uid } = useUserData();
  const { push, present } = useNavigation();
  const logMeal = useLogMeal();
  const { copyDay } = useMealActions();
  const draft = useMealDraft();
  const logged = useLive(sources.meals(uid));
  const plan = useLive(sources.dietPlan(uid));
  const settings = useFoodLog();
  const text = useNativeState('');
  const [query, setQuery] = useState('');
  const meals = valueOf(logged);
  const dietPlan = valueOf(plan);
  const markers = useMemo(() => calorieDays(meals ?? [], dietPlan).map(markerOf), [meals, dietPlan]);

  const status = statusOf(logged, plan);
  if (status === 'failed') return <LoadFailure title={t('nutritionDayLoadFailed')} />;
  if (!meals || status === 'loading' || !settings) return <LoadingView />;

  const target = dietPlan && planDayTarget(dietPlan.days, day);
  const dayBefore = mealsOnDay(meals, addDays(day, -1));
  const canCopy = dayBefore.length > 0 && mealsOnDay(meals, day).length === 0;
  const hours = timelineHours(day, meals, settings);
  return (
    <TopBar
      bar={
        <VStack spacing={0}>
          <CalendarStrip
            day={day}
            markers={markers}
            onDayChange={onDayChange}
            isExpanded={isCalendarOpen}
            onExpandedChange={onCalendarOpenChange}
            showsStrip={settings.showCalendarWeekBanner}
          />
          {target ? <MacroHeader eaten={totalsOf(mealsOnDay(meals, day))} target={target} settings={settings} onPress={() => push({ screen: 'nutritionOverview', day })} /> : null}
        </VStack>
      }>
      <List modifiers={[scrollIndicators('hidden'), headerProminence('increased'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('nutritionSearchPrompt'), onChange: setQuery })]}>
        {query.trim() ? (
          <SearchResults query={query.trim()} showsBranded={settings.showBrandedFoods} />
        ) : (
          <>
            {/* Which month a picked day is in: the strip gives only its number and weekday. */}
            <Section modifiers={[listSectionMargins({ edges: 'vertical', length: 0 })]}>
              <Text modifiers={[Type.sectionTitle, ...bareRow]}>{format.date(startOfDay(day))}</Text>
            </Section>
            {draft ? (
              <Section>
                <ListRowButton
                  title={t('mealDraftTitle')}
                  subtitle={t('mealDraftDetail', { count: draft.items.length, calories: format.kcal(totalsOf([draft]).calories) })}
                  systemImage={Symbol.meal}
                  onPress={() => router.push('/meal')}
                />
              </Section>
            ) : null}
            {canCopy ? (
              <Section>
                <Button label={t('nutritionCopyPreviousDay')} systemImage={Symbol.duplicate} onPress={() => void copyDay(dayBefore, day)} />
              </Section>
            ) : null}
            {hours.length === 0 ? (
              <EmptyDay onLog={() => logMeal(timeOnDay(day, new Date()))} />
            ) : (
              hours.map((hour) => <Hour key={hour.hour.getTime()} {...hour} day={day} settings={settings} />)
            )}
            <Section title={t('nutritionLibraryHeader')}>
              <ListRowButton title={t('nutritionFoods')} systemImage={Symbol.food} onPress={() => push({ screen: 'foods' })} />
              <ListRowButton title={t('nutritionRecipes')} systemImage={Symbol.recipe} onPress={() => push({ screen: 'recipes' })} />
            </Section>
            <Section>
              <ListRowButton title={t('nutritionTimelineActions')} systemImage={Symbol.more} onPress={() => present({ sheet: 'timelineActions', day })} />
              <ListRowButton title={t('nutritionOverviewTitle')} systemImage={Symbol.nutrition} onPress={() => push({ screen: 'nutritionOverview', day })} />
              <ListRowButton title={t('nutritionCustomizeFoodLog')} systemImage={Symbol.settings} onPress={() => push({ screen: 'settings', page: 'foodLog' })} />
            </Section>
          </>
        )}
      </List>
    </TopBar>
  );
}

const spoken: Record<CalorieDay['state'], (fraction: number) => string> = {
  logged: () => t('calendarLogged'),
  progress: (fraction) => t('calendarProgress', { percent: format.percent(fraction) }),
  met: () => t('calendarGoalMet'),
  over: () => t('calendarOverGoal'),
};
const markerOf = ({ day, fraction, state }: CalorieDay): DayMarker => ({ day, fraction, state, spoken: spoken[state](fraction) });

/** A row that is not on a card. */
const bareRow = [
  listRowBackground(Colors.clear),
  listRowSeparator('hidden'),
  listRowInsets({ top: Spacing.xs, leading: 0, bottom: Spacing.xs, trailing: 0 }),
];
/** A food's row meets the next, so a meal is one card. */
const mealRow = (isFirst: boolean, isLast: boolean) => [
  listRowBackground(Colors.clear),
  listRowSeparator('hidden'),
  listRowInsets({ top: isFirst ? Spacing.xs : 0, leading: 0, bottom: isLast ? Spacing.xs : 0, trailing: 0 }),
];
const timelineSection = [listSectionMargins({ edges: 'vertical', length: 0 }), listSectionSpacing(0)];

type HourProps = TimelineHour & { day: string; settings: FoodLog };

function Hour({ hour, meals, day, settings }: HourProps) {
  return (
    <>
      <Section modifiers={timelineSection}>
        <HourHeader hour={hour} meals={meals} settings={settings} />
      </Section>
      {meals.map((meal) => (
        <Meal key={meal.mealId} meal={meal} day={day} settings={settings} />
      ))}
    </>
  );
}

function HourHeader({ hour, meals, settings }: TimelineHour & { settings: FoodLog }) {
  const logMeal = useLogMeal();
  const totals = totalsOf(meals);
  const time = format.time(hour);
  return (
    <HStack spacing={Spacing.s} modifiers={bareRow}>
      <Text
        modifiers={[
          Type.labelStrong, monospacedDigit(), lineLimit(1), fixedSize(), foregroundStyle(Ink.secondary), padding({ horizontal: Spacing.s }),
          frame({ minWidth: Spacing.gutter, minHeight: ControlSize.small }), background(Tinted.secondary, shapes.capsule()),
        ]}>
        {time}
      </Text>
      {settings.showAddFoodsButton ? (
        <Button
          onPress={() => logMeal(timeInHour(hour, new Date(), settings.autoSetCurrentTime))}
          modifiers={[buttonStyle('plain'), accessibilityLabel(t('nutritionLogMealAt', { time }))]}>
          <PlusCircle />
        </Button>
      ) : null}
      <Spacer />
      {meals.length > 0 && settings.showHourlyMacroTotals ? (
        <HStack spacing={Spacing.s} modifiers={[fixedSize(), padding({ trailing: Spacing.s })]}>
          {macros.map((macro) => (
            <Stat key={macro} value={formatNumber(macroOf(macro, totals))} label={t(macroName[macro])} alignment="center" />
          ))}
        </HStack>
      ) : null}
    </HStack>
  );
}

function PlusCircle() {
  return (
    <HStack
      modifiers={[foregroundStyle(Colors.accent), frame({ width: ControlSize.small, height: ControlSize.small }), background(Tinted.secondary, shapes.circle())]}>
      <Image systemName={Symbol.add} modifiers={[Type.labelStrong]} />
    </HStack>
  );
}

/** A meal's foods, in a section of their own so they stay together under one time. */
function Meal({ meal, day, settings }: { meal: MealLog; day: string; settings: FoodLog }) {
  const { push } = useNavigation();
  const { deleteItem, logAgain } = useMealActions();
  const view = () => push({ screen: 'mealDetail', mealId: meal.mealId });
  return (
    <Section modifiers={timelineSection}>
      {meal.items.map((item, index) => (
        <SwipeActions key={item.itemId} modifiers={mealRow(index === 0, index === meal.items.length - 1)}>
          <ContextMenu>
            <ContextMenu.Trigger>
              <MealItemRow item={item} settings={settings} isFirst={index === 0} isLast={index === meal.items.length - 1} time={index === 0 ? meal.date : undefined} onPress={view} onEdit={() => push({ screen: 'mealItemAmount', mealId: meal.mealId, itemId: item.itemId })} />
            </ContextMenu.Trigger>
            <ContextMenu.Items>
              <Button label={t('nutritionViewMeal')} systemImage={Symbol.meal} onPress={view} />
              <Button label={t('nutritionLogMealAgain')} systemImage={Symbol.logAgain} onPress={() => void logAgain(meal, day)} />
              <Button label={t('nutritionDeleteItem')} systemImage={Symbol.delete} role="destructive" onPress={() => void deleteItem(meal, item)} />
            </ContextMenu.Items>
          </ContextMenu>
          <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
            <Button label={t('nutritionDeleteItem')} systemImage={Symbol.delete} role="destructive" onPress={() => void deleteItem(meal, item)} />
          </SwipeActions.Actions>
          <SwipeActions.Actions edge="leading" allowsFullSwipe={false}>
            <Button label={t('nutritionLogAgain')} systemImage={Symbol.logAgain} onPress={() => void logAgain(meal, day)} modifiers={[tint(Colors.accent)]} />
            <Button label={t('nutritionMeal')} systemImage={Symbol.meal} onPress={view} />
          </SwipeActions.Actions>
        </SwipeActions>
      ))}
    </Section>
  );
}

/** With empty hours hidden there is no + to log at, so the day's one job is here. */
const EmptyDay = ({ onLog }: { onLog: () => void }) => (
  <Section>
    <ContentUnavailableView
      title={t('nutritionNothingLoggedTitle')}
      systemImage={Symbol.meal}
      description={t('nutritionNothingLoggedMessage')}
      actions={
        <Button onPress={onLog} modifiers={[buttonStyle('borderedProminent')]}>
          <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('nutritionLogMeal')}</Text>
        </Button>
      }
    />
  </Section>
);

function SearchResults({ query, showsBranded }: { query: string; showsBranded: boolean }) {
  const { uid } = useUserData();
  const { push } = useNavigation();
  const foods = findFoods(valueOf(useLive(sources.foods(uid))) ?? [], query, showsBranded);
  const recipes = findRecipes(valueOf(useLive(sources.recipes(uid))) ?? [], query);
  if (foods.length === 0 && recipes.length === 0) {
    return (
      <Section>
        <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
      </Section>
    );
  }
  return (
    <>
      {recipes.length > 0 ? (
        <Section title={t('nutritionSearchRecipes')}>
          {recipes.map(({ recipeId, name }) => (
            <ListRowButton key={recipeId} title={name} onPress={() => push({ screen: 'recipeDetail', recipeId })} />
          ))}
        </Section>
      ) : null}
      {foods.length > 0 ? (
        <Section title={t('nutritionSearchFoods')}>
          {foods.map(({ ingredientId, name, brandName }) => (
            <ListRowButton key={ingredientId} title={name} subtitle={brandName} onPress={() => push({ screen: 'foodDetail', foodId: ingredientId })} />
          ))}
        </Section>
      ) : null}
    </>
  );
}
