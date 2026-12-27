import {
  AuthorizationRequestStatus, AuthorizationStatus, BiologicalSex, type ObjectTypeIdentifier, type QuantityTypeIdentifier, type SampleTypeIdentifierWriteable, WorkoutActivityType,
  authorizationStatusFor, currentAppSource, getBiologicalSexAsync, getDateOfBirthAsync, getRequestStatusForAuthorization, isHealthDataAvailable, queryQuantitySamples,
  queryStatisticsCollectionForQuantity, requestAuthorization, saveQuantitySample, saveWorkoutSample,
} from '@kingstinct/react-native-healthkit';

import { dayKeyOf } from '@/day';

import type { FoodTotals, Health, HealthSample, HealthScope } from './health';

const id = {
  steps: 'HKQuantityTypeIdentifierStepCount',
  weight: 'HKQuantityTypeIdentifierBodyMass',
  bodyFat: 'HKQuantityTypeIdentifierBodyFatPercentage',
  height: 'HKQuantityTypeIdentifierHeight',
  workout: 'HKWorkoutTypeIdentifier',
} as const;
const food = {
  calories: ['HKQuantityTypeIdentifierDietaryEnergyConsumed', 'kcal'],
  protein: ['HKQuantityTypeIdentifierDietaryProtein', 'g'],
  carbs: ['HKQuantityTypeIdentifierDietaryCarbohydrates', 'g'],
  fat_total: ['HKQuantityTypeIdentifierDietaryFatTotal', 'g'],
} as const satisfies Record<keyof FoodTotals, readonly [QuantityTypeIdentifier, string]>;

const access: Record<HealthScope, { toRead?: readonly ObjectTypeIdentifier[]; toShare?: readonly SampleTypeIdentifierWriteable[] }> = {
  workouts: { toShare: [id.workout] },
  steps: { toRead: [id.steps] },
  body: { toRead: [id.weight, id.bodyFat], toShare: [id.weight] },
  nutrition: { toRead: Object.values(food).map(([type]) => type) },
  dateOfBirth: { toRead: ['HKCharacteristicTypeIdentifierDateOfBirth'] },
  sex: { toRead: ['HKCharacteristicTypeIdentifierBiologicalSex'] },
  height: { toRead: [id.height] },
  weight: { toRead: [id.weight] },
};

/** Any number that isn't above zero asks for every sample. */
const everything = 0;

async function samples(type: typeof id.weight | typeof id.bodyFat, unit: 'kg' | '%', from: Date, to: Date): Promise<HealthSample[]> {
  const own = currentAppSource().bundleIdentifier;
  const found = await queryQuantitySamples(type, { unit, limit: everything, filter: { date: { startDate: from, endDate: to, strictStartDate: true } } });
  return found
    .filter(({ sourceRevision }) => sourceRevision.source.bundleIdentifier !== own)
    .map(({ uuid, quantity, startDate }) => ({ uuid: uuid.toUpperCase(), value: quantity, date: startDate }));
}

async function latest(type: typeof id.weight | typeof id.height, unit: 'kg' | 'cm'): Promise<number | undefined> {
  const [newest] = await queryQuantitySamples(type, { unit, limit: 1, ascending: false });
  return newest?.quantity;
}

/** Each day's total. The store itself leaves out what two devices both counted. */
async function dailyTotals(type: QuantityTypeIdentifier, unit: string, from: Date, to: Date): Promise<[day: string, total: number][]> {
  const days = await queryStatisticsCollectionForQuantity(type, ['cumulativeSum'], from, { day: 1 }, { unit, filter: { date: { startDate: from, endDate: to, strictStartDate: true } } });
  return days.flatMap(({ startDate, sumQuantity }) => (startDate && sumQuantity && sumQuantity.quantity > 0 ? [[dayKeyOf(startDate), sumQuantity.quantity] as [string, number]] : []));
}

const canShare = (type: typeof id.weight | typeof id.workout) => isHealthDataAvailable() && authorizationStatusFor(type) === AuthorizationStatus.sharingAuthorized;

/** Apple Health, through `@kingstinct/react-native-healthkit`. */
export const appleHealth: Health = {
  isAvailable: isHealthDataAvailable,
  ask: async (scope) => void (isHealthDataAvailable() && (await requestAuthorization(access[scope]))),
  wasAsked: async (scope) => isHealthDataAvailable() && (await getRequestStatusForAuthorization(access[scope])) === AuthorizationRequestStatus.unnecessary,
  dailySteps: async (from, to) => new Map((await dailyTotals(id.steps, 'count', from, to)).map(([day, total]) => [day, Math.round(total)])),
  async dailyFood(from, to) {
    const days = new Map<string, FoodTotals>();
    for (const [nutrient, [type, unit]] of Object.entries(food)) {
      for (const [day, total] of await dailyTotals(type, unit, from, to)) days.set(day, { ...days.get(day), [nutrient]: total });
    }
    return days;
  },
  weights: (from, to) => samples(id.weight, 'kg', from, to),
  // A fraction there, whatever the unit's name.
  bodyFat: async (from, to) => (await samples(id.bodyFat, '%', from, to)).map((sample) => ({ ...sample, value: sample.value * 100 })),
  dateOfBirth: getDateOfBirthAsync,
  async sex() {
    const sex = await getBiologicalSexAsync();
    return sex === BiologicalSex.female ? 'female' : sex === BiologicalSex.male ? 'male' : undefined;
  },
  heightCentimeters: () => latest(id.height, 'cm'),
  weightKilograms: () => latest(id.weight, 'kg'),
  saveWeight: async (kilograms, date) => (canShare(id.weight) ? (await saveQuantitySample(id.weight, 'kg', kilograms, date, date))?.uuid.toUpperCase() : undefined),
  async saveWorkout({ start, end, name }) {
    if (canShare(id.workout)) await saveWorkoutSample(WorkoutActivityType.traditionalStrengthTraining, [], start, end, undefined, { HKWorkoutBrandName: name });
  },
};
