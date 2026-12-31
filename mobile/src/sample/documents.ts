/**
 * What the sample build's user has logged, as the documents Firestore would hold, so every screen
 * reads the sample exactly as it reads a real account.
 */
import catalogue from '@contracts/catalogue/PrebuiltExercises.json';

import { dayKeyOf } from '@/day';
import { paths } from '@/data/sources';
import { sampleUser } from '@/features/auth/auth';
import { newGym } from '@/features/gyms/gym';
import { type OnboardingStep, disclaimerVersion, onboardingSteps } from '@/features/onboarding/onboarding';
import type { Model, Stored, Value } from '@/models/codec';
import { type GymProfile, gymProfile } from '@/models/gym';
import * as nutrition from '@/models/nutrition';
import { type ActivityNotification, type SessionComment, activityNotification, challenge, coachChat, followRequest, sessionComment, share } from '@/models/social';
import * as training from '@/models/training';
import * as user from '@/models/user';

import { sampleChat } from './coach';
import { samplePhotos } from './photos';

const uid = sampleUser.uid;
const activeMesocycleId = 'sample-mesocycle';
const gymId = 'sample-gym';
const earlierMesocycleId = 'sample-earlier-mesocycle';

type Documents = Record<string, Stored>;

function documents<M extends Model<any, any>>(collection: string, model: M, values: Value<M>[], idOf: (value: Value<M>) => string): Documents {
  return Object.fromEntries(values.map((value) => [`${collection}/${idOf(value)}`, model.encode(value)]));
}

/** `days` before `now`, at the given time. */
function ago(now: Date, days: number, hour: number, minute = 0): Date {
  return new Date(now.getFullYear(), now.getMonth(), now.getDate() - days, hour, minute);
}

/** A profile that has got as far as `step` of onboarding, and what it had saved on the way. */
export function onboardingDocuments(now: Date, step: OnboardingStep): Documents {
  const all = sampleDocuments(now);
  const path = `users/${uid}`;
  const { keys } = user.user;
  const saved: Record<OnboardingStep, readonly (keyof user.User)[]> = {
    account: [],
    disclaimer: ['submittedFirstName', 'submittedDateOfBirth', 'submittedGender', 'submittedHeightCentimeters', 'submittedWeightKilograms', 'submittedExerciseFrequency', 'submittedDailyActivityLevel'],
    goal: ['acceptedHealthDisclaimerVersion'],
    gym: ['submittedCurrentGoalId'],
    program: ['submittedFavouriteGymProfileId'],
    diet: ['submittedActiveMesocycleId'],
  };
  const fields = onboardingSteps.slice(0, onboardingSteps.indexOf(step) + 1).flatMap((done) => saved[done]);
  const from: Record<string, unknown> = { ...all[path], [keys.acceptedHealthDisclaimerVersion]: disclaimerVersion };
  return {
    ...(step === 'diet' ? all : {}),
    [path]: { [keys.userId]: uid, [keys.didCompleteOnboarding]: false, ...Object.fromEntries(fields.map((field) => [keys[field], from[keys[field]]])) },
  };
}

type Sample = {
  checkInIsDue?: boolean;
  hasCoach?: boolean;
  isOnBreak?: boolean;
  /** Everything done, or a day of rest. Otherwise the pull day and dinner are still to come. */
  today?: 'done' | 'rest';
  /** Nothing eaten today after this. */
  until?: Date;
  /** Ice cream last night. */
  isOverYesterday?: boolean;
  /** Calories and macros to eat to. */
  hasTargets?: boolean;
};

/** The user's profile as the functions copy it for others: a few of its fields. */
const publicCopy = (now: Date): Documents => {
  const { userId, firstName, lastName, displayName, username, followingIds, isPrivate, weeklySessionGoal, didCompleteOnboarding } = profile(now);
  return {
    [`${paths.publicProfiles}/${uid}`]: user.user.encode({ userId, firstName, lastName, displayName, username, followingIds, isPrivate, weeklySessionGoal, didCompleteOnboarding }),
  };
};

