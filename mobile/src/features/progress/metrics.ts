/** What each figure on the Progress tab shows on its card, and on the screen the card opens. */
import {
  type BodyRatioKind, type Muscle, type VolumeSuggestion, bodyRatio, estimated1RM, loggedAverage, planDayTarget, recentBestSets, recommendVolume, volumeInputs,
} from '@maths';

import { addDays, dayKeyOf, startOfDay } from '@/day';
import { muscleName } from '@/features/library/exercises';
import { type Macro, macroOf } from '@/features/nutrition/mealDay';
import { type NutrientLine, nutrientSections, nutrientTotals } from '@/features/nutrition/nutrients';
import { macroName } from '@/features/nutrition/text';
import { loadKg, loggedSets, volumeText } from '@/features/workout/stats';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { MethodId } from '@/science/methods';

import { type Site, ratioName, siteName } from './body';
import { ageOn } from './expenditure';
import { goalFraction } from './goal';
import { type Point, type Progress, cardReadings, goalProgress, habit, lastDays, lastFew, setsInLastWeek, sinceWeekAgo, total } from './progress';

/** The hue a metric is drawn in. */
export type Tint =
  | 'workouts' | 'exercises' | 'muscleGroups' | 'expenditure' | 'scaleWeight' | 'bodyFat' | 'measurements' | 'goalProgress' | 'steps' | 'habits'
  | 'nutrition' | 'calories' | 'protein' | 'carbs' | 'fat' | 'vitamins' | 'minerals' | 'otherNutrients';

export type NutrientName = NutrientLine['key'];
export type Metric =
  | {
      of:
        | 'workouts' | 'expenditure' | 'energyBalance' | 'weightTrend' | 'scaleWeight' | 'bodyFat' | 'steps' | 'macros'
        | 'weighInHabit' | 'workoutHabit' | 'foodHabit';
    }
  | { of: 'goalProgress' }
  | { of: 'macro'; macro: Macro }
  | { of: 'nutrient'; nutrient: NutrientName }
  | { of: 'measurement'; site: Site }
  | { of: 'ratio'; ratio: BodyRatioKind }
  | { of: 'muscle'; muscle: Muscle }
  | { of: 'oneRepMax'; exerciseId: string };

/** Every metric but the goal's, which is one bar and not a chart. */
export type PlottedMetric = Exclude<Metric, { of: 'goalProgress' }>;

export type Line = { name: string; tint: Tint; points: Point[]; /** Over the other series' bars. */ isLine?: boolean };
export type CardChart =
  | { kind: 'line' | 'bars' | 'combo'; series: Line[] }
  | { kind: 'progress'; value: number; target?: number; maximum: number }
  | { kind: 'habit'; days: boolean[] };

export type Card = {
  title: string;
  subtitle: string;
  value: string;
  unit?: string;
  tint: Tint;
  chart: CardChart;
  /** What the chart shows, for VoiceOver. */
  spoken?: string;
  /** How the figure is worked out, for the ones that are. */
  method?: MethodId;
};

export type Entry = { at: Date; text: string; /** The measurement it was read from. */ id?: string };
export type Detail = {
  title: string;
  unit: string;
  decimals: number;
  kind: 'line' | 'bar' | 'stackedBar' | 'combo' | 'contribution';
  series: Line[];
  /** All Recorded Data, newest first. */
  entries: Entry[];
  /** Said when there are none. */
  empty: string;
  method?: MethodId;
};

const nutrients = new Map(nutrientSections.flatMap(({ section, lines }) => lines.map((line) => [line.key, { ...line, section }] as const)));
const sectionTint = { carbs: 'carbs', fats: 'fat', vitamins: 'vitamins', minerals: 'minerals', other: 'otherNutrients' } as const;
const whole = (value: number) => formatNumber(value);

/** A figure with its unit, as every chart and list writes it. */
const amount = (value: number, unit: string, digits: number) => (unit === '%' ? format.percent(value / 100, digits) : `${formatNumber(value, digits)}\u00A0${unit}`);

export const nutrientName = (nutrient: NutrientName) => t(nutrients.get(nutrient)!.name);

export const exerciseName = (exerciseId: string, { library, finished }: Progress): string =>
  library().find(({ id }) => id === exerciseId)?.name ??
  finished().flatMap(({ exercises }) => exercises).find(({ templateId }) => templateId === exerciseId)?.name ??
  t('exerciseNotFound');

