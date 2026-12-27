import { addDays, daysBetween } from './dayKey.ts';
import type { DailySample } from './expenditureSamples.ts';
import { clamp, mean, median, roundHalfAway } from './numbers.ts';
import { WEIGH_IN, isGrossWeighIn, robustWeighInVariance, weighInVariance } from './weightTrend.ts';

export type ExpenditureEstimate = {
  day: string;
  kcal: number;
  /** The formula while the filter calibrates, the filter, or the formula held by the user's choice. */
  source: 'prior' | 'adaptive' | 'fixed';
  isProvisional: boolean;
  trendWeightKg: number | null;
  weeklyTrendChangeKg: number | null;
  weeklyTrendChangeSDKg: number | null;
  /** Complete logged days in the window: logged, not excluded, not read as partial. */
  loggedDays: number;
  weighInCount: number;
  /** Days in the window with a sample. */
  windowDays: number;
  stepAdjustmentKcal: number;
  sdKcal: number | null;
  /** Mean intake over the last week's complete logged days, for the adherence check. */
  recentIntakeKcal: number | null;
};

// One Kalman filter, run a day at a time, whose state is the trend weight L (kg), habitual intake E
// and expenditure T (kcal/day on the scale the user logs). Weigh-ins observe L, complete logged days
// observe E, and L moves by (E − T)/ρ a day.
export const EXPENDITURE = {
  // Energy density used when none is passed: the conventional figure (EnergyDensity.swift).
  kcalPerKg: 7700,
  windowDays: 28,
  // Calibrating until all four hold (design choice — tune by replay; Hall & Chow 2011 for the
  // order of magnitude): 21 days, 14 weigh-ins, SD below 200 kcal and 80% of the window logged.
  minDays: 21,
  minWeighIns: 14,
  maxCalibratedSDKcal: 200,
  calibratedLoggedFraction: 0.8,
  // Design choice — tune by replay: below 60% logged, a logged day is trusted half as much.
  inflatedNoiseBelowLoggedFraction: 0.6,
  intakeNoiseInflation: 2,
  // Design choice: a logged day below half the current estimate is read as partly logged.
  partialDayFraction: 0.5,
  // σ_I: the user's own SD of logged intake, held inside 300–500 kcal (design choice).
  intakeNoiseMinKcal: 300,
  intakeNoiseMaxKcal: 500,
  intakeNoiseDefaultKcal: 400,
  intakeNoiseMinDays: 7,
  // Process noise per day (design choice — tune by replay): q_E and q_T.
  intakeDriftKcalPerDay: 30,
  expenditureDriftKcalPerDay: 13,
  // Prior on T: the formula, SD the larger of 15% and 340 kcal (NASEM 2023 RMSE).
  priorSDFraction: 0.15,
  priorSDFloorKcal: 340,
  // Design choice: E starts at the prior with SD 500 kcal.
  initialIntakeSDKcal: 500,
  // Guard only: the figure shown never leaves 60–160% of the formula.
  priorBoundLow: 0.6,
  priorBoundHigh: 1.6,
  // Step nowcast: net walking cost (ACSM equation, ≈0.0004 kcal per step per kg).
  kcalPerStepPerKg: 0.0004,
  maxStepNowcastKcal: 300,
  nowcastRecentDays: 7,
  // The adherence check averages this many days of logged intake.
  recentIntakeDays: 7,
} as const;

/** A 3×3 matrix, row by row. */
type Matrix3 = readonly number[];
const mat = {
  mul: (a: Matrix3, b: Matrix3): number[] => Array.from({ length: 9 }, (_, i) => {
    const r = Math.floor(i / 3) * 3;
    const c = i % 3;
    return a[r]! * b[c]! + a[r + 1]! * b[3 + c]! + a[r + 2]! * b[6 + c]!;
  }),
  transpose: (a: Matrix3): number[] => [0, 3, 6, 1, 4, 7, 2, 5, 8].map((i) => a[i]!),
};

