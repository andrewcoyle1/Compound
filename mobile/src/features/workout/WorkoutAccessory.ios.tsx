import { Button, HStack, Host, Image, Spacer, Text, VStack } from '@expo/ui/swift-ui';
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
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';

import { t } from '@/l10n';

import { clockStart, progress } from './model';
import { useWorkout } from './useWorkout';

/** The workout under way, over the tab bar: a tap opens it again, and a rest can be skipped. */
export function WorkoutAccessory() {
  const { tracker, dispatch } = useWorkout();
  const placement = NativeTabs.BottomAccessory.usePlacement();
  if (!tracker) return null;

  const { session, restStartedAt, restEndsAt, pausedAt } = tracker;
  const isResting = restEndsAt !== undefined && restEndsAt > Date.now();
  const clock = [Type.metricSmall, monospacedDigit(), multilineTextAlignment('trailing'), foregroundStyle(isResting ? Ink.primary : Ink.secondary)];
  return (
    <Host style={{ flex: 1 }} modifiers={[tint(Colors.accent)]}>
      <HStack spacing={0} modifiers={[padding({ horizontal: Spacing.l }), frame({ maxWidth: Infinity, maxHeight: Infinity })]}>
        <Button
          onPress={() => router.push('/workout')}
          modifiers={[buttonStyle('plain'), accessibilityElement('ignore'), accessibilityLabel(t('trackerResumeNamed', { name: session.name })), accessibilityAddTraits(['isButton'])]}>
          <HStack spacing={Spacing.m} modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity }), contentShape(shapes.rectangle())]}>
            <Glyph name={Symbol.workout} size={20} />
            <VStack alignment="leading" spacing={0}>
              <Text modifiers={[Type.rowDetailStrong, lineLimit(1)]}>{session.name}</Text>
              {placement === 'inline' ? null : (
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{t('trackerStripProgress', progress(session.exercises))}</Text>
              )}
            </VStack>
            <Spacer />
            {isResting ? (
              <Text
                timerInterval={{ lower: new Date(restStartedAt ?? restEndsAt), upper: new Date(restEndsAt) }}
                countsDown
                modifiers={[...clock, frame({ maxWidth: 72, alignment: 'trailing' })]}
              />
            ) : pausedAt !== undefined ? (
              <Text modifiers={clock}>{t('trackerPaused')}</Text>
            ) : (
              <Text date={clockStart(tracker)} dateStyle="timer" modifiers={[...clock, frame({ maxWidth: 72, alignment: 'trailing' })]} />
            )}
          </HStack>
        </Button>
        {isResting ? (
          <Button onPress={() => dispatch({ type: 'skipRest' })} modifiers={[buttonStyle('plain'), accessibilityLabel(t('accessorySkipRest'))]}>
            <Image
              systemName={Symbol.skip}
              modifiers={[Type.rowDetailStrong, frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]}
            />
          </Button>
        ) : null}
      </HStack>
    </Host>
  );
}