export function sampleDocuments(now: Date, { checkInIsDue = false, hasCoach = true, isOnBreak = false, today, until, isOverYesterday = false, hasTargets = true }: Sample = {}): Documents {
  const { mesocycles, macrocycles, workout } = program(now);
  const eaten = [...meals(now), ...(today === 'done' ? [dinner(now)] : []), ...(isOverYesterday ? [iceCream(now)] : [])];
  const trained = today === 'done' ? [betterPull(now)] : today === 'rest' ? [restDay(now)] : [];
  return {
    [`users/${uid}`]: user.user.encode(profile(now)),
    ...publicCopy(now),
    ...documents(paths.sessions(uid), training.workoutSession, [...sessions(now), ...trained], ({ id }) => id),
    ...documents(`users/${uid}/strava_activities`, training.stravaImportedActivity, runs(now), ({ id }) => id),
    ...documents(paths.mesocycles(uid), training.mesocycle, mesocycles, ({ id }) => id),
    ...documents(paths.macrocycles(uid), training.macrocycle, macrocycles, ({ id }) => id),
    ...documents(paths.workouts(uid), training.workoutTemplate, [workout], ({ workoutId }) => workoutId),
    ...documents(paths.meals(uid), nutrition.mealLog, eaten.filter(({ date, dayKey }) => !until || date <= until || dayKey !== dayKeyOf(now)), ({ mealId }) => mealId),
    ...documents(paths.progressPhotos(uid), user.progressPhoto, progressPhotos(now), ({ id }) => id),
    ...documents(paths.measurements(uid), user.bodyMeasurement, weighIns(now), ({ id }) => id),
    ...documents(paths.steps(uid), user.steps, steps(now), ({ id }) => id),
    ...documents(paths.foods(uid), nutrition.food, sampleFoods(now), ({ ingredientId }) => ingredientId),
    ...documents(paths.recipes(uid), nutrition.recipeTemplate, recipes(now), ({ recipeId }) => recipeId),
    ...documents(paths.gyms(uid), gymProfile, gyms(now), ({ id }) => id),
    ...(hasTargets ? { [paths.dietPlan(uid)]: nutrition.dietPlan.encode(dietPlan(now)) } : {}),
    [paths.goal(uid)]: user.weightGoal.encode({
      goalId: uid, userId: uid, objective: 'loseWeight', startingWeightKg: 84, targetWeightKg: 78, weeklyChangeKg: 0.4, createdAt: ago(now, 40, 9), status: 'active',
    }),
    [paths.checkInRecord(uid)]: nutrition.checkInRecord.encode({
      id: 'check_in_record', authorId: uid, lastCompletedWeekStart: ago(now, ((now.getDay() + 6) % 7) + (checkInIsDue ? 7 : 0), 0),
    }),
    ...(isOnBreak ? { [paths.loggingBreak(uid)]: nutrition.loggingBreak.encode({ id: 'logging_break', authorId: uid, startDate: ago(now, 2, 9) }) } : {}),
    [paths.privateSettings(uid)]: user.privateUserSettings.encode({ pushMealReminders: true, socialPushStreakReminder: true, coachConsent: hasCoach, coachConsentAt: hasCoach ? ago(now, 7, 9) : undefined }),
    ...(hasCoach ? documents(paths.coachChats(uid), coachChat, [sampleChat(now)], ({ id }) => id) : {}),
    ...friends(now),
  };
}

/** A friend's like, for the banner that says what just happened. */
export const newsPath = `${paths.notifications(uid)}/sample-news`;
export const news = (now: Date): Stored =>
  activityNotification.encode({ type: 'like', actorId: friendId('Bob'), actorName: 'Bob', sessionId: 'sample-session-1', sessionAuthorId: uid, dateCreated: now, isRead: false, isReply: false });

function gyms(now: Date): GymProfile[] {
  const named = (id: string, name: string) => {
    let next = 0;
    return newGym({ uid, name, now: ago(now, 60, 9), unit: 'kilograms', stackName: 'Kilogram stack', newId: () => (next++ === 0 ? id : `${id}-${next}`) });
  };
  const home = named('sample-home-gym', 'Garage');
  return [named(gymId, 'City Gym'), { ...home, cableMachines: home.cableMachines.map((machine) => ({ ...machine, isActive: false })) }];
}

function profile(now: Date): user.User {
  return {
    userId: uid,
    email: sampleUser.email,
    displayName: sampleUser.displayName,
    firstName: 'Alice',
    lastName: 'Cooper',
    username: 'alice.cooper',
    creationDate: ago(now, 180, 9),
    submittedDateOfBirth: new Date(1996, 10, 13),
    submittedGender: 'female',
    submittedHeightCentimeters: 175,
    submittedWeightKilograms: 84,
    submittedExerciseFrequency: '3-4',
    submittedDailyActivityLevel: 'moderate',
    submittedCurrentGoalId: uid,
    submittedActiveMesocycleId: activeMesocycleId,
    submittedFavouriteGymProfileId: gymId,
    weeklySessionGoal: 4,
    followingIds: friendsOf.map(({ name }) => friendId(name)),
    didCompleteOnboarding: true,
  };
}

