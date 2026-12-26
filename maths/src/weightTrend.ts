import { daysBetween } from './dayKey.ts';
import { median } from './numbers.ts';

// The weight trend: one filter for the chart and the engine. Weigh-in noise and the robust update are
// shared with the expenditure filter, so both read the scale the same way.
export const WEIGH_IN = {
  // R_W = (0.5% of body weight)², from a 0.53% day-to-day SD (Schneditz 2023).
  noiseFraction: 0.005,
  // Design choice — tune by replay: the noise never drops below (0.3 kg)².
  noiseFloorKg: 0.3,
  // Design choice — tune by replay: q_L, real level shifts (water) per day.
  levelNoiseKgPerDay: 0.05,
  // Design choice — tune by replay: Huber threshold in innovation SDs.
  huberK: 2.5,
  // Design choice — tune by replay: a reading this far from the trend waits for confirmation.
  grossErrorKg: 3,
  grossErrorFraction: 0.04,
  // The trend starts at the median of this many first weigh-ins.
  seedWeighIns: 3,
} as const;

export const WEIGHT_TREND = {
  // Design choice — tune by replay: slope random walk, about (q_E + q_T)/ρ² of the engine.
  slopeNoiseKgPerDay: 0.004,
  initialSlopeSDKgPerDay: 0.1,
} as const;

/** The variances of the level and the slope, and their covariance: [P_LL, P_Lb, P_bb]. */
type Covariance = readonly [number, number, number];
type Matrix2 = readonly [number, number, number, number];
type TrendState = { level: number; slope: number; p: Covariance };

export function weighInVariance(levelKg: number): number {
  return Math.max((WEIGH_IN.noiseFraction * levelKg) ** 2, WEIGH_IN.noiseFloorKg ** 2);
}

export function isGrossWeighIn(innovation: number, levelKg: number): boolean {
  return Math.abs(innovation) > Math.max(WEIGH_IN.grossErrorKg, WEIGH_IN.grossErrorFraction * levelKg);
}

// Huber-type robust update: an innovation beyond huberK predicted SDs has its variance inflated by
// the square of how far beyond it is, so it pulls the trend no harder than one at the threshold.
export function robustWeighInVariance(innovation: number, predictedVariance: number, levelKg: number): number {
  const r = weighInVariance(levelKg);
  const ratio = Math.abs(innovation) / (WEIGH_IN.huberK * Math.sqrt(predictedVariance + r));
  return r * Math.max(1, ratio * ratio);
}

// A local-linear-trend Kalman filter over weigh-ins (level L, slope b per day) with the true gap in
// days between them, a robust update, and a Rauch-Tung-Striebel pass so past points use later data.
// `values` are weigh-ins sorted by time; `days` their day keys (one per value), or null for one a
// day. Only the first weigh-in of a day updates the trend. One trend value per input.
export function weightTrend(values: readonly number[], days: readonly string[] | null = null): number[] {
  const n = values.length;
  if (n === 0) return [];
  const dayIndex = (i: number) => (days ? daysBetween(days[0]!, days[i]!) : i);
  const isFirstOfDay = (i: number) => i === 0 || dayIndex(i) !== dayIndex(i - 1);

  const seed: number[] = [];
  for (let i = 0; i < n && seed.length < WEIGH_IN.seedWeighIns; i++) if (isFirstOfDay(i)) seed.push(values[i]!);
  let level = median(seed)!;
  let slope = 0;
  let p: Covariance = [weighInVariance(level), 0, WEIGHT_TREND.initialSlopeSDKgPerDay ** 2];
  const qb = WEIGHT_TREND.slopeNoiseKgPerDay ** 2;
  const qL = WEIGH_IN.levelNoiseKgPerDay ** 2;

  const filtered: TrendState[] = [];
  const predicted: TrendState[] = [];
  const gaps: number[] = [];
  let held: number | null = null;
  let lastDay = dayIndex(0);
  for (let i = 0; i < n; i++) {
    const dt = dayIndex(i) - lastDay;
    lastDay = dayIndex(i);
    level += slope * dt;
    p = [
      p[0] + 2 * dt * p[1] + dt * dt * p[2] + qb * dt * dt * dt / 3 + qL * dt,
      p[1] + dt * p[2] + qb * dt * dt / 2,
      p[2] + qb * dt,
    ];
    predicted.push({ level, slope, p });
    gaps.push(dt);

    if (i > 0 && isFirstOfDay(i)) {
      const innovation = values[i]! - level;
      let r: number | null = null;
      if (!isGrossWeighIn(innovation, level)) {
        held = null;
        r = robustWeighInVariance(innovation, p[0], level);
      } else if (held != null && Math.sign(held) === Math.sign(innovation)) {
        // A second reading off the same way confirms a real shift: open the level up to it,
        // as process noise, so the smoother does not drag earlier points across the step.
        held = null;
        p = [p[0] + innovation * innovation, p[1], p[2]];
        predicted[i] = { level, slope, p };
        r = weighInVariance(level);
      } else {
        held = innovation;
      }
      if (r != null) {
        const s = p[0] + r;
        const k0 = p[0] / s;
        const k1 = p[1] / s;
        level += k0 * innovation;
        slope += k1 * innovation;
        p = [(1 - k0) * p[0], (1 - k0) * p[1], p[2] - k1 * p[1]];
      }
    }
    filtered.push({ level, slope, p });
  }

  const smoothed = filtered.map((x) => x.level);
  let next = { level, slope };
  for (let i = n - 2; i >= 0; i--) {
    const f = filtered[i]!;
    const pr = predicted[i + 1]!;
    const dt = gaps[i + 1]!;
    // C = P_f Fᵀ P_pred⁻¹ with F = [[1, dt], [0, 1]].
    const a: Matrix2 = [f.p[0] + dt * f.p[1], f.p[1], f.p[1] + dt * f.p[2], f.p[2]];
    const det = pr.p[0] * pr.p[2] - pr.p[1] * pr.p[1];
    /* node:coverage ignore next 4 */
    if (!(det > 0)) {
      next = { level: f.level, slope: f.slope };
      continue;
    }
    const inv: Matrix2 = [pr.p[2] / det, -pr.p[1] / det, -pr.p[1] / det, pr.p[0] / det];
    const c: Matrix2 = [a[0] * inv[0] + a[1] * inv[2], a[0] * inv[1] + a[1] * inv[3], a[2] * inv[0] + a[3] * inv[2], a[2] * inv[1] + a[3] * inv[3]];
    const dl = next.level - pr.level;
    const ds = next.slope - pr.slope;
    next = { level: f.level + c[0] * dl + c[1] * ds, slope: f.slope + c[2] * dl + c[3] * ds };
    smoothed[i] = next.level;
  }
  return smoothed;
}
