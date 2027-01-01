import { gymProfile } from '@/models/gym';
import {
  type MealLog, checkInRecord, dietPlan, food, foodLogSettings, healthKitMealId, loggingBreak, mealLog, nutritionDayAnnotation, nutritionStrategySettings,
  recipeTemplate,
} from '@/models/nutrition';
import { type WorkoutSession, exercise, exerciseSettings, macrocycle, mesocycle, stravaImportedActivity, workoutSession, workoutSettings, workoutTemplate } from '@/models/training';
import { type ActivityNotification, activityNotification, challenge, challengeProgress, coachChat, followRequest, sessionComment, share } from '@/models/social';
import { type User, analyticsSettings, bodyMeasurement, privateUserSettings, progressPhoto, steps, user, weightGoal } from '@/models/user';

import { type Source, documentSource, joinedSource, nothing, querySource } from './live';
import { decodeEach } from './store';

/**
 * Where each thing the user keeps is stored, and how a screen follows it
 * (the `*_repository` packages of the Flutter app).
 */
export const paths = {
  /** What anyone signed in may read of a profile. The functions write it; the profile itself is only its owner's. */
  publicProfiles: 'public_profiles',
  sessions: (uid: string) => `users/${uid}/workout_sessions`,
  meals: (uid: string) => `users/${uid}/meal_logs`,
  measurements: (uid: string) => `users/${uid}/body_measurements`,
  progressPhotos: (uid: string) => `users/${uid}/progress_photos`,
  steps: (uid: string) => `users/${uid}/steps`,
  foods: (uid: string) => `users/${uid}/foods`,
  recipes: (uid: string) => `users/${uid}/recipe_templates`,
  workouts: (uid: string) => `users/${uid}/workout_templates`,
  gyms: (uid: string) => `users/${uid}/gym_profiles`,
  mesocycles: (uid: string) => `users/${uid}/mesocycles`,
  macrocycles: (uid: string) => `users/${uid}/macrocycles`,
  dayAnnotations: (uid: string) => `users/${uid}/nutrition_day_annotations`,
  dietPlan: (uid: string) => `diet_plans/${uid}`,
  /** A goal saved before goals had ids is under the user's own. */
  goal: (uid: string, goalId?: string) => `users/${uid}/goals/${goalId || uid}`,
  analyticsSettings: (uid: string) => `users/${uid}/analytics_settings/analytics_settings`,
  foodLogSettings: (uid: string) => `users/${uid}/food_log_settings/food_log_settings`,
  workoutSettings: (uid: string) => `users/${uid}/workout_settings/workout_settings`,
  /** The users' own exercises, all in one collection. */
  exercises: 'exercise_templates',
  exerciseSettings: (uid: string) => `users/${uid}/exercise_settings`,
  /** Every workout's, in one collection. */
  comments: 'workout_session_comments',
  reports: 'reports',
  notifications: (uid: string) => `users/${uid}/notifications`,
  followRequests: (uid: string) => `users/${uid}/follow_requests`,
  followRequest: (targetId: string, requesterId: string) => `users/${targetId}/follow_requests/${requesterId}`,
  challenge: (id: string) => `challenges/${id}`,
  share: (id: string) => `shares/${id}`,
  /** Written by the functions; the app only reads and deletes them. */
  coachChats: (uid: string) => `users/${uid}/coach_chats`,
  /** What only the user and the functions read. */
  privateSettings: (uid: string) => `users/${uid}/private/settings`,
  strategySettings: (uid: string) => `users/${uid}/nutrition_strategy_settings/nutrition_strategy_settings`,
  checkInRecord: (uid: string) => `users/${uid}/check_in_record/check_in_record`,
  loggingBreak: (uid: string) => `users/${uid}/logging_break/logging_break`,
};

const mine = (collection: string, uid: string) => ({ collection, where: [['author_id', '==', uid]] as const });

const liveOldestFirst = <T extends { date: Date; deletedAt?: Date }>(entries: T[]) =>
  entries.filter((entry) => !entry.deletedAt).sort((a, b) => a.date.getTime() - b.date.getTime());

/**
 * Leaves out a day's Apple Health import when anything was logged in Compound that day, so the same
 * food isn't counted twice. A day with only the import keeps it.
 */
export function withoutDuplicateHealthImports(meals: MealLog[]): MealLog[] {
  const isImport = (meal: MealLog) => meal.mealId === healthKitMealId(meal.dayKey);
  const logged = new Set(meals.filter((meal) => !isImport(meal)).map((meal) => meal.dayKey));
  return meals.filter((meal) => !isImport(meal) || !logged.has(meal.dayKey));
}

export const mostFollowers = 200;

