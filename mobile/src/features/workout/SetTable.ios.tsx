import { Button, HStack, Image, Menu, ProgressView, Spacer, SwipeActions, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits,
  accessibilityElement,
  accessibilityHint,
  accessibilityLabel,
  accessibilityValue,
  background,
  buttonStyle,
  contentShape,
  disabled,
  foregroundStyle,
  frame,
  id,
  listRowInsets,
  listRowSeparator,
  monospacedDigit,
  padding,
  progressViewStyle,
  shapes,
  strokeBorder,
} from '@expo/ui/swift-ui/modifiers';

import { Chip } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';

import { t } from '@/l10n';

import { type Action, type Exercise, type Field, type Keypad, type Rest, type WorkoutSet, fieldText, isReady, workingSetNumber } from './model';
import { duration, figures, placeholder, setName } from './text';

/** The table's columns (`SetTable.swift`). */
const Column = { set: ControlSize.row, last: 78, weight: 70, reps: 50, done: ControlSize.row, cellHeight: 35 } as const;
const circleSide = ControlSize.thumbnail - Spacing.xs;

/** A row of the table: no separator, and flush with the card's top, bottom and leading edges. */
const tableRow = [listRowSeparator('hidden'), listRowInsets({ top: 0, bottom: 0, leading: 0, trailing: Spacing.l })];

export function SetTableHeadings() {
  return (
    <HStack alignment="center" modifiers={[Type.caption2, foregroundStyle(Ink.secondary), ...tableRow]}>
      <Text modifiers={[frame({ width: Column.set })]}>{t('trackerColumnSet')}</Text>
      <Spacer />
      <HStack modifiers={[frame({ width: Column.last, height: ControlSize.row })]}>
        <Chip text={t('trackerColumnLast')} systemImage={Symbol.history} ink={Ink.secondary} fill={Tinted.secondary} />
      </HStack>
      <Spacer />
      <HStack spacing={Spacing.s}>
        <Text modifiers={[frame({ width: Column.weight })]}>{t('trackerColumnKg')}</Text>
        <Text modifiers={[frame({ width: Column.reps })]}>{t('trackerColumnReps')}</Text>
      </HStack>
      <Spacer />
      <Text modifiers={[frame({ width: Column.done })]}>{t('trackerColumnDone')}</Text>
    </HStack>
  );
}

type SetRowProps = {
  exercise: Exercise;
  set: WorkoutSet;
  keypad?: Keypad;
  dispatch: (action: Action) => void;
  onLog: (setId: string) => void;
};

export function SetRow({ exercise, set, keypad, dispatch, onLog }: SetRowProps) {
  const isDone = set.completedAt !== undefined;
  const name = setName(exercise, set);
  const lastText = set.last && figures(set.last)?.replace(' kg', '');
  const remove = () => dispatch({ type: 'deleteSet', setId: set.id });

  return (
    <SwipeActions modifiers={[id(set.id), ...tableRow]}>
      <HStack modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('contain'), accessibilityLabel(name)]}>
        <Menu
          label={<SetCircle exercise={exercise} set={set} isMuted={isDone} />}
          modifiers={[buttonStyle('plain'), accessibilityLabel(name), accessibilityHint(t('trackerSetOptions'))]}>
          <Button label={t('trackerDeleteSet')} systemImage={Symbol.delete} role="destructive" onPress={remove} />
        </Menu>
        <Spacer />
        <Button
          onPress={() => dispatch({ type: 'fillFromLast', setId: set.id })}
          modifiers={[buttonStyle('plain'), disabled(isDone || !set.last), accessibilityHint(t('trackerFillsSet'))]}>
          <VStack spacing={0} modifiers={[frame({ width: Column.last, height: ControlSize.row }), contentShape(shapes.rectangle()), foregroundStyle(Ink.secondary)]}>
            <Text modifiers={[Type.label, monospacedDigit()]}>{lastText ?? placeholder}</Text>
            {set.last?.rir === undefined ? null : <Text modifiers={[Type.caption2]}>{t('trackerRirValue', { value: set.last.rir })}</Text>}
          </VStack>
        </Button>
        <Spacer />
        <HStack spacing={Spacing.s}>
          {(['weight', 'reps'] as const).map((field) => (
            <SetField
              key={field}
              field={field}
              set={set}
              name={name}
              isMuted={isDone}
              keypad={keypad?.setId === set.id && keypad.field === field ? keypad : undefined}
              onPress={() => dispatch({ type: 'openKeypad', setId: set.id, field })}
            />
          ))}
        </HStack>
        <Spacer />
        <DoneButton set={set} name={name} onPress={() => (isDone ? dispatch({ type: 'unlog', setId: set.id }) : onLog(set.id))} />
      </HStack>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        <Button label={t('trackerDeleteSet')} systemImage={Symbol.delete} role="destructive" onPress={remove} />
      </SwipeActions.Actions>
    </SwipeActions>
  );
}

