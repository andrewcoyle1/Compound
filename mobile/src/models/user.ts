import { type Codec, type Value, boolean, date, double, int, lenient, list, map, model, named, oneOf, optional, string } from './codec';

/** The account, its private settings, and the body (`user_*.dart`, `body_*.dart`, `steps_model.dart`, `weight_goal.dart`). */

export const gender = oneOf(['male', 'female', 'prefer_not_to_say']);
export const exerciseFrequency = oneOf(['never', '1-2', '3-4', '5-6', 'daily']);
export const activityLevel = oneOf(['sedentary', 'light', 'moderate', 'active', 'very_active']);
export const cardioFitnessLevel = oneOf(['beginner', 'novice', 'intermediate', 'advanced', 'elite']);
export const lengthUnitPreference = oneOf(['centimeters', 'inches']);
export const weightUnitPreference = oneOf(['kilograms', 'pounds']);
export const distanceUnitPreference = oneOf(['kilometers', 'miles']);
export const weightSource = oneOf(['manual', 'healthkit', 'imported']);
export const stepsSource = oneOf(['manual', 'healthkit', 'imported']);
export const goalStatus = oneOf(['active', 'completed', 'abandoned', 'paused']);
export const overarchingObjective = oneOf(['loseWeight', 'maintain', 'gainWeight']);
export const progressPhotoPose = oneOf(['front', 'side', 'back']);

/** `users/{uid}` */
export const user = model({
  userId: string,
  email: optional(string),
  isAnonymous: optional(boolean),
  authProviders: optional(list(string)),
  displayName: optional(string),
  firstName: optional(string),
  lastName: optional(string),
  phoneNumber: optional(string),
  photoUrl: optional(string),
  creationDate: optional(date),
  creationVersion: optional(string),
  lastSignInDate: optional(date),
  submittedEmail: optional(string),
  submittedFirstName: optional(string),
  submittedLastName: optional(string),
  submittedProfileImage: optional(string),
  submittedDateOfBirth: optional(date),
  submittedGender: optional(gender),
  submittedHeightCentimeters: optional(double),
  submittedWeightKilograms: optional(double),
  submittedExerciseFrequency: optional(exerciseFrequency),
  submittedDailyActivityLevel: optional(activityLevel),
  submittedCardioFitnessLevel: optional(cardioFitnessLevel),
  submittedLengthUnitPreference: optional(lengthUnitPreference),
  submittedWeightUnitPreference: optional(weightUnitPreference),
  submittedDistanceUnitPreference: optional(distanceUnitPreference),
  submittedCurrentGoalId: optional(string),
  submittedActiveMesocycleId: optional(string),
  submittedFavouriteGymProfileId: optional(string),
  didCompleteOnboarding: boolean,
  blockedUserIds: optional(list(string)),
  followingIds: optional(list(string)),
  isPrivate: optional(boolean),
  socialPushLikes: optional(boolean),
  socialPushComments: optional(boolean),
  socialPushFollows: optional(boolean),
  socialPushNudges: optional(boolean),
  socialPushMentions: optional(boolean),
  fcmToken: optional(string),
  acceptedHealthDisclaimerVersion: optional(string),
  acceptedHealthDisclaimerDate: optional(date),
  acceptedHealthPrivacyPolicyVersion: optional(string),
  acceptedHealthPrivacyPolicyDate: optional(date),
  username: optional(string),
  weeklySessionGoal: optional(int),
});

/** Days away from training, up to the day back. */
export const trainingBreak = model({ from: date, until: date });

/** `users/{uid}/private/settings` */
export const privateUserSettings = model({
  fcmToken: optional(string),
  socialPushLikes: optional(boolean),
  socialPushComments: optional(boolean),
  socialPushFollows: optional(boolean),
  socialPushNudges: optional(boolean),
  socialPushMentions: optional(boolean),
  socialPushShares: optional(boolean),
  reminderHour: optional(int),
  timezone: optional(string),
  socialPushStreakReminder: optional(boolean),
  socialPushWeeklyDigest: optional(boolean),
  weekStreak: optional(int),
  weekSessions: optional(int),
  weekGoal: optional(int),
  weekEndsAt: optional(date),
  lastTrainedAt: optional(date),
  weekSpares: optional(int),
  workoutStartedAt: optional(date),
  socialPushChallenges: optional(boolean),
  pushComeBackReminders: optional(boolean),
  pushMealReminders: optional(boolean),
  coachConsent: optional(boolean),
  coachConsentAt: optional(date),
  coachEnabled: optional(boolean),
  mutedUserIds: optional(list(string)),
  barUserIds: optional(list(string)),
  trainingDays: optional(list(int)),
  trainingCue: optional(string),
  trainingCueMinutes: optional(int),
  trainingIdentity: optional(string),
  pushTrainingReminders: optional(boolean),
  trainingBreaks: optional(list(trainingBreak)),
  declinedInvitations: optional(list(string)),
});

