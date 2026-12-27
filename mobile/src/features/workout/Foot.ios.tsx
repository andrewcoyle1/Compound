import { Button, HStack, Image, ScrollView, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  Animation, accessibilityAddTraits, accessibilityLabel, animation, background, buttonStyle, contentShape, disabled, fixedSize, foregroundStyle, frame, lineLimit,
  monospacedDigit, multilineTextAlignment, padding, shapes,
} from '@expo/ui/swift-ui/modifiers';
import { useRef } from 'react';

import { REST_DONE_GRACE_MS, SLOT_TAP_LOCKOUT_MS, exactRirChoice, rirText } from '@maths';

import { CallToActionButton, Chip } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { correctionTarget, findSet, loadingOf, rirChoices, slotAt } from './model';
import { badge, figures, logTitle, setName } from './text';
import type { Work } from './useWorkout';

/** One button for whatever comes next, with +15s beside it and the last set to correct above it while resting. */
export function Foot({ work, onFinish }: { work: Work; onFinish: () => void }) {
  const { tracker, dispatch, log } = work;
  const slot = slotAt(tracker, Date.now());
  const isResting = slot?.type === 'skipRest';

  // A tap meant for what the button did a moment ago must not do what it does now.
  const key = slot ? `${slot.type} ${slot.type === 'log' ? slot.setId : ''}` : '';
  const changed = useRef({ key, at: 0, wait: 0 });
  if (changed.current.key !== key) {
    const ranOut = changed.current.key.startsWith('skipRest') && tracker.restStartedAt !== undefined;
    changed.current = { key, at: Date.now(), wait: ranOut ? REST_DONE_GRACE_MS : SLOT_TAP_LOCKOUT_MS };
  }

  const press = () => {
    if (!slot || Date.now() - changed.current.at < changed.current.wait) return;
    switch (slot.type) {
      case 'log':
        return log(slot.setId);
      case 'skipRest':
        return dispatch({ type: 'skipRest' });
      case 'next':
        return dispatch({ type: 'openExercise', exerciseId: slot.exerciseId });
      case 'finish':
        return onFinish();
      case 'resume':
        return dispatch({ type: 'togglePause' });
    }
  };
  const title = slotTitle(work, slot);

  return (
    <VStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l, bottom: Spacing.s }), animation(Animation.smooth(), isResting)]}>
      <DeletedBar work={work} />
      <CorrectionBar work={work} />
      {slot ? (
        <HStack spacing={Spacing.s}>
          <CallToActionButton onPress={press} label={title}>
            {isResting && tracker.restEndsAt !== undefined
              ? [
                  <Text key="title">{title}</Text>,
                  <Text
                    key="clock"
                    timerInterval={{ lower: new Date(tracker.restStartedAt ?? tracker.restEndsAt), upper: new Date(tracker.restEndsAt) }}
                    countsDown
                    modifiers={[monospacedDigit(), frame({ maxWidth: 48 })]}
                  />,
                ]
              : [
                  <Text key="title" modifiers={[lineLimit(2), multilineTextAlignment('center')]}>
                    {title}
                  </Text>,
                ]}
          </CallToActionButton>
          {isResting ? (
            <CallToActionButton isPrimary={false} label={t('trackerAddRestSpoken')} onPress={() => dispatch({ type: 'addRest' })}>
              <Text>{t('trackerAddRestShort')}</Text>
            </CallToActionButton>
          ) : null}
        </HStack>
      ) : null}
    </VStack>
  );
}

function slotTitle({ tracker, surroundings }: Work, slot: ReturnType<typeof slotAt>): string {
  switch (slot?.type) {
    case 'log': {
      const found = findSet(tracker.session, slot.setId);
      return found ? logTitle(found.set, found.exercise, loadingOf(found.exercise, surroundings).units) : '';
    }
    case 'skipRest':
      return t('trackerSkipRest');
    case 'next':
      return t('trackerNext', { name: tracker.session.exercises.find(({ id }) => id === slot.exerciseId)?.name ?? '' });
    case 'finish':
      return t('trackerFinishTitle');
    case 'resume':
      return t('trackerResume');
    default:
      return '';
  }
}

