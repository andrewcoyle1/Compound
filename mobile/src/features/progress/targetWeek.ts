/** A week's eating against the plan's targets, a row for each of calories and the macros (`progress_carousel.dart`). */
import { type Macros, ZERO_MACROS, planDayTarget } from '@maths';

import { startOfDay } from '@/day';
import { type Macro, macroOf } from '@/features/nutrition/mealDay';
import { macroName } from '@/features/nutrition/text';
import * as format from '@/format';
import { locale, t } from '@/l10n';

import { type Progress, weekDays } from './progress';

const rows: readonly Macro[] = ['calories', 'protein', 'fat', 'carbs'];

/** `selected` is the day whose figures the rows end with; the whole week's without one. */
export function targetWeek(progress: Progress, selected?: number) {
  const days = weekDays(progress);
  const plan = progress.dietPlan;
  const eaten = days.map((day) => progress.eatenOn(day));
  const targets = days.map((day) => (plan && planDayTarget(plan.days, day)) ?? ZERO_MACROS);
  const name = (day: string) => startOfDay(day).toLocaleDateString(locale, { weekday: 'long' });
  return {
    days: days.map((day) => startOfDay(day).toLocaleDateString(locale, { weekday: 'narrow' })),
    today: days.indexOf(progress.today),
    rows: rows.map((macro) => {
      const amount = (value: number) => (macro === 'calories' ? format.kcal(value) : format.grams(Math.round(value)));
      const of = (macros: Macros) => macroOf(macro, macros);
      const spoken = (value: number, target: number) => {
        const amounts = t('targetChartAmountOf', { amount: amount(value), target: amount(target) });
        return target > 0 && value > target ? t('targetChartOverTarget', { amounts }) : amounts;
      };
      const sum = (values: readonly Macros[]) => (selected === undefined ? values.reduce((total, value) => total + of(value), 0) : of(values[selected]!));
      const title = t(macroName[macro]);
      return {
        macro,
        eaten: eaten.map(of),
        targets: targets.map(of),
        dayLabels: days.map((day) => `${title}, ${name(day)}`),
        dayValues: days.map((_, index) => spoken(of(eaten[index]!), of(targets[index]!))),
        amount: amount(sum(eaten)),
        target: t('targetChartOf', { target: amount(sum(targets)) }),
        summaryLabel: selected === undefined ? t('targetChartThisWeek', { metric: title }) : `${title}, ${name(days[selected]!)}`,
        summaryValue: spoken(sum(eaten), sum(targets)),
      };
    }),
  };
}