// MARK: - Training

const exercises = new Map(catalogue.exercises.map((stored) => [stored.id, training.exercise.decode(stored)]));

/** An exercise, the weight and reps its sets reach now, and how much its weight goes up at a time. */
type Lift = { id: string; kg: number; reps: number[]; step: number; warmUps?: [kg: number, reps: number][]; restSeconds: number };
type SampleWorkout = { id: string; name: string; lifts: Lift[] };

const push: SampleWorkout = {
  id: 'sample-push',
  name: 'Push Day A',
  lifts: [
    { id: 'system-barbell-bench-press', kg: 82.5, reps: [8, 8, 7], step: 2.5, warmUps: [[40, 10], [60, 5]], restSeconds: 180 },
    { id: 'system-45-degree-incline-dumbbell-press', kg: 28, reps: [10, 9, 8], step: 2, restSeconds: 120 },
    { id: 'system-dumbbell-seated-shoulder-press', kg: 22, reps: [10, 9, 9], step: 2, restSeconds: 120 },
    { id: 'system-cable-pushdown-straight-bar', kg: 32.5, reps: [12, 11, 10], step: 2.5, restSeconds: 90 },
  ],
};
const pull: SampleWorkout = {
  id: 'sample-pull',
  name: 'Pull Day A',
  lifts: [
    { id: 'system-t-bar-row', kg: 60, reps: [10, 10, 10], step: 2.5, warmUps: [[30, 10]], restSeconds: 150 },
    { id: 'system-wide-grip-cable-lat-pulldown', kg: 65, reps: [10, 10, 9], step: 2.5, restSeconds: 120 },
    { id: 'system-seated-row', kg: 70, reps: [9, 9, 9], step: 2.5, restSeconds: 120 },
    { id: 'system-ez-barbell-preacher-curl', kg: 27.5, reps: [11, 11, 10], step: 2.5, restSeconds: 90 },
    { id: 'system-cable-rope-hammer-curl', kg: 20, reps: [14, 13], step: 2.5, restSeconds: 90 },
  ],
};
const legs: SampleWorkout = {
  id: 'sample-legs',
  name: 'Leg Day A',
  lifts: [
    { id: 'system-barbell-squat', kg: 110, reps: [6, 6, 5], step: 2.5, warmUps: [[60, 5], [90, 2]], restSeconds: 210 },
    { id: 'system-barbell-romanian-deadlift', kg: 95, reps: [8, 8, 8], step: 2.5, restSeconds: 150 },
    { id: 'system-seated-leg-extension', kg: 55, reps: [12, 12, 11], step: 5, restSeconds: 90 },
    { id: 'system-lying-leg-curl', kg: 45, reps: [12, 11, 10], step: 5, restSeconds: 90 },
  ],
};

const exerciseOf = ({ id }: Lift) => {
  const found = exercises.get(id);
  if (!found) throw new Error(`The catalogue has no ${id}`);
  return found;
};

/** Push yesterday, legs two days before that, pull two days before: the same every five days, back about six months. */
const rhythm: [workout: SampleWorkout, daysAgo: number][] = [[push, 1], [legs, 3], [pull, 5]];
const cycleDays = 5;

/** The block began with the push day three microcycles back, so today is the third microcycle's pull day. */
const blockStartedDaysAgo = 1 + 2 * cycleDays;

/** Runs brought in from Strava, two a week. */
const runs = (now: Date): training.StravaImportedActivity[] =>
  [2, 5, 9, 12, 16, 19].map((daysAgo, index) => ({
    id: `${8000 + index}`, name: index % 2 === 0 ? 'Morning Run' : 'Lunch Run', sportType: 'Run', startDate: ago(now, daysAgo, index % 2 === 0 ? 7 : 12), elapsedTime: 1800 + index * 60, movingTime: 1740 + index * 45,
    distance: 5200 + index * 310,
  }));

function sessions(now: Date): training.WorkoutSession[] {
  return Array.from({ length: 34 }, (_, cyclesAgo) => cyclesAgo)
    .filter((cyclesAgo) => cyclesAgo !== 9 && cyclesAgo !== 10) // Two weeks away.
    .flatMap((cyclesAgo) => rhythm.map(([workout, daysAgo]) => session(workout, now, daysAgo + cyclesAgo * cycleDays, cyclesAgo)));
}

