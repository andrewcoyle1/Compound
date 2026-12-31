import { strToU8 } from 'fflate';
import { router } from 'expo-router';
import { Settings } from 'react-native';

import { checkInWeekStart, weekStartOf } from '@maths';

import { addDays, dayKeyOf, firstWeekday, startOfDay } from '@/day';
import { sampleUser } from '@/features/auth/auth';
import { emptyMeal } from '@/features/nutrition/logMeal';
import type { OnboardingStep } from '@/features/onboarding/onboarding';
import { type ShareCard, type ShareFormat, weekCard, workoutCard } from '@/features/sharing/shareCard';
import { shareCard } from '@/features/sharing/useShareCard';
import { weeklyReview } from '@/features/today/weeklyReview';
import { finishedWorkouts } from '@/features/history/describe';
import { activeWorkout } from '@/features/workout/activeWorkout';
import { type Action, type Tracker, reduce } from '@/features/workout/model';
import { mealDraft } from '@/features/nutrition/mealDraft';
import type { MealLog } from '@/models/nutrition';
import type { Route, Sheet } from '@/routes';

import { challengeId, friendId, meals, sampleMesocycle, sampleDocuments, sampleHistory, shareId } from './documents';
import { samplePlank, sampleWorkout } from './workout';

const scenarios = [
  'today', 'todayWeighIn', 'todayMeal', 'todayDinner', 'todaySteps', 'todayDone', 'todayRest', 'todayBreak', 'workout', 'rest', 'keypad', 'stopwatch', 'plateCalculator', 'exerciseEquipmentSheet', 'exerciseSettings', 'minimized', 'methodInfo', 'signIn', 'checkIn', 'checkInSheet', 'weightGoal', 'goalTarget', 'goalRate', 'goalSummary', 'dietPlan', 'dietPlanReview', 'newAccount', 'onboardingName', 'onboardingBirth', 'onboardingHeight', 'onboardingBurn', 'onboardingDisclaimer', 'onboardingGoal', 'onboardingGym', 'onboardingProgram', 'onboardingDiet', 'weeklyReview', 'history', 'workoutDetail', 'shareStory', 'shareSquare', 'shareWeek', 'correctWorkout', 'startTime', 'workoutLength', 'training',
  'workouts', 'workoutPlan', 'customWorkout', 'createWorkout', 'editWorkout', 'editTargets', 'mesocycles', 'importProgram', 'createMesocycle', 'editMesocycle', 'prebuiltMesocycle', 'macrocycles', 'createMacrocycle', 'editMacrocycle',
  'exercises', 'createExercise', 'exerciseMuscles', 'exerciseEquipment', 'exerciseDetails', 'exercise', 'exerciseCharts', 'exerciseRecords',
  'nutrition', 'nutritionMorning', 'nutritionOver', 'nutritionNew', 'nutritionMotion', 'meal', 'nutritionOverview', 'foods', 'food', 'recipe',
  'progress', 'nutritionAnalytics', 'expenditure', 'energyBalance', 'weightTrend', 'goalProgress', 'weighInHabit', 'muscle', 'muscleBalance', 'ratio', 'progressPhotos', 'comparePhotos',
  'profile', 'editProfile', 'username', 'weeklyGoal', 'deleteAccount', 'saveAccount', 'social', 'peopleSearch', 'person', 'followers', 'comments', 'friendWorkout', 'report', 'notifications', 'challenge', 'newChallenge', 'sendToFriends', 'sharedItem', 'settings', 'units', 'foodLogSettings', 'expenditureSettings', 'workoutSettings', 'restTimer', 'timerDuration', 'gymProfiles', 'gym', 'plates', 'stacks',
  'logWeight', 'logMeasurement', 'timelineActions', 'itemAmount', 'createFood', 'createRecipe', 'logMeal', 'addFood', 'scanFood', 'mealPhoto', 'describeMeal', 'quickAdd', 'logFood', 'logMealMotion',
  'subscribe', 'paywall', 'paywallAppStore', 'coachPremium', 'coachConsent', 'coach', 'coachChat', 'coachChats', 'coachSettings',
  'notificationSettings', 'siri', 'liveActivity', 'notificationsOff', 'activityBanner', 'integrations', 'stravaConnect', 'todayMotion',
] as const;
export type Scenario = (typeof scenarios)[number];

