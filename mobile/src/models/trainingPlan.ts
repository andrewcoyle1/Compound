import { boolean, date, double, int, list, model, openOneOf, optional, record, string, withDefault } from './codec';

/**
 * The SwiftUI app's saved training plan (docs/specs/training-plan-saved.md). This app doesn't read or write any of it: the
 * models are here so that the contract is checked from this side too. Words are open, because a newer app may add one.
 */
const sport = openOneOf(['swim', 'ride', 'run']);
const minutes = model({ swim: int, ride: int, run: int });

export const trainingPlan = model({
  planId: string,
  userId: string,
  createdAt: date,
  from: string,
  generator: int,
  status: openOneOf(['active', 'replaced', 'finished', 'abandoned']),
  races: list(model({
    day: string,
    distance: openOneOf(['sprint', 'olympic', 'half', 'full', 'tenK', 'halfMarathon', 'marathon']),
    priority: openOneOf(['A', 'B', 'C']),
  })),
  answers: model({
    usualMinutes: int,
    mostMinutes: int,
    usualBySport: optional(minutes),
    longest: minutes,
    longRideDay: int,
    longRunDay: int,
    poolDays: withDefault(list(int), []),
    liftDays: withDefault(list(int), []),
    restDays: withDefault(list(int), []),
    goal: openOneOf(['finish', 'time']),
    racedBefore: withDefault(boolean, false),
    careful: withDefault(list(sport), []),
    afterBreak: withDefault(boolean, false),
    weakSport: optional(sport),
    fixed: optional(list(model({ day: int, kind: sport, minutes: int, effort: openOneOf(['easy', 'hard']) }))),
    crossTrain: optional(boolean),
    sports: optional(list(sport)),
  }),
  profile: openOneOf(['standard', 'gentle', 'littleTime']),
  settings: optional(record(double)),
  thresholds: optional(model({
    run_pace_s: optional(double),
    ftp_w: optional(double),
    swim_pace_s: optional(double),
    heart_rest: optional(double),
    heart_max: optional(double),
  })),
  thresholdTests: optional(list(model({ day: string, kind: sport, value: double }))),
  replacesPlanId: optional(string),
  endedOn: optional(string),
  reason: optional(openOneOf(['answers', 'behind', 'break', 'race', 'generator'])),
});

export const cardioSession = model({
  sessionId: string,
  userId: string,
  createdAt: date,
  day: string,
  kind: sport,
  minutes: int,
  distance_m: optional(double),
  climbed_m: optional(double),
  heartRate: optional(double),
  effort: optional(int),
  source: openOneOf(['health', 'manual']),
  healthId: optional(string),
  planId: optional(string),
  plannedIndex: optional(int),
  testResult: optional(double),
});

export const planWeek = model({
  planId: string,
  userId: string,
  monday: string,
  sore: optional(list(model({
    area: openOneOf(['foot', 'ankle', 'shin', 'calf', 'knee', 'thigh', 'hip', 'back', 'shoulder']),
    pain: int,
    isWorse: boolean,
  }))),
  illness: optional(openOneOf(['headCold', 'feverOrChest'])),
  daysOff: optional(int),
  moved: optional(list(model({ index: int, toDay: string }))),
  skipped: optional(list(int)),
  declinedOn: optional(string),
});
