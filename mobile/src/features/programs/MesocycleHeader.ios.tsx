import { Circle, HStack, Image, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityHidden, foregroundStyle, frame } from '@expo/ui/swift-ui/modifiers';
import type { ColorValue } from 'react-native';

import { Chip, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { t } from '@/l10n';
import type { Mesocycle } from '@/models/training';

import { type Phase, isRest } from './schedule';

/** The icon the user picked is stored as its SF Symbol's name. */
export const mesocycleSymbol = ({ icon }: Mesocycle) => (icon || Symbol.mesocycle) as SymbolName;

/** The color the user picked. The default one, black, can't be seen on a dark screen, so it is the accent: black on light and white on dark. */
export function mesocycleColor(stored: string | undefined): { ink: ColorValue; fill: ColorValue } {
  const digits = /^#?([0-9a-f]{6})$/i.exec(stored ?? '')?.[1];
  return digits && digits !== '000000' ? { ink: `#${digits}`, fill: `#${digits}26` } : { ink: Colors.accent, fill: Tinted.accent };
}

export const workoutCount = ({ workoutTemplates }: Mesocycle) => workoutTemplates.filter((day) => !isRest(day)).length;

const phaseNames = { hypertrophy: 'programPhaseHypertrophy', strength: 'programPhaseStrength', power: 'programPhasePower' } as const satisfies Record<Phase, string>;

/** A mesocycle's icon and name over what it holds. */
export function MesocycleHeader({ mesocycle, isDeload = false, phase }: { mesocycle: Mesocycle; isDeload?: boolean; phase?: Phase }) {
  const { ink, fill } = mesocycleColor(mesocycle.colour);
  return (
    <HStack spacing={Spacing.m} modifiers={[accessibilityElement('combine')]}>
      <ZStack modifiers={[frame({ width: ControlSize.row, height: ControlSize.row }), accessibilityHidden(true)]}>
        <Circle modifiers={[foregroundStyle(fill)]} />
        <Image systemName={mesocycleSymbol(mesocycle)} modifiers={[Type.rowTitle, foregroundStyle(ink)]} />
      </ZStack>
      <VStack alignment="leading" spacing={Spacing.xxs}>
        <Text modifiers={[Type.sectionTitle, foregroundStyle(Ink.primary)]}>{mesocycle.name}</Text>
        <HStack spacing={Spacing.xs}>
          {isDeload ? <Chip text={t('programDeloadWeek')} ink={Ink.secondary} fill={Tinted.secondary} /> : null}
          {phase ? <Chip text={t(phaseNames[phase])} ink={Ink.secondary} fill={Tinted.secondary} /> : null}
          <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('workoutsCount', { count: workoutCount(mesocycle) })}</Text>
        </HStack>
      </VStack>
    </HStack>
  );
}