function session({ id, name, lifts }: SampleWorkout, now: Date, daysAgo: number, cyclesAgo: number): training.WorkoutSession {
  const start = ago(now, daysAgo, 18, 5);
  const sessionId = `sample-session-${daysAgo}`;
  let clock = start.getTime();
  const logged = lifts.map((lift, index): training.WorkoutExercise => {
    const exercise = exerciseOf(lift);
    const kg = Math.max(lift.kg * 0.6, lift.kg - lift.step * Math.floor(cyclesAgo / 2));
    const rows = [...(lift.warmUps ?? []).map(([warmUp, reps]) => ({ kg: warmUp, reps, isWarmup: true })), ...lift.reps.map((reps) => ({ kg, reps, isWarmup: false }))];
    return {
      id: `${sessionId}-${index}`,
      authorId: uid,
      templateId: lift.id,
      name: exercise.name,
      trackingMode: 'weightReps',
      index,
      imageName: exercise.imageUrl,
      restSeconds: lift.restSeconds,
      setTargets: setTargets(lift),
      equipmentVariations: [],
      substituteExerciseIds: [],
      sets: rows.map(({ kg: weightKg, reps, isWarmup }, setIndex): training.WorkoutSet => {
        clock += (lift.restSeconds + 45) * 1000;
        const at = new Date(clock);
        return {
          id: `${sessionId}-${index}-${setIndex}`, authorId: uid, index: setIndex, reps, weightKg, isWarmup, completedAt: at, dateCreated: at,
          rpe: isWarmup ? undefined : 8 + Math.min(1.5, setIndex * 0.5),
        };
      }),
    };
  });
  const endedAt = new Date(clock);
  return {
    id: sessionId,
    // One microcycle's are left for Strava's page to offer.
    stravaActivityId: cyclesAgo === 2 ? undefined : 9000 + daysAgo,
    authorId: uid,
    name,
    workoutTemplateId: id,
    mesocycleId: daysAgo <= blockStartedDaysAgo ? activeMesocycleId : earlierMesocycleId,
    dateCreated: start,
    dateModified: endedAt,
    endedAt,
    exercises: logged,
    isRestDay: false,
    likedByUserIds: daysAgo === 1 ? [friendId('Bob')] : [],
  };
}

/** Today's pull day, with more on the bar than ever. */
function betterPull(now: Date): training.WorkoutSession {
  const done = session({ ...pull, lifts: pull.lifts.map((lift, index) => (index === 0 ? { ...lift, kg: lift.kg + lift.step } : lift)) }, now, 0, 0);
  return { ...done, id: 'sample-session-today' };
}

function restDay(now: Date): training.WorkoutSession {
  const at = ago(now, 0, 7);
  return {
    id: 'sample-rest-today', authorId: uid, name: 'Rest', workoutTemplateId: 'sample-rest', mesocycleId: activeMesocycleId, dateCreated: at, dateModified: at, endedAt: at, exercises: [], isRestDay: true,
    likedByUserIds: [],
  };
}

const setTargets = ({ id, reps }: Lift): training.SetTarget[] =>
  reps.map((_, index) => ({ id: `${id}-${index + 1}`, setNumber: index + 1, minReps: 8, maxReps: 12, rirTarget: 2, setType: 'standard' }));

/** The mesocycle the user is following. */
export const sampleHistory = (now: Date) => ({ profile: profile(now), sessions: sessions(now) });
export const sampleMesocycle = (now: Date) => program(now).mesocycles[0]!;

