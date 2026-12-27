/** Where a new user is in setting the app up (`onboarding_step.dart`), and what they are asked about themselves (`account_setup_cubit.dart`). */
import { ACTIVITY_PAL, estimateTDEE, restingKcal } from '@maths';

import type { Change } from '@/data/changes';
import { prebuiltMesocycles } from '@/features/library/prebuilt';
import { workoutsIn } from '@/features/nutrition/dietPlan';
import { ageOn } from '@/features/progress/expenditure';
import type { Mesocycle } from '@/models/training';
import { type User, user } from '@/models/user';

export const onboardingSteps = ['account', 'disclaimer', 'goal', 'gym', 'program', 'diet'] as const;
export type OnboardingStep = (typeof onboardingSteps)[number];

/** The notices as the app words them now. Raising one asks everyone still setting up to accept it again. */
export const disclaimerVersion = '2025.10.05';
export const privacyVersion = '2025.10.05';

/** The step to go on from, read from what the profile holds; none once done. Whoever has finished stays finished, whatever they delete later. */
export function onboardingStep(profile: User): OnboardingStep | undefined {
  if (profile.didCompleteOnboarding) return undefined;
  if (!answered(profile)) return 'account';
  if (profile.acceptedHealthDisclaimerVersion !== disclaimerVersion) return 'disclaimer';
  if (!profile.submittedCurrentGoalId) return 'goal';
  if (!profile.submittedFavouriteGymProfileId) return 'gym';
  if (!profile.submittedActiveMesocycleId) return 'program';
  return 'diet';
}

/** How many questions each step asks, for the bar at their top. */
const questions: Record<OnboardingStep, number> = { account: 8, disclaimer: 1, goal: 4, gym: 1, program: 1, diet: 4 };

export function questionsBefore(step: OnboardingStep): { before: number; total: number } {
  const sum = (steps: readonly OnboardingStep[]) => steps.reduce((count, name) => count + questions[name], 0);
  return { before: sum(onboardingSteps.slice(0, onboardingSteps.indexOf(step))), total: sum(onboardingSteps) };
}

type Known<K extends keyof User> = { [P in K]-?: NonNullable<User[P]> };
const required = [
  'submittedDateOfBirth', 'submittedGender', 'submittedHeightCentimeters', 'submittedWeightKilograms', 'submittedExerciseFrequency', 'submittedDailyActivityLevel',
] as const satisfies readonly (keyof User)[];

const answered = (profile: Partial<User>): profile is Partial<User> & Known<(typeof required)[number]> => required.every((field) => profile[field] !== undefined);

/** What is asked before the first estimate. The unanswered ones have no safe guess. */
export type Answers = Known<'submittedDateOfBirth' | 'submittedHeightCentimeters' | 'submittedWeightKilograms' | 'submittedLengthUnitPreference' | 'submittedWeightUnitPreference'> &
  Pick<User, 'submittedGender' | 'submittedExerciseFrequency' | 'submittedDailyActivityLevel'>;

/** What the questions open on: what the profile has already, else an adult of usual size. */
export function openingAnswers(profile: User, { isMetric, now }: { isMetric: boolean; now: Date }): Answers {
  return {
    submittedGender: profile.submittedGender,
    submittedDateOfBirth: profile.submittedDateOfBirth ?? birthday(new Date(now.getFullYear() - 18, now.getMonth(), now.getDate())),
    submittedHeightCentimeters: profile.submittedHeightCentimeters ?? 175,
    submittedLengthUnitPreference: profile.submittedLengthUnitPreference ?? (isMetric ? 'centimeters' : 'inches'),
    submittedWeightKilograms: profile.submittedWeightKilograms ?? (isMetric ? 70 : 154 / 2.20462),
    submittedWeightUnitPreference: profile.submittedWeightUnitPreference ?? (isMetric ? 'kilograms' : 'pounds'),
    submittedExerciseFrequency: profile.submittedExerciseFrequency,
    submittedDailyActivityLevel: profile.submittedDailyActivityLevel,
  };
}

/** The day at noon, so that a flight doesn't move it to the one beside it. */
export const birthday = (day: Date): Date => new Date(day.getFullYear(), day.getMonth(), day.getDate(), 12);

const merging = (uid: string, fields: Partial<User>): Change => ({
  path: `users/${uid}`,
  stored: Object.fromEntries(Object.entries(fields).map(([field, value]) => [user.keys[field as keyof User], value])),
});

export const nameSaved = (uid: string, first: string, last: string): Change => merging(uid, { submittedFirstName: first.trim(), submittedLastName: last.trim() });

/** Everything about their body, once there is all of it. */
export const answersSaved = (uid: string, answers: Answers): Change | undefined => (answered(answers) ? merging(uid, answers) : undefined);

export const noticesAccepted = (uid: string, now: Date): Change =>
  merging(uid, {
    acceptedHealthDisclaimerVersion: disclaimerVersion,
    acceptedHealthDisclaimerDate: now,
    acceptedHealthPrivacyPolicyVersion: privacyVersion,
    acceptedHealthPrivacyPolicyDate: now,
  });

export const onboardingDone = (uid: string): Change => merging(uid, { didCompleteOnboarding: true });

/** The first estimate and its parts, whole and adding up. Digestion is a tenth of it. */
export function breakdown(answers: Answers, now: Date) {
  const { submittedDailyActivityLevel: activity = 'moderate' } = answers;
  const body = {
    gender: answers.submittedGender,
    weightKg: answers.submittedWeightKilograms,
    heightCm: answers.submittedHeightCentimeters,
    ageYears: Math.max(14, ageOn(answers.submittedDateOfBirth, now)),
  };
  const total = Math.round(estimateTDEE({ ...body, activity }));
  const resting = Math.min(Math.round(restingKcal(body)), total);
  const digestion = Math.min(Math.round(total * 0.1), total - resting);
  return { total, resting, digestion, activity: total - resting - digestion, multiplier: ACTIVITY_PAL[activity] };
}

const recommendedId = {
  never: 'program-full-body', '1-2': 'program-full-body', '3-4': 'program-upper-lower', '5-6': 'program-push-pull-legs', daily: 'program-push-pull-legs',
} as const satisfies Record<NonNullable<User['submittedExerciseFrequency']>, string>;

/** The app's own mesocycles: the one for how often the user trains, and the rest, fewest workouts a week first. */
export function programsFor(frequency: User['submittedExerciseFrequency'], programs: readonly Mesocycle[] = prebuiltMesocycles()) {
  const recommended = programs.find(({ id }) => frequency && id === recommendedId[frequency]);
  const others = programs.filter((program) => program !== recommended).sort((a, b) => workoutsIn(a) - workoutsIn(b) || a.name.localeCompare(b.name));
  return { recommended, others };
}

/** Feet and inches from one rounded total, so 5 ft 12 in can't be shown. */
export function feetAndInches(centimeters: number): { feet: number; inches: number } {
  const total = Math.round(centimeters / 2.54);
  return { feet: Math.floor(total / 12), inches: total % 12 };
}

export const centimetersIn = ({ feet, inches }: { feet: number; inches: number }): number => Math.round((feet * 12 + inches) * 2.54);
