import { HStack, Section, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, foregroundStyle, monospacedDigit } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useState } from 'react';

import { calorieFloor } from '@maths';

import { LoadFailure } from '@/data/LoadFailure';
import { useUserData } from '@/data/LiveProvider';
import { IconLine, ListRow, LoadingView, RowValue, Stat } from '@/design/components';
import { Choices, QuestionScreen } from '@/design/question';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { DietPlan } from '@/models/nutrition';
import type { User } from '@/models/user';
import { PathStack, SheetPage, usePath } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { type DietChoices, buildPlan, choicesOf, diets, distributions, planSaved, proteins, recommendedChoices, restingAbove, trainingDaysOf } from './dietPlan';
import { usePlanSaving } from './usePlanSaving';

type Read = NonNullable<ReturnType<typeof usePlanSaving>['read']>;

const dietName = { balanced: 'dietBalanced', lowFat: 'dietLowFat', lowCarb: 'dietLowCarb', keto: 'dietKeto' } as const;
const dietAbout = { balanced: 'dietBalancedDetail', lowFat: 'dietLowFatDetail', lowCarb: 'dietLowCarbDetail', keto: 'dietKetoDetail' } as const;
const distributionName = { even: 'distributionEven', varied: 'distributionVaried' } as const;
const distributionAbout = { even: 'distributionEvenDetail', varied: 'distributionVariedDetail' } as const;
const proteinName = { low: 'proteinLow', moderate: 'proteinModerate', high: 'proteinHigh', veryHigh: 'proteinVeryHigh' } as const;
const proteinAbout = { low: 'proteinLowDetail', moderate: 'proteinModerateDetail', high: 'proteinHighDetail', veryHigh: 'proteinVeryHighDetail' } as const;

/** Makes the diet plan, or makes it again with other answers, a question at a time. `opensOnPlan` is for a picture of the last. */
export function DietPlanSheet({ opensOnPlan = false, onClose }: SheetProps) {
  const { hasFailed, read, save } = usePlanSaving('nutritionOverviewUpdateFailed');
  if (read) return <Questions opensOnPlan={opensOnPlan} onClose={onClose} read={read} save={save} />;
  return (
    <SheetPage title={t('settingsNutritionPlan')} onClose={onClose}>
      {hasFailed ? <LoadFailure title={t('planLoadFailed')} /> : <LoadingView />}
    </SheetPage>
  );
}

type Step = 'distribution' | 'protein' | 'plan';
type SheetProps = { opensOnPlan?: boolean; onClose: () => void };

function Questions({ opensOnPlan, onClose, read: { logs, expenditureKcal }, save }: Required<SheetProps> & { read: Read; save: ReturnType<typeof usePlanSaving>['save'] }) {
  const { uid, profile } = useUserData();
  const path = usePath<Step>();
  const { push } = path;
  useEffect(() => {
    if (opensOnPlan) push('distribution', 'protein', 'plan');
  }, [opensOnPlan, push]);
  const { dietPlan, goal, mesocycle } = logs;
  const [choices, setChoices] = useState(() => (dietPlan ? choicesOf(dietPlan) : recommendedChoices(mesocycle)));
  const choose = (change: Partial<DietChoices>) => setChoices((current) => ({ ...current, ...change }));
  const make = () => buildPlan({ profile, choices, expenditureKcal, goal, mesocycle }, new Date());

  const render = (step: Step) => {
    switch (step) {
      case 'distribution':
        return (
          <QuestionScreen title={t('onboardingDistributionTitle')} action={{ label: t('onboardingContinue'), onPress: () => path.push('protein') }}>
            <Choices
              header={<MethodInfoHeader title={t('onboardingDistributionHeader')} method="calorie-cycling" />}
              options={distributions.map((value) => ({ value, label: t(distributionName[value]), about: t(distributionAbout[value]) }))}
              selected={choices.distribution}
              onSelect={(distribution) => choose({ distribution })}
            />
          </QuestionScreen>
        );
      case 'protein':
        return (
          <QuestionScreen title={t('onboardingProteinTitle')} action={{ label: t('onboardingContinue'), onPress: () => path.push('plan') }}>
            <Choices
              header={<MethodInfoHeader title={t('onboardingProteinHeader')} method="protein-target" />}
              footer={t('onboardingProteinFooter')}
              options={proteins.map((value) => ({ value, label: t(proteinName[value]), about: t(proteinAbout[value]) }))}
              selected={choices.protein}
              onSelect={(protein) => choose({ protein })}
            />
          </QuestionScreen>
        );
      case 'plan':
        return (
          <QuestionScreen title={t('onboardingPlanTitle')} action={{ label: t('editorSave'), onPress: () => void save([planSaved(uid, make())], onClose) }}>
            <PlanReview plan={make()} choices={choices} profile={profile} trainingDays={mesocycle && trainingDaysOf(mesocycle)} />
          </QuestionScreen>
        );
    }
  };

  return (
    <PathStack path={path} render={render}>
      <QuestionScreen title={t('onboardingDietTitle')} onClose={onClose} action={{ label: t('onboardingContinue'), onPress: () => path.push('distribution') }}>
        <Choices
          header={<MethodInfoHeader title={t('onboardingDietHeader')} method="macro-split" />}
          options={diets.map((value) => ({ value, label: t(dietName[value]), about: t(dietAbout[value]) }))}
          selected={choices.diet}
          onSelect={(diet) => choose({ diet })}
        />
      </QuestionScreen>
    </PathStack>
  );
}