function program(now: Date): { mesocycles: training.Mesocycle[]; macrocycles: training.Macrocycle[]; workout: training.WorkoutTemplate } {
  const startedAt = ago(now, blockStartedDaysAgo, 8);
  const dates = { dateCreated: startedAt, dateModified: startedAt };
  const plan = ({ id, name, lifts }: SampleWorkout): training.WorkoutTemplate => ({
    workoutId: id,
    authorId: uid,
    name,
    ...dates,
    exercises: lifts.map((lift) => ({
      id: `${id}-${lift.id}`, exercise: exerciseOf(lift), setTargets: setTargets(lift), setRestTimers: true, warmupSetCount: lift.warmUps?.length,
      restSeconds: lift.restSeconds, substituteExerciseIds: [], setTargetsByMicrocycle: [],
    })),
  });
  const workoutTemplates = [plan(push), plan(pull), plan(legs), { workoutId: 'sample-rest', authorId: uid, name: 'Rest', exercises: [], ...dates }];
  const mesocycle: training.Mesocycle = {
    id: activeMesocycleId, authorId: uid, name: 'Push Pull Legs', icon: 'dumbbell', colour: '#FF9500', numMicrocycles: 6, deload: 'end', periodisation: false, ...dates,
    workoutTemplates,
  };
  const macrocycle: training.Macrocycle = {
    id: 'sample-macrocycle', authorId: uid, name: 'Winter Strength', mesocycleIds: [earlierMesocycleId, activeMesocycleId], status: 'active', mesocycleIndex: 1,
    mesocycleStartedAt: startedAt, skips: [], iteration: 1, ...dates,
  };
  const quick = plan(push);
  return {
    mesocycles: [mesocycle, { ...mesocycle, id: earlierMesocycleId, name: 'Base Building', icon: 'flag.pattern.checkered', colour: '#000000', numMicrocycles: 8 }],
    macrocycles: [macrocycle, { ...macrocycle, id: 'sample-ended-macrocycle', name: 'Summer Cut', mesocycleIds: [earlierMesocycleId], status: 'ended', mesocycleIndex: 0 }],
    workout: {
      ...quick,
      workoutId: 'sample-quick-push',
      name: 'Quick Push',
      description: 'For days with half an hour.',
      exercises: quick.exercises.slice(0, 3).map((one, index) => ({
        ...one,
        supersetGroupId: index > 0 ? 'sample-superset' : undefined,
        notes: index === 0 ? 'Pause for a second at the bottom.' : undefined,
        setTargets: index === 0 ? one.setTargets.map((target, set) => ({ ...target, minReps: 5 + set, maxReps: 7 + set })) : one.setTargets,
      })),
    },
  };
}

// MARK: - Nutrition

/** Per 100 g: calories, protein, carbs, fat, fiber, sugar, and sodium in milligrams. */
const foods = {
  'Ice Cream': [207, 3.5, 23.6, 11, 0.7, 21.2, 80],
  'Rolled Oats': [379, 13.2, 67.7, 6.5, 10.1, 1, 6],
  'Reduced-Fat Milk': [46, 3.5, 4.7, 1.7, 0, 4.7, 44],
  Banana: [89, 1.1, 22.8, 0.3, 2.6, 12.2, 1],
  Blueberries: [57, 0.7, 14.5, 0.3, 2.4, 10, 1],
  'Greek Yogurt': [59, 10.3, 3.6, 0.4, 0, 3.2, 36],
  Eggs: [143, 12.6, 0.7, 9.5, 0, 0.4, 142],
  'Whole Wheat Bread': [247, 13, 41, 3.4, 7, 6, 450],
  Avocado: [160, 2, 8.5, 14.7, 6.7, 0.7, 7],
  'Chicken Breast': [165, 31, 0, 3.6, 0, 0, 74],
  'Basmati Rice': [121, 3.5, 25.2, 0.4, 0.4, 0.1, 1],
  Broccoli: [34, 2.8, 6.6, 0.4, 2.6, 1.7, 33],
  Salmon: [208, 20.4, 0, 13.4, 0, 0, 59],
  'Sweet Potato': [86, 1.6, 20.1, 0.1, 3, 4.2, 55],
  Almonds: [579, 21.2, 21.6, 49.9, 12.5, 4.4, 1],
  'Lean Ground Beef': [137, 21.4, 0, 5.5, 0, 0, 66],
  Pasta: [149, 5.9, 30, 1.7, 3.9, 0.8, 4],
} satisfies Record<string, [number, number, number, number, number, number, number]>;
type Plate = Partial<Record<keyof typeof foods, number>>;

/** Two days' eating by turns; today has had all but dinner. */
const menus: [hour: number, plate: Plate][][] = [
  [
    [7, { 'Rolled Oats': 70, 'Reduced-Fat Milk': 250, Banana: 120 }],
    [12, { 'Chicken Breast': 180, 'Basmati Rice': 200, Broccoli: 120 }],
    [16, { 'Greek Yogurt': 200, Blueberries: 80, Almonds: 15 }],
    [19, { Salmon: 180, 'Sweet Potato': 350, Broccoli: 150 }],
    [21, { 'Greek Yogurt': 200, 'Rolled Oats': 40 }],
  ],
  [
    [8, { Eggs: 150, 'Whole Wheat Bread': 100, Avocado: 70 }],
    [13, { 'Lean Ground Beef': 200, Pasta: 300, Broccoli: 100 }],
    [16, { 'Greek Yogurt': 200, Banana: 120 }],
    [20, { 'Chicken Breast': 200, 'Basmati Rice': 300, Avocado: 60 }],
  ],
];

const foodId = (name: string) => `sample-food-${name.toLowerCase().replace(/\W+/g, '-')}`;

