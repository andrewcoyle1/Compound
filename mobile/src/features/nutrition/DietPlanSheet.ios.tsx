import { HStack, Section, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, foregroundStyle, monospacedDigit } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useState } from 'react';

import { calorieFloor } from '@maths';

import type { Change } from '@/data/changes';
import { LoadFailure } from '@/data/LoadFailure';
import { useUserData } from '@/data/LiveProvider';
import { IconLine, ListRow, LoadingView, RowValue, Stat } from '@/design/components';
import { Choices, QuestionScreen, closeButton } from '@/design/question';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { DietPlan } from '@/models/nutrition';
import type { User } from '@/models/user';
import { PathStack, SheetPage, usePath } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { type DietChoices, buildPlan, choicesOf, diets, distributions, planSaved, proteins, recommendedChoices, restingAbove, workoutsIn } from './dietPlan';
import { usePlanSaving } from './usePlanSaving';

type Read = NonNullable<ReturnType<typeof usePlanSaving>['read']>;

const dietName = { balanced: 'dietBalanced', lowFat: 'dietLowFat', lowCarb: 'dietLowCarb', keto: 'dietKeto' } as const;
const dietAbout = { balanced: 'dietBalancedDetail', lowFat: 'dietLowFatDetail', lowCarb: 'dietLowCarbDetail', keto: 'dietKetoDetail' } as const;
const distributionName = { even: 'distributionEven', varied: 'distributionVaried' } as const;
const distributionAbout = { even: 'distributionEvenDetail', varied: 'distributionVariedDetail' } as const;
const proteinName = { low: 'proteinLow', moderate: 'proteinModerate', high: 'proteinHigh', veryHigh: 'proteinVeryHigh' } as const;
const proteinAbout = { low: 'proteinLowDetail', moderate: 'proteinModerateDetail', high: 'proteinHighDetail', veryHigh: 'proteinVeryHighDetail' } as const;

type Step = 'diet' | 'distribution' | 'protein' | 'plan';
type QuestionsProps = {
  /** For a picture of the last question. */
  opensOnPlan?: boolean;
  /** Left out in onboarding, which starts by offering the recommended plan. */
  onClose?: () => void;
  /** Saved with the plan. */
  also?: readonly Change[];
  onSaved?: () => void;
};

/** Makes the diet plan, or makes it again with other answers, a question at a time. */
export const DietPlanSheet = ({ onClose, ...questions }: QuestionsProps & { onClose: () => void }) => <DietQuestions {...questions} onClose={onClose} onSaved={onClose} />;

export function DietQuestions(props: QuestionsProps) {
  const { hasFailed, read, save } = usePlanSaving('nutritionOverviewUpdateFailed');
  if (read) return <Questions {...props} read={read} save={save} />;
  return (
    <SheetPage title={t('settingsNutritionPlan')} onClose={props.onClose}>
      {hasFailed ? <LoadFailure title={t('planLoadFailed')} /> : <LoadingView />}
    </SheetPage>
  );
}

function Questions({ opensOnPlan = false, onClose, also = [], onSaved, read: { logs, expenditureKcal }, save }: QuestionsProps & { read: Read; save: ReturnType<typeof usePlanSaving>['save'] }) {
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

  const dietQuestion = (
    <QuestionScreen index={0} title={t('onboardingDietTitle')} leave={closeButton(onClose)} action={{ onPress: () => path.push('distribution') }}>
      <Choices
        header={<MethodInfoHeader title={t('onboardingDietHeader')} method="macro-split" />}
        options={diets.map((value) => ({ value, label: t(dietName[value]), about: t(dietAbout[value]) }))}
        selected={choices.diet}
        onSelect={(diet) => choose({ diet })}
      />
    </QuestionScreen>
  );

  const render = (step: Step) => {
    switch (step) {
      case 'diet':
        return dietQuestion;
      case 'distribution':
        return (
          <QuestionScreen index={1} title={t('onboardingDistributionTitle')} action={{ onPress: () => path.push('protein') }}>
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
          <QuestionScreen index={2} title={t('onboardingProteinTitle')} action={{ onPress: () => path.push('plan') }}>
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
          <QuestionScreen index={3} title={t('onboardingPlanTitle')} action={{ label: onClose && t('editorSave'), onPress: () => void save([planSaved(uid, make()), ...also], onSaved) }}>
            <PlanReview plan={make()} choices={choices} profile={profile} trainingDays={mesocycle && workoutsIn(mesocycle)} />
          </QuestionScreen>
        );
    }
  };

  return (
    <PathStack path={path} render={render}>
      {onClose ? (
        dietQuestion
      ) : (
        <QuestionScreen
          index={-1}
          title={t('onboardingDietIntroTitle')}
          action={{
            label: t('onboardingUseRecommendedPlan'),
            onPress() {
              setChoices(recommendedChoices(mesocycle));
              path.push('plan');
            },
          }}
          other={{ label: t('onboardingCustomize'), onPress: () => path.push('diet') }}>
          <Section title={t('onboardingDietProgram')} footer={<Text>{t('onboardingDietIntroFooter')}</Text>}>
            <Text>{t('onboardingDietIntroText')}</Text>
          </Section>
        </QuestionScreen>
      )}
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
          <IconLine systemImage={Symbol.warning} title={t('onboardingBelowResting', { kcal: format.kcal(Math.round(resting)) })} iconInk={Colors.warning} modifiers={[foregroundStyle(Ink.primary)]} />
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