// MARK: - Cards

function trendCard(title: string, tint: Tint, points: Point[], { unit, digits = 1, subtitle }: { unit: string; digits?: number; subtitle: string }): Card {
  const latest = points.at(-1);
  return {
    title,
    subtitle: latest ? subtitle : t('progressNoEntries'),
    value: latest ? formatNumber(latest.value, digits) : format.placeholder,
    unit,
    tint,
    chart: { kind: 'line', series: [{ name: title, tint, points }] },
    spoken: latest && t('progressTrendChartValue', { first: amount(points[0]!.value, unit, digits), last: amount(latest.value, unit, digits) }),
  };
}

function setsCard(title: string, tint: Tint, subtitle: string, points: Point[]): Card {
  const sets = total(points);
  return {
    title,
    subtitle,
    value: formatNumber(sets, 1),
    unit: t('progressSetsUnit'),
    tint,
    chart: { kind: 'bars', series: [{ name: t('statSets'), tint, points }] },
    spoken: t('progressSetsChartValue', { total: formatNumber(sets, 1), most: formatNumber(Math.max(0, ...points.map(({ value }) => value)), 1) }),
  };
}

function habitCard(title: string, dates: Date[], progress: Progress): Card {
  const { days, daysThisWeek } = habit(dates, progress);
  return {
    title,
    subtitle: t('progressLast30Days'),
    value: whole(daysThisWeek),
    unit: t('progressThisWeek'),
    tint: 'habits',
    chart: { kind: 'habit', days },
    spoken: t('progressGridChartValue', { count: whole(days.filter(Boolean).length) }),
  };
}

/** One of today's nutrients against its target, or against what is usual when there is none. */
function todayCard(title: string, tint: Tint, value: number | undefined, { unit, digits, target, usual, subtitle = t('progressToday') }: { unit: string; digits: number; target?: number; usual: number; subtitle?: string }): Card {
  const figure = amount(value ?? 0, unit, digits);
  return {
    title,
    subtitle: value === undefined ? t('progressNoData') : subtitle,
    value: value === undefined ? format.placeholder : formatNumber(value, digits),
    unit,
    tint,
    chart: { kind: 'progress', value: value ?? 0, target, maximum: Math.max(value ?? 0, (target || usual) * 1.2) },
    spoken: value === undefined ? undefined : target ? t('progressOfTarget', { current: figure, target: amount(target, unit, digits) }) : figure,
  };
}

const usualMacro: Record<Macro, number> = { calories: 2000, protein: 150, fat: 80, carbs: 250 };

/** What one macro of a plate or a day comes to. */
export const macroCard = (macro: Macro, eaten: number | undefined, target: number | undefined, subtitle?: string): Card =>
  todayCard(t(macroName[macro]), macro, eaten, { unit: macro === 'calories' ? 'kcal' : 'g', digits: macro === 'calories' ? 0 : 1, target, usual: usualMacro[macro], subtitle });

/** The last week's days with food logged. */
const loggedInWeek = ({ loggedDays, today }: Progress) => loggedDays().filter(({ day }) => day > addDays(today, -cardReadings));
const mean = (values: readonly number[]) => values.reduce((sum, value) => sum + value, 0) / values.length;

