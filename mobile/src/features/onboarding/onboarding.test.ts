import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { removed } from '@/data/store';
import { birthday } from '@/features/account/birthday';
import { type User, user } from '@/models/user';
import { onboardingDocuments } from '@/sample/documents';

import {
  answersSaved, breakdown, nameSaved, noticesAccepted, onboardingDone, onboardingStep, onboardingSteps, openingAnswers, programsFor, questionsBefore,
} from './onboarding';

const now = new Date(2026, 11, 26, 9);
const fresh: User = { userId: 'me', didCompleteOnboarding: false };
const body = {
  submittedDateOfBirth: new Date(1994, 4, 17, 12), submittedGender: 'female', submittedHeightCentimeters: 168, submittedLengthUnitPreference: 'centimeters',
  submittedWeightKilograms: 72, submittedWeightUnitPreference: 'kilograms', submittedExerciseFrequency: '3-4', submittedDailyActivityLevel: 'moderate',
} as const;

it('leaves a picture alone unless it was changed', () => {
  expect(nameSaved('me', 'Sam', '').stored).not.toHaveProperty('submitted_profile_image');
  expect(nameSaved('me', 'Sam', '', { submittedProfileImage: 'https://new' }).stored).toMatchObject({ submitted_profile_image: 'https://new' });
  expect(nameSaved('me', 'Sam', '', { submittedProfileImage: undefined }).stored).toMatchObject({ submitted_profile_image: removed });
});

describe('onboardingStep', () => {
  it('goes on from what the profile holds', async () => {
    const store = memoryStore({ 'users/me': user.encode(fresh) });
    const step = () => onboardingStep(user.decode(store.documents.get('users/me')!));
    const { keys } = user;
    expect(step()).toBe('account');
    await applyChanges(store, [nameSaved('me', ' Sam ', '')]);
    expect(store.documents.get('users/me')).toMatchObject({ submitted_first_name: 'Sam', submitted_last_name: '' });
    expect(step()).toBe('account');
    await applyChanges(store, [answersSaved('me', body)!]);
    expect(step()).toBe('disclaimer');
    await applyChanges(store, [noticesAccepted('me', now)]);
    expect(step()).toBe('goal');
    for (const [field, next] of [['submittedCurrentGoalId', 'gym'], ['submittedFavouriteGymProfileId', 'program'], ['submittedActiveMesocycleId', 'diet']] as const) {
      await store.merge('users/me', { [keys[field]]: 'id' });
      expect(step()).toBe(next);
    }
    await applyChanges(store, [onboardingDone('me')]);
    expect(step()).toBeUndefined();
  });
  it('asks again after the notice changes, but never sends back who has finished', () => {
    expect(onboardingStep({ ...fresh, ...body, acceptedHealthDisclaimerVersion: '2024.01.01' })).toBe('disclaimer');
    expect(onboardingStep({ ...fresh, didCompleteOnboarding: true })).toBeUndefined();
  });
  it('matches the samples the pictures are taken of', () => {
    for (const step of onboardingSteps) expect(onboardingStep(user.decode(onboardingDocuments(now, step)['users/mock_user_123']!))).toBe(step);
  });
});

test('the bar at the top fills by question', () => {
  expect(questionsBefore('account')).toEqual({ before: 0, total: 19 });
  expect(questionsBefore('diet')).toEqual({ before: 15, total: 19 });
});

describe('answers', () => {
  it('open on what is known, in the units of the country', () => {
    expect(openingAnswers(fresh, { isMetric: false, now })).toMatchObject({
      submittedDateOfBirth: new Date(2008, 11, 26, 12), submittedLengthUnitPreference: 'inches', submittedWeightUnitPreference: 'pounds', submittedGender: undefined,
    });
    expect(openingAnswers({ ...fresh, ...body }, { isMetric: false, now })).toEqual(body);
  });
  it('are saved only once they are all given', () => {
    expect(answersSaved('me', { ...body, submittedGender: undefined })).toBeUndefined();
  });
  it('keep a birthday on its day', () => {
    expect(birthday(new Date(1994, 4, 17, 0, 5))).toEqual(new Date(1994, 4, 17, 12));
  });
});

test('breakdown adds up to the estimate', () => {
  // 10 × 72 + 6.25 × 168 − 5 × 32 − 161 = 1,449, times 1.7
  expect(breakdown(body, now)).toEqual({ total: 2463, resting: 1449, digestion: 246, activity: 768, multiplier: 1.7 });
});

test('programsFor puts the one for how often they train first', () => {
  expect(programsFor('3-4').recommended?.id).toBe('program-upper-lower');
  expect(programsFor('never').recommended?.id).toBe('program-full-body');
  expect(programsFor(undefined).recommended).toBeUndefined();
  const { recommended, others } = programsFor('daily');
  expect(others).not.toContain(recommended);
  expect(others.length).toBeGreaterThan(1);
});
