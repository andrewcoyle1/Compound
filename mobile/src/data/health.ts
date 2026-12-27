import type { Gender } from '@maths';

/** One reading, in kilograms for a weight and percent for body fat. `uuid` is its id in the health store. */
export type HealthSample = { uuid: string; value: number; date: Date };

/** What one feature needs. Each asks for its own when it is first used, so the system's sheet lists only that. */
export type HealthScope = 'workouts' | 'steps' | 'body' | 'nutrition' | 'dateOfBirth' | 'sex' | 'height' | 'weight';

export type FoodTotals = { calories?: number; protein?: number; carbs?: number; fat_total?: number };

/**
 * The phone's health store: Apple Health, and later Health Connect. What the user refused reads as
 * empty, never as a failure. Days are the device's, by their `yyyy-MM-dd`.
 */
export interface Health {
  isAvailable(): boolean;
  /** Shows the system's sheet for what hasn't been asked about yet. */
  ask(scope: HealthScope): Promise<void>;
  /** Whether everything in it has been asked about, however it was answered. */
  wasAsked(scope: HealthScope): Promise<boolean>;
  /** Each day's steps, a step two devices counted only once. Days with none are left out. */
  dailySteps(from: Date, to: Date): Promise<Map<string, number>>;
  dailyFood(from: Date, to: Date): Promise<Map<string, FoodTotals>>;
  /** Without what this app wrote there. */
  weights(from: Date, to: Date): Promise<HealthSample[]>;
  bodyFat(from: Date, to: Date): Promise<HealthSample[]>;
  dateOfBirth(): Promise<Date | undefined>;
  sex(): Promise<Gender | undefined>;
  heightCentimeters(): Promise<number | undefined>;
  weightKilograms(): Promise<number | undefined>;
  /** Saves a weigh-in if it may, and answers its id there. */
  saveWeight(kilograms: number, date: Date): Promise<string | undefined>;
  /** Saves a strength workout if it may. */
  saveWorkout(workout: { start: Date; end: Date; name: string }): Promise<void>;
}

type Held = {
  isAvailable: boolean;
  steps: Map<string, number>;
  food: Map<string, FoodTotals>;
  weights: HealthSample[];
  bodyFat: HealthSample[];
  dateOfBirth?: Date;
  sex?: Gender;
  heightCentimeters?: number;
  weightKilograms?: number;
};

/** A health store in memory, for samples and tests. */
export function memoryHealth(given: Partial<Held> = {}) {
  const held: Held = { isAvailable: true, steps: new Map(), food: new Map(), weights: [], bodyFat: [], ...given };
  const asked = new Set<HealthScope>();
  const saved = { weights: [] as { kilograms: number; date: Date }[], workouts: [] as { start: Date; end: Date; name: string }[] };
  const within = (samples: HealthSample[], from: Date, to: Date) => samples.filter(({ date }) => date >= from && date < to);
  return {
    held,
    asked,
    saved,
    isAvailable: () => held.isAvailable,
    ask: async (scope) => void asked.add(scope),
    wasAsked: async (scope) => asked.has(scope),
    dailySteps: async () => held.steps,
    dailyFood: async () => held.food,
    weights: async (from, to) => within(held.weights, from, to),
    bodyFat: async (from, to) => within(held.bodyFat, from, to),
    dateOfBirth: async () => held.dateOfBirth,
    sex: async () => held.sex,
    heightCentimeters: async () => held.heightCentimeters,
    weightKilograms: async () => held.weightKilograms,
    async saveWeight(kilograms, date) {
      saved.weights.push({ kilograms, date });
      return `00000000-0000-4000-8000-${`${saved.weights.length}`.padStart(12, '0')}`;
    },
    saveWorkout: async (workout) => void saved.workouts.push(workout),
  } satisfies Health & { held: Held; asked: Set<HealthScope>; saved: typeof saved };
}
