import { Button, HStack, Host, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement,
  accessibilityLabel,
  accessibilityAddTraits,
  buttonStyle,
  contentShape,
  foregroundStyle,
  frame,
  lineLimit,
  monospacedDigit,
  multilineTextAlignment,
  padding,
  shapes,
  tint,
} from '@expo/ui/swift-ui/modifiers';
import { NativeTabs } from 'expo-router/native-tabs';
import { router } from 'expo-router';

import { Glyph } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';

import { t } from '@/l10n';

import { progress } from './model';
import { useWorkout } from './WorkoutProvider';

/** The workout under way, over the tab bar: a tap opens it again. */
export function WorkoutAccessory() {
  const { workout } = useWorkout();
  const placement = NativeTabs.BottomAccessory.usePlacement();
  if (!workout) return null;

  const totals = workout.exercises.map(progress).reduce((sum, { done, total }) => ({ done: sum.done + done, total: sum.total + total }), { done: 0, total: 0 });
  const rest = workout.rest && !workout.rest.isOver ? workout.rest : undefined;
  return (
    <Host style={{ flex: 1 }} modifiers={[tint(Colors.accent)]}>
      <Button
        onPress={() => router.push('/workout')}
        modifiers={[buttonStyle('plain'), accessibilityElement('ignore'), accessibilityLabel(t('trackerResumeNamed', { name: workout.name })), accessibilityAddTraits(['isButton'])]}>
        <HStack spacing={Spacing.m} modifiers={[padding({ horizontal: Spacing.l }), frame({ maxWidth: Infinity, maxHeight: Infinity }), contentShape(shapes.rectangle())]}>
          <Glyph name={Symbol.workout} size={20} />
          <VStack alignment="leading" spacing={0}>
            <Text modifiers={[Type.rowDetailStrong, lineLimit(1)]}>{workout.name}</Text>
            {placement === 'inline' ? null : (
              <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{t('trackerStripProgress', totals)}</Text>
            )}
          </VStack>
          <Spacer />
          <Text
            {...(rest ? { timerInterval: { lower: new Date(rest.startedAt), upper: new Date(rest.endsAt) }, countsDown: true } : { date: new Date(workout.startedAt), dateStyle: 'timer' as const })}
            modifiers={[Type.metricSmall, monospacedDigit(), multilineTextAlignment('trailing'), foregroundStyle(rest ? Ink.primary : Ink.secondary), frame({ maxWidth: 72, alignment: 'trailing' })]}
          />
        </HStack>
      </Button>
    </Host>
  );
}
