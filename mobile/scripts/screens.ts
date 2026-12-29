import { existsSync, readFileSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';

import { isNative } from './native-key.ts';

/**
 * Chooses the screens a pull request photographs: those whose code it changes, by following the imports from each screen.
 */

/** The screen that each scenario of `src/sample/scenario.ts` shows. */
export const screens: Record<string, string[]> = {
  'features/today/TodayScreen': ['today', 'todayMeal', 'todayRest', 'todayDone', 'todayWeighIn', 'todayDinner', 'todaySteps', 'todayBreak', 'todayMotion', 'methodInfo', 'newAccount'],
  'features/today/WeeklyReviewScreen': ['weeklyReview'],
  'features/checkIn/Cards': ['checkIn'],
  'features/checkIn/CheckInSheet': ['checkInSheet'],
  'features/goal/WeightGoalSheet': ['weightGoal', 'goalTarget', 'goalRate', 'goalSummary'],
  'features/workout/WorkoutScreen': ['workout', 'rest', 'keypad', 'stopwatch'],
  'features/workout/PlateCalculator': ['plateCalculator'],
  'features/workout/EquipmentSheet': ['exerciseEquipmentSheet'],
  'features/workout/ExerciseSettingsSheet': ['exerciseSettings'],
  'features/workout/WorkoutAccessory': ['minimized'],
  'features/workout/useLiveActivity': ['liveActivity'],
  'features/auth/SignInScreen': ['signIn'],
  'features/onboarding/AccountStep': ['onboardingName', 'onboardingBirth', 'onboardingHeight', 'onboardingBurn'],
  'features/onboarding/OnboardingSteps': ['onboardingDisclaimer', 'onboardingGoal', 'onboardingGym', 'onboardingProgram', 'onboardingDiet'],
  'features/history/WorkoutHistoryScreen': ['history'],
  'features/history/WorkoutDetailScreen': ['workoutDetail', 'correctWorkout', 'startTime', 'workoutLength', 'friendWorkout'],
  'features/sharing/useShareCard': ['shareStory', 'shareSquare', 'shareWeek'],
  'features/sharing/SendToFriends': ['sendToFriends'],
  'features/sharing/SharedItemScreen': ['sharedItem'],
  'features/programs/TrainingScreen': ['training'],
  'features/programs/MesocyclesScreen': ['mesocycles', 'createMesocycle'],
  'features/programs/PrebuiltMesocycleScreen': ['prebuiltMesocycle'],
  'features/programs/MacrocyclesScreen': ['macrocycles', 'createMacrocycle', 'editMacrocycle'],
  'features/importProgram/ImportProgramSheet': ['importProgram'],
  'features/library/WorkoutsScreen': ['workouts', 'createWorkout'],
  'features/library/WorkoutPlanScreen': ['workoutPlan', 'customWorkout', 'editWorkout', 'editTargets', 'editMesocycle'],
  'features/library/ExercisesScreen': ['exercises', 'createExercise', 'exerciseMuscles', 'exerciseEquipment', 'exerciseDetails'],
  'features/library/ExerciseDetailScreen': ['exercise', 'exerciseCharts', 'exerciseRecords'],
  'features/nutrition/NutritionScreen': ['nutrition', 'nutritionMotion', 'nutritionMorning', 'nutritionOver', 'nutritionNew'],
  'features/nutrition/MealDetailScreen': ['meal'],
  'features/nutrition/MealItemAmountScreen': ['itemAmount'],
  'features/nutrition/NutritionOverviewScreen': ['nutritionOverview'],
  'features/nutrition/FoodLibraryScreens': ['foods', 'createFood', 'createRecipe'],
  'features/nutrition/FoodDetailScreen': ['food'],
  'features/nutrition/RecipeDetailScreen': ['recipe'],
  'features/nutrition/DietPlanSheet': ['dietPlan', 'dietPlanReview'],
  'features/nutrition/TimelineActionsSheet': ['timelineActions'],
  'app/meal': ['logMeal', 'logMealMotion', 'logFood', 'addFood', 'mealPhoto', 'describeMeal', 'scanFood', 'quickAdd'],
  'features/progress/ProgressScreen': ['progress'],
  'features/progress/ProgressSectionScreen': ['nutritionAnalytics'],
  'features/progress/MetricScreen': ['expenditure', 'energyBalance', 'weightTrend', 'goalProgress', 'weighInHabit', 'muscle', 'ratio'],
  'features/progress/MuscleBalanceScreen': ['muscleBalance'],
  'features/progressPhotos/ProgressPhotosScreen': ['progressPhotos'],
  'features/progressPhotos/ComparePhotosScreen': ['comparePhotos'],
  'features/body/LogBodySheet': ['logWeight', 'logMeasurement'],
  'features/social/SocialScreen': ['social', 'peopleSearch'],
  'features/social/ProfileScreen': ['profile'],
  'features/social/PersonScreen': ['person'],
  'features/social/PeopleScreen': ['followers'],
  'features/social/CommentsScreen': ['comments'],
  'features/social/ReportSheet': ['report'],
  'features/account/EditProfileSheet': ['editProfile', 'username'],
  'features/account/WeeklyGoalSheet': ['weeklyGoal'],
  'features/notifications/NotificationsScreen': ['notifications'],
  'app/(tabs)/_layout': ['activityBanner'],
  'features/challenges/ChallengeScreen': ['challenge'],
  'features/challenges/NewChallengeSheet': ['newChallenge'],
  'features/settings/SettingsScreen': ['settings', 'deleteAccount', 'saveAccount', 'notificationSettings', 'notificationsOff', 'siri', 'integrations', 'stravaConnect', 'coachSettings'],
  'features/settings/GeneralPages': ['units'],
  'features/settings/NutritionPages': ['foodLogSettings', 'expenditureSettings'],
  'features/settings/WorkoutPages': ['workoutSettings', 'restTimer', 'timerDuration'],
  'features/gyms/GymProfilesScreen': ['gymProfiles'],
  'features/gyms/GymScreen': ['gym'],
  'features/gyms/WeightsScreen': ['plates'],
  'features/gyms/StacksScreen': ['stacks'],
  'features/paywall/SubscribeScreen': ['subscribe'],
  'features/paywall/PaywallScreen': ['paywall', 'paywallAppStore', 'coachPremium'],
  'features/coach/CoachScreen': ['coachConsent', 'coach', 'coachChat'],
  'features/coach/CoachChatsScreen': ['coachChats'],
};

/** Photographed when what changed is behind every screen: the native half, the tabs' own frame, the sample data, the services. */
export const mainScreens = ['today', 'training', 'nutrition', 'progress', 'workout'];

/** About twelve minutes on GitHub's Mac, in light and dark. */
export const mostScreens = 12;

/** These reach every screen from every other, so imports are not followed through them. */
const hubs = ['src/screens.tsx', 'src/sample/scenario.ts', 'src/services/index.ts'];

const endings = ['', '.ios.tsx', '.ios.ts', '.tsx', '.ts', '/index.ios.ts', '/index.ts'];
const isFile = (path: string) => existsSync(path) && statSync(path).isFile();

/** What a file imports, but for types and packages. `root` is `mobile/`, and paths are from there. */
function importsOf(root: string, file: string): string[] {
  if (!/\.tsx?$/.test(file)) return [];
  const code = readFileSync(join(root, file), 'utf8');
  const names = [
    ...code.matchAll(/^(?:import|export)\s+(?!type\b)(?:[^'";]*?\sfrom\s+)?'([^']+)'/gm),
    ...code.matchAll(/\b(?:require|import)\('([^']+)'\)/g),
  ].map((match) => match[1] ?? '');
  return names.flatMap((name) => {
    const base = name.startsWith('.') ? join(dirname(file), name)
      : name === '@maths' ? '../maths/src/index'
      : name.startsWith('@contracts/') ? name.replace('@contracts', '../contracts')
      : name.startsWith('@assets/') ? name.replace('@assets', 'assets')
      : name.startsWith('@/') ? name.replace('@', 'src')
      : undefined;
    const ending = base === undefined ? undefined : endings.find((each) => isFile(join(root, base + each)));
    return base === undefined || ending === undefined ? [] : [base + ending];
  });
}

/** The file that draws a screen of the list above. */
export const fileOf = (root: string, screen: string) =>
  endings.map((ending) => `src/${screen}${ending}`).find((path) => isFile(join(root, path)));

/** The words of the app that a file of strings gained or changed. */
export function changedStrings(before: string, after: string): string[] {
  const [old, now] = [before, after].map((text) => JSON.parse(text) as Record<string, unknown>);
  return Object.keys(now ?? {}).filter((key) => JSON.stringify(now?.[key]) !== JSON.stringify(old?.[key]));
}

export type Choice = { photographed: string[]; left: string[] };

/**
 * The scenarios to photograph for the files changed, `most` of them at the most, and those left out for that.
 * A screen comes first when a file changed that few others share, and each gets one picture before any gets two.
 * The main screens go ahead of those that merely share what most screens do.
 * `added` are new scenarios, which are always photographed. `strings` are changed words, which count as the files that say them.
 */
export function choose(root: string, changed: string[], { added = [], strings = [], most = mostScreens }: { added?: string[]; strings?: string[]; most?: number } = {}): Choice {
  const imports = new Map<string, string[]>();
  const direct = (file: string) => {
    const known = imports.get(file);
    if (known) return known;
    const found = importsOf(root, file);
    imports.set(file, found);
    return found;
  };
  const reached = Object.keys(screens).map((screen) => {
    const start = fileOf(root, screen);
    const files = new Set(start ? [start] : []);
    for (const file of files) if (!hubs.includes(file) || file === start) direct(file).forEach((next) => files.add(next));
    return { screen, files };
  });

  const code = changed.filter((file) => /^(src|assets|\.\.\/(maths\/src|contracts))\//.test(file) && !/\.test\.tsx?$|^src\/l10n\/.*\.json$/.test(file) && isFile(join(root, file)));
  const isSaid = (file: string) => {
    const text = /\.tsx?$/.test(file) ? readFileSync(join(root, file), 'utf8') : '';
    return strings.some((key) => text.includes(`'${key}'`));
  };
  const saying = strings.length ? [...new Set(reached.flatMap(({ files }) => [...files]))].filter(isSaid) : [];
  const files = [...new Set([...code, ...saying])].filter((file) => !hubs.includes(file));

  const sharedBy = new Map(files.map((file) => [file, reached.filter((each) => each.files.has(file)).length]));
  const touched = reached
    .map(({ screen, files: own }) => ({ screen, share: Math.min(...files.filter((file) => own.has(file)).map((file) => sharedBy.get(file) ?? Infinity)) }))
    .filter(({ share }) => share !== Infinity)
    .sort((a, b) => a.share - b.share);

  const inTurn = (some: typeof touched) => {
    const longest = Math.max(0, ...some.map(({ screen }) => screens[screen]?.length ?? 0));
    return Array.from({ length: longest }, (_, turn) => some.flatMap(({ screen }) => screens[screen]?.[turn] ?? [])).flat();
  };
  const isOwn = ({ share }: { share: number }) => share <= reached.length / 4;
  // Hubs, and what only they import. Of the contracts, the app reads just the catalogue.
  const isBehindAll = changed.some((file) => !file.startsWith('../') && (isNative(file) || file === 'scripts/screenshots.sh')) || code.some((file) => file.startsWith('src/') && (hubs.includes(file) || sharedBy.get(file) === 0));
  const all = [...new Set([...added, ...touched.filter(isOwn).flatMap(({ screen }) => screens[screen]?.[0] ?? []), ...(isBehindAll ? mainScreens : []), ...inTurn(touched.filter(isOwn)), ...inTurn(touched.filter((each) => !isOwn(each)))])];
  const room = Math.max(most, added.length);
  return { photographed: all.slice(0, room), left: all.slice(room) };
}

/** The scenarios listed in `src/sample/scenario.ts`. */
export const scenariosIn = (code: string) =>
  [...(/^const scenarios = \[([\s\S]*?)^\]/m.exec(code)?.[1] ?? '').matchAll(/'([^']+)'/g)].map((match) => match[1] ?? '');
