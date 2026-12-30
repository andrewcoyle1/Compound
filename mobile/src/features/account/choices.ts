/** The answers to what the app asks about the user, as they are named (`onboarding_labels.dart`). */
import { t } from '@/l10n';
import type { User } from '@/models/user';

type Choice<K extends keyof User> = { value: NonNullable<User[K]>; label: string; about?: string };

export const sexes: readonly Choice<'submittedGender'>[] = [
  { value: 'male', label: t('genderMale') },
  { value: 'female', label: t('genderFemale') },
  { value: 'prefer_not_to_say', label: t('genderPreferNotToSay'), about: t('genderPreferNotToSayDetail') },
];
export const frequencies: readonly Choice<'submittedExerciseFrequency'>[] = [
  { value: 'never', label: t('frequencyNever') },
  { value: '1-2', label: t('frequencyOneToTwo') },
  { value: '3-4', label: t('frequencyThreeToFour') },
  { value: '5-6', label: t('frequencyFiveToSix') },
  { value: 'daily', label: t('frequencyDaily') },
];
export const activities: readonly Choice<'submittedDailyActivityLevel'>[] = [
  { value: 'sedentary', label: t('activitySedentary'), about: t('activitySedentaryDetail') },
  { value: 'light', label: t('activityLight'), about: t('activityLightDetail') },
  { value: 'moderate', label: t('activityModerate'), about: t('activityModerateDetail') },
  { value: 'active', label: t('activityActive'), about: t('activityActiveDetail') },
  { value: 'very_active', label: t('activityVeryActive'), about: t('activityVeryActiveDetail') },
];
export const cardioLevels: readonly Choice<'submittedCardioFitnessLevel'>[] = [
  { value: 'beginner', label: t('editProfileCardioBeginner') },
  { value: 'novice', label: t('editProfileCardioNovice') },
  { value: 'intermediate', label: t('editProfileCardioIntermediate') },
  { value: 'advanced', label: t('editProfileCardioAdvanced') },
  { value: 'elite', label: t('editProfileCardioElite') },
];