export function cardOf(metric: Metric, progress: Progress): Card {
  const { today } = progress;
  const weight = format.weightSymbol(progress.weightUnit);
  switch (metric.of) {
    case 'workouts': {
      const points = lastFew(progress.workouts());
      return { ...setsCard(t('progressWorkouts'), 'workouts', points.length > 0 ? t('progressLast7Workouts') : t('progressNoWorkouts'), points), ...(points.length > 0 ? {} : { value: format.placeholder }) };
    }
    case 'expenditure': {
      const { on, latest } = progress.expenditure();
      const points = lastDays(today, cardReadings).map((day) => ({ at: startOfDay(day), value: on(day) }));
      return { ...trendCard(t('expenditureTitle'), 'expenditure', points, { unit: 'kcal', digits: 0, subtitle: t('progressLast7Days') }), value: whole(latest!.kcal), method: 'adaptive-expenditure' };
    }
    case 'energyBalance':
      return energyBalanceCard(progress);
    case 'weightTrend':
      return {
        ...trendCard(t('weightTrendTitle'), 'scaleWeight', progress.inWeightUnit(lastFew(progress.trend())), { unit: weight, subtitle: t('progressLast7Entries') }),
        method: 'weight-trend',
      };
    case 'scaleWeight':
      return trendCard(t('scaleWeightTitle'), 'scaleWeight', progress.inWeightUnit(lastFew(progress.weighIns())), { unit: weight, subtitle: t('progressLast7Entries') });
    case 'bodyFat':
      return trendCard(t('progressVisualBodyFat'), 'bodyFat', lastFew(progress.readings(({ bodyFatPercentage }) => bodyFatPercentage)), {
        unit: '%', subtitle: t('progressLast7Entries'),
      });
    case 'measurement':
      return trendCard(t(siteName[metric.site]), 'measurements', progress.inLengthUnit(lastFew(progress.readings((entry) => entry[metric.site]))), {
        unit: progress.lengthSymbol, subtitle: t('progressLast7Entries'),
      });
    case 'ratio': {
      const points = lastFew(ratioReadings(metric.ratio, progress));
      const card = trendCard(t(ratioName[metric.ratio]), 'measurements', points, { unit: '', digits: 2, subtitle: t('progressLastEntries', { count: points.length }) });
      return { ...card, unit: undefined, method: ratioMethod[metric.ratio] };
    }
    case 'steps':
      return trendCard(t('progressSteps'), 'steps', sinceWeekAgo(progress.steps(), today), { unit: t('progressStepsUnit'), digits: 0, subtitle: t('progressLast7Days') });
    case 'goalProgress': {
      const state = goalProgress(progress);
      const percent = Math.round((state?.fraction ?? 0) * 100);
      const isMeasured = state?.fraction !== undefined;
      return {
        title: t('progressGoalProgress'),
        subtitle: isMeasured ? t('progressTowardTarget') : state ? t('progressNoEntries') : t('progressNoGoalSet'),
        value: isMeasured ? whole(percent) : format.placeholder,
        unit: '%',
        tint: 'goalProgress',
        chart: { kind: 'progress', value: percent, target: 100, maximum: 100 },
        method: 'goal-progress',
      };
    }
    case 'weighInHabit':
      return habitCard(t('progressWeighIn'), progress.weighIns().map(({ at }) => at), progress);
    case 'workoutHabit':
      return habitCard(t('progressWorkouts'), progress.workouts().map(({ at }) => at), progress);
    case 'foodHabit':
      return habitCard(t('progressFoodLogging'), progress.loggedDays().map(({ at }) => at), progress);
    case 'macros': {
      const days = loggedInWeek(progress);
      const average = (macro: Macro) => format.grams(mean(days.map(({ totals }) => macroOf(macro, totals))));
      return {
        title: t('progressMacros'),
        subtitle: days.length > 0 ? t('progressLast7Days') : t('progressNoData'),
        // Over the days logged: a day without food logged isn't a day without eating.
        value: days.length > 0 ? whole(mean(days.map(({ totals }) => totals.calories))) : format.placeholder,
        unit: 'kcal',
        tint: 'nutrition',
        chart: { kind: 'bars', series: macroLines(lastDays(today, cardReadings).map((day) => ({ at: startOfDay(day), totals: progress.eatenOn(day) }))) },
        spoken: days.length > 0 ? t('progressMacrosChartValue', { protein: average('protein'), carbs: average('carbs'), fat: average('fat') }) : undefined,
      };
    }
    case 'macro': {
      const { macro } = metric;
      const isLogged = progress.loggedDays().at(-1)?.day === today;
      const target = progress.dietPlan && planDayTarget(progress.dietPlan.days, today);
      return macroCard(macro, isLogged ? macroOf(macro, progress.eatenOn(today)) : undefined, target && macroOf(macro, target));
    }
    case 'nutrient': {
      const { unit, section } = nutrients.get(metric.nutrient)!;
      const eaten = progress.loggedDays().at(-1);
      const value = eaten?.day === today ? nutrientTotals(eaten.meals)[metric.nutrient] : undefined;
      return todayCard(nutrientName(metric.nutrient), sectionTint[section], value, { unit, digits: nutrientDigits(value), usual: 50 });
    }
    case 'muscle': {
      return setsCard(muscleName(metric.muscle), 'muscleGroups', t('progressLast7Days'), setsInLastWeek(metric.muscle, progress));
    }
    case 'oneRepMax': {
      const unit = progress.unitOf(metric.exerciseId);
      const points = (recentBestSets(progress.forMaths()).get(metric.exerciseId)?.points ?? []).map(({ at, value }) => ({ at: new Date(at), value })).reverse();
      const card = trendCard(exerciseName(metric.exerciseId, progress), 'exercises', progress.inWeightUnit(points, unit), { unit: format.weightSymbol(unit), subtitle: t('progressLast7Workouts') });
      return points.length === 0 ? card : { ...card, value: formatNumber(format.inUnit(Math.max(...points.map(({ value }) => value)), unit), 1) };
    }
  }
}