/** What a plan comes to, before it is saved. */
export function PlanReview({ plan, choices, profile, trainingDays }: { plan: DietPlan; choices: DietChoices; profile: User; trainingDays?: number }) {
  const average = (of: 'calories' | 'proteinGrams') => plan.days.reduce((sum, day) => sum + day[of], 0) / plan.days.length;
  const resting = restingAbove(plan, profile, plan.createdAt);
  const row = (title: string, value: string) => <ListRow title={title} accessory={<RowValue>{value}</RowValue>} />;
  return (
    <>
      <Section header={<MethodInfoHeader title={t('settingsNutritionPlan')} method="calorie-cycling" />}>
        <VStack alignment="leading" spacing={Spacing.m}>
          <VStack alignment="leading" modifiers={[accessibilityElement('combine')]}>
            <Text modifiers={[Type.metricLarge, monospacedDigit()]}>{formatNumber(Math.round(average('calories')))}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('onboardingPlanAverageCalories')}</Text>
          </VStack>
          <HStack alignment="top">
            <Stat value={format.grams(average('proteinGrams'))} label={t('onboardingPlanProteinStat')} />
            <Spacer />
            {trainingDays === undefined ? null : (
              <>
                <Stat value={formatNumber(trainingDays)} label={t('onboardingPlanTrainingDaysStat')} />
                <Spacer />
              </>
            )}
            <Stat value={formatNumber(plan.tdeeEstimate)} label={t('onboardingPlanBurnStat')} />
          </HStack>
        </VStack>
        {resting === undefined ? null : (
          <IconLine systemImage={Symbol.warning} title={t('onboardingBelowResting', { kcal: format.kcal(Math.round(resting)) })} modifiers={[foregroundStyle(Colors.warning)]} />
        )}
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingOverview')} method="calorie-floor" />} footer={<Text>{t('onboardingPlanFooter')}</Text>}>
        {row(t('onboardingDietHeader'), t(dietName[choices.diet]))}
        {row(t('calorieFloorMethodTitle'), format.kcal(calorieFloor(profile.submittedGender)))}
        {row(t('onboardingDistributionHeader'), t(distributionName[choices.distribution]))}
        {row(t('onboardingProteinHeader'), t(proteinName[choices.protein]))}
      </Section>
      <Section header={<MethodInfoHeader title={t('onboardingSevenDayTargets')} method="calorie-cycling" />}>
        {plan.days.map((day, index) => (
          <ListRow
            key={index}
            // The first is Monday, and weekdays are counted from Sunday as 1.
            title={format.weekdayName(((index + 1) % 7) + 1)}
            subtitle={t('onboardingPlanDayMacros', {
              calories: format.kcal(Math.round(day.calories)),
              protein: format.grams(day.proteinGrams),
              carbs: format.grams(day.carbGrams),
              fat: format.grams(day.fatGrams),
            })}
          />
        ))}
      </Section>
    </>
  );
}
