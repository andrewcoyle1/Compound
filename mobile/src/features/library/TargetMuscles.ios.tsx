import { HStack, ScrollView, Section, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityElement, background, foregroundStyle, padding, shapes } from '@expo/ui/swift-ui/modifiers';

import { ListRow, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';
import type { WorkoutTemplateExercise } from '@/models/training';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { plannedMuscles, plannedSetsText } from './workouts';

/** The sets planned for each muscle. */
export function TargetMuscles({ exercises }: { exercises: readonly WorkoutTemplateExercise[] }) {
  const muscles = plannedMuscles(exercises);
  return (
    <Section header={<MethodInfoHeader title={t('exerciseTargetMusclesHeader')} method="volume.plannedSets" />}>
      {muscles.length === 0 ? (
        <ListRow title={t('workoutNoTargetMuscles')} systemImage={Symbol.muscleGroup} />
      ) : (
        <ScrollView axes="horizontal" showsIndicators={false} modifiers={bareRow}>
          <HStack spacing={Spacing.s}>
            {muscles.map(({ muscle, name, sets, exercises: count }) => (
              <VStack
                key={muscle}
                alignment="leading"
                spacing={Spacing.xxs}
                modifiers={[
                  padding({ all: Spacing.m }),
                  background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.m, roundedCornerStyle: 'continuous' })),
                  accessibilityElement('combine'),
                ]}>
                <Text modifiers={[Type.rowDetailStrong]}>{name}</Text>
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('targetSetsValue', { sets: plannedSetsText(sets) })}</Text>
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('exerciseCount', { count })}</Text>
              </VStack>
            ))}
          </HStack>
        </ScrollView>
      )}
    </Section>
  );
}