function nutrientsIn(name: keyof typeof foods, amount: number): nutrition.NutrientMap {
  const [calories, protein, carbs, fat, fiber, sugar, sodium] = foods[name].map((per100) => (per100 * amount) / 100) as [number, number, number, number, number, number, number];
  return { calories, protein, carbs, fat_total: fat, fiber, sugar, sodium_mg: sodium };
}

const sampleFoods = (now: Date): nutrition.Food[] => (Object.keys(foods) as (keyof typeof foods)[]).map((name) => sampleFood(name, now));

/** The foods with a household measure of their own. */
const portions: Partial<Record<keyof typeof foods, Partial<nutrition.Food>>> = { 'Rolled Oats': { portionName: 'cup', portionSize: 0.5, servingWeight: 40 } };

const sampleFood = (name: keyof typeof foods, now: Date): nutrition.Food => ({
  ingredientId: foodId(name), authorId: uid, name, measurementMethod: 'weight', nutrients: nutrientsIn(name, 100), dateCreated: ago(now, 90, 9), dateModified: ago(now, 90, 9), ...portions[name],
});

function recipes(now: Date): nutrition.RecipeTemplate[] {
  const recipe = (name: string, description: string, servingQuantity: number, plate: Plate, preparationSteps: string[], prepTimeMins: number, cookTimeMins: number) => ({
    recipeId: `sample-recipe-${name.toLowerCase().replace(/\W+/g, '-')}`, authorId: uid, name, description, servingQuantity, preparationSteps, prepTimeMins, cookTimeMins,
    dateCreated: ago(now, 60, 9), dateModified: ago(now, 60, 9),
    ingredients: (Object.entries(plate) as [keyof typeof foods, number][]).map(([food, amount]) => ({ ingredient: sampleFood(food, now), amount, unit: 'grams' as const })),
  });
  return [
    recipe('Overnight Oats', 'Breakfast made the night before.', 2, { 'Rolled Oats': 120, 'Greek Yogurt': 300, 'Reduced-Fat Milk': 200, Blueberries: 150 },
      ['Mix the oats, yogurt and milk.', 'Leave in the fridge overnight.', 'Top with the blueberries.'], 10, 0),
    recipe('Chicken Rice Bowl', 'Four lunches from one pan.', 4, { 'Chicken Breast': 720, 'Basmati Rice': 800, Broccoli: 500, Avocado: 200 },
      ['Cook the rice.', 'Fry the chicken for 12 minutes.', 'Steam the broccoli and slice the avocado.'], 15, 25),
  ];
}

function mealItem(name: keyof typeof foods, amount: number, itemId: string): nutrition.MealItem {
  return {
    itemId, sourceType: 'ingredient', sourceId: foodId(name), displayName: name, amount, unit: 'g', resolvedGrams: amount,
    nutrients: nutrientsIn(name, amount),
  };
}

export function meals(now: Date): nutrition.MealLog[] {
  return Array.from({ length: 60 }, (_, daysAgo) => daysAgo)
    .filter((daysAgo) => daysAgo % 9 !== 8) // A day not logged now and then.
    .flatMap((daysAgo) => {
      const menu = menus[daysAgo % 2]!;
      return (daysAgo === 0 ? menu.slice(0, 3) : menu).map(([hour, plate], index): nutrition.MealLog => {
        const at = ago(now, daysAgo, hour, 15);
        const mealId = `sample-meal-${dayKeyOf(at)}-${index}`;
        return {
          mealId, authorId: uid, dayKey: dayKeyOf(at), date: at,
          items: Object.entries(plate).map(([name, amount], item) => mealItem(name as keyof typeof foods, amount, `${mealId}-${item}`)),
        };
      });
    });
}

/** What is left of the day's target. */
const dinner = (now: Date): nutrition.MealLog => {
  const at = ago(now, 0, 19, 20);
  const plate: Plate = { Salmon: 200, 'Sweet Potato': 350, Avocado: 100, 'Greek Yogurt': 250 };
  return {
    mealId: 'sample-dinner', authorId: uid, dayKey: dayKeyOf(at), date: at,
    items: Object.entries(plate).map(([name, amount], item) => mealItem(name as keyof typeof foods, amount, `sample-dinner-${item}`)),
  };
};

/** What takes yesterday past its target. */
const iceCream = (now: Date): nutrition.MealLog => {
  const at = ago(now, 1, 21, 40);
  return { mealId: 'sample-ice-cream', authorId: uid, dayKey: dayKeyOf(at), date: at, items: [mealItem('Ice Cream', 155, 'sample-ice-cream-0')] };
};