export const sources = {
  /** The signed-in user's own profile. */
  profile: (uid: string) => documentSource(`users/${uid}`, user),
  /** What anyone may see of someone's profile. */
  publicProfile: (uid: string) => documentSource(`${paths.publicProfiles}/${uid}`, user),
  sessions: (uid: string) => querySource(mine(paths.sessions(uid), uid), workoutSession),
  meals: (uid: string) => querySource(mine(paths.meals(uid), uid), mealLog, withoutDuplicateHealthImports),
  /** Oldest first, without deleted ones. */
  measurements: (uid: string) => querySource(mine(paths.measurements(uid), uid), bodyMeasurement, liveOldestFirst),
  /** Newest first. */
  progressPhotos: (uid: string) =>
    querySource({ collection: paths.progressPhotos(uid) }, progressPhoto, (photos) => [...photos].sort((a, b) => b.date.getTime() - a.date.getTime())),
  steps: (uid: string) => querySource(mine(paths.steps(uid), uid), steps, liveOldestFirst),
  foods: (uid: string) => querySource({ collection: paths.foods(uid) }, food),
  recipes: (uid: string) => querySource({ collection: paths.recipes(uid) }, recipeTemplate),
  gyms: (uid: string) => querySource({ collection: paths.gyms(uid) }, gymProfile, (gyms) => gyms.filter(({ deletedAt }) => !deletedAt)),
  /** The workouts the user has made. A mesocycle keeps its own days. */
  workouts: (uid: string) => querySource({ collection: paths.workouts(uid) }, workoutTemplate),
  mesocycles: (uid: string) => querySource({ collection: paths.mesocycles(uid) }, mesocycle),
  macrocycles: (uid: string) => querySource({ collection: paths.macrocycles(uid) }, macrocycle),
  dayAnnotations: (uid: string) => querySource({ collection: paths.dayAnnotations(uid) }, nutritionDayAnnotation),
  /** The user's own exercises. The ones that come with the app are in `features/library/exercises.ts`. */
  exercises: (uid: string) => querySource(mine(paths.exercises, uid), exercise),
  dietPlan: (uid: string) => documentSource(paths.dietPlan(uid), dietPlan),
  goal: (uid: string, goalId?: string) => documentSource(paths.goal(uid, goalId), weightGoal),
  analyticsSettings: (uid: string) => documentSource(paths.analyticsSettings(uid), analyticsSettings),
  foodLogSettings: (uid: string) => documentSource(paths.foodLogSettings(uid), foodLogSettings),
  workoutSettings: (uid: string) => documentSource(paths.workoutSettings(uid), workoutSettings),
  /** The note and rest the user keeps for an exercise, under the exercise's id. */
  exerciseSettings: (uid: string) => querySource({ collection: paths.exerciseSettings(uid) }, exerciseSettings),
  privateSettings: (uid: string) => documentSource(paths.privateSettings(uid), privateUserSettings),
  coachChats: (uid: string) => querySource({ collection: paths.coachChats(uid) }, coachChat),
  coachChat: (uid: string, chatId: string) => documentSource(`${paths.coachChats(uid)}/${chatId}`, coachChat),
  strategySettings: (uid: string) => documentSource(paths.strategySettings(uid), nutritionStrategySettings),
  checkInRecord: (uid: string) => documentSource(paths.checkInRecord(uid), checkInRecord),
  loggingBreak: (uid: string) => documentSource(paths.loggingBreak(uid), loggingBreak),
  /** Imported by the backend, and only ever shown to the user themselves. */
  stravaActivities: (uid: string) => querySource({ collection: `users/${uid}/strava_activities` }, stravaImportedActivity),
  /** The first `mostFollowers` of them, with any the user has blocked. */
  followers: (uid: string) => querySource({ collection: paths.publicProfiles, where: [[user.keys.followingIds, 'array-contains', uid]], limit: mostFollowers }, user),
  /** The people the user follows. */
  following: (profile: User) => sources.people(followedIds(profile)),
  /** The newest workouts of the people the user follows. */
  followingSessions: (profile: User) => {
    const ids = followedIds(profile);
    // Each person's on their own: the server refuses those of a private profile the user does not follow, and one such must not hide the rest.
    return ids.length > 0 ? joinedSource(ids.map((id) => orNone(newestSessions(id, 20)))) : nothing<WorkoutSession>('followingSessions');
  },
  people: (ids: readonly string[]) =>
    ids.length > 0 ? joinedSource(inGroups(ids).map((some) => querySource({ collection: paths.publicProfiles, where: [['user_id', 'in', some]] }, user))) : nothing<User>('people'),
  /** Someone else's newest workouts. */
  sessionsBy: (authorId: string) =>
    newestSessions(authorId, 30),
  session: (authorId: string, sessionId: string) => documentSource(`${paths.sessions(authorId)}/${sessionId}`, workoutSession),
  /** A workout's comments, without deleted ones. */
  comments: (sessionId: string, authorId: string) =>
    querySource({ collection: paths.comments, where: [['session_id', '==', sessionId], ['session_author_id', '==', authorId]] }, sessionComment, (comments) => comments.filter(({ deletedAt }) => !deletedAt)),
  /** The newest `limit` notifications. */
  notifications: (uid: string, limit = notificationPage): Source<ReceivedNotification[]> => ({
    key: `${paths.notifications(uid)}:${limit}`,
    watch: (store, onChange, onError, report) =>
      store.watchAll(
        { collection: paths.notifications(uid), newestFirstBy: activityNotification.keys.dateCreated, limit },
        (documents) => onChange(decodeEach(documents, activityNotification, (notification, id) => ({ id, ...notification }), report)),
        onError,
      ),
  }),
  /** The requests to follow the user that wait on their answer, without anyone they have blocked. */
  followRequests: ({ userId, blockedUserIds = [] }: User) =>
    querySource({ collection: paths.followRequests(userId), where: [['status', '==', 'pending']] }, followRequest, (requests) =>
      requests.filter(({ requesterId }) => !blockedUserIds.includes(requesterId)),
    ),
  challenges: (uid: string) => querySource({ collection: 'challenges', where: [[challenge.keys.memberIds, 'array-contains', uid]] }, challenge),
  challenge: (id: string) => documentSource(paths.challenge(id), challenge),
  /** Something sent to the user, or by them. */
  share: (id: string) => documentSource(paths.share(id), share),
  /** How many workouts each member of these challenges has done in them. */
  challengeProgress: (ids: readonly string[]): Source<MemberProgress[]> => (ids.length > 0 ? joinedSource(ids.map(progressOf)) : nothing<MemberProgress>('challengeProgress')),
  /** The requests to follow a private profile that `uid` has sent and that wait on an answer. */
  sentFollowRequests: (uid: string): Source<string[]> => ({
    key: `sentFollowRequests:${uid}`,
    // Whom it went to is only in the document's path.
    watch: (store, onChange, onError) =>
      store.watchAll(
        { collection: 'follow_requests', isGroup: true, where: [['requester_id', '==', uid], ['status', '==', 'pending']] },
        (documents) => onChange(documents.map(({ path }) => path.split('/').at(-3)!)),
        onError,
      ),
  }),
};

