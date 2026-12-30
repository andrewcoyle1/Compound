import { HStack, Rectangle, RoundedRectangle, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityHidden, foregroundStyle, frame, monospacedDigit, padding } from '@expo/ui/swift-ui/modifiers';

import type { Plate, PlateLoading as Loading, WeightUnit } from '@maths';

import { Colors, Ink, Spacing, Type } from '@/design/tokens';

import { loadingSum, platesText } from './text';

/** The drawing's measurements (`PlateLoadingView.swift`). */
const Sleeve = { width: 88, height: 40, shaft: 4, inset: 11, collar: 14, gap: 1, thinnest: 3, thickest: 8, corner: 1 } as const;

type PlateLoadingProps = { loading: Loading; /** The gym's, for their colors. */ plates: readonly Plate[]; unit: WeightUnit; /** Off where the sum has a line of its own. */ showsSum?: boolean };

/** How a weight goes on the bar: one end of it drawn with its plates, the plates counted, and the sum. */
export function PlateLoading({ loading, plates, unit, showsSum = true }: PlateLoadingProps) {
  return (
    <HStack spacing={Spacing.m} modifiers={[accessibilityElement('combine')]}>
      <BarEnd perSide={loading.perSide} plates={plates} />
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
        {loading.perSide.length > 0 ? <Text modifiers={[Type.rowTitle, monospacedDigit()]}>{platesText(loading)}</Text> : null}
        {showsSum ? <Text modifiers={[Type.rowDetail, monospacedDigit(), foregroundStyle(Ink.secondary)]}>{loadingSum(loading, unit)}</Text> : null}
      </VStack>
    </HStack>
  );
}

/** One end of a bar, its plates outward from the collar: taller for heavier, in the gym's color for each. */
function BarEnd({ perSide, plates }: { perSide: readonly number[]; plates: readonly Plate[] }) {
  const heaviest = Math.max(1, ...perSide);
  const width = Math.max(Sleeve.thinnest, Math.min(Sleeve.thickest, (Sleeve.width * 0.8) / Math.max(perSide.length, 1) - Sleeve.gap));
  const color = (weight: number) => plates.find((plate) => Math.abs(plate.weight - weight) < 0.001)?.color || Colors.accent;
  return (
    <ZStack alignment="leading" modifiers={[frame({ width: Sleeve.width, height: Sleeve.height }), accessibilityHidden(true)]}>
      <Rectangle modifiers={[foregroundStyle(Ink.secondary), frame({ width: Sleeve.width, height: Sleeve.shaft })]} />
      <HStack spacing={Sleeve.gap} modifiers={[padding({ leading: Sleeve.inset })]}>
        <Rectangle modifiers={[foregroundStyle(Ink.secondary), frame({ width: Sleeve.shaft, height: Sleeve.collar })]} />
        {perSide.map((weight, index) => (
          <RoundedRectangle key={index} cornerRadius={Sleeve.corner} modifiers={[foregroundStyle(color(weight)), frame({ width, height: Sleeve.height * (0.4 + (0.6 * weight) / heaviest) })]} />
        ))}
      </HStack>
    </ZStack>
  );
}