function dietPlan(now: Date): nutrition.DietPlan {
  const day = (calories: number) => ({ calories, proteinGrams: 165, fatGrams: 75, carbGrams: (calories - 165 * 4 - 75 * 9) / 4 });
  return {
    planId: uid, userId: uid, createdAt: ago(now, 40, 9), tdeeEstimate: 2850, preferredDiet: 'balanced', calorieFloor: 'standard', trainingType: 'moderate',
    calorieDistribution: 'even', proteinIntake: 'moderate', days: Array.from({ length: 7 }, () => day(2450)),
  };
}

// MARK: - Body

/** About 0.3 kg a week down to 82.4 kg today, with the day-to-day noise of real weigh-ins. */
function weighIns(now: Date): user.BodyMeasurement[] {
  return Array.from({ length: 120 }, (_, index) => 119 - index)
    .filter((daysAgo) => daysAgo % 5 !== 3)
    .map((daysAgo) => {
      const date = ago(now, daysAgo, 7, 10);
      const noise = daysAgo === 0 ? 0 : 0.35 * Math.sin(daysAgo * 1.3) + 0.15 * Math.sin(daysAgo * 0.45);
      const isTapeDay = daysAgo % 14 === 0;
      return {
        id: `sample-weight-${dayKeyOf(date)}`, authorId: uid, date, dateCreated: date, source: 'manual' as const,
        weightKg: Math.round((82.4 + daysAgo * 0.043 + noise) * 10) / 10,
        ...(daysAgo % 7 === 0 ? { bodyFatPercentage: Math.round((21.8 + daysAgo * 0.03) * 10) / 10 } : {}),
        ...(isTapeDay ? { waistCircumference: 84 + daysAgo * 0.05, hipCircumference: 97 + daysAgo * 0.03 } : {}),
      };
    });
}

function steps(now: Date): user.Steps[] {
  return Array.from({ length: 60 }, (_, daysAgo) => {
    const date = ago(now, daysAgo, 0);
    const isWeekend = date.getDay() % 6 === 0;
    const number = daysAgo === 0 ? 8421 : (isWeekend ? 5200 : 9400) + Math.round(2400 * Math.sin(daysAgo * 1.7));
    return { id: `sample-steps-${dayKeyOf(date)}`, authorId: uid, number, date, source: 'healthkit' as const, dateCreated: date, dateModified: date };
  });
}

// MARK: - Friends

type Friend = {
  name: string;
  lastName: string;
  goal: number;
  /** When they trained, in days ago. */
  trained: number[];
  followsBack?: boolean;
};

/** Some have trained today, some only earlier, so the circle has someone to nudge. */
const friendsOf: Friend[] = [
  { name: 'Bob', lastName: 'Marsh', goal: 4, trained: [0, 2, 4, 7, 9], followsBack: true },
  { name: 'Charlie', lastName: 'Osei', goal: 3, trained: [0, 3, 8], followsBack: true },
  { name: 'Dana', lastName: 'Whitlock', goal: 5, trained: [0, 1, 2, 5, 6, 8] },
  { name: 'Erin', lastName: 'Vale', goal: 3, trained: [1, 6] },
];
/** Follow the user, who doesn't follow them. */
const followers: Friend[] = [{ name: 'Grace', lastName: 'Adair', goal: 3, trained: [], followsBack: true }];
export const friendId = (name: string) => `sample-friend-${name.toLowerCase()}`;