/** A program to import, one of whose exercises isn't in the library. */
const sampleProgram = `Winter Strength
Day,Exercise,Intensity Technique,Warm-up Sets,Working Sets,Reps,Last Set RPE,Rest
Week 1
Upper,Barbell Bench Press,,2,3,6-8,9,2-3 min
,Tempo Cable Row,Myo Reps,1,3,10-12,9,1-2 min
Lower,Barbell Squat,,3,3,5,8,3 min
Rest Day
`;

const squat = 'system-barbell-squat';

const nutritionScenarios: readonly Scenario[] = ['nutrition', 'nutritionMorning', 'nutritionOver', 'nutritionNew', 'nutritionMotion', 'logMealMotion'];

/** The tab a scenario opens on, when it isn't Today. */
export const scenarioTab = (scenario: Scenario) =>
  scenario === 'peopleSearch' ? 'social' : nutritionScenarios.includes(scenario) ? 'nutrition' : scenario === 'training' || scenario === 'progress' || scenario === 'social' ? scenario : undefined;

/** The screen a scenario opens on top of Today. */
export function scenarioRoute(scenario: Scenario): Route | undefined {
  switch (scenario) {
    case 'weeklyReview':
      return { screen: 'weeklyReview', week: addDays(weekStartOf(dayKeyOf(new Date()), firstWeekday()), -7) };
    case 'history':
      return { screen: 'workoutHistory' };
    case 'workoutDetail':
      return { screen: 'workoutDetail', sessionId: 'sample-session-1' };
    case 'correctWorkout':
      return { screen: 'workoutDetail', sessionId: 'sample-session-1', editing: 'workout' };
    case 'startTime':
      return { screen: 'workoutDetail', sessionId: 'sample-session-1', editing: 'start' };
    case 'workoutLength':
      return { screen: 'workoutDetail', sessionId: 'sample-session-1', editing: 'duration' };
    case 'workouts':
    case 'mesocycles':
    case 'macrocycles':
      return { screen: scenario };
    case 'workoutPlan':
      return { screen: 'workoutPlan', workoutId: 'sample-legs', mesocycleId: 'sample-mesocycle', microcycle: 6, isPreview: true };
    case 'customWorkout':
      return { screen: 'workoutPlan', workoutId: 'sample-quick-push' };
    case 'createWorkout':
      return { screen: 'workouts', isCreating: true };
    case 'editWorkout':
      return { screen: 'workoutPlan', workoutId: 'sample-quick-push', editing: {} };
    case 'editTargets':
      return { screen: 'workoutPlan', workoutId: 'sample-quick-push', editing: { exerciseId: 'sample-push-system-barbell-bench-press' } };
    case 'createMacrocycle':
      return { screen: 'macrocycles', isCreating: true };
    case 'editMacrocycle':
      return { screen: 'macrocycles', opens: 'sample-macrocycle' };
    case 'createMesocycle':
      return { screen: 'mesocycles', isCreating: true };
    case 'editMesocycle':
      return { screen: 'workoutPlan', workoutId: 'sample-legs', mesocycleId: 'sample-mesocycle', editing: {} };
    case 'prebuiltMesocycle':
      return { screen: 'prebuiltMesocycle', mesocycleId: 'program-push-pull-legs' };
    case 'exercises':
      return { screen: 'exercises' };
    case 'createExercise':
      return { screen: 'exercises', isCreating: true };
    case 'exerciseMuscles':
      return { screen: 'exercises', isCreating: true, step: 'muscles' };
    case 'exerciseEquipment':
      return { screen: 'exercises', isCreating: true, step: 'equipment' };
    case 'exerciseDetails':
      return { screen: 'exercises', isCreating: true, step: 'details' };
    case 'exercise':
      return { screen: 'exerciseDetail', exerciseId: squat };
    case 'exerciseCharts':
      return { screen: 'exerciseDetail', exerciseId: squat, opensOn: 'charts' };
    case 'exerciseRecords':
      return { screen: 'exerciseDetail', exerciseId: squat, opensOn: 'records' };
    case 'meal':
      return { screen: 'mealDetail', mealId: `sample-meal-${dayKeyOf(new Date())}-1` };
    case 'itemAmount': {
      const mealId = `sample-meal-${dayKeyOf(new Date())}-1`;
      return { screen: 'mealItemAmount', mealId, itemId: `${mealId}-0` };
    }
    case 'nutritionOverview':
      return { screen: 'nutritionOverview', day: dayKeyOf(new Date()) };
    case 'foods':
      return { screen: 'foods' };
    case 'createFood':
      return { screen: 'foods', isCreating: true };
    case 'createRecipe':
      return { screen: 'recipes', isCreating: true };
    case 'food':
      return { screen: 'foodDetail', foodId: 'sample-food-rolled-oats' };
    case 'recipe':
      return { screen: 'recipeDetail', recipeId: 'sample-recipe-overnight-oats' };
    case 'nutritionAnalytics':
      return { screen: 'progressSection', section: 'nutrition' };
    case 'expenditure':
    case 'energyBalance':
    case 'weightTrend':
    case 'goalProgress':
    case 'weighInHabit':
      return { screen: 'metric', metric: { of: scenario } };
    case 'muscle':
      return { screen: 'metric', metric: { of: 'muscle', muscle: 'quads' } };
    case 'ratio':
      return { screen: 'metric', metric: { of: 'ratio', ratio: 'waistToHeight' } };
    case 'muscleBalance':
      return { screen: 'muscleBalance' };
    case 'progressPhotos':
      return { screen: 'progressPhotos' };
    case 'comparePhotos':
      return { screen: 'comparePhotos', before: 'sample-photo-before', after: 'sample-photo-front', opensOn: 'slider' };
    case 'profile':
    case 'settings':
      return { screen: scenario };
    case 'person':
      return { screen: 'person', userId: friendId('Bob') };
    case 'followers':
      return { screen: 'people', list: 'followers', userId: sampleUser.uid };
    case 'comments':
      return { screen: 'comments', sessionId: `${friendId('Bob')}-1`, authorId: friendId('Bob') };
    case 'notifications':
      return { screen: 'notifications' };
    case 'sharedItem':
      return { screen: 'sharedItem', shareId };
    case 'challenge':
      return { screen: 'challenge', challengeId };
    case 'friendWorkout':
      return { screen: 'workoutDetail', sessionId: `${friendId('Bob')}-1`, authorId: friendId('Bob') };
    case 'deleteAccount':
    case 'saveAccount':
      return { screen: 'settings', page: scenario };
    case 'gymProfiles':
      return { screen: 'gymProfiles' };
    case 'gym':
      return { screen: 'gym', gymId: 'sample-gym' };
    case 'plates':
      return { screen: 'gymEquipment', gymId: 'sample-gym', list: 'freeWeights', itemId: 'weight_plates' };
    case 'stacks':
      return { screen: 'gymEquipment', gymId: 'sample-gym', list: 'cableMachines', itemId: 'cable_lat_pulldown_machine' };
    case 'coachChats':
      return { screen: 'coachChats', about: { kind: 'today' } };
    case 'coachChat':
      return { screen: 'coachChat', about: { kind: 'today' }, chatId: addDays(dayKeyOf(new Date()), -1) };
    case 'notificationSettings':
    case 'notificationsOff':
      return { screen: 'settings', page: 'notifications' };
    case 'siri':
      return { screen: 'settings', page: 'siri' };
    case 'integrations':
    case 'stravaConnect':
      return { screen: 'settings', page: 'integrations' };
    case 'coachSettings':
      return { screen: 'settings', page: 'coach' };
    case 'units':
    case 'restTimer':
    case 'timerDuration':
      return { screen: 'settings', page: scenario };
    case 'foodLogSettings':
      return { screen: 'settings', page: 'foodLog' };
    case 'expenditureSettings':
      return { screen: 'settings', page: 'expenditure' };
    case 'workoutSettings':
      return { screen: 'settings', page: 'workout' };
    default:
      return undefined;
  }
}

