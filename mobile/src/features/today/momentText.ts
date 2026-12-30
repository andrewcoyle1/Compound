/** What each moment is called on the row of circles, and to VoiceOver. */
import type { RibbonMoment } from '@/design/views';
import * as format from '@/format';
import { type MessageKey, t } from '@/l10n';

import { type MealName, type Moment, mealName } from './moments';

export const mealNames: Record<MealName, MessageKey> = { breakfast: 'todayBreakfast', lunch: 'todayLunch', dinner: 'todayDinner', snack: 'todaySnack' };

export function momentName(moment: Moment): string {
  switch (moment.kind) {
    case 'checkIn':
      return t('todayMomentCheckIn');
    case 'weighIn':
      return t('todayMomentWeighIn');
    case 'meals':
      return moment.meals.length > 1 ? t('todayMomentMeals', { count: moment.meals.length }) : t(mealNames[mealName(moment.meals[0]!.date)]);
    case 'nextMeal':
      return t(moment.meal ? mealNames[moment.meal] : 'nutritionMeal');
    case 'workout':
    case 'program':
      return t('todayMomentWorkout');
    case 'rest':
      return t('programRest');
    case 'break':
      return t('todayMomentBreak');
    case 'health':
      return t('todayMomentHealth');
    case 'steps':
      return t('todaySteps');
  }
}

/** Its time under the circle, "~5:30" for one that is a guess, or its name when there is none. */
export function momentLabel(moment: Moment): string {
  if (!moment.at || (moment.kind === 'meals' && moment.meals.length > 1)) return momentName(moment);
  return `${moment.isDone ? '' : '~'}${format.clock(moment.at)}`;
}

export function ribbonMoment(moment: Moment, symbols: Record<Moment['kind'], string>): RibbonMoment {
  const { id, kind, isDone, at, fraction } = moment;
  const time = at && (isDone ? format.time(at) : t('todayPlannedAt', { time: format.time(at) }));
  return {
    id, isDone, fraction, symbol: symbols[kind], label: momentLabel(moment),
    spoken: [momentName(moment), time].filter(Boolean).join(', '),
    value: t(isDone ? 'todayItemDone' : 'todayItemNotDone'),
  };
}

/** The size at which a title's longest word still fits in `width`, up to `largest`. */
export function posterSize(title: string, width: number, largest = 60): number {
  const longest = Math.max(...title.split(/\s+/).map((word) => word.length));
  // A heavy letter is about 0.62 of its size wide.
  return Math.max(28, Math.min(largest, Math.floor(width / (longest * 0.62))));
}