/** Nothing under a tenth matters, and nor does the tenth from 100 up. */
const nutrientDigits = (value = 0) => (value >= 100 ? 0 : 1);

const ratioReadings = (ratio: BodyRatioKind, { readings, profile }: Progress) =>
  readings(({ waistCircumference, hipCircumference }) => bodyRatio(ratio, { waistCm: waistCircumference, hipCm: hipCircumference, heightCm: profile.submittedHeightCentimeters }));

const ratioMethod: Record<BodyRatioKind, MethodId> = { waistToHeight: 'habits.waistToHeight', waistToHip: 'habits.waistToHip' };

const macroLines = (days: { at: Date; totals: Parameters<typeof macroOf>[1] }[]): Line[] =>
  (['protein', 'carbs', 'fat'] as const).map((macro) => ({ name: t(macroName[macro]), tint: macro, points: days.map(({ at, totals }) => ({ at, value: macroOf(macro, totals) })) }));

function energyBalanceCard(progress: Progress): Card {
  const { on, latest } = progress.expenditure();
  const days = lastDays(progress.today, cardReadings).map((day) => ({ at: startOfDay(day), intake: progress.eatenOn(day).calories, spent: on(day) }));
  const average = loggedAverage(days.map(({ intake }) => intake));
  const balance = average && Math.round(latest!.kcal - average.meanKcal);
  return {
    title: t('energyBalanceTitle'),
    subtitle: average ? t('energyBalanceLoggedDays', { days: average.days }) : t('progressLast7Days'),
    value: balance === null ? format.placeholder : whole(Math.abs(balance)),
    unit: !balance ? 'kcal' : balance > 0 ? t('progressKcalDeficitUnit') : t('progressKcalSurplusUnit'),
    tint: 'calories',
    chart: {
      kind: 'combo',
      series: [
        { name: t('expenditureIntake'), tint: 'calories', points: days.map(({ at, intake }) => ({ at, value: intake })) },
        { name: t('expenditureTitle'), tint: 'expenditure', isLine: true, points: days.map(({ at, spent }) => ({ at, value: spent })) },
      ],
    },
    spoken: average ? t('energyBalanceChartValue', { intake: format.kcal(average.meanKcal), expenditure: format.kcal(latest!.kcal) }) : undefined,
    method: 'energy-balance',
  };
}

// MARK: - Screens

const newestFirst = (points: readonly Point[], text: (point: Point) => string): Entry[] => points.map((point) => ({ at: point.at, text: text(point), id: point.id })).reverse();

function line(title: string, tint: Tint, points: Point[], { unit, decimals = 1, empty, method, name = title }: { unit: string; decimals?: number; empty: string; method?: MethodId; name?: string }): Detail {
  const text = ({ value }: Point) => (unit ? amount(value, unit, decimals) : formatNumber(value, decimals));
  return { title, unit, decimals, kind: 'line', series: [{ name, tint, points }], entries: newestFirst(points, text), empty, method };
}

/** The screen's days of energy: long enough for the season's trend, short enough to read. */
const energyDays = 90;