const addModes = { addFood: 'search', scanFood: 'scan', mealPhoto: 'photo', describeMeal: 'describe', quickAdd: 'quickAdd', logFood: 'search' } as const;
/** What else the logger opens with. */
const addWith: Partial<Record<Scenario, string>> = { describeMeal: '&says=Two eggs on buttered toast', logFood: '&food=sample-food-rolled-oats' };
const addMode = (scenario: Scenario) => (addModes as Partial<Record<Scenario, string>>)[scenario];

/** The plate a scenario opens the meal logger with. */
function scenarioPlate(scenario: Scenario): MealLog | undefined {
  if (scenario !== 'logMeal' && !addMode(scenario)) return undefined;
  const now = new Date();
  const plate = emptyMeal(sampleUser.uid, 'sample-plate', timeIn(scenario, now) ?? now);
  const lastWeek = addDays(dayKeyOf(now), -7);
  const dinner = scenario === 'logMeal' ? meals(now).find(({ dayKey, date }) => dayKey === lastWeek && date.getHours() >= 18) : undefined;
  return { ...plate, items: dinner?.items ?? [] };
}

/** The step of onboarding a scenario is at, and which of its questions. */
const onboarding: Partial<Record<Scenario, { step: OnboardingStep; question?: 'birth' | 'height' | 'expenditure' }>> = {
  subscribe: { step: 'account' },
  onboardingName: { step: 'account' },
  onboardingBirth: { step: 'account', question: 'birth' },
  onboardingHeight: { step: 'account', question: 'height' },
  onboardingBurn: { step: 'account', question: 'expenditure' },
  onboardingDisclaimer: { step: 'disclaimer' },
  onboardingGoal: { step: 'goal' },
  onboardingGym: { step: 'gym' },
  onboardingProgram: { step: 'program' },
  onboardingDiet: { step: 'diet' },
};
export const scenarioOnboarding = (scenario: Scenario) => onboarding[scenario]?.step;
export const scenarioQuestion = (scenario: Scenario) => onboarding[scenario]?.question;

