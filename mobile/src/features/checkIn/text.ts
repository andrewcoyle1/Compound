import { type AdherenceNote, type ExpenditureEstimate, type TargetProposal, likelyRange } from '@maths';

import * as format from '@/format';
import { formatNumber, t } from '@/l10n';

/** "2,180 kcal a day, up from 2,050." */
export const proposalText = ({ proposedTargetKcal, currentTargetKcal }: TargetProposal) =>
  t(proposedTargetKcal > currentTargetKcal ? 'proposalSummaryUp' : 'proposalSummaryDown', { proposed: formatNumber(proposedTargetKcal), current: formatNumber(currentTargetKcal) });

export const adherenceText = ({ recentIntakeKcal, targetKcal }: AdherenceNote) =>
  t('checkInAdherence', { intake: formatNumber(recentIntakeKcal), target: formatNumber(targetKcal) });

/** "down 0.4 kg" a week, in the user's unit. */
export function trendText(weeklyKg: number | null | undefined, unit: format.WeightUnit): string {
  if (weeklyKg == null) return t('checkInNotEnoughData');
  if (Math.round(format.inUnit(Math.abs(weeklyKg), unit) * 10) === 0) return t('checkInTrendSteady');
  return t(weeklyKg < 0 ? 'checkInTrendDownBy' : 'checkInTrendUpBy', { amount: format.weight(Math.abs(weeklyKg), unit) });
}

/** "2,450 kcal a day", with its likely range once it is worked out from the logs. */
export function expenditureText(estimate: ExpenditureEstimate): string {
  const range = likelyRange(estimate);
  const kcal = formatNumber(estimate.kcal);
  if (range) return t('checkInExpenditureRange', { kcal, low: formatNumber(range.low), high: formatNumber(range.high) });
  return t(estimate.source === 'prior' ? 'checkInExpenditureCalibrating' : 'checkInExpenditureValue', { kcal });
}
