import { HStack, ScrollView, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, accessibilityLabel, foregroundStyle, lineLimit, listRowInsets } from '@expo/ui/swift-ui/modifiers';

import { Chip } from '@/design/components';
import { Colors, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { Flow } from '@/design/views';
import { t } from '@/l10n';
import type { WorkoutTemplate } from '@/models/training';

import { type MuscleTag, muscleTags } from './workouts';

/** Muscles as chips that scroll sideways: filled for the primary ones. */
export const MuscleChips = ({ muscles }: { muscles: readonly MuscleTag[] }) => (
  <ScrollView axes="horizontal" showsIndicators={false}>
    <HStack spacing={Spacing.xs}>
      {muscles.map(({ muscle, name, isPrimary }) => (
        <HStack key={muscle} modifiers={[accessibilityElement('ignore'), accessibilityLabel(t(isPrimary ? 'muscleChipPrimary' : 'muscleChipSecondary', { muscle: name }))]}>
          <Chip text={name} {...(isPrimary ? {} : { ink: Ink.secondary, fill: Tinted.secondary })} />
        </HStack>
      ))}
    </HStack>
  </ScrollView>
);

/** The muscles a day is for. Those it only touches are on the day's own screen. */
const PrimaryMuscles = ({ muscles }: { muscles: readonly MuscleTag[] }) => (
  <Flow spacing={Spacing.xs}>
    {muscles
      .filter(({ isPrimary }) => isPrimary)
      .map(({ muscle, name }) => (
        <Chip key={muscle} text={name} />
      ))}
  </Flow>
);

/** For a day under its mesocycle: in line with the mesocycle, not set in as a disclosure group sets its rows. */
export const dayInsets = listRowInsets({ top: Spacing.s, leading: 0, bottom: Spacing.s, trailing: Spacing.l });

/** A planned workout: its name, its exercises and the muscles they train. A day without exercises is a rest. */
export function WorkoutPlanRow({ plan, badge, isCurrent = false }: { plan: WorkoutTemplate; badge?: string; /** Fills the badge. */ isCurrent?: boolean }) {
  return (
    <VStack alignment="leading" spacing={Spacing.xs}>
      <HStack spacing={Spacing.xs}>
        <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Ink.primary)]}>{plan.name}</Text>
        {badge ? <Chip text={badge} {...(isCurrent ? { ink: Colors.onAccent, fill: Colors.accent } : {})} /> : null}
      </HStack>
      {plan.exercises.length > 0 ? (
        <>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(2)]}>{plan.exercises.map(({ exercise }) => exercise.name).join(', ')}</Text>
          <PrimaryMuscles muscles={muscleTags(plan)} />
        </>
      ) : null}
    </VStack>
  );
}
