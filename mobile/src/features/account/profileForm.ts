/** Editing the profile (`edit_profile_cubit.dart`). */
import type { Change } from '@/data/changes';
import type { User } from '@/models/user';

import { profileChange } from './profileChange';

/** Where the user's own picture is stored. */
export const portraitPath = (uid: string) => `users/${uid}/profile`;

export type ProfileForm = { submittedFirstName: string; submittedLastName: string } & Pick<
  User,
  /** One just picked is on the device until it is saved. */
  'submittedProfileImage' | 'submittedDateOfBirth' | 'submittedGender' | 'submittedHeightCentimeters' | 'submittedCardioFitnessLevel' | 'submittedExerciseFrequency' | 'submittedDailyActivityLevel'
>;

/** The names are the ones the user gave, else their sign-in's. */
export const openingForm = (profile: User): ProfileForm => ({
  submittedFirstName: profile.submittedFirstName ?? profile.firstName ?? '',
  submittedLastName: profile.submittedLastName ?? profile.lastName ?? '',
  submittedProfileImage: profile.submittedProfileImage,
  submittedDateOfBirth: profile.submittedDateOfBirth,
  submittedGender: profile.submittedGender,
  submittedHeightCentimeters: profile.submittedHeightCentimeters,
  submittedCardioFitnessLevel: profile.submittedCardioFitnessLevel,
  submittedExerciseFrequency: profile.submittedExerciseFrequency,
  submittedDailyActivityLevel: profile.submittedDailyActivityLevel,
});

const trimmed = (form: ProfileForm): ProfileForm => ({ ...form, submittedFirstName: form.submittedFirstName.trim(), submittedLastName: form.submittedLastName.trim() });

/** Only what was changed, so nothing altered meanwhile on another device is written over. Undefined when nothing was. */
export function profileSaved(uid: string, opened: ProfileForm, form: ProfileForm): Change | undefined {
  const before = trimmed(opened);
  const fields = Object.entries(trimmed(form)).filter(([field, value]) => value !== before[field as keyof ProfileForm]);
  return fields.length ? profileChange(uid, Object.fromEntries(fields)) : undefined;
}

export const hasName = (form: ProfileForm) => form.submittedFirstName.trim() !== '';
