/** The Progress tab's sections, and the cards each holds (`progress_section.dart`). */
import type { SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { macros } from '@/features/nutrition/mealDay';
import { nutrientSections } from '@/features/nutrition/nutrients';
import type { MessageKey } from '@/l10n';
import type { AnalyticsSettings } from '@/models/user';
import type { MethodId } from '@/science/methods';

import { ratios, siteGroups } from './body';
import { type Metric, estimatedExercises } from './metrics';
import { type Progress, muscleRegions, topMuscles } from './progress';

export type SectionId = 'insights_and_analytics' | 'habits' | 'nutrition' | 'body_metrics' | 'muscle_groups' | 'exercises';

/** In the order the tab shows them. The ids are the ones kept when a section is hidden. */
export const sections: readonly { id: SectionId; title: MessageKey; symbol: SymbolName; method?: MethodId }[] = [
  { id: 'insights_and_analytics', title: 'progressInsightsHeader', symbol: Symbol.analytics },
  { id: 'habits', title: 'progressHabitsHeader', symbol: Symbol.habits },
  { id: 'nutrition', title: 'progressNutritionHeader', symbol: Symbol.nutrition },
  { id: 'body_metrics', title: 'progressBodyMetricsHeader', symbol: Symbol.measurement },
  { id: 'muscle_groups', title: 'progressMuscleGroups', symbol: Symbol.muscleGroup, method: 'volume.hardSets' },
  { id: 'exercises', title: 'progressExercises', symbol: Symbol.exercise, method: 'training.e1rm' },
];

export const sectionOf = (id: SectionId) => sections.find((section) => section.id === id)!;
export const isHidden = (id: SectionId, settings: AnalyticsSettings | undefined) => settings?.hiddenSectionIds.includes(id) ?? false;

/** What the tab shows of a section. */
export function highlights(id: SectionId, progress: Progress): Metric[] {
  switch (id) {
    case 'insights_and_analytics':
      return [{ of: 'workouts' }, { of: 'expenditure' }, { of: 'weightTrend' }, { of: 'goalProgress' }, { of: 'energyBalance' }];
    case 'habits':
      return [{ of: 'weighInHabit' }, { of: 'workoutHabit' }];
    case 'nutrition':
      return [{ of: 'macros' }, { of: 'macro', macro: 'protein' }];
    case 'body_metrics':
      return [{ of: 'scaleWeight' }, { of: 'bodyFat' }];
    case 'muscle_groups':
      return topMuscles(progress).map((muscle) => ({ of: 'muscle', muscle }));
    case 'exercises':
      return estimatedExercises(progress)
        .slice(0, 2)
        .map((exerciseId) => ({ of: 'oneRepMax', exerciseId }));
  }
}

export type CardGroup = { title?: MessageKey; metrics: Metric[]; method?: MethodId; /** Said in place of the cards when there are none. */ empty?: MessageKey };

/** Everything in a section, for its own screen. */
export function cardGroups(id: SectionId, progress: Progress): CardGroup[] {
  switch (id) {
    case 'insights_and_analytics':
      return [
        { title: 'insightsActivity', metrics: [{ of: 'workouts' }] },
        { title: 'insightsEnergy', metrics: [{ of: 'expenditure' }, { of: 'energyBalance' }] },
        { title: 'insightsBody', metrics: [{ of: 'weightTrend' }] },
        { title: 'insightsGoals', metrics: [{ of: 'goalProgress' }] },
      ];
    case 'habits':
      return [
        { title: 'progressGeneralHeader', metrics: [{ of: 'weighInHabit' }] },
        { title: 'habitsTraining', metrics: [{ of: 'workoutHabit' }] },
        { title: 'progressNutritionHeader', metrics: [{ of: 'foodHabit' }] },
      ];
    case 'nutrition':
      return [
        { title: 'nutritionAnalyticsCaloriesAndMacros', metrics: [{ of: 'macros' }, ...macros.map((macro): Metric => ({ of: 'macro', macro }))] },
        ...nutrientSections.map(({ title, lines }) => ({ title, metrics: lines.map(({ key }): Metric => ({ of: 'nutrient', nutrient: key })) })),
      ];
    case 'body_metrics': {
      const hasWaist = progress.readings(({ waistCircumference }) => waistCircumference).length > 0;
      return [
        { title: 'bodyMetricsWeightAndBodyFat', metrics: [{ of: 'scaleWeight' }, { of: 'bodyFat' }] },
        ...siteGroups.map(({ title, sites }) => ({ title, metrics: sites.map((site): Metric => ({ of: 'measurement', site })) })),
        { title: 'bodyMetricsRatios', metrics: hasWaist ? ratios.map((ratio): Metric => ({ of: 'ratio', ratio })) : [], empty: 'bodyMetricsRatiosEmpty' },
      ];
    }
    case 'muscle_groups':
      return muscleRegions.map(({ title, muscles }) => ({ title, metrics: muscles.map((muscle): Metric => ({ of: 'muscle', muscle })) }));
    case 'exercises':
      return [{ metrics: estimatedExercises(progress).map((exerciseId): Metric => ({ of: 'oneRepMax', exerciseId })), empty: 'progressNoWorkouts' }];
  }
}
