/** The weekly check-in (`check_in_flow.dart`, docs/specs/weekly-check-in.md): the week under review, its steps, and what each saves. */
import { EXPENDITURE, dayOffsetInWeek } from '@maths';

import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { addDays, dayKeyOf, startOfDay } from '@/day';
import { mealsOnDay, totalsOf } from '@/features/nutrition/mealDay';
import { type MealLog, type NutritionDayAnnotation, type NutritionStrategySettings, checkInRecord, loggingBreak, nutritionDayAnnotation } from '@/models/nutrition';
import type { BodyMeasurement } from '@/models/user';

export type CheckInStep = 'introduction' | 'partialLogging' | 'weighIn' | 'fasting' | 'loggingBreak' | 'programUpdate';

/** A reviewed day. `intakeKcal` is missing when nothing was logged. */
export type CheckInDay = { dayKey: string; intakeKcal?: number };
/** What a day can be marked as. */
export type DayMark = 'isPartiallyLogged' | 'isFastingDay';

/** How old a weigh-in may be before the check-in asks for another. */
const weighInRecencyDays = 3;

type FlowInput = {
  /** The Monday of the week it is for. */
  week: Date;
  settings: Omit<NutritionStrategySettings, 'authorId'>;
  /** The current estimate, which a fast check-in holds each day's intake against. */
  expenditureKcal: number;
  meals: readonly MealLog[];
  measurements: readonly BodyMeasurement[];
  /** Whether a logging break is open. */
  isPaused: boolean;
};

/**
 * Goes over the seven days before the day it was due, however late it is opened.
 * Worked out once, when it opens: a step that appeared halfway through would move the finish line.
 */
export function checkInFlow({ week, settings, expenditureKcal, meals, measurements, isPaused }: FlowInput, now: Date) {
  const today = dayKeyOf(now);
  const due = addDays(dayKeyOf(week), dayOffsetInWeek(settings.checkInWeekday));
  const end = due < today ? due : today;
  const days = Array.from({ length: 7 }, (_, index): CheckInDay => {
    const dayKey = addDays(end, index - 7);
    const logged = mealsOnDay(meals, dayKey);
    return { dayKey, intakeKcal: logged.length > 0 ? totalsOf(logged).calories : undefined };
  });
  const logged = days.filter(({ intakeKcal }) => intakeKcal !== undefined);
  const partialDays = !settings.fastCheckIn ? days : logged.filter(({ intakeKcal = 0 }) => intakeKcal < expenditureKcal * EXPENDITURE.partialDayFraction);
  const fastingDays = days.filter(({ intakeKcal }) => intakeKcal === undefined);

  const weighIns = measurements.filter(({ deletedAt, weightKg }) => !deletedAt && weightKg !== undefined);
  const recent = startOfDay(addDays(today, -weighInRecencyDays));
  const hasRecentWeighIn = weighIns.some(({ date }) => date >= recent);

  const included: Record<CheckInStep, boolean> = {
    introduction: !settings.fastCheckIn,
    partialLogging: settings.partialLoggingEnabled && logged.length > 0 && partialDays.length > 0,
    weighIn: settings.weighInEnabled && !hasRecentWeighIn,
    fasting: settings.fastingEnabled && fastingDays.length > 0,
    // Starting one is offered on the last step: few weeks need it, so it isn't a question every week.
    loggingBreak: settings.loggingBreakEnabled && isPaused,
    programUpdate: true,
  };
  return {
    steps: (Object.keys(included) as CheckInStep[]).filter((step) => included[step]),
    partialDays,
    fastingDays,
    loggedDays: logged.length,
    weighIns: weighIns.filter(({ date }) => date >= startOfDay(days[0]!.dayKey) && date < startOfDay(end)).length,
    isLate: due < today,
  };
}

/** The days already marked so. */
export const markedDays = (annotations: readonly NutritionDayAnnotation[], mark: DayMark): ReadonlySet<string> =>
  new Set(annotations.filter((annotation) => annotation[mark]).map(({ dayKey }) => dayKey));

/**
 * Marks each of `days` or takes its mark off, leaving its other mark. A day that already says so is
 * not written again, and one left with no mark is deleted, as the older apps do.
 */
export function markChanges(uid: string, mark: DayMark, days: readonly CheckInDay[], marked: ReadonlySet<string>, annotations: readonly NutritionDayAnnotation[], now: Date): Change[] {
  return days.flatMap(({ dayKey }) => {
    const current = annotations.find((annotation) => annotation.dayKey === dayKey);
    const isMarked = marked.has(dayKey);
    if ((current?.[mark] ?? false) === isMarked) return [];
    const next = { dayKey, authorId: uid, isPartiallyLogged: false, isFastingDay: false, ...current, [mark]: isMarked, dateModified: now };
    const path = `${paths.dayAnnotations(uid)}/${dayKey}`;
    return [next.isPartiallyLogged || next.isFastingDay ? { path, stored: nutritionDayAnnotation.encode(next) } : { path }];
  });
}

/** An open-ended break. An earlier one's end is taken off, or this one would read as over. */
export const breakStarted = (uid: string, now: Date): Change => ({
  path: paths.loggingBreak(uid),
  stored: { ...loggingBreak.encode({ id: 'logging_break', authorId: uid, startDate: now }), [loggingBreak.keys.endDate]: removed },
});

export const breakEnded = (uid: string, now: Date): Change => ({ path: paths.loggingBreak(uid), stored: { [loggingBreak.keys.endDate]: now } });

/** Only the one week is written, so the other is never overwritten. */
export const weekRecorded = (uid: string, outcome: 'lastCompletedWeekStart' | 'lastSkippedWeekStart', weekStart: Date): Change => ({
  path: paths.checkInRecord(uid),
  stored: checkInRecord.encode({ id: 'check_in_record', authorId: uid, [outcome]: weekStart }),
});