export const notificationPage = 50;

/** A notification's id is its document's, which isn't stored in it. */
export type ReceivedNotification = ActivityNotification & { id: string };
export type MemberProgress = { challengeId: string; memberId: string; sessions: number };

/** How long to wait before asking again for a challenge's progress, in milliseconds. */
const progressRetries = [2_000, 5_000, 15_000];

/**
 * One challenge's progress. The server refuses it until it has the challenge itself, which one just made may
 * not have reached, so a refusal is asked again; until then nobody has done anything.
 */
const progressOf = (challengeId: string): Source<MemberProgress[]> => ({
  key: `challengeProgress:${challengeId}`,
  watch(store, onChange, _onError, report) {
    let stop = () => {};
    let timer: ReturnType<typeof setTimeout> | undefined;
    const follow = (attempt: number) => {
      stop = store.watchAll(
        { collection: `${paths.challenge(challengeId)}/progress` },
        (documents) => onChange(decodeEach(documents, challengeProgress, ({ sessions }, memberId) => ({ challengeId, memberId, sessions }), report)),
        (error) => {
          onChange([]);
          const wait = progressRetries[attempt];
          if (wait === undefined) report(`Could not follow the progress of ${challengeId}`, error);
          else timer = setTimeout(() => follow(attempt + 1), wait);
        },
      );
    };
    follow(0);
    return () => {
      clearTimeout(timer);
      stop();
    };
  },
});

const newestSessions = (authorId: string, limit: number) => querySource({ collection: paths.sessions(authorId), newestFirstBy: 'date_created', limit }, workoutSession);

/** A list that is empty, not failed, when the server refuses it. */
const orNone = <T>(source: Source<T[]>): Source<T[]> => ({
  key: `orNone:${source.key}`,
  watch: (store, onChange, _onError, report) => source.watch(store, onChange, () => onChange([]), report),
});

/** Whom the user follows, without anyone they have blocked. */
const followedIds = ({ followingIds = [], blockedUserIds = [] }: User) => [...new Set(followingIds)].filter((id) => !blockedUserIds.includes(id));

/** Firestore's `in` takes 30 values at most. */
const inGroups = (ids: readonly string[]) => Array.from({ length: Math.ceil(ids.length / 30) }, (_, index) => ids.slice(index * 30, (index + 1) * 30));