const goalSteps: Partial<Record<Scenario, 'target' | 'rate' | 'summary'>> = { goalTarget: 'target', goalRate: 'rate', goalSummary: 'summary' };

/** The sheet a scenario opens over Today. */
export function scenarioSheet(scenario: Scenario): Sheet | undefined {
  if (scenario === 'logWeight') return { sheet: 'logWeight' };
  if (scenario === 'checkInSheet') return { sheet: 'checkIn', week: startOfDay(checkInWeekStart(dayKeyOf(new Date()))).getTime() };
  if (scenario === 'weightGoal') return { sheet: 'weightGoal', isEditing: true };
  const goalStep = goalSteps[scenario];
  if (goalStep) return { sheet: 'weightGoal', isEditing: true, opensOn: goalStep };
  if (scenario === 'dietPlan' || scenario === 'dietPlanReview') return { sheet: 'dietPlan', opensOnPlan: scenario === 'dietPlanReview' };
  if (scenario === 'editProfile' || scenario === 'username') return { sheet: 'editProfile', opensOn: scenario === 'username' ? 'username' : undefined };
  if (scenario === 'report') return { sheet: 'report', type: 'user', id: friendId('Bob'), authorId: friendId('Bob') };
  if (scenario === 'newChallenge') return { sheet: 'newChallenge' };
  if (scenario === 'importProgram') return { sheet: 'importProgram', opens: { name: 'Winter Strength.csv', bytes: strToU8(sampleProgram) }, onSaved: () => undefined };
  if (scenario === 'sendToFriends') return { sheet: 'sendToFriends', plan: { kind: 'mesocycle', payload: sampleMesocycle(new Date()) } };
  if (scenario === 'paywall' || scenario === 'paywallAppStore') return { sheet: 'paywall' };
  if (scenario === 'coachPremium' || scenario === 'coach' || scenario === 'coachConsent') return { sheet: 'coach', about: { kind: 'today' } };
  if (scenario === 'weeklyGoal') return { sheet: 'weeklyGoal' };
  if (scenario === 'timelineActions') return { sheet: 'timelineActions', day: dayKeyOf(new Date()) };
  return scenario === 'logMeasurement' ? { sheet: 'logMeasurement', site: 'waistCircumference' } : undefined;
}