function friends(now: Date): Documents {
  return Object.assign(
    {},
    ...[...friendsOf, ...followers].map(({ name, lastName, goal, trained, followsBack }, index) => {
      const id = friendId(name);
      const own = trained.map((daysAgo, order) => {
        const workout = [pull, push, legs][order % 3]!;
        // Today's ended a moment ago, whatever the time.
        const at = daysAgo === 0 ? new Date(now.getTime() - (friendsOf.length - index) * 60_000) : undefined;
        return {
          ...session(workout, now, daysAgo, order),
          id: `${id}-${order + 1}`, authorId: id, mesocycleId: undefined, likedByUserIds: order === 0 && name === 'Bob' ? [uid, friendId('Dana')] : [], weekStreakCount: 6 - index,
          ...(at ? { dateCreated: at, dateModified: at, endedAt: at } : {}),
        };
      });
      const person = {
        userId: id, firstName: name, lastName, displayName: name, username: name.toLowerCase(), weeklySessionGoal: goal, didCompleteOnboarding: true,
        followingIds: [...(followsBack ? [uid] : []), friendId('Dana'), friendId('Charlie')].filter((other) => other !== id),
      };
      return {
        [`users/${id}`]: user.user.encode(person),
        [`${paths.publicProfiles}/${id}`]: user.user.encode(person),
        ...documents(paths.sessions(id), training.workoutSession, own, (value) => value.id),
      };
    }),
    documents(paths.comments, sessionComment, comments(now), (comment) => comment.id),
    ...notices(now).map(([id, notice]) => ({ [`${paths.notifications(uid)}/${id}`]: activityNotification.encode(notice) })),
    { [paths.followRequest(uid, friendId('Henry'))]: followRequest.encode({ requesterId: friendId('Henry'), requesterName: 'Henry Lund', dateCreated: ago(now, 1, 9), status: 'pending' }) },
    { [paths.share(shareId)]: share.encode({
      id: shareId, fromUserId: friendId('Dana'), toUserId: uid, dateCreated: ago(now, 0, 7), status: 'pending', kind: 'mesocycle', payload: { ...sampleMesocycle(now), name: 'Winter Block' },
    }) },
    { [paths.challenge(challengeId)]: challenge.encode({
      id: challengeId, ownerId: friendId('Bob'), title: 'Finish the Year Strong', targetSessions: 8, startsAt: ago(now, 6, 9), endsAt: ago(now, -8, 9),
      memberIds: [friendId('Bob'), uid, friendId('Charlie')], dateCreated: ago(now, 6, 9),
    }) },
    ...([['Bob', 5], ['Charlie', 2]] as const).map(([name, count]) => ({ [`${paths.challenge(challengeId)}/progress/${friendId(name)}`]: { sessions: count } })),
    { [`${paths.challenge(challengeId)}/progress/${uid}`]: { sessions: 3 } },
  ) as Documents;
}

/** Photos of a month ago and of today. */
export const progressPhotos = (now: Date): user.ProgressPhoto[] =>
  ([['front', 'front', 0], ['side', 'side', 0], ['back', 'back', 0], ['before', 'front', 30], ['beforeSide', 'side', 30]] as const).map(([picture, pose, days], index) => ({
    id: `sample-photo-${picture}`, authorId: uid, date: ago(now, days, 7, 30 - index), pose, storagePath: `${paths.progressPhotos(uid)}/sample-photo-${picture}.jpg`,
    imageUrl: samplePhotos[picture], weightKg: days ? 83.4 : 82.1,
  }));

export const challengeId = 'sample-challenge';
export const shareId = 'sample-share';

/** What friends did with the user's workout of yesterday, and lately. */
function notices(now: Date): [id: string, notice: ActivityNotification][] {
  const from = (type: ActivityNotification['type'], name: string, hoursAgo: number, more: Partial<ActivityNotification> = {}): [string, ActivityNotification] => [
    `sample-${type}-${name}`,
    {
      type, actorId: friendId(name), actorName: name, sessionId: '', sessionAuthorId: uid, dateCreated: new Date(now.getTime() - hoursAgo * 60 * 60_000), isRead: false, isReply: false, ...more,
    },
  ];
  const workout = { sessionId: 'sample-session-1' };
  return [
    from('comment', 'Dana', 1, { ...workout, commentText: 'Strong finish on the bench!' }),
    from('like', 'Bob', 2, workout),
    from('like', 'Charlie', 5, workout),
    from('share', 'Dana', 7, { commentText: 'Winter Block', shareId }),
    from('follow', 'Grace', 26),
    from('nudge', 'Bob', 50, { isRead: true }),
  ];
}

/** On Bob's workout of today. */
function comments(now: Date): SessionComment[] {
  const written = (id: string, name: string, minutesAgo: number, text: string, more: Partial<SessionComment> = {}): SessionComment => ({
    id: `sample-comment-${id}`, sessionId: `${friendId('Bob')}-1`, sessionAuthorId: friendId('Bob'), authorId: name === 'Alice' ? uid : friendId(name), authorName: name, authorImageUrl: null, text,
    dateCreated: new Date(now.getTime() - minutesAgo * 60_000), parentId: null, mentionedUserIds: [], likedByUserIds: [], ...more,
  });
  return [
    written('1', 'Dana', 48, 'Those rows are flying up. What are you doing for recovery?', { likedByUserIds: [friendId('Bob'), uid] }),
    written('2', 'Bob', 31, 'Mostly sleep, @dana. And your mobility routine!', { parentId: 'sample-comment-1', mentionedUserIds: [friendId('Dana')] }),
    written('3', 'Alice', 6, 'Joining you on Thursday'),
  ];
}
