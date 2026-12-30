import { Button, HStack, Image, Menu, Section, Spacer, SwipeActions, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityHint, accessibilityLabel, accessibilityValue, background, buttonStyle, contentShape, disabled,
  foregroundStyle, frame, id, lineLimit, listRowBackground, listRowInsets, listRowSeparator, minimumScaleFactor, monospacedDigit, multilineTextAlignment, padding, shapes,
  strokeBorder, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import type { ReactElement } from 'react';
import { AccessibilityInfo, Alert } from 'react-native';

import { type SetTypeChoice, type TrackingMode, exactRirChoice, lastSet, offersDrop, offersMiniSet, offersSetTypes, rirText, setTypeChoice, setTypeOptions } from '@maths';

import { confirmed } from '@/confirm';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { TimerBar } from '@/design/views';
import * as format from '@/format';
import { t } from '@/l10n';
import type { WorkoutExercise, WorkoutSet } from '@/models/training';

import { type EntryUnits, type Keypad, type SetField, fieldsOf } from './keypad';
import { chosenUnits } from './activeWorkout';
import { type Tracker, findSet, loadingOf, loggedRowsLostBy, problemWith } from './model';
import { rulesExercise, rulesSet } from './rules';
import { badge as badgeOf, deleteTitle, distanceSymbol, fieldText, figures, kindChip, setName, setTypeName, subSetsDeleted, targetPlaceholder } from './text';
import type { Work } from './useWorkout';

/** The table's columns (`SetTable.swift`). */
const Column = { set: ControlSize.row, last: 78, weight: 70, reps: 50, distance: 64, duration: 64, done: ControlSize.row, cellHeight: 40 } as const;
const circleSide = ControlSize.thumbnail - Spacing.xs;

/** A row of the table: no separator, and flush with the card's top, bottom and leading edges. */
const tableRow = [listRowSeparator('hidden'), listRowInsets({ top: 0, bottom: 0, leading: 0, trailing: Spacing.l })];

const heading = (field: SetField, units: EntryUnits) =>
  ({ weight: format.weightSymbol(units.weight), reps: t('trackerColumnReps'), distance: distanceSymbol(units.distance), duration: t('trackerColumnTime') })[field];

const plainFields: Record<TrackingMode, SetField[]> = { weightReps: ['weight', 'reps'], repsOnly: ['reps'], timeOnly: ['duration'], distanceTime: ['distance', 'duration'] };

type HeadingsProps = { work: Work; members: readonly WorkoutExercise[]; /** The members differ in units or columns, so each field names its own. */ isMixed: boolean };

export function SetTableHeadings({ work, members, isMixed }: HeadingsProps) {
  const [first] = members;
  if (!first) return null;
  const { units } = loadingOf(first, work.surroundings);
  return (
    <HStack alignment="center" modifiers={[Type.caption2, foregroundStyle(Ink.secondary), ...tableRow]}>
      <Text modifiers={[frame({ width: Column.set })]}>{t('trackerColumnSet')}</Text>
      <Spacer />
      <HStack modifiers={[frame({ width: Column.last, height: ControlSize.row })]}>
        <Text>{t('trackerColumnLast')}</Text>
      </HStack>
      <Spacer />
      <HStack spacing={Spacing.s}>
        {plainFields[first.trackingMode].map((field) =>
          !isMixed && (field === 'weight' || field === 'distance') ? (
            <UnitMenu key={field} work={work} members={members} field={field} units={units}>
              <HStack spacing={Spacing.xxs} modifiers={[frame({ width: Column[field], height: ControlSize.row }), contentShape(shapes.rectangle())]}>
                <Text>{heading(field, units)}</Text>
                <Image systemName={Symbol.choose} modifiers={[Type.caption2]} />
              </HStack>
            </UnitMenu>
          ) : (
            <Text key={field} modifiers={[frame({ width: Column[field] })]}>
              {isMixed ? '' : heading(field, units)}
            </Text>
          ),
        )}
      </HStack>
      <Spacer />
      <Text modifiers={[frame({ width: Column.done })]}>{t('trackerColumnDone')}</Text>
    </HStack>
  );
}

type UnitMenuProps = { work: Work; members: readonly WorkoutExercise[]; field: 'weight' | 'distance'; units: EntryUnits; children: ReactElement };

/** The unit an exercise is typed in, for good: the choice is kept for the exercise on this device. */
export function UnitMenu({ work, members, field, units, children }: UnitMenuProps) {
  const { surroundings, dispatch } = work;
  const choose = (change: Partial<ReturnType<typeof surroundings.unitsFor>>) =>
    members.forEach(({ templateId }) => chosenUnits.choose(surroundings.uid, templateId, { ...surroundings.unitsFor(templateId), ...change }));

  const chooseWeight = (unit: EntryUnits['weight']) => {
    if (unit === units.weight) return;
    const change = (converts: boolean) => () => {
      choose({ weightUnit: unit, isChosen: true });
      members.forEach(({ id: exerciseId }) => dispatch({ type: 'weightUnit', exerciseId, unit, converts }));
    };
    Alert.alert(t('trackerChangeWeightUnit'), t('trackerUnitChangeMessage'), [
      { text: t('trackerDisplayOnly'), onPress: change(false) },
      { text: t('trackerConvertValues'), onPress: change(true) },
      { text: t('trackerCancel'), style: 'cancel' },
    ]);
  };
  const names = { kilograms: t('unitKilograms'), pounds: t('unitPounds'), meters: t('unitMeters'), miles: t('unitMiles') };
  const isWeight = field === 'weight';
  const option = <U extends keyof typeof names>(unit: U, current: string, onPress: () => void) => (
    <Button key={unit} label={names[unit]} systemImage={unit === current ? Symbol.selected : undefined} onPress={onPress} />
  );
  return (
    <Menu
      label={children}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(isWeight ? t('trackerWeightUnitLabel', { unit: names[units.weight] }) : t('trackerDistanceUnitLabel', { unit: names[units.distance] })),
      ]}>
      {isWeight
        ? (['kilograms', 'pounds'] as const).map((unit) => option(unit, units.weight, () => chooseWeight(unit)))
        : (['meters', 'miles'] as const).map((unit) => option(unit, units.distance, () => choose({ distanceUnit: unit })))}
    </Menu>
  );
}

