/** What Apple Health's days change in the user's documents (`import_rules.dart`, `health_repository.dart`). */
import type { Change } from '@/data/changes';
import type { FoodTotals, HealthSample } from '@/data/health';
import { paths } from '@/data/sources';
import { removed } from '@/data/store';
import { dayKeyOf, startOfDay } from '@/day';
import { mealDeleted, mealSaved } from '@/features/nutrition/logMeal';
import { type MealLog, healthKitMealId } from '@/models/nutrition';
import { type BodyMeasurement, type Steps, bodyMeasurement, steps } from '@/models/user';

type Importing = { uid: string; now: Date };

const seconds = (date: Date) => Math.floor(date.getTime() / 1000);

function byDay<T extends { date: Date }>(entries: readonly T[]): Map<string, T[]> {
  const days = new Map<string, T[]>();
  for (const entry of entries) {
    const day = dayKeyOf(entry.date);
    days.set(day, [...(days.get(day) ?? []), entry]);
  }
  return days;
}

/**
 * One entry a day, holding the day's total. `entries` are the user's, deleted ones too: a day the user
 * deleted stays deleted. Nothing read changes nothing, since that is also what no access looks like.
 */
export function stepChanges(totals: ReadonlyMap<string, number>, entries: readonly Steps[], { uid, now, from }: Importing & { from: Date }): Change[] {
  if (totals.size === 0) return [];
  const days = byDay(entries);
  const imported = entries.filter(({ source, date }) => source === 'healthkit' && date >= from).map(({ date }) => dayKeyOf(date));
  return [...new Set([...totals.keys(), ...imported])].sort().flatMap((day): Change[] => {
    const total = totals.get(day) ?? 0;
    const entered = days.get(day) ?? [];
    const existing = entered.find(({ source }) => source === 'healthkit');
    if (existing) {
      if (existing.deletedAt || existing.number === total) return [];
      return [{ path: `${paths.steps(uid)}/${existing.id}`, stored: { [steps.keys.number]: total, [steps.keys.dateModified]: now }, isUpdate: true }];
    }
    // Nothing to add, or a count entered here that day is as high.
    if (total <= 0 || entered.some(({ deletedAt, number }) => !deletedAt && number >= total)) return [];
    const date = startOfDay(day);
    // By the day, so two devices that import it make one entry.
    const entry: Steps = { id: `healthkit-steps-${seconds(date)}`, authorId: uid, number: total, date, source: 'healthkit', dateCreated: now, dateModified: now };
    return [{ path: `${paths.steps(uid)}/${entry.id}`, stored: steps.encode(entry) }];
  });
}

const uuidPattern = /^[0-9A-F]{8}-(?:[0-9A-F]{4}-){3}[0-9A-F]{12}$/;
/** Nothing else may be stored as one, or no app could read the entry. */
export const healthUuid = (id: string | undefined): string | undefined => (id && uuidPattern.test(id.toUpperCase()) ? id.toUpperCase() : undefined);

function bestOfDay(samples: readonly HealthSample[], isBetter: (one: HealthSample, best: HealthSample) => boolean): Map<string, HealthSample> {
  const days = new Map<string, HealthSample>();
  for (const sample of samples) {
    const best = days.get(dayKeyOf(sample.date));
    if (!best || isBetter(sample, best)) days.set(dayKeyOf(sample.date), sample);
  }
  return days;
}

/** One entry a day, at its lowest weigh-in and its latest body fat. */
export function bodyChanges({ weights, bodyFat }: { weights: readonly HealthSample[]; bodyFat: readonly HealthSample[] }, entries: readonly BodyMeasurement[], uid: string): Change[] {
  if (weights.length === 0) return [];
  const lowest = bestOfDay(weights, (one, best) => one.value < best.value);
  const latestFat = bestOfDay(bodyFat, (one, best) => one.date > best.date);
  const days = byDay(entries);
  const { keys } = bodyMeasurement;
  const imported = entries.filter(({ source }) => source === 'healthkit').map(({ date }) => dayKeyOf(date));
  return [...new Set([...lowest.keys(), ...imported])].sort().flatMap((day): Change[] => {
    const weight = lowest.get(day);
    const fat = latestFat.get(day);
    const entered = days.get(day) ?? [];
    const existing = entered.find(({ source }) => source === 'healthkit');
    if (existing?.deletedAt) return [];
    if (!weight) {
      if (existing?.weightKg === undefined) return [];
      // Deleted in Health. What was added to the entry here stays.
      return [{ path: `${paths.measurements(uid)}/${existing.id}`, stored: { [keys.weightKg]: removed, [keys.bodyFatPercentage]: removed, [keys.healthKitUuid]: removed }, isUpdate: true }];
    }
    const uuid = healthUuid(weight.uuid);
    if (existing) {
      // The same reading again leaves the weight be, so one the user took out here doesn't come back.
      const isNew = existing.healthKitUuid !== uuid;
      const isNewFat = fat !== undefined && existing.bodyFatPercentage !== fat.value;
      if (!isNew && !isNewFat) return [];
      return [{
        path: `${paths.measurements(uid)}/${existing.id}`,
        stored: {
          ...(isNew ? { [keys.weightKg]: weight.value, [keys.date]: weight.date, [keys.healthKitUuid]: uuid ?? removed } : {}),
          ...(isNewFat ? { [keys.bodyFatPercentage]: fat.value } : {}),
        },
        isUpdate: true,
      }];
    }
    // A weigh-in logged here that day already reads as low.
    if (entered.some(({ deletedAt, weightKg }) => !deletedAt && weightKg !== undefined && weightKg <= weight.value)) return [];
    const entry: BodyMeasurement = {
      id: `healthkit-${uid}-${seconds(startOfDay(day))}`, authorId: uid, date: weight.date, source: 'healthkit', dateCreated: weight.date,
      weightKg: weight.value, bodyFatPercentage: fat?.value, healthKitUuid: uuid,
    };
    return [{ path: `${paths.measurements(uid)}/${entry.id}`, stored: bodyMeasurement.encode(entry) }];
  });
}

/** What other apps logged that day, as one quick-add item. The library has no such food, so only the day's totals count it. */
function healthMeal(uid: string, day: string, nutrients: FoodTotals): MealLog {
  const id = healthKitMealId(day);
  return {
    mealId: id, authorId: uid, dayKey: day, date: startOfDay(day),
    items: [{ itemId: id, sourceType: 'quick_add', sourceId: id, displayName: 'Apple Health', amount: 1, unit: 'serving', nutrients }],
  };
}

const isSame = (a: FoodTotals, b: FoodTotals) => (['calories', 'protein', 'carbs', 'fat_total'] as const).every((key) => a[key] === b[key]);

/** One meal a day, gone when the day empties. One a meal logged here stands in for is kept right too, for when that meal goes. */
export function foodChanges(totals: ReadonlyMap<string, FoodTotals>, meals: readonly MealLog[], { uid, from }: { uid: string; from: Date }): Change[] {
  if (totals.size === 0) return [];
  const imported = new Map(meals.filter(({ mealId, dayKey }) => mealId === healthKitMealId(dayKey)).map((meal) => [meal.dayKey, meal]));
  const kept = [...imported.values()].filter(({ date }) => date >= from).map(({ dayKey }) => dayKey);
  return [...new Set([...totals.keys(), ...kept])].sort().flatMap((day): Change[] => {
    const existing = imported.get(day);
    const total = totals.get(day);
    if (!total) return existing ? [mealDeleted(existing)] : [];
    return existing && isSame(existing.items[0]?.nutrients ?? {}, total) ? [] : [mealSaved(healthMeal(uid, day, total))];
  });
}
