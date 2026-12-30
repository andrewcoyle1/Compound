import { memoryNotifier } from '@/data/notifier';

import { comeBackReminders, habitReminders, idleWorkout, isOn, mealReminders, restOver, shouldOffer, shownInFront } from './reminders';

const now = new Date(2026, 11, 27, 9);

describe('reminders', () => {
  it('come back after one, three and five days', () => {
    expect(comeBackReminders(now).map(({ kind, when }) => [kind, when])).toEqual([
      ['comeBack1', { at: new Date(2026, 11, 28, 9) }], ['comeBack3', { at: new Date(2026, 11, 30, 9) }], ['comeBack5', { at: new Date(2027, 0, 1, 9) }],
    ]);
  });

  it('ask for each meal daily, quietly, and open Nutrition', () => {
    expect(mealReminders().map(({ when }) => when)).toEqual([{ hour: 8, minute: 0 }, { hour: 12, minute: 30 }, { hour: 18, minute: 30 }]);
    expect(mealReminders().every(({ level, data }) => level === 'passive' && data?.['tab'] === 'nutrition')).toBe(true);
  });

  it('follow the settings, where only the meal ones start off', () => {
    const kinds = (settings: Parameters<typeof habitReminders>[0]) => habitReminders(settings, now).map(({ kind }) => kind);
    expect(kinds(undefined)).toEqual(['comeBack1', 'comeBack3', 'comeBack5']);
    expect(kinds({ pushComeBackReminders: false, pushMealReminders: true })).toEqual(['breakfast', 'lunch', 'dinner']);
    expect(isOn({}, 'socialPushStreakReminder')).toBe(false);
    expect(isOn({}, 'socialPushLikes')).toBe(true);
    expect(isOn({ socialPushLikes: false }, 'socialPushLikes')).toBe(false);
  });

  it('end a rest through a Focus, with a sound only when asked for', () => {
    expect(restOver(now, 'Next: Row', false)).toMatchObject({ body: 'Next: Row', level: 'timeSensitive', isSilent: true });
    expect(restOver(now, undefined, true)).toMatchObject({ body: '', isSilent: false });
  });

  it('ask about an idle workout an hour after its last set', () => expect(idleWorkout(now).when).toEqual({ at: new Date(2026, 11, 27, 10) }));

  it('stay out of the way of the open app', () => {
    expect(shownInFront({ kind: 'restOver' })).toBe('none');
    expect(shownInFront({ type: 'like' })).toBe('list');
    expect(shownInFront({ type: 'streak_reminder' })).toBe('banner');
    expect(shownInFront({ kind: 'breakfast' })).toBe('banner');
  });
});

describe('offers', () => {
  it('are made once, to those who never answered', () => {
    expect(shouldOffer('meal', { settings: undefined, wasShown: false })).toBe(true);
    expect(shouldOffer('meal', { settings: {}, wasShown: true })).toBe(false);
    expect(shouldOffer('meal', { settings: { pushMealReminders: false }, wasShown: false })).toBe(false);
  });
  it('wait for a streak of two weeks', () => {
    expect(shouldOffer('streak', { settings: {}, wasShown: false, weeks: 1 })).toBe(false);
    expect(shouldOffer('streak', { settings: {}, wasShown: false, weeks: 2 })).toBe(true);
  });
});

describe('memoryNotifier', () => {
  it('keeps one of a kind', async () => {
    const notifier = memoryNotifier('unasked');
    expect(await notifier.ask()).toBe('allowed');
    await notifier.set(idleWorkout(now));
    await notifier.set(idleWorkout(new Date(2026, 11, 27, 11)));
    expect(notifier.pending.size).toBe(1);
    await notifier.withdraw('idleWorkout');
    expect(notifier.pending.size).toBe(0);
  });
  it('can’t undo a refusal', async () => expect(await memoryNotifier('denied').ask()).toBe('denied'));
});