type SetRowProps = {
  work: Work;
  exercise: WorkoutExercise;
  set: WorkoutSet;
  last: WorkoutExercise | undefined;
  /** What a superset's row is called in place of its number: "B1·1". */
  label?: string;
  /** The set the button at the foot logs. */
  isNext: boolean;
  isMixed: boolean;
};

export function SetRow({ work, exercise, set, last, label, isNext, isMixed }: SetRowProps) {
  const { tracker, surroundings, dispatch, log } = work;
  const isDone = set.completedAt !== undefined;
  const badge = label ?? badgeOf(set, exercise);
  const name = setName(set, badge);
  const { units } = loadingOf(exercise, surroundings);
  const before = lastSet(rulesSet(set), rulesExercise(exercise), last ? rulesExercise(last) : null);
  const previous = before && last?.sets.find((one) => one.id === before.id);
  const lastRir = previous ? exactRirChoice(previous.rpe ?? null) : null;
  const lastText = previous && figures(previous, exercise.trackingMode, units);
  const keypad = tracker.keypad?.setId === set.id ? tracker.keypad : undefined;
  const chip = kindChip(set);
  const fields = fieldsOf(set, exercise.trackingMode);
  const toggleHold = (targetSeconds: number | undefined) => {
    const at = Date.now();
    if (tracker.hold?.setId === set.id) AccessibilityInfo.announceForAccessibility(format.duration(Math.round((at - tracker.hold.startedAt) / 1000)));
    dispatch({ type: 'toggleHold', setId: set.id, at, targetSeconds });
  };
  const remove = async () => {
    const also = subSetsDeleted(set, exercise);
    if (also && !(await confirmed(t('trackerDeleteSetTitle', { name }), also, deleteTitle(set)))) return;
    dispatch({ type: 'deleteSet', setId: set.id });
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  };

  return (
    <SwipeActions modifiers={[id(set.id), ...tableRow, ...(isNext ? [listRowBackground(Colors.current)] : [])]}>
      <HStack modifiers={[padding({ vertical: Spacing.xs }), accessibilityElement('contain'), accessibilityLabel(name)]}>
        <VStack spacing={0}>
          <SetMenu work={work} exercise={exercise} set={set} badge={badge} name={name} isNext={isNext} onDelete={() => void remove()} />
          {chip ? <Text modifiers={[Type.caption2, foregroundStyle(Ink.secondary), lineLimit(1), minimumScaleFactor(0.7), frame({ width: Column.set })]}>{chip}</Text> : null}
        </VStack>
        <Spacer />
        <Button
          onPress={() => previous && dispatch({ type: 'fillFromLast', setId: set.id, last: previous })}
          modifiers={[
            buttonStyle('plain'), disabled(isDone || !previous), accessibilityLabel(`${t('trackerColumnLast')}, ${lastText ?? format.placeholder}`),
            accessibilityHint(t('trackerFillsSet')),
          ]}>
          <VStack spacing={0} modifiers={[frame({ width: Column.last, height: ControlSize.row }), contentShape(shapes.rectangle()), foregroundStyle(Ink.secondary)]}>
            <Text modifiers={[Type.label, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.7)]}>{lastText ?? format.placeholder}</Text>
            {lastRir === null ? null : <Text modifiers={[Type.caption2]}>{t('trackerRirValue', { value: rirText(lastRir) })}</Text>}
          </VStack>
        </Button>
        <Spacer />
        <HStack spacing={Spacing.s}>
          {fields.map((field) => {
            const cell = (
              <Field
                key={field}
                field={field}
                set={set}
                units={units}
                name={name}
                isMuted={isDone}
                caption={isMixed ? heading(field, units) : undefined}
                keypad={keypad?.field === field ? keypad : undefined}
                onPress={() => dispatch({ type: 'openKeypad', setId: set.id, field })}
              />
            );
            if (field !== 'duration' || fields.includes('distance') || isDone) return cell;
            return (
              <Stopwatch
                key={field}
                name={name}
                hold={tracker.hold?.setId === set.id ? tracker.hold : undefined}
                // The plan's time for a stretch or hold, else last time's.
                onPress={() => toggleHold(set.parentSetId ? set.durationSec : previous?.durationSec)}>
                {cell}
              </Stopwatch>
            );
          })}
        </HStack>
        <Spacer />
        <DoneButton
          isDone={isDone}
          isReady={problemWith(tracker, set.id, surroundings) === undefined}
          name={name}
          onPress={() => (isDone ? dispatch({ type: 'unlog', setId: set.id }) : log(set.id))}
        />
      </HStack>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        <Button label={deleteTitle(set)} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
      </SwipeActions.Actions>
    </SwipeActions>
  );
}