function SetCircle({ exercise, set, isMuted }: { exercise: Exercise; set: WorkoutSet; isMuted: boolean }) {
  return (
    <HStack modifiers={[frame({ width: Column.set, height: ControlSize.row }), contentShape(shapes.circle())]}>
      <Text
        modifiers={[
          set.isWarmup ? Type.labelStrong : Type.label,
          foregroundStyle(isMuted ? Ink.secondary : Ink.primary),
          frame({ width: circleSide, height: circleSide }),
          background(set.isWarmup ? Tinted.warmup : Tinted.secondary, shapes.circle()),
        ]}>
        {set.isWarmup ? t('trackerWarmupLetter') : `${workingSetNumber(exercise, set.id)}`}
      </Text>
    </HStack>
  );
}

type SetFieldProps = { field: Field; set: WorkoutSet; name: string; isMuted: boolean; keypad?: Keypad; onPress: () => void };

/** A number to type into: plain until it is the one the keypad edits, then ringed and tinted. */
function SetField({ field, set, name, isMuted, keypad, onPress }: SetFieldProps) {
  const text = keypad ? keypad.text : fieldText(set, field);
  const shape = shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' });
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(`${name}, ${t(field === 'weight' ? 'trackerFieldWeightKg' : 'metricReps')}`),
        accessibilityValue(text || t('trackerFieldEmpty')),
        ...(keypad ? [accessibilityAddTraits(['isSelected'])] : []),
      ]}>
      <Text
        modifiers={[
          Type.rowTitle,
          monospacedDigit(),
          foregroundStyle(isMuted || !text ? Ink.secondary : Ink.primary),
          frame({ width: field === 'weight' ? Column.weight : Column.reps, height: Column.cellHeight }),
          contentShape(shapes.rectangle()),
          ...(keypad
            ? [
                background(Tinted.accent, shape),
                strokeBorder({ color: Colors.accent, style: { lineWidth: 2 }, shape: 'roundedRectangle', cornerRadius: Radius.s }),
              ]
            : []),
        ]}>
        {text || placeholder}
      </Text>
    </Button>
  );
}

function DoneButton({ set, name, onPress }: { set: WorkoutSet; name: string; onPress: () => void }) {
  const isDone = set.completedAt !== undefined;
  const ready = isReady(set);
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        disabled(!isDone && !ready),
        accessibilityLabel(isDone ? t('trackerSetCompleted', { name }) : t('trackerCompleteSet', { name })),
      ]}>
      <Image
        systemName={isDone ? Symbol.success : ready ? Symbol.notDone : Symbol.notReady}
        modifiers={[
          Type.doneMark,
          foregroundStyle(isDone ? Colors.success : ready ? Ink.secondary : Ink.tertiary),
          frame({ width: Column.done, height: ControlSize.row }),
          contentShape(shapes.rectangle()),
        ]}
      />
    </Button>
  );
}

/** The rest under the set that started it: a filling line and its clock, then Ready. */
export function RestRow({ rest }: { rest: Rest }) {
  if (rest.isOver) {
    return (
      <HStack
        spacing={Spacing.xs}
        modifiers={[
          Type.labelStrong,
          padding({ horizontal: Spacing.l, vertical: Spacing.xs }),
          accessibilityElement('ignore'),
          accessibilityLabel(t('trackerRestOverSpoken')),
          ...tableRow,
        ]}>
        <Image systemName={Symbol.success} modifiers={[Type.labelStrong, foregroundStyle(Colors.success)]} />
        <Text>{t('trackerRestReady')}</Text>
        <Spacer />
      </HStack>
    );
  }
  const interval = { lower: new Date(rest.startedAt), upper: new Date(rest.endsAt) };
  return (
    <HStack
      spacing={Spacing.m}
      modifiers={[padding({ leading: Spacing.l, vertical: Spacing.xs }), accessibilityElement('combine'), ...tableRow]}>
      <ProgressView timerInterval={interval} countsDown={false} modifiers={[progressViewStyle('linear')]}>
        <Text>{''}</Text>
      </ProgressView>
      <HStack spacing={0} modifiers={[Type.labelStrong, monospacedDigit()]}>
        <Text>{`${t('trackerRestLabel')} `}</Text>
        <Text timerInterval={interval} countsDown />
        <Text>{`/${duration((rest.endsAt - rest.startedAt) / 1000)}`}</Text>
      </HStack>
    </HStack>
  );
}

export function AddSetRow({ onPress }: { onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(t('trackerAddSet')), ...tableRow]}>
      <HStack modifiers={[padding({ vertical: Spacing.xs, bottom: Spacing.s })]}>
        <HStack modifiers={[frame({ width: Column.set, height: ControlSize.row }), contentShape(shapes.circle())]}>
          <Image
            systemName={Symbol.add}
            modifiers={[Type.labelStrong, frame({ width: circleSide, height: circleSide }), background(Tinted.secondary, shapes.circle())]}
          />
        </HStack>
        <Spacer />
      </HStack>
    </Button>
  );
}
