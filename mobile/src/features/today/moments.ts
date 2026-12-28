/** The day as a row of moments: what was done, when, and what is still to come. */
import type { TodaysWorkout } from '@/features/programs/todaysWorkout';
import { isFinishedWorkout } from '@/features/workout/stats';
import { dayKeyOf, isSameDay } from '@/day';
import type { MealLog } from '@/models/nutrition';

import type { ChecklistItem, ChecklistKind } from './checklist';
import { type Logs, type StarterStep, countedSessions } from './day';

export type MealName = 'breakfast' | 'lunch' | 'dinner' | 'snack';

export type MomentKind =
  | { kind: 'checkIn'; week: Date }
  | { kind: 'weighIn' | 'workout' | 'rest' | 'steps' }
  /** Meals already logged: one, or the day's first few when there are too many to show each. */
  | { kind: 'meals'; meals: MealLog[] }
  /** Food still to log. Without a name it is any meal. */
  | { kind: 'nextMeal'; meal?: MealName; /** Nothing usually comes after it. */ isLast: boolean }
  /** No workout to do: nothing is followed, or the program has run out. */
  | { kind: 'program' }
  /** Logging is paused. */
  | { kind: 'break' }
  /** Steps have never arrived. */
  | { kind: 'health' };

export type Moment = MomentKind & {
  id: string;
  isDone: boolean;
  /** When it was done, or usually is. Missing when that isn't known, or has gone by. */
  at?: Date;
  /** How far along it is, 0 to 1. */
  fraction?: number;
};

// What follows is Compound's own choice, not a finding.

/** The hours a meal is named by. Anything between them is a snack. */
const mealHours: [name: MealName, from: number, to: number][] = [['breakfast', 4, 11], ['lunch', 11, 16], ['dinner', 17, 22]];
/** A usual time is read from the last four weeks, and takes at least three days to be one. */
const usualDays = 28;
const fewestTimes = 3;
/** Usual times are guesses, so they are shown to the nearest ten minutes. */
const roundedTo = 10;
/** A meal is expected when it is on at least half the days with any, until two hours after its time. */
const lateMinutes = 120;
/** From noon a missed weigh-in is no longer what the day opens on. */
const weighInUntil = 12;
/** As many circles as fit an iPhone. */
export const mostMoments = 7;

export const mealName = (at: Date): MealName => mealHours.find(([, from, to]) => at.getHours() >= from && at.getHours() < to)?.[0] ?? 'snack';

const minuteOf = (at: Date) => at.getHours() * 60 + at.getMinutes();

/** The first of each earlier day in the last four weeks. */
function earlierDays(times: readonly Date[], now: Date): Date[] {
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const from = new Date(now.getFullYear(), now.getMonth(), now.getDate() - usualDays);
  const first = new Map<string, Date>();
  for (const at of times) {
    if (at < from || at >= today) continue;
    const day = dayKeyOf(at);
    const known = first.get(day);
    if (!known || at < known) first.set(day, at);
  }
  return [...first.values()];
}

/** When something is usually done, as a time today: the middle one of the last four weeks' times. */
export function usualTime(times: readonly Date[], now: Date): Date | undefined {
  const minutes = earlierDays(times, now).map(minuteOf).sort((a, b) => a - b);
  if (minutes.length < fewestTimes) return undefined;
  const middle = minutes[Math.floor(minutes.length / 2)]!;
  return new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, Math.round(middle / roundedTo) * roundedTo);
}

/** The meals usually eaten that are still to come today. */
export function expectedMeals(meals: readonly MealLog[], now: Date): { meal: MealName; at: Date }[] {
  const loggedDays = earlierDays(meals.map(({ date }) => date), now).length;
  return mealHours.flatMap(([meal]) => {
    const times = meals.map(({ date }) => date).filter((date) => mealName(date) === meal);
    const at = usualTime(times, now);
    const isUsual = earlierDays(times, now).length * 2 >= loggedDays;
    const isLogged = times.some((date) => isSameDay(date, now));
    return at && isUsual && !isLogged && minuteOf(now) <= minuteOf(at) + lateMinutes ? [{ meal, at }] : [];
  });
}

type Input = {
  logs: Pick<Logs, 'uid' | 'sessions' | 'meals' | 'measurements'>;
  workout: TodaysWorkout;
  items: readonly ChecklistItem[];
  checkInWeek?: Date;
  isOnBreak: boolean;
  /** The first steps still waiting, unless they were hidden. */
  starter: readonly StarterStep[];
};

/** Where those to come with no time go: after the timed ones, in this order. */
const untimed: Moment['kind'][] = ['program', 'workout', 'nextMeal', 'weighIn', 'break', 'health', 'steps'];