type SetMenuProps = { work: Work; exercise: WorkoutExercise; set: WorkoutSet; badge: string; name: string; isNext: boolean; onDelete: () => void };

/** The set's number, which opens what can be done to it: its type, another drop or mini-set, and delete. */
function SetMenu({ work: { tracker, dispatch }, exercise, set, badge, name, isNext, onDelete }: SetMenuProps) {
  const own = rulesSet(set);
  const choose = async (choice: SetTypeChoice) => {
    const current = findSet(tracker.session, set.id);
    const lost = current ? loggedRowsLostBy(current.exercise, set.id, choice) : 0;
    if (lost > 0 && !(await confirmed(t('trackerChangeTypeTitle', { name, type: setTypeName(choice) }), t('trackerChangeTypeMessage', { count: lost }), t('trackerChange')))) return;
    dispatch({ type: 'setType', setId: set.id, choice });
  };
  return (
    <Menu
      label={<SetCircle badge={badge} isWarmup={set.isWarmup} isSubSet={set.parentSetId !== undefined} isMuted={set.completedAt !== undefined} isNext={isNext} />}
      modifiers={[buttonStyle('plain'), accessibilityLabel(name), accessibilityHint(t('trackerSetOptions'))]}>
      {offersSetTypes(own) ? (
        <Section title={t('trackerSetType')}>
          {setTypeOptions(own).map((choice) => (
            <Button
              key={choice}
              label={setTypeName(choice)}
              systemImage={choice === setTypeChoice(own) ? Symbol.selected : undefined}
              onPress={() => void choose(choice)}
            />
          ))}
        </Section>
      ) : null}
      {offersDrop(own) ? <Button label={t('trackerAddDrop')} systemImage={Symbol.add} onPress={() => dispatch({ type: 'addSubSet', setId: set.id, kind: 'drop' })} /> : null}
      {offersMiniSet(own) ? <Button label={t('trackerAddMiniSet')} systemImage={Symbol.add} onPress={() => dispatch({ type: 'addSubSet', setId: set.id, kind: 'mini' })} /> : null}
      <Section>
        <Button label={deleteTitle(set)} systemImage={Symbol.delete} role="destructive" onPress={onDelete} />
      </Section>
    </Menu>
  );
}