/** Trend weight (kg), habitual intake and expenditure (kcal/day), their covariance, and a gross weigh-in waiting for a second to confirm it. */
export type FilterState = { x: readonly [number, number, number]; p: Matrix3; held: number | null };

export function expenditureFilterStart({ levelKg, priorKcal }: { levelKg: number; priorKcal: number }): FilterState {
  const priorSD = Math.max(EXPENDITURE.priorSDFloorKcal, EXPENDITURE.priorSDFraction * priorKcal);
  return {
    x: [levelKg, priorKcal, priorKcal],
    p: [weighInVariance(levelKg), 0, 0, 0, EXPENDITURE.initialIntakeSDKcal ** 2, 0, 0, 0, priorSD ** 2],
    held: null,
  };
}

export function expenditureFilterPredict(state: FilterState, kcalPerKg: number): FilterState {
  const a = 1 / kcalPerKg;
  const f = [1, a, -a, 0, 1, 0, 0, 0, 1];
  const [l, e, t] = state.x;
  const p = mat.mul(mat.mul(f, state.p), mat.transpose(f));
  p[0]! += WEIGH_IN.levelNoiseKgPerDay ** 2;
  p[4]! += EXPENDITURE.intakeDriftKcalPerDay ** 2;
  p[8]! += EXPENDITURE.expenditureDriftKcalPerDay ** 2;
  return { ...state, x: [l + (e - t) * a, e, t], p };
}

/** A reading of the state at `index`: 0 for the weight, 1 for the intake. */
function observe(state: FilterState, index: 0 | 1, value: number, variance: number): FilterState {
  const innovation = value - state.x[index];
  const s = state.p[index * 4]! + variance;
  if (!(s > 0) || !Number.isFinite(s)) return state;
  const gain = (row: number) => state.p[row * 3 + index]! / s;
  const [l, e, t] = state.x;
  const x = [l + gain(0) * innovation, e + gain(1) * innovation, t + gain(2) * innovation] as const;
  const p = state.p.map((v, i) => v - gain(Math.floor(i / 3)) * state.p[index * 3 + (i % 3)]!);
  return { ...state, x, p };
}

// Returns the new state and whether the reading was used (false while it is held).
export function expenditureFilterWeighIn(state: FilterState, weightKg: number): { state: FilterState; used: boolean } {
  const level = state.x[0];
  const innovation = weightKg - level;
  if (!isGrossWeighIn(innovation, level)) {
    return { state: observe({ ...state, held: null }, 0, weightKg, robustWeighInVariance(innovation, state.p[0]!, level)), used: true };
  }
  if (state.held != null && Math.sign(state.held) === Math.sign(innovation)) {
    const p = [...state.p];
    p[0]! += innovation * innovation;
    return { state: observe({ ...state, p, held: null }, 0, weightKg, weighInVariance(level)), used: true };
  }
  return { state: { ...state, held: innovation }, used: false };
}

export function expenditureFilterIntake(state: FilterState, intakeKcal: number, sdKcal: number): FilterState {
  return observe(state, 1, intakeKcal, sdKcal * sdKcal);
}

function priorEstimate(day: string, kcal: number, fixed: boolean): ExpenditureEstimate {
  return {
    day, kcal: roundHalfAway(kcal), source: fixed ? "fixed" : "prior", isProvisional: !fixed,
    trendWeightKg: null, weeklyTrendChangeKg: null, loggedDays: 0, weighInCount: 0, windowDays: 0, stepAdjustmentKcal: 0,
    sdKcal: null, weeklyTrendChangeSDKg: null, recentIntakeKcal: null,
  };
}

function standardDeviation(values: readonly number[]): number {
  const m = mean(values);
  return Math.sqrt(values.reduce((a, v) => a + (v - m) ** 2, 0) / (values.length - 1));
}

