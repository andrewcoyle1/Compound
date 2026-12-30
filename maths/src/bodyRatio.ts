import type { Gender } from './formulaExpenditure.ts';

export type BodyRatioKind = 'waistToHeight' | 'waistToHip';

/**
 * Where a ratio falls on its screening bands; screening, not diagnosis. Waist to height follows NICE
 * NG246 (2025), waist to hip the WHO 2008 consultation (published 2011).
 */
export type BodyRatioBand = 'underHalfHeight' | 'increasedRisk' | 'highRisk' | 'belowCutOff' | 'substantiallyIncreasedRisk';

export const isConcern = (band: BodyRatioBand): boolean => band !== 'underHalfHeight' && band !== 'belowCutOff';

export const WAIST_TO_HEIGHT = { increased: 0.5, high: 0.6 } as const;

/** The WHO waist-to-hip cut-off; none without a sex to apply. */
export function waistToHipCutOff(sex: Gender | null | undefined): number | null {
  return sex === 'male' ? 0.9 : sex === 'female' ? 0.85 : null;
}

/** The band for `ratio`; none for waist to hip without a sex. */
export function bodyRatioBand(kind: BodyRatioKind, ratio: number, sex: Gender | null | undefined): BodyRatioBand | null {
  if (kind === 'waistToHeight') {
    if (ratio >= WAIST_TO_HEIGHT.high) return 'highRisk';
    return ratio >= WAIST_TO_HEIGHT.increased ? 'increasedRisk' : 'underHalfHeight';
  }
  const cutOff = waistToHipCutOff(sex);
  if (cutOff == null) return null;
  return ratio >= cutOff ? 'substantiallyIncreasedRisk' : 'belowCutOff';
}

/** The waist over the height, or over the same entry's hips, all in centimeters. */
export function bodyRatio(
  kind: BodyRatioKind,
  { waistCm, hipCm, heightCm }: { waistCm?: number | null; hipCm?: number | null; heightCm?: number | null },
): number | null {
  const over = kind === 'waistToHeight' ? heightCm : hipCm;
  return waistCm != null && waistCm > 0 && over != null && over > 0 ? waistCm / over : null;
}