/** What a metric's own screen shows. */
export function detailOf(metric: PlottedMetric, progress: Progress): Detail {
  const weight = format.weightSymbol(progress.weightUnit);
  switch (metric.of) {
    case 'workouts':
    case 'workoutHabit': {
      const finished = [...progress.finished()].reverse();
      const points = progress.workouts();
      return {
        title: t('progressWorkouts'),
        unit: metric.of === 'workouts' ? t('progressSetsUnit') : t('progressWorkoutsUnit'),
        decimals: 0,
        kind: metric.of === 'workouts' ? 'bar' : 'contribution',
        series: [
          metric.of === 'workouts'
            ? { name: t('statSets'), tint: 'workouts', points }
            : { name: t('progressWorkouts'), tint: 'habits', points: points.map(({ at }) => ({ at, value: 1 })) },
        ],
        entries: finished.map((session, index) => ({
          at: session.endedAt!,
          text: [t('setCount', { count: points[points.length - 1 - index]!.value }), volumeText(session)].filter(Boolean).join(' · '),
        })),
        empty: t('workoutsEmpty'),
      };
    }
    case 'expenditure': {
      const { on, latest } = progress.expenditure();
      const points = lastDays(latest!.day, energyDays).map((day) => ({ at: startOfDay(day), value: on(day) }));
      return line(t('expenditureTitle'), 'expenditure', points, { unit: 'kcal', decimals: 0, empty: t('expenditureNoData'), method: 'adaptive-expenditure' });
    }
    case 'energyBalance': {
      const { on } = progress.expenditure();
      const spent = lastDays(progress.today, energyDays).map((day) => ({ at: startOfDay(day), value: on(day) }));
      const eaten = progress.loggedDays().filter(({ at, totals }) => at >= spent[0]!.at && totals.calories > 0);
      return {
        title: t('energyBalanceTitle'),
        unit: 'kcal',
        decimals: 0,
        kind: 'combo',
        series: [
          { name: t('expenditureIntake'), tint: 'calories', points: eaten.map(({ at, totals }) => ({ at, value: totals.calories })) },
          { name: t('expenditureTitle'), tint: 'expenditure', isLine: true, points: spent },
        ],
        entries: eaten.map(({ at, day, totals }) => ({ at, text: balanceText(on(day) - totals.calories) })).reverse(),
        empty: t('energyBalanceNoData'),
        method: 'energy-balance',
      };
    }
    case 'weightTrend': {
      const trend = progress.inWeightUnit(progress.trend());
      const detail = line(t('weightTrendTitle'), 'scaleWeight', trend, { unit: weight, empty: t('weightNoEntries'), method: 'weight-trend', name: t('weightTrendSeries') });
      return { ...detail, series: [...detail.series, { name: t('scaleWeightTitle'), tint: 'measurements', points: progress.inWeightUnit(progress.weighIns()) }] };
    }
    case 'scaleWeight':
      return line(t('scaleWeightTitle'), 'scaleWeight', progress.inWeightUnit(progress.weighIns()), { unit: weight, empty: t('weightNoEntries') });
    case 'weighInHabit':
      return {
        ...line(t('progressWeighIn'), 'habits', progress.inWeightUnit(progress.weighIns()), { unit: weight, empty: t('weighInEmpty') }),
        unit: t('progressWeighInsUnit'),
        kind: 'contribution',
        series: [{ name: t('progressWeighIn'), tint: 'habits', points: progress.weighIns().map(({ at }) => ({ at, value: 1 })) }],
      };
    case 'foodHabit': {
      const days = progress.loggedDays();
      return {
        title: t('progressFoodLogging'),
        unit: t('progressDaysUnit'),
        decimals: 0,
        kind: 'contribution',
        series: [{ name: t('progressFoodLogging'), tint: 'habits', points: days.map(({ at }) => ({ at, value: 1 })) }],
        entries: days.map(({ at, totals }) => ({ at, text: format.kcal(totals.calories) })).reverse(),
        empty: t('foodLoggingEmpty'),
      };
    }
    case 'bodyFat':
      return line(t('progressVisualBodyFat'), 'bodyFat', progress.readings(({ bodyFatPercentage }) => bodyFatPercentage), { unit: '%', empty: t('bodyFatEmpty'), name: t('bodyFatSeries') });
    case 'measurement': {
      const name = t(siteName[metric.site]);
      return line(t('measurementCircumference', { name }), 'measurements', progress.inLengthUnit(progress.readings((entry) => entry[metric.site])), {
        unit: progress.lengthSymbol, empty: t('measurementEmpty', { name: name.toLowerCase() }),
      });
    }
    case 'ratio': {
      const isToHeight = metric.ratio === 'waistToHeight';
      return line(t(ratioName[metric.ratio]), 'measurements', ratioReadings(metric.ratio, progress), {
        unit: '', decimals: 2, name: t('bodyRatioSeries'), method: ratioMethod[metric.ratio],
        empty: t(isToHeight ? 'bodyRatioWaistToHeightRequirement' : 'bodyRatioWaistToHipRequirement'),
      });
    }
    case 'steps': {
      const points = progress.steps();
      return {
        ...line(t('progressSteps'), 'steps', points, { unit: t('progressStepsUnit'), decimals: 0, empty: t('stepsEmpty') }),
        kind: 'bar',
        entries: newestFirst(points, ({ value }) => t('stepsEntry', { steps: whole(value) })),
        method: 'habits.stepGoal',
      };
    }
    case 'macros': {
      const days = progress.loggedDays().filter(({ totals }) => totals.proteinGrams + totals.carbGrams + totals.fatGrams > 0);
      return {
        title: t('progressMacros'),
        unit: 'g',
        decimals: 0,
        kind: 'stackedBar',
        series: macroLines(days),
        entries: days
          .map(({ at, totals }) => ({
            at,
            text: t('nutritionMetricMacrosEntry', { protein: format.grams(totals.proteinGrams), carbs: format.grams(totals.carbGrams), fat: format.grams(totals.fatGrams) }),
          }))
          .reverse(),
        empty: t('nutritionMetricMacrosEmpty'),
      };
    }
    case 'macro': {
      const { macro } = metric;
      return nutritionDetail(t(macroName[macro]), macro, macro === 'calories' ? 'kcal' : 'g', progress.loggedDays().map(({ at, totals }) => ({ at, value: macroOf(macro, totals) })));
    }
    case 'nutrient': {
      const { unit, section } = nutrients.get(metric.nutrient)!;
      const points = progress.loggedDays().map(({ at, meals }) => ({ at, value: nutrientTotals(meals)[metric.nutrient] ?? 0 }));
      return nutritionDetail(nutrientName(metric.nutrient), sectionTint[section], unit, points);
    }
    case 'muscle': {
      const name = muscleName(metric.muscle);
      const days = Object.entries(progress.muscleDays()[metric.muscle] ?? {}).sort(([a], [b]) => (a < b ? -1 : 1));
      const points = days.map(([day, value]) => ({ at: startOfDay(day), value }));
      return {
        ...line(name, 'muscleGroups', points, { unit: t('progressSetsUnit'), empty: t('muscleSetsEmpty', { muscle: name }), name: t('statSets') }),
        kind: 'bar',
        entries: newestFirst(points, ({ value }) => setsText(value)),
        method: 'volume.hardSets',
      };
    }
    case 'oneRepMax': {
      const name = exerciseName(metric.exerciseId, progress);
      const unit = progress.unitOf(metric.exerciseId);
      const points = progress.inWeightUnit(oneRepMaxDays(metric.exerciseId, progress), unit);
      return line(name, 'exercises', points, { unit: format.weightSymbol(unit), empty: t('oneRepMaxEmpty', { exercise: name }), method: 'training.e1rm', name: t('oneRepMaxSeries') });
    }
  }
}