/**
 * The state to open in, for screenshots: `xcrun simctl launch <udid> <bundle id> -scenario rest`.
 * Launch arguments reach the app as user defaults.
 */
export function launchScenario(): Scenario {
  const name: unknown = Settings.get('scenario');
  return scenarios.find((scenario) => scenario === name) ?? 'today';
}

/** The hour each scenario on Today or Nutrition is at, so its pictures don't depend on when they are taken, and the moment it has picked. */
const timedScenarios: Partial<Record<Scenario, { hour: number; picks?: 'weighIn' | 'meals' | 'nextMeal' | 'steps' | 'rest' | 'break' }>> = {
  today: { hour: 16.7 },
  todayWeighIn: { hour: 16.7, picks: 'weighIn' },
  todayMeal: { hour: 16.7, picks: 'meals' },
  todayDinner: { hour: 16.7, picks: 'nextMeal' },
  todaySteps: { hour: 16.7, picks: 'steps' },
  todayDone: { hour: 21 },
  todayRest: { hour: 10.5, picks: 'rest' },
  todayBreak: { hour: 16.7, picks: 'break' },
  checkIn: { hour: 9 },
  methodInfo: { hour: 16.7, picks: 'steps' },
  todayMotion: { hour: 16.7 },
  nutrition: { hour: 16.7 },
  nutritionMorning: { hour: 7 },
  nutritionOver: { hour: 16.7 },
  nutritionNew: { hour: 9 },
  nutritionMotion: { hour: 16.7 },
  // At dinner, whose usual meals the logger then offers.
  logMeal: { hour: 18.7 },
  addFood: { hour: 18.7 },
  mealPhoto: { hour: 18.7 },
  describeMeal: { hour: 18.7 },
  logFood: { hour: 18.7 },
  logMealMotion: { hour: 18.7 },
};
export const scenarioMoment = () => (isScreenshot() ? timedScenarios[launchScenario()]?.picks : undefined);

/** The day a scenario has picked on the Nutrition tab, when it isn't today. */
export const scenarioDay = (today: string) => (isScreenshot() && launchScenario() === 'nutritionOver' ? addDays(today, -1) : undefined);

const timeIn = (scenario: Scenario, now: Date) => {
  const hour = timedScenarios[scenario]?.hour;
  return hour === undefined ? undefined : new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, Math.round(hour * 60));
};

/** `now`, or the scenario's own hour of the same day. */
export const scenarioTime = (now: Date): Date => (isScreenshot() && timeIn(launchScenario(), now)) || now;

/** The sample account as a scenario has it. */
export const scenarioDocuments = (scenario: Scenario, now: Date) =>
  sampleDocuments(now, {
    checkInIsDue: scenario === 'checkIn' || scenario === 'checkInSheet',
    hasCoach: scenario !== 'coachConsent',
    isOnBreak: scenario === 'todayBreak',
    today: scenario === 'todayDone' ? 'done' : scenario === 'todayRest' ? 'rest' : undefined,
    until: timeIn(scenario, now),
    isOverYesterday: scenario === 'nutritionOver',
    hasTargets: scenario !== 'nutritionNew',
  });

/** Whether the app was opened for screenshots. */
export const isScreenshot = () => Settings.get('scenario') !== undefined;