// The window's counts and the step nowcast (ExpenditureWindowStats). `usedIntake` marks the days
// whose intake the filter read: logged, not excluded, not partial.
function windowStats(window: readonly DailySample[], usedIntake: ReadonlySet<string>, trendWeightKg: number | null) {
  const loggedDays = window.filter((s) => usedIntake.has(s.day)).length;
  const weighInCount = window.filter((s) => s.weightKg != null).length;
  const daysPresent = window.length;
  const recent = window.slice(-EXPENDITURE.recentIntakeDays).filter((s) => usedIntake.has(s.day)).map((s) => s.intakeKcal!);

  const stepNowcast = () => {
    const steps = window.flatMap((s) => s.steps ?? []);
    if (steps.length * 2 < daysPresent || steps.length === 0 || trendWeightKg == null) return 0;
    const raw = (mean(steps.slice(-EXPENDITURE.nowcastRecentDays)) - mean(steps)) * EXPENDITURE.kcalPerStepPerKg * trendWeightKg;
    return clamp(raw, -EXPENDITURE.maxStepNowcastKcal, EXPENDITURE.maxStepNowcastKcal, 0);
  };
  return {
    loggedDays, weighInCount, daysPresent, stepNowcast,
    loggedFraction: daysPresent > 0 ? loggedDays / daysPresent : 0,
    recentIntakeKcal: recent.length > 0 ? mean(recent) : null,
  };
}

// σ_I for a logged day: the SD of the complete logged days in the 28 days ending on it, held
// inside 300–500 kcal, doubled when under 60% of those days are logged.
function intakeNoise(day: string, byDay: ReadonlyMap<string, DailySample>, usedIntake: ReadonlySet<string>): number {
  const values: number[] = [];
  let present = 0;
  for (let offset = -(EXPENDITURE.windowDays - 1); offset <= 0; offset++) {
    const d = addDays(day, offset);
    const sample = byDay.get(d);
    if (!sample) continue;
    present += 1;
    if (usedIntake.has(d)) values.push(sample.intakeKcal!);
  }
  const sd = values.length >= EXPENDITURE.intakeNoiseMinDays
    ? clamp(standardDeviation(values), EXPENDITURE.intakeNoiseMinKcal, EXPENDITURE.intakeNoiseMaxKcal, EXPENDITURE.intakeNoiseDefaultKcal)
    : EXPENDITURE.intakeNoiseDefaultKcal;
  return values.length < EXPENDITURE.inflatedNoiseBelowLoggedFraction * present ? sd * EXPENDITURE.intakeNoiseInflation : sd;
}

export type ExpenditureSettings = {
  /** "fixed" holds the formula; anything else adapts. */
  calculationMode?: string | null;
  /** Restarts the replay from this day. */
  calculationStartDay?: string | null;
  stepInformedUpdates?: boolean | null;
};

export type ExpenditureHistoryInput = {
  samples: readonly DailySample[];
  /** The formula expenditure. */
  priorKcal: number;
  settings?: ExpenditureSettings;
  today: string;
  /** The energy in a kilogram of change (`energyDensityKcalPerKg`). */
  kcalPerKg?: number;
};