function nutritionDetail(title: string, tint: Tint, unit: string, all: Point[]): Detail {
  // A day without the nutrient recorded is a gap, not a zero.
  const points = all.filter(({ value }) => value > 0);
  return {
    ...line(title, tint, points, { unit, decimals: 0, empty: t('nutritionMetricEmpty', { metric: title.toLowerCase() }) }),
    decimals: nutrientDigits(Math.max(0, ...points.map(({ value }) => value))),
    kind: 'bar',
    entries: newestFirst(points, ({ value }) => amount(value, unit, unit === 'kcal' ? 0 : nutrientDigits(value))),
  };
}

/** "Balanced", "350 deficit" */
function balanceText(kcal: number): string {
  const rounded = Math.round(kcal);
  if (rounded === 0) return t('energyBalanceBalanced');
  return rounded > 0 ? t('energyBalanceKcalDeficit', { kcal: whole(rounded) }) : t('energyBalanceKcalSurplus', { kcal: whole(-rounded) });
}

/** "4 sets", "4.5 sets" */
export const setsText = (sets: number) => (Number.isInteger(sets) ? t('setCount', { count: sets }) : t('setCountDecimal', { count: formatNumber(sets, 1) }));

/** The day's best estimate, for each day the exercise was done. */
function oneRepMaxDays(exerciseId: string, { finished }: Progress): Point[] {
  const best = new Map<string, number>();
  for (const { endedAt, exercises } of finished()) {
    const sets = exercises.filter(({ templateId }) => templateId === exerciseId).flatMap(loggedSets);
    const estimates = sets.map((set) => (set.parentSetId ? 0 : (estimated1RM(loadKg(set) ?? 0, set.reps ?? 0, set.rpe) ?? 0)));
    const day = dayKeyOf(endedAt!);
    const value = Math.max(best.get(day) ?? 0, ...estimates);
    if (value > 0) best.set(day, value);
  }
  return [...best].sort(([a], [b]) => (a < b ? -1 : 1)).map(([day, value]) => ({ at: startOfDay(day), value }));
}

