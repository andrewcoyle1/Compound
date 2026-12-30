import { MUSCLES } from '@maths';

import { addDays, dayKeyOf } from '@/day';
import { sampleLogs } from '@/sample/logs';
import type { WorkoutSession } from '@/models/training';

import { ratios, siteGroups } from './body';
import { expenditureOf } from './expenditure';
import { goalFraction } from './goal';
import { type Metric, cardOf, detailOf, entriesOf, loggedField, readingsSummary } from './metrics';
import { type ProgressLogs, habit, progressOf, sinceWeekAgo, topMuscles, workoutsThisWeek } from './progress';
import { recentRecords } from './records';
import { cardGroups, highlights, sections } from './sections';
import { targetWeek } from './targetWeek';

const now = new Date('2026-12-26T18:00:00');
const today = '2026-12-26';
const { logs: sample } = sampleLogs(now);
const sampleProgress = (changes: Partial<ProgressLogs> = {}) => progressOf({ ...sample, exercises: [], annotations: [], ...changes }, now, 1);
const empty: Partial<ProgressLogs> = { sessions: [], meals: [], measurements: [], steps: [], dietPlan: undefined, goal: undefined };
const plain = (text: string | undefined) => text?.replace(/\u00A0/g, ' ');

const everyMetric = (progress: ReturnType<typeof progressOf>): Metric[] => [
  ...sections.flatMap(({ id }) => [...highlights(id, progress), ...cardGroups(id, progress).flatMap(({ metrics }) => metrics)]),
  ...ratios.map((ratio): Metric => ({ of: 'ratio', ratio })),
  { of: 'steps' },
];

describe('every metric', () => {
  it('has a card and a screen with nothing logged', () => {
    const progress = sampleProgress(empty);
    for (const metric of everyMetric(progress)) {
      const { value, spoken } = cardOf(metric, progress);
      expect(`${value} ${spoken}`).not.toMatch(/NaN|Infinity/);
      if (metric.of !== 'goalProgress') expect(JSON.stringify(readingsSummary(detailOf(metric, progress), now))).not.toMatch(/NaN|Infinity/);
      expect(entriesOf(metric, progress)).toHaveLength(metric.of === 'expenditure' ? 90 : 0);
    }
  });

  it('lists its entries newest first', () => {
    const progress = sampleProgress();
    for (const metric of everyMetric(progress)) {
      expect(cardOf(metric, progress).value).not.toMatch(/NaN|Infinity/);
      const times = entriesOf(metric, progress).map(({ at }) => at.getTime());
      expect(times).toEqual([...times].sort((a, b) => b - a));
    }
  });
});

it('shows an exercise in the unit chosen for it, and the rest in the user’s', () => {
  const all = everyMetric(sampleProgress()).filter((metric) => metric.of === 'oneRepMax');
  const [chosen, other] = [all[0]!, all.find(({ exerciseId }) => exerciseId !== all[0]!.exerciseId)!];
  const usual = sampleProgress();
  const progress = sampleProgress({ unitOf: (id) => (id === chosen.exerciseId ? 'pounds' : 'kilograms') });
  expect([cardOf(chosen, progress).unit, detailOf(chosen, progress).unit]).toEqual(['lb', 'lb']);
  expect(Number(cardOf(chosen, progress).value)).toBeCloseTo(Number(cardOf(chosen, usual).value) * 2.2046, 0);
  expect(cardOf(other, progress)).toEqual(cardOf(other, usual));
});

it('can delete what was logged, but not what is worked out from it', () => {
  const progress = sampleProgress();
  for (const metric of everyMetric(progress)) {
    const field = loggedField(metric);
    const ids = entriesOf(metric, progress).map(({ id }) => id);
    if (!field) continue;
    const logged = sample.measurements.filter((one) => one[field] !== undefined);
    expect(ids).toEqual(logged.map(({ id }) => id).reverse());
  }
  expect(loggedField({ of: 'scaleWeight' })).toBe('weightKg');
  expect(loggedField({ of: 'weightTrend' })).toBeUndefined();
  expect(loggedField({ of: 'ratio', ratio: 'waistToHip' })).toBeUndefined();
});

describe('cards', () => {
  it('averages the macros over the days logged only', () => {
    const { meals } = sample;
    const yesterday = meals.filter(({ dayKey }) => dayKey === addDays(today, -1));
    const alone = cardOf({ of: 'macros' }, sampleProgress({ meals: yesterday }));
    const twice = yesterday.map((meal) => ({ ...meal, dayKey: addDays(meal.dayKey, -1) }));
    expect(alone.value).not.toBe('0');
    expect(cardOf({ of: 'macros' }, sampleProgress({ meals: [...yesterday, ...twice] })).value).toBe(alone.value);
  });

  it('shows no goal, then no weigh-in since it was set, then the way there', () => {
    const goal = { ...sample.goal!, startingWeightKg: 90, targetWeightKg: 80 };
    expect(cardOf({ of: 'goalProgress' }, sampleProgress({ goal: undefined })).subtitle).toBe('No Goal Set');
    expect(cardOf({ of: 'goalProgress' }, sampleProgress({ goal: { ...goal, createdAt: now } })).value).toBe('—');
    expect(Number(cardOf({ of: 'goalProgress' }, sampleProgress({ goal })).value)).toBeGreaterThan(50);
  });

  it('leads the exercises with a logged estimate, strongest first', () => {
    const progress = sampleProgress();
    const [{ metrics }] = cardGroups('exercises', progress) as [{ metrics: Metric[] }];
    const best = metrics.map((metric) => Number(cardOf(metric, progress).value.replace(',', '')));
    expect(best.length).toBeGreaterThan(2);
    expect(best).toEqual([...best].sort((a, b) => b - a));
    expect(highlights('exercises', progress)).toEqual(metrics.slice(0, 2));
  });

  it('invents no muscles when none was trained', () => expect(topMuscles(sampleProgress(empty))).toEqual([]));
});

