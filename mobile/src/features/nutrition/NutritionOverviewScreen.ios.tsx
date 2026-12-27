import { HStack, List, ProgressView, Section, Spacer, Text, Toolbar, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, foregroundStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, padding, tint } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { macroProgress, planDayTarget } from '@maths';

import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { startOfDay } from '@/day';
import { ListRow, LoadingView, RowValue } from '@/design/components';
import { Switch } from '@/design/rows';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { CheckInCard, LoggingBreakCard, ProposalCard } from '@/features/checkIn/Cards';
import { useCheckIn } from '@/features/checkIn/useCheckIn';
import * as format from '@/format';
import { t } from '@/l10n';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { type Macro, macroOf, mealsOnDay, totalsOf } from './mealDay';
import { contributors, nutrientBreakdown } from './nutrients';
import { macroLine, macroName } from './text';

/** A day's food in full: calories and macros against the targets, what they came from, and every nutrient recorded. */
export function NutritionOverviewScreen({ day }: { day: string }) {
  return (
    <Toolbar modifiers={[navigationTitle(t('nutritionOverviewTitle')), navigationBarTitleDisplayMode('inline')]}>
      <Overview day={day} />
    </Toolbar>
  );
}

function Overview({ day }: { day: string }) {
  const { uid } = useUserData();
  const logged = useLive(sources.meals(uid));
  const plan = useLive(sources.dietPlan(uid));
  const [showsContributors, setShowsContributors] = useState(false);
  const { dueWeek, isPaused, proposal, accept, dismiss } = useCheckIn();
  const status = statusOf(logged, plan);
  if (status === 'failed') return <LoadFailure title={t('nutritionDayLoadFailed')} />;
  if (status === 'loading') return <LoadingView />;

  const meals = mealsOnDay(valueOf(logged) ?? [], day);
  const dietPlan = valueOf(plan);
  const totals = totalsOf(meals);
  const target = dietPlan && planDayTarget(dietPlan.days, day);
  const foods = contributors(meals);
  return (
    <List>
      <Section title={format.date(startOfDay(day))}>
        <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('combine')]}>
          <HStack modifiers={[monospacedDigit()]}>
            <Text modifiers={[Type.sectionTitle]}>{t('caloriesConsumed', { value: format.kcal(totals.calories) })}</Text>
            <Spacer />
            {target ? <Text modifiers={[foregroundStyle(Ink.secondary)]}>{`/ ${format.kcal(target.calories)}`}</Text> : null}
          </HStack>
          {target ? <ProgressView value={macroProgress(totals.calories, target.calories)} modifiers={[tint(Colors.metric.calories)]} /> : null}
        </VStack>
      </Section>
      {dueWeek ? <CheckInCard week={dueWeek} /> : isPaused ? <LoggingBreakCard /> : proposal ? <ProposalCard proposal={proposal} onAccept={() => void accept()} onDismiss={dismiss} /> : null}
      <Section header={<MethodInfoHeader title={t('progressMacros')} method="macro-split" />}>
        {(['protein', 'carbs', 'fat'] as const).map((macro) => (
          <MacroRow key={macro} macro={macro} eaten={macroOf(macro, totals)} target={target && macroOf(macro, target)} />
        ))}
      </Section>
      {foods.length > 0 ? (
        <Section>
          <Switch label={t('nutritionOverviewTopContributors')} isOn={showsContributors} onChange={setShowsContributors} />
          {showsContributors
            ? foods.map(({ name, macros }) => <ListRow key={name} title={name} subtitle={macroLine(macros)} accessory={<RowValue>{format.kcal(macros.calories)}</RowValue>} />)
            : null}
        </Section>
      ) : null}
      {nutrientBreakdown(meals).map(({ title, lines }) => (
        <Section key={title} title={t(title)}>
          {lines.map(({ key, name, value, unit }) => (
            <ListRow key={key} title={t(name)} accessory={<RowValue>{format.nutrient(value, unit)}</RowValue>} />
          ))}
        </Section>
      ))}
    </List>
  );
}

function MacroRow({ macro, eaten, target }: { macro: Macro; eaten: number; target?: number }) {
  return (
    <VStack alignment="leading" spacing={Spacing.xs} modifiers={[padding({ vertical: Spacing.xxs }), accessibilityElement('combine')]}>
      <HStack modifiers={[monospacedDigit()]}>
        <Text>{t(macroName[macro])}</Text>
        <Spacer />
        <Text modifiers={[foregroundStyle(Ink.secondary)]}>{format.grams(eaten)}</Text>
        {target === undefined ? null : <Text modifiers={[Type.label, foregroundStyle(Ink.tertiary)]}>{`/ ${format.grams(target)}`}</Text>}
      </HStack>
      {target === undefined ? null : <ProgressView value={macroProgress(eaten, target)} modifiers={[tint(Colors.metric[macro])]} />}
    </VStack>
  );
}