/** The exercises with an estimate, strongest first. */
export const estimatedExercises = ({ forMaths }: Progress): string[] =>
  [...recentBestSets(forMaths())]
    .map(([id, { points }]) => ({ id, best: Math.max(...points.map(({ value }) => value)) }))
    .sort((a, b) => b.best - a.best)
    .map(({ id }) => id);

/** The latest, the highest, the lowest and the average day, for the rows under a chart. Ties go to the latest. */
export function readingsSummary({ kind, series, unit, decimals }: Detail, now: Date): { title: string; value: string; unit: string; day?: Date }[] {
  const isTotal = kind === 'bar' || kind === 'stackedBar';
  const days = new Map<string, number[]>();
  for (const { at, value } of isTotal ? series.flatMap(({ points }) => points) : (series[0]?.points ?? [])) days.set(dayKeyOf(at), [...(days.get(dayKeyOf(at)) ?? []), value]);
  const all = [...days].sort(([a], [b]) => (a < b ? -1 : 1)).map(([day, values]) => ({ day, value: isTotal ? values.reduce((sum, value) => sum + value, 0) : mean(values) }));
  const latest = all.at(-1);
  if (!latest) return [];
  const row = (title: 'metricLatest' | 'metricHighest' | 'metricLowest', { day, value }: { day: string; value: number }) => ({
    title: t(title, { date: dayName(day, now) }), value: formatNumber(value, decimals), unit, day: startOfDay(day),
  });
  const values = all.map(({ value }) => value);
  const [least, most] = [Math.min(...values), Math.max(...values)];
  const rows = [row('metricLatest', latest)];
  if (least === most) return rows;
  return [
    ...rows,
    row('metricHighest', all.findLast(({ value }) => value === most)!),
    row('metricLowest', all.findLast(({ value }) => value === least)!),
    { title: t(isTotal ? 'metricDailyAverage' : 'metricAverage'), value: formatNumber(mean(values), decimals), unit },
  ];
}

/** "Today", "Yesterday", "Dec 12", or "Dec 12, 2025" in another year. */
export function dayName(day: string, now: Date): string {
  const today = dayKeyOf(now);
  if (day === today) return t('metricToday');
  if (day === addDays(today, -1)) return t('metricYesterday');
  const date = startOfDay(day);
  return date.getFullYear() === now.getFullYear() ? format.dayMonth(date) : format.date(date);
}

/** Every entry behind a metric, newest first. */
export function entriesOf(metric: Metric, progress: Progress): Entry[] {
  if (metric.of !== 'goalProgress') return detailOf(metric, progress).entries;
  const { goal, trend, weightUnit } = progress;
  if (!goal) return [];
  const since = trend().filter(({ at }) => at >= goal.createdAt);
  return newestFirst(since, ({ value }) => t('goalProgressEntry', { weight: format.weight(value, weightUnit), percent: format.percent(goalFraction(goal, value)) }));
}

/** The field a metric reads straight from a measurement, so that one of its entries can be deleted. A trend or a ratio is worked out. */
export function loggedField(metric: Metric): Site | 'weightKg' | 'bodyFatPercentage' | undefined {
  if (metric.of === 'measurement') return metric.site;
  if (metric.of === 'bodyFat') return 'bodyFatPercentage';
  return metric.of === 'scaleWeight' || metric.of === 'weighInHabit' ? 'weightKg' : undefined;
}

/** What to do about a muscle's weekly sets. */
export function volumeSuggestion(muscle: Muscle, { forMaths, muscles, now, today, profile }: Progress): VolumeSuggestion {
  return recommendVolume(
    volumeInputs(muscle, {
      sessions: forMaths(),
      templates: muscles(),
      windowStart: startOfDay(addDays(today, -28)).getTime(),
      end: now.getTime(),
      endDay: today,
      age: profile.submittedDateOfBirth && ageOn(profile.submittedDateOfBirth, now),
    }),
  );
}