const bar = [
  padding({ horizontal: Spacing.m, vertical: Spacing.xs }),
  background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.xl, roundedCornerStyle: 'continuous' })),
];

function UndoButton({ onPress }: { onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('borderless')]}>
      <Text modifiers={[Type.labelStrong, frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>{t('trackerUndo')}</Text>
    </Button>
  );
}

/** Takes back a deleted set, until the next change. */
function DeletedBar({ work: { tracker, dispatch } }: { work: Work }) {
  if (tracker.undo?.kind !== 'delete') return null;
  return (
    <HStack spacing={Spacing.s} modifiers={bar}>
      <Image systemName={Symbol.delete} modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary)]} />
      <Text modifiers={[Type.labelStrong]}>{t('trackerSetDeleted')}</Text>
      <Spacer />
      <UndoButton onPress={() => dispatch({ type: 'undo' })} />
    </HStack>
  );
}

function CorrectionBar({ work: { tracker, surroundings, dispatch } }: { work: Work }) {
  const target = tracker.undo?.kind === 'delete' ? undefined : correctionTarget(tracker, Date.now());
  if (!target) return null;
  const { exercise, set } = target;
  const title = [exercise.name, setName(set, badge(set, exercise)), figures(set, exercise.trackingMode, loadingOf(exercise, surroundings).units)].filter(Boolean).join(' · ');
  const chosen = exactRirChoice(set.rpe ?? null);
  return (
    <VStack alignment="leading" spacing={Spacing.xxs} modifiers={bar}>
      <HStack spacing={Spacing.s}>
        <Image systemName={Symbol.success} modifiers={[Type.labelStrong, foregroundStyle(Colors.success)]} />
        <Text modifiers={[Type.labelStrong, monospacedDigit(), lineLimit(2), frame({ maxWidth: Infinity, alignment: 'leading' })]}>{title}</Text>
        {set.reps === undefined ? null : (
          <>
            <RepsButton systemImage={Symbol.decrease} label={t('trackerRemoveRep')} isDisabled={set.reps <= 1} onPress={() => dispatch({ type: 'correctReps', setId: set.id, delta: -1 })} />
            <RepsButton systemImage={Symbol.add} label={t('trackerAddRep')} onPress={() => dispatch({ type: 'correctReps', setId: set.id, delta: 1 })} />
          </>
        )}
        <UndoButton onPress={() => dispatch({ type: 'unlog', setId: set.id })} />
      </HStack>
      <HStack spacing={Spacing.m}>
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('trackerRirTitle')}</Text>
        <ScrollView axes="horizontal" showsIndicators={false} modifiers={[fixedSize({ horizontal: false, vertical: true })]}>
          <HStack spacing={Spacing.s}>
            {rirChoices.map((rir) => {
              const isSelected = chosen === rir;
              return (
                <Button
                  key={rir}
                  onPress={() => dispatch({ type: 'toggleRir', setId: set.id, rir })}
                  modifiers={[
                    buttonStyle('borderless'),
                    accessibilityLabel(t('trackerRirChip', { value: rirText(rir) })),
                    ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : []),
                  ]}>
                  <HStack modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
                    <Chip text={rirText(rir)} ink={isSelected ? Colors.onAccent : Colors.accent} fill={isSelected ? Colors.accent : Tinted.accent} />
                  </HStack>
                </Button>
              );
            })}
          </HStack>
        </ScrollView>
      </HStack>
    </VStack>
  );
}

function RepsButton({ systemImage, label, isDisabled = false, onPress }: { systemImage: 'plus' | 'minus'; label: string; isDisabled?: boolean; onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('borderless'), disabled(isDisabled), accessibilityLabel(label)]}>
      <Image
        systemName={systemImage}
        modifiers={[
          Type.labelStrong,
          frame({ width: ControlSize.row, height: ControlSize.row }),
          background(Colors.secondaryFill, shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' })),
          contentShape(shapes.rectangle()),
        ]}
      />
    </Button>
  );
}