/** What was done, in order, then what is to come. Steps last all day, so they are always at the end. */
export function momentsOf({ logs, workout, items, checkInWeek, isOnBreak, starter }: Input, now: Date): Moment[] {
  const { uid, sessions, measurements } = logs;
  const item = (kind: ChecklistKind) => items.find((one) => one.kind === kind);
  const todaysMeals = logs.meals.filter(({ dayKey }) => dayKey === dayKeyOf(now)).sort((a, b) => a.date.getTime() - b.date.getTime());
  const weighIns = measurements.filter(({ weightKg }) => weightKg !== undefined).map(({ date }) => date);
  /** Its usual time, while that is still ahead. */
  const ahead = (at: Date | undefined) => (at && at > now ? at : undefined);
  /** The usual times of what is late but still to do, which keeps its place. */
  const usual = new Map<string, Date>();

  const others: Moment[] = [];
  const add = (moment: Omit<Moment, 'id'> & MomentKind) => others.push({ id: moment.kind, ...moment });

  if (checkInWeek) add({ kind: 'checkIn', week: checkInWeek, isDone: false });
  const weighedAt = weighIns.findLast((date) => isSameDay(date, now));
  add({ kind: 'weighIn', isDone: weighedAt !== undefined, at: weighedAt ?? ahead(usualTime(weighIns, now)) });

  // One done outside the program is today's workout too, as it is on the checklist.
  const trained = todaysSession(logs, workout, now);
  if (trained || workout.kind === 'done') add({ kind: 'workout', isDone: true, at: trained?.dateCreated });
  else if (workout.kind === 'rest') add({ kind: 'rest', isDone: true });
  else if (workout.kind === 'planned') {
    const at = usualTime(countedSessions(sessions, uid, now).map(({ dateCreated }) => dateCreated), now);
    if (at) usual.set('workout', at);
    add({ kind: 'workout', isDone: false, at: ahead(at) });
  } else add({ kind: 'program', isDone: false });

  if (isOnBreak) add({ kind: 'break', isDone: false });
  else if (!item('nutrition')?.isDone) {
    const expected = expectedMeals(logs.meals, now);
    if (expected.length === 0) add({ kind: 'nextMeal', isLast: true, isDone: false });
    expected.forEach(({ meal, at }, index) => {
      const id = `next-${meal}`;
      usual.set(id, at);
      others.push({ id, kind: 'nextMeal', meal, at: ahead(at), isLast: index === expected.length - 1, isDone: false });
    });
  }

  const steps = item('steps');
  if (steps) add({ kind: 'steps', isDone: steps.isDone, fraction: steps.fraction });
  else if (starter.includes('appleHealth')) add({ kind: 'health', isDone: false });

  const all = [...others, ...mealMoments(todaysMeals, Math.max(1, mostMoments - others.length))];
  const done = all.filter(({ isDone, kind }) => isDone && kind !== 'steps').sort((a, b) => (a.at?.getTime() ?? 0) - (b.at?.getTime() ?? 0));
  const place = ({ id, kind, at }: Moment) => (kind === 'checkIn' ? 0 : ((at ?? usual.get(id))?.getTime() ?? Number.MAX_SAFE_INTEGER - untimed.length + untimed.indexOf(kind)));
  const toCome = all.filter(({ isDone, kind }) => !isDone && kind !== 'steps').sort((a, b) => place(a) - place(b));
  return [...done, ...toCome, ...all.filter(({ kind }) => kind === 'steps')];
}

/** The workout finished today: the program's, else the newest. */
export function todaysSession({ uid, sessions }: Pick<Logs, 'uid' | 'sessions'>, workout: TodaysWorkout, now: Date) {
  if (workout.kind === 'done' && workout.session) return workout.session;
  return sessions
    .filter((one) => one.authorId === uid && isFinishedWorkout(one) && isSameDay(one.endedAt!, now))
    .sort((a, b) => a.endedAt!.getTime() - b.endedAt!.getTime())
    .at(-1);
}

/** Each meal by itself, or the first ones together when there isn't room for that. */
function mealMoments(meals: readonly MealLog[], room: number): Moment[] {
  const together = meals.length > room ? meals.length - room + 1 : 1;
  const groups = meals.length === 0 ? [] : [meals.slice(0, together), ...meals.slice(together).map((meal) => [meal])];
  return groups.map((group) => ({ kind: 'meals', id: group[0]!.mealId, meals: group, isDone: true, at: group[0]!.date }));
}

/** Where "now" falls: after this many moments. */
export const momentsBehind = (moments: readonly Moment[]) => moments.filter(({ isDone, kind }) => isDone && kind !== 'steps').length;

type Opening = { isUnderWay: boolean; isComplete: boolean; /** Nothing was ever logged. */ isNew: boolean };

/** The moment the screen opens on: what is next, or what the day came to. */
export function opensOn(moments: readonly Moment[], { isUnderWay, isComplete, isNew }: Opening, now: Date): Moment | undefined {
  const find = (...kinds: Moment['kind'][]) => moments.find(({ kind }) => kinds.includes(kind));
  if (isUnderWay) return find('workout') ?? find('program') ?? moments[0];
  const checkIn = find('checkIn');
  if (checkIn) return checkIn;
  if (isComplete) return find('workout', 'rest') ?? moments[momentsBehind(moments) - 1] ?? moments[0];
  const isNext = ({ kind, isDone }: Moment) =>
    !isDone && (kind === 'workout' || kind === 'nextMeal' || (kind === 'weighIn' && now.getHours() < weighInUntil) || (kind === 'program' && isNew));
  return moments.find(isNext) ?? moments.find(({ isDone, kind }) => !isDone && kind !== 'program' && kind !== 'health') ?? moments[0];
}
