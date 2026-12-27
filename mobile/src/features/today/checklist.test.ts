import { unbroken } from '@/format';

import { type Day, buildChecklist, socialPulse } from './checklist';

const day: Day = {
  training: { kind: 'planned', name: 'Pull Day A' },
  nutrition: { calories: 1420, calorieTarget: 2450, protein: 104, proteinTarget: 165, mealsLogged: 3 },
  weighIn: { latestKg: 82.4, isToday: true, weekChangeKg: -0.3, goalWeeklyChangeKg: -0.4, unit: 'kilograms' },
  steps: { today: 8421, goal: 8000 },
};
const item = (change: Partial<Day>, kind: string) => buildChecklist({ ...day, ...change }).find((row) => row.kind === kind);

it('says what is done and where each item stands', () => {
  expect(buildChecklist(day)).toEqual([
    { kind: 'training', isDone: false, detail: 'Pull Day A' },
    { kind: 'nutrition', isDone: false, detail: unbroken(['1,420 / 2,450 kcal', '104 / 165 g protein']), fraction: 1420 / 2450 },
    { kind: 'weighIn', isDone: true, detail: unbroken(['82.4 kg', '−0.3 kg this week', 'goal −0.4 kg/wk']) },
    { kind: 'steps', isDone: true, detail: '8,421 / 8,000 steps', fraction: 1 },
  ]);
});

it('counts calories within 10% either side, and needs the protein too', () => {
  const eat = (calories: number, protein: number) =>
    item({ nutrition: { calories, calorieTarget: 2000, protein, proteinTarget: 150, mealsLogged: 1 } }, 'nutrition')?.isDone;
  expect([eat(1800, 150), eat(2200, 150), eat(1799, 150), eat(2201, 150), eat(2000, 149)]).toEqual([true, true, false, false, false]);
});

it('needs only a logged meal without a calorie target', () => {
  const nutrition = { calories: 0, protein: 0, mealsLogged: 0 };
  expect(item({ nutrition }, 'nutrition')).toMatchObject({ isDone: false, detail: 'Nothing logged yet' });
  expect(item({ nutrition: { ...nutrition, calories: 500, mealsLogged: 1 } }, 'nutrition')).toMatchObject({ isDone: true, detail: '500 kcal logged' });
});

it('ticks a rest day, and leaves out what there is no data for', () => {
  expect(item({ training: { kind: 'restDay' } }, 'training')?.isDone).toBe(true);
  expect(item({ training: { kind: 'nothingPlanned' } }, 'training')).toBeUndefined();
  expect(item({ steps: undefined }, 'steps')).toBeUndefined();
  expect(item({ weighIn: { isToday: false, unit: 'kilograms' } }, 'weighIn')?.detail).toBe('No weigh-ins yet');
});

it('names the friends who trained', () => {
  expect(socialPulse([])).toBeUndefined();
  expect(socialPulse(['Alice'])).toBe('Alice trained today');
  expect(socialPulse(['Alice', 'Bob'])).toBe('Alice and Bob trained today');
  expect(socialPulse(['Alice', 'Bob', 'Cleo'])).toBe('Alice, Bob and 1 other trained today');
});