function SetCircle({ badge, isWarmup, isSubSet, isMuted, isNext }: { badge: string; isWarmup: boolean; isSubSet: boolean; isMuted: boolean; isNext: boolean }) {
  // The next set's is filled as the button at the foot is, which logs it.
  const isFilled = isNext && !isWarmup && !isSubSet;
  const face = [
    isWarmup || isFilled ? Type.labelStrong : Type.label,
    foregroundStyle(isFilled ? Colors.onAccent : isMuted ? Ink.secondary : Ink.primary),
    frame({ width: circleSide, height: circleSide }),
  ];
  return (
    <HStack modifiers={[frame({ width: Column.set, height: ControlSize.row }), contentShape(shapes.circle())]}>
      {isSubSet ? (
        // Unfilled and set in, so it reads as part of the set above.
        <Image systemName={Symbol.subSet} modifiers={[...face, padding({ leading: Spacing.s })]} />
      ) : (
        <Text
          modifiers={[
            ...face,
            lineLimit(1),
            minimumScaleFactor(0.7),
            background(isWarmup ? Tinted.warmup : isFilled ? Colors.accent : Tinted.secondary, shapes.circle()),
          ]}>
          {badge}
        </Text>
      )}
    </HStack>
  );
}

type FieldProps = { field: SetField; set: WorkoutSet; units: EntryUnits; name: string; caption?: string; isMuted: boolean; keypad?: Keypad; onPress: () => void };

const spokenField = (field: SetField, { weight, distance }: EntryUnits) =>
  ({
    weight: `${t('metricWeight')}, ${t(weight === 'pounds' ? 'unitPounds' : 'unitKilograms')}`,
    reps: t('metricReps'),
    distance: `${t('sessionDistance')}, ${t(distance === 'miles' ? 'unitMiles' : 'unitMeters')}`,
    duration: t('trackerColumnTime'),
  })[field];

/** A figure to type into: plain until it is the one the keypad edits, then ringed and tinted. */
function Field({ field, set, units, name, caption, isMuted, keypad, onPress }: FieldProps) {
  const text = fieldText(field, set, units, keypad?.text);
  // A set done with bands alone has no weight to show.
  const bands = field === 'weight' && !text ? set.bands?.join(', ') : undefined;
  const hint = bands ?? (field === 'reps' ? targetPlaceholder(set) : undefined) ?? format.placeholder;
  const shape = shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' });
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(`${name}, ${spokenField(field, units)}`),
        accessibilityValue(text || bands || t('trackerFieldEmpty')),
        ...(keypad ? [accessibilityAddTraits(['isSelected'])] : []),
      ]}>
      <VStack spacing={0}>
        <Text
          modifiers={[
            Type.metric,
            monospacedDigit(),
            lineLimit(1),
            minimumScaleFactor(0.6),
            foregroundStyle(isMuted || !text ? Ink.secondary : Ink.primary),
            frame({ width: Column[field], height: Column.cellHeight }),
            contentShape(shapes.rectangle()),
            ...(keypad
              ? [
                  background(Colors.surface, shape),
                  strokeBorder({ color: Colors.accent, style: { lineWidth: 2 }, shape: 'roundedRectangle', cornerRadius: Radius.s }),
                ]
              : []),
          ]}>
          {text || hint}
        </Text>
        {caption ? <Text modifiers={[Type.caption2, foregroundStyle(Ink.secondary)]}>{caption}</Text> : null}
      </VStack>
    </Button>
  );
}

/** Longer than anyone holds one: a clock counting up needs an end. */
const longestHold = 24 * 60 * 60 * 1000;

type StopwatchProps = { name: string; hold: Tracker['hold']; onPress: () => void; children: ReactElement };

