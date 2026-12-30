import { t } from '@/l10n';
import type { User } from '@/models/user';

export type LengthUnit = NonNullable<User['submittedLengthUnitPreference']>;

/** Feet and inches from one rounded total, so 5 ft 12 in can't be shown. */
export function feetAndInches(centimeters: number): { feet: number; inches: number } {
  const total = Math.round(centimeters / 2.54);
  return { feet: Math.floor(total / 12), inches: total % 12 };
}

export const centimetersIn = ({ feet, inches }: { feet: number; inches: number }): number => Math.round((feet * 12 + inches) * 2.54);

/** "5 ft 9 in", or "175 cm". */
export function heightText(centimeters: number, unit: LengthUnit): string {
  if (unit === 'centimeters') return t('onboardingCentimetres', { value: Math.round(centimeters) });
  const { feet, inches } = feetAndInches(centimeters);
  return `${t('onboardingFeet', { value: feet })} ${t('onboardingInches', { value: inches })}`;
}
