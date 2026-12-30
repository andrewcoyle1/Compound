import { EIGHTY_PERCENT_Z } from './energyBalance.ts';
import { weighInVariance } from './weightTrend.ts';

/**
 * Whether two estimates of one figure differ by more than their own uncertainty: the 80% interval of
 * their difference leaves out zero. The two are taken as independent.
 */
export function isRealChange(change: number, firstSD: number, lastSD: number): boolean {
  return Math.abs(change) > EIGHTY_PERCENT_Z * Math.hypot(firstSD, lastSD);
}

/**
 * The same for the weight trend. Each end is taken to be as unsure as one weigh-in there, which is the
 * careful side: the trend is surer than any one of its weigh-ins.
 */
export function isRealWeightChange(firstKg: number, lastKg: number): boolean {
  return isRealChange(lastKg - firstKg, Math.sqrt(weighInVariance(firstKg)), Math.sqrt(weighInVariance(lastKg)));
}