/** The sheet a scenario opens over the workout. */
const workoutSheets: Partial<Record<Scenario, 'plates' | 'equipment' | 'settings'>> = { plateCalculator: 'plates', exerciseEquipmentSheet: 'equipment', exerciseSettings: 'settings' };

/** The workout a scenario has under way: the sample pull day begun 11 minutes ago, its first two sets logged but for `workout`. */
function scenarioWorkout(scenario: Scenario, now: number): Tracker | undefined {
  if (!['workout', 'rest', 'keypad', 'stopwatch', 'minimized', 'liveActivity'].includes(scenario) && !workoutSheets[scenario]) return undefined;
  const { tracker, surroundings, at } = sampleWorkout(new Date(now - 11 * 60 * 1000));
  if (scenario === 'workout') return tracker;
  if (scenario === 'stopwatch') {
    const added = reduce(tracker, { type: 'addExercises', exercises: [samplePlank(surroundings.library)] }, surroundings, at);
    const held = added.session.exercises.at(-1);
    const [set] = held?.sets ?? [];
    if (!held || !set) return tracker;
    const actions: Action[] = [{ type: 'addSet', exerciseIds: [held.id] }, { type: 'openExercise', exerciseId: held.id }, { type: 'toggleHold', setId: set.id, at: now - 28 * 1000, targetSeconds: 60 }];
    return actions.reduce((current, action) => reduce(current, action, surroundings, at), added);
  }
  const [first] = tracker.session.exercises;
  const [warmUp, set, next] = first?.sets ?? [];
  if (!first || !warmUp || !set || !next) return tracker;
  const actions: Action[] = [
    { type: 'dismissNote', exerciseId: first.id },
    { type: 'log', setId: warmUp.id },
    { type: 'log', setId: set.id },
    ...(scenario === 'keypad' || scenario === 'plateCalculator' ? ([{ type: 'skipRest' }, { type: 'openKeypad', setId: next.id, field: 'weight' }] as const) : []),
  ];
  return actions.reduce((current, action) => reduce(current, action, surroundings, { ...at, now: new Date(now - 30 * 1000) }), tracker);
}

/** The picture a scenario shares. */
function scenarioCard(scenario: Scenario, now: Date): ShareCard | undefined {
  const shapes: Partial<Record<Scenario, ShareFormat>> = { shareStory: 'story', shareSquare: 'square' };
  const shape = shapes[scenario];
  if (!shape && scenario !== 'shareWeek') return undefined;
  const { profile, sessions } = sampleHistory(now);
  if (!shape) {
    const lastWeek = addDays(weekStartOf(dayKeyOf(now), firstWeekday()), -7);
    return weekCard(weeklyReview({ uid: sampleUser.uid, profile, sessions, meals: [], measurements: [], dietPlan: undefined, exercises: [] }, lastWeek, now), true, 'kilometers');
  }
  const [session] = finishedWorkouts(sessions);
  return session && workoutCard({ session, author: profile, history: sessions, distanceUnit: 'kilometers', firstWeekday: firstWeekday() }, shape);
}

/** What a scenario leaves on the device, and the screen it opens over the tabs. Screenshots launch one after another, so each starts from nothing. */
export function openScenario(scenario: Scenario) {
  if (!isScreenshot()) return;
  const plate = scenarioPlate(scenario);
  if (plate) mealDraft.keep(plate);
  else mealDraft.clear(sampleUser.uid);
  activeWorkout.set(sampleUser.uid, scenarioWorkout(scenario, Date.now()));

  const opens = workoutSheets[scenario];
  const over = plate ? `/meal?adds=${addMode(scenario) ?? ''}${addWith[scenario] ?? ''}` as const : opens ? `/workout?opens=${opens}` as const : ['workout', 'rest', 'keypad', 'stopwatch'].includes(scenario) ? '/workout' : undefined;
  // Pushed while the tabs are still being put up, it can be dropped.
  if (over) setTimeout(() => router.push(over), 500);
  const card = scenarioCard(scenario, new Date());
  if (card) setTimeout(() => void shareCard(card), 1500);
}