/** A timed set's stopwatch, beside its time (`SetStopwatch.swift`). While it runs its clock takes the time's place, over a line that fills toward the target. */
function Stopwatch({ name, hold, onPress, children }: StopwatchProps) {
  const shape = shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' });
  if (!hold) {
    return (
      <HStack spacing={Spacing.xs}>
        <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(`${t('trackerStartTimer')}, ${name}`)]}>
          <Image
            systemName={Symbol.start}
            modifiers={[Type.rowDetail, foregroundStyle(Colors.accent), frame({ width: ControlSize.row, height: ControlSize.row }), background(Tinted.secondary, shape), contentShape(shape)]}
          />
        </Button>
        {children}
      </HStack>
    );
  }
  const { startedAt, targetSeconds } = hold;
  const lower = new Date(startedAt);
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(`${t('trackerStopTimer')}, ${name}`), accessibilityHint(t('trackerStopTimerHint'))]}>
      <VStack
        spacing={Spacing.xxs}
        modifiers={[
          foregroundStyle(Colors.onAccent), tint(Colors.onAccent), padding({ horizontal: Spacing.xs }), frame({ width: ControlSize.row + Spacing.xs + Column.duration, height: ControlSize.row }),
          background(Colors.accent, shape), contentShape(shape),
        ]}>
        <Text timerInterval={{ lower, upper: new Date(startedAt + longestHold) }} countsDown={false} modifiers={[Type.rowTitle, monospacedDigit(), lineLimit(1), minimumScaleFactor(0.7), multilineTextAlignment('center')]} />
        {targetSeconds ? (
          <TimerBar from={lower} to={new Date(startedAt + targetSeconds * 1000)} />
        ) : null}
      </VStack>
    </Button>
  );
}

/** The circle that logs a set. Dashed until the set can be logged; a tap then says what is missing. */
function DoneButton({ isDone, isReady, name, onPress }: { isDone: boolean; isReady: boolean; name: string; onPress: () => void }) {
  return (
    <Button
      onPress={onPress}
      modifiers={[buttonStyle('plain'), accessibilityLabel(isDone ? t('trackerSetCompleted', { name }) : t('trackerCompleteSet', { name }))]}>
      <Image
        systemName={isDone ? Symbol.success : isReady ? Symbol.notDone : Symbol.notReady}
        modifiers={[
          Type.doneMark,
          foregroundStyle(isDone ? Colors.success : isReady ? Ink.secondary : Ink.tertiary),
          frame({ width: Column.done, height: ControlSize.row }),
          contentShape(shapes.rectangle()),
        ]}
      />
    </Button>
  );
}

/** The rest under the set that started it: a filling line and its clock, then Ready until the next set. */
export function RestRow({ tracker: { restStartedAt, restEndsAt } }: { tracker: Tracker }) {
  if (restStartedAt === undefined || restEndsAt === undefined) {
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
  const interval = { lower: new Date(restStartedAt), upper: new Date(restEndsAt) };
  return (
    <HStack
      spacing={Spacing.m}
      modifiers={[padding({ leading: Spacing.l, vertical: Spacing.xs }), accessibilityElement('combine'), ...tableRow]}>
      <TimerBar from={interval.lower} to={interval.upper} />
      <HStack spacing={0} modifiers={[Type.labelStrong, monospacedDigit()]}>
        <Text>{`${t('trackerRestLabel')} `}</Text>
        <Text timerInterval={interval} countsDown />
        <Text>{`/${format.duration((restEndsAt - restStartedAt) / 1000)}`}</Text>
      </HStack>
    </HStack>
  );
}

export function AddSetRow({ label, onPress }: { label: string; onPress: () => void }) {
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(label), ...tableRow]}>
      <HStack modifiers={[padding({ vertical: Spacing.xs, bottom: Spacing.s })]}>
        <HStack modifiers={[frame({ width: Column.set, height: ControlSize.row }), contentShape(shapes.circle())]}>
          <Image
            systemName={Symbol.add}
            modifiers={[Type.labelStrong, frame({ width: circleSide, height: circleSide }), background(Tinted.secondary, shapes.circle())]}
          />
        </HStack>
        <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary)]}>{label}</Text>
        <Spacer />
      </HStack>
    </Button>
  );
}