/** One estimate per day from the first usable sample through `today`; the prior for `today` alone when there is none. */
export function expenditureHistory({ samples, priorKcal, settings = {}, today, kcalPerKg = EXPENDITURE.kcalPerKg }: ExpenditureHistoryInput): ExpenditureEstimate[] {
  const prior = Number.isFinite(priorKcal) ? priorKcal : 0;
  const rho = Number.isFinite(kcalPerKg) && kcalPerKg > 0 ? kcalPerKg : EXPENDITURE.kcalPerKg;
  const fixed = settings.calculationMode === "fixed";
  const usable = samples
    .filter((s) => s.day < today && (settings.calculationStartDay == null || s.day >= settings.calculationStartDay))
    .sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
  const firstDay = usable[0]?.day;
  if (firstDay === undefined) return [priorEstimate(today, prior, fixed)];

  const byDay = new Map(usable.map((sample) => [sample.day, sample]));
  const seed = median(usable.flatMap((s) => s.weightKg ?? []).slice(0, WEIGH_IN.seedWeighIns));
  const usedIntake = new Set<string>();
  let state: FilterState | null = null;
  let weighInsUsed = 0;
  const estimates: ExpenditureEstimate[] = [];

  for (let day = firstDay; day <= today; day = addDays(day, 1)) {
    estimates.push(estimateFor(day));
    if (day < today) process(day);
  }
  return estimates;

  function process(day: string) {
    const sample = byDay.get(day);
    let isFirstFilterDay = false;
    if (state) {
      state = expenditureFilterPredict(state, rho);
    } else if (sample?.weightKg != null) {
      // The filter starts on the first weigh-in, at the median of the first few.
      state = expenditureFilterStart({ levelKg: seed!, priorKcal: prior });
      weighInsUsed = 1;
      isFirstFilterDay = true;
    }
    if (!sample) return;
    if (state && !isFirstFilterDay && sample.weightKg != null) {
      const result = expenditureFilterWeighIn(state, sample.weightKg);
      state = result.state;
      if (result.used) weighInsUsed += 1;
    }

    if (sample.intakeKcal == null || sample.isExcluded) return;
    // A logged day far below what the body spends is read as partly logged, unless it was a fast.
    const expenditure = state ? state.x[2] : prior;
    if (!sample.isFastingDay && sample.intakeKcal < EXPENDITURE.partialDayFraction * expenditure) return;
    usedIntake.add(day);
    if (state) state = expenditureFilterIntake(state, sample.intakeKcal, intakeNoise(day, byDay, usedIntake));
  }

  function estimateFor(day: string): ExpenditureEstimate {
    const window: DailySample[] = [];
    for (let offset = -EXPENDITURE.windowDays; offset <= -1; offset++) {
      const sample = byDay.get(addDays(day, offset));
      if (sample) window.push(sample);
    }
    const trendWeightKg = state ? state.x[0] : null;
    const stats = windowStats(window, usedIntake, trendWeightKg);
    const base = {
      day, trendWeightKg, loggedDays: stats.loggedDays, weighInCount: stats.weighInCount, windowDays: stats.daysPresent,
      recentIntakeKcal: stats.recentIntakeKcal,
    };
    const daysOfData = daysBetween(firstDay!, day);
    const enoughWeighIns = state != null && daysOfData >= EXPENDITURE.minDays && weighInsUsed >= EXPENDITURE.minWeighIns;
    const rate = state != null && enoughWeighIns
      ? {
        weeklyTrendChangeKg: ((state.x[1] - state.x[2]) * 7) / rho,
        weeklyTrendChangeSDKg: (Math.sqrt(Math.max(0, state.p[4]! + state.p[8]! - 2 * state.p[5]!)) * 7) / rho,
      }
      : { weeklyTrendChangeKg: null, weeklyTrendChangeSDKg: null };
    const sdKcal = state ? Math.sqrt(Math.max(0, state.p[8]!)) : null;

    if (fixed) {
      return { ...base, ...rate, kcal: roundHalfAway(prior), source: "fixed", isProvisional: false, stepAdjustmentKcal: 0, sdKcal: null };
    }
    const calibrated = enoughWeighIns
      && sdKcal != null
      && sdKcal < EXPENDITURE.maxCalibratedSDKcal
      && stats.loggedFraction >= EXPENDITURE.calibratedLoggedFraction;
    if (!calibrated || state == null) {
      return { ...base, ...rate, kcal: roundHalfAway(prior), source: "prior", isProvisional: true, stepAdjustmentKcal: 0, sdKcal };
    }
    const bounded = prior > 0
      ? clamp(state.x[2], prior * EXPENDITURE.priorBoundLow, prior * EXPENDITURE.priorBoundHigh, prior)
      : state.x[2];
    const nowcast = settings.stepInformedUpdates ? stats.stepNowcast() : 0;
    return { ...base, ...rate, kcal: roundHalfAway(bounded + nowcast), source: "adaptive", isProvisional: false, stepAdjustmentKcal: nowcast, sdKcal };
  }
}