/** `usernames/{username}` */
export const usernameReservation = model({ userId: string, dateCreated: lenient(date) });

/** Upper case, as Swift writes one. */
const uuid: Codec<string> = {
  decode(value) {
    const text = string.decode(value);
    if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(text)) throw new TypeError(`Expected a UUID, found ${text}`);
    return text.toUpperCase();
  },
  encode: (value) => value,
};

export const bodyMeasurement = model({
  id: string,
  authorId: string,
  weightKg: optional(double),
  bodyFatPercentage: optional(double),
  neckCircumference: optional(double),
  shoulderCircumference: optional(double),
  bustCircumference: optional(double),
  chestCircumference: optional(double),
  waistCircumference: optional(double),
  hipCircumference: optional(double),
  leftBicepCircumference: optional(double),
  rightBicepCircumference: optional(double),
  leftForearmCircumference: optional(double),
  rightForearmCircumference: optional(double),
  leftWristCircumference: optional(double),
  rightWristCircumference: optional(double),
  leftThighCircumference: optional(double),
  rightThighCircumference: optional(double),
  leftCalfCircumference: optional(double),
  rightCalfCircumference: optional(double),
  leftAnkleCircumference: optional(double),
  rightAnkleCircumference: optional(double),
  progressPhotoUrls: optional(list(string)),
  date,
  source: weightSource,
  notes: optional(string),
  dateCreated: date,
  deletedAt: optional(date),
  healthKitUuid: named('healthkit_uuid', optional(uuid)),
});

export const steps = model({
  id: string,
  authorId: string,
  number: int,
  date,
  source: stepsSource,
  dateCreated: date,
  dateModified: date,
  deletedAt: optional(date),
  healthKitId: named('healthkit_id', optional(string)),
});

/** Stored as Swift encodes the enum: a map with one key, such as `{ loseWeight: {} }`, never a string. */
const storedObjective: Codec<Value<typeof overarchingObjective>> = {
  decode(value) {
    const stored = map.decode(value);
    const [found, ...others] = overarchingObjective.values.filter((known) => known in stored);
    if (!found || others.length > 0) throw new TypeError(`Expected one objective, found ${JSON.stringify(value)}`);
    map.decode(stored[found]);
    return found;
  },
  encode: (value) => ({ [value]: {} }),
};

export const weightGoal = model(
  {
    goalId: string,
    userId: string,
    objective: storedObjective,
    startingWeightKg: double,
    targetWeightKg: double,
    weeklyChangeKg: double,
    createdAt: date,
    status: goalStatus,
    completedAt: optional(date),
  },
  // Goals saved before they had ids are known by their owner's.
  { upgrade: (stored) => ({ ...stored, goal_id: stored['goal_id'] ?? stored['user_id'] }) },
);

export const progressPhoto = model({
  id: string,
  authorId: string,
  date,
  pose: progressPhotoPose,
  storagePath: string,
  imageUrl: optional(string),
  weightKg: optional(double),
  note: optional(string),
});

export const analyticsSettings = model({ id: string, authorId: string, hiddenSectionIds: list(string), dailyStepGoal: optional(int) });

export const shortcutSettings = model({ id: string, authorId: string, quickActionIds: optional(list(string)) });

export type User = Value<typeof user>;
export type PrivateUserSettings = Value<typeof privateUserSettings>;
export type BodyMeasurement = Value<typeof bodyMeasurement>;
export type Steps = Value<typeof steps>;
export type WeightGoal = Value<typeof weightGoal>;
export type ProgressPhoto = Value<typeof progressPhoto>;
export type AnalyticsSettings = Value<typeof analyticsSettings>;
export type ShortcutSettings = Value<typeof shortcutSettings>;