describe('the week', () => {
  it('counts a habit once a day', () => {
    const at = (text: string) => new Date(text);
    const dates = ['2026-12-26T07:00:00', '2026-12-26T19:00:00', '2026-12-22T07:00:00', '2026-12-20T07:00:00'].map(at);
    const { days, daysThisWeek } = habit(dates, { today, weekStart: '2026-12-21' });
    expect(daysThisWeek).toBe(2);
    expect(days.filter(Boolean)).toHaveLength(3);
    expect(days.at(-1)).toBe(true);
  });

  it('keeps the last seven days of readings', () => {
    const point = (day: string) => ({ at: new Date(`${day}T08:00:00`), value: 1 });
    expect(sinceWeekAgo([point('2026-12-19'), point('2026-12-20'), point(today)], today).map(({ at }) => dayKeyOf(at))).toEqual(['2026-12-20', today]);
  });

  it('counts only the program when asked', () => {
    const progress = sampleProgress();
    const all = workoutsThisWeek(progress);
    expect(all.length).toBeGreaterThan(0);
    expect(workoutsThisWeek(progress, 'another')).toEqual([]);
  });

  it('adds the week up, or shows the day picked', () => {
    const progress = sampleProgress();
    const calories = (day?: number) => targetWeek(progress, day).rows[0]!;
    expect(plain(calories().target)).toBe('of 17,150 kcal');
    expect(plain(calories(0).target)).toBe('of 2,450 kcal');
    expect(calories(0).summaryLabel).toBe('Calories, Monday');
    expect(targetWeek(progress).today).toBe(5);
  });
});

describe('readingsSummary', () => {
  const point = (day: string, value: number, hour = 8) => ({ at: new Date(`${day}T${`${hour}`.padStart(2, '0')}:00:00`), value });
  const summary = (kind: 'line' | 'bar', points: ReturnType<typeof point>[]) =>
    readingsSummary({ title: '', unit: 'kg', decimals: 1, kind, series: [{ name: '', tint: 'steps', points }], entries: [], empty: '' }, now).map(({ title, value }) => [title, value]);

  it('names the days, and gives a tie to the latest', () => {
    expect(summary('line', [point('2025-12-01', 80), point('2026-12-12', 82), point('2026-12-25', 82), point(today, 81)])).toEqual([
      ['Latest: Today', '81'],
      ['Highest: Yesterday', '82'],
      ['Lowest: Dec 1, 2025', '80'],
      ['Average', '81.3'],
    ]);
  });

  it('adds up a day of bars, and averages a day of readings', () => {
    const day = [point(today, 2), point(today, 4, 12)];
    expect(summary('bar', day)).toEqual([['Latest: Today', '6']]);
    expect(summary('line', day)).toEqual([['Latest: Today', '3']]);
  });
});

describe('goalFraction', () => {
  it.each([
    [90, 80, 85, 0.5],
    [70, 80, 75, 0.5],
    [90, 80, 95, 0],
    [90, 80, 79, 1],
    [80, 80, 80, 0],
  ])('from %i to %i kg, at %i kg', (startingWeightKg, targetWeightKg, current, fraction) => {
    expect(goalFraction({ startingWeightKg, targetWeightKg }, current)).toBe(fraction);
  });
});

describe('recentRecords', () => {
  const session = (day: string, sets: { weightKg?: number; reps: number; isWarmup?: boolean }[]) =>
    ({
      id: day, name: '', endedAt: new Date(`${day}T10:00:00`), dateCreated: new Date(`${day}T09:00:00`),
      exercises: [{ id: 'e', templateId: 'bench', name: 'Bench', sets: sets.map((set, index) => ({ id: `${index}`, isWarmup: false, completedAt: now, ...set })) }],
    }) as unknown as WorkoutSession;

  it('keeps the day a best was first reached, and leaves warm-ups out', () => {
    const done = [session('2026-12-01', [{ weightKg: 100, reps: 5 }]), session('2026-12-08', [{ weightKg: 100, reps: 5 }]), session('2026-12-10', [{ weightKg: 200, reps: 9, isWarmup: true }])];
    expect(recentRecords('reps', done)).toMatchObject([{ value: 5, date: new Date('2026-12-01T10:00:00') }]);
    expect(recentRecords('volume', done)).toMatchObject([{ value: 500 }]);
  });
});

describe('expenditureOf', () => {
  const logs = { ...sample, annotations: [] };
  it('stops at a break that is still open, and not at one that ended', () => {
    const startDate = new Date('2026-12-10T00:00:00');
    expect(expenditureOf({ ...logs, pause: { startDate } }, now).latest?.day).toBe('2026-12-10');
    expect(expenditureOf({ ...logs, pause: { startDate, endDate: new Date('2026-12-12T00:00:00') } }, now).latest?.day).toBe(today);
    expect(expenditureOf({ ...logs, pause: { startDate: new Date('2026-12-28T00:00:00') } }, now).latest?.day).toBe(today);
  });
});

it('covers every place the tape goes and every muscle', () => {
  expect(siteGroups.flatMap(({ sites }) => sites)).toHaveLength(18);
  expect(cardGroups('muscle_groups', sampleProgress()).flatMap(({ metrics }) => metrics)).toHaveLength(MUSCLES.length);
});
