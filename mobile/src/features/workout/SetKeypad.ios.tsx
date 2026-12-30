import { Button, Grid, HStack, Image, ScrollView, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits,
  accessibilityHint,
  accessibilityLabel,
  background,
  buttonStyle,
  contentShape,
  dynamicTypeSize,
  font,
  foregroundStyle,
  frame,
  glassEffect,
  ignoreSafeArea,
  lineLimit,
  minimumScaleFactor,
  monospacedDigit,
  opacity,
  padding,
  shapes,
} from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { type PlateLoading as Loading, exactRirChoice, plateLoading, rirText, setRound } from '@maths';

import { IconLine, type SymbolName, QuietButton } from '@/design/components';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Type } from '@/design/tokens';

import { amountIn, weightSymbol } from '@/format';
import { formatNumber, t } from '@/l10n';
import type { WorkoutExercise, WorkoutSet } from '@/models/training';

import { fieldsOf } from './keypad';
import { findSet, loadingOf, rirChoices } from './model';
import { PlateLoading } from './PlateLoading';
import { type PlateSetup, nearestLoads, plateSetup, totalIn } from './plates';
import { rulesExercise, rulesSet } from './rules';
import { decimalKey, fieldName, loadingSum, stackText } from './text';
import { usePlatesShown } from './usePlatesShown';
import type { Work } from './useWorkout';

/** The system keypad's measurements (`SetKeyboardView.swift`). */
const Keys = { height: 48, spacing: 6, rowSpacing: 7 } as const;
/** Room at the end of a list for its last row to scroll clear of the keypad. */
export const keypadRoom = 360;
const sideColumn = ControlSize.row * 2 + Keys.spacing;
const oneLine = lineLimit(1);
const keyShape = shapes.roundedRectangle({ cornerRadius: Radius.m, roundedCornerStyle: 'continuous' });

/** The keypad docked at the foot of the workout. Every key changes the set as it is pressed; Next goes along its row, and ✓ logs it. */
export function SetKeypad({ work, onPlates }: { work: Work; /** Opens the plate calculator. */ onPlates?: (setup: PlateSetup) => void }) {
  const [showsPlates, togglePlates] = usePlatesShown();
  const { tracker, surroundings, dispatch, log } = work;
  const { keypad } = tracker;
  const found = keypad && findSet(tracker.session, keypad.setId);
  if (!found) return null;

  const { exercise, set } = found;
  const { units, step } = loadingOf(exercise, surroundings);
  const { field } = keypad;
  const isWeight = field === 'weight';
  const total = totalIn(set, units.weight);
  const takesPlates = isWeight && step.baseWeight !== null;
  const loading = takesPlates ? plateLoading(step, total ?? null) : null;
  const pin = isWeight ? stackText(step, total, units.weight) : undefined;
  const fields = fieldsOf(set, exercise.trackingMode);
  const next = fields[fields.indexOf(field) + 1];
  const digit = (key: string) => <Key text={key} label={key} isKey onPress={() => dispatch({ type: 'key', key })} />;
  const finish = () => (set.completedAt === undefined ? log(set.id) : dispatch({ type: 'closeKeypad' }));

  return (
    <VStack
      spacing={Keys.rowSpacing}
      modifiers={[
        padding({ horizontal: Spacing.s, top: Spacing.l, bottom: Spacing.s }),
        dynamicTypeSize('xLarge'),
        glassEffect({ glass: { variant: 'regular' }, shape: 'roundedRectangle', cornerRadius: Radius.xl }),
        padding({ horizontal: Spacing.xs }),
        ignoreSafeArea(),
      ]}>
      {/* A weight the bar can't carry brings the plates back up, with the nearest that it can. */}
      {takesPlates && (showsPlates || !loading) ? <Plates work={work} exercise={exercise} set={set} loading={loading} onPlates={onPlates} /> : null}
      {isWeight && step.bands.length > 0 ? (
        <Chips title={t('keypadBands')}>
          {step.bands.map((name) => (
            <KeyChip key={name} title={name} isSelected={set.bands?.includes(name)} onPress={() => dispatch({ type: 'band', name })} />
          ))}
        </Chips>
      ) : null}
      {pin ? <Text modifiers={[Type.rowDetail, monospacedDigit(), foregroundStyle(Ink.secondary), frame({ maxWidth: Infinity, minHeight: ControlSize.small })]}>{pin}</Text> : null}
      {field === 'reps' ? <RepsChips work={work} exercise={exercise} set={set} /> : null}
      <Grid horizontalSpacing={Keys.spacing} verticalSpacing={Keys.rowSpacing}>
        <Grid.Row>
          {digit('1')}
          {digit('2')}
          {digit('3')}
          <Key symbol={Symbol.hideKeyboard} label={t('keypadHide')} width={sideColumn} onPress={() => dispatch({ type: 'closeKeypad' })} />
        </Grid.Row>
        <Grid.Row>
          {digit('4')}
          {digit('5')}
          {digit('6')}
          {takesPlates ? (
            <Key symbol={Symbol.plateCalculator} label={t('keypadShowPlates')} isSelected={showsPlates} width={sideColumn} onPress={togglePlates} />
          ) : isWeight && units.isAssisted ? (
            <Key text="±" label={t('keypadChangeSign')} hint={t('keypadChangeSignHint')} width={sideColumn} onPress={() => dispatch({ type: 'sign' })} />
          ) : (
            <BlankKey width={sideColumn} />
          )}
        </Grid.Row>
        <Grid.Row>
          {digit('7')}
          {digit('8')}
          {digit('9')}
          {isWeight ? (
            <HStack spacing={Keys.spacing} modifiers={[frame({ width: sideColumn })]}>
              <Key symbol={Symbol.decrease} label={t('keypadDecrease')} onPress={() => dispatch({ type: 'step', direction: -1 })} />
              <Key symbol={Symbol.add} label={t('keypadIncrease')} onPress={() => dispatch({ type: 'step', direction: 1 })} />
            </HStack>
          ) : (
            <BlankKey width={sideColumn} />
          )}
        </Grid.Row>
        <Grid.Row>
          {isWeight || field === 'distance' ? (
            <Key text={decimalKey} label={t('keypadDecimal')} isKey isPlain onPress={() => dispatch({ type: 'key', key: '.' })} />
          ) : (
            <BlankKey />
          )}
          {digit('0')}
          <Key symbol={Symbol.deleteBackward} label={t('keypadDelete')} isKey isPlain onPress={() => dispatch({ type: 'backspace' })} />
          {next ? (
            <Key
              symbol={Symbol.nextField}
              label={t('keypadNext', { field: fieldName(next) })}
              isProminent
              width={sideColumn}
              onPress={() => dispatch({ type: 'nextField', setId: set.id })}
            />
          ) : (
            <Key symbol={Symbol.selected} label={t(set.completedAt === undefined ? 'keypadLogSet' : 'keypadDone')} isProminent width={sideColumn} onPress={finish} />
          )}
        </Grid.Row>
      </Grid>
    </VStack>
  );
}

type PlatesProps = { work: Work; exercise: WorkoutExercise; set: WorkoutSet; loading: Loading | null; onPlates?: (setup: PlateSetup) => void };

/** The plates for the weight being typed, which open the plate calculator, or the nearest weights the bar can carry. */
function Plates({ work: { surroundings, dispatch }, exercise, set, loading, onPlates }: PlatesProps) {
  const { step, unit } = loadingOf(exercise, surroundings);
  const setup = plateSetup(exercise, set, surroundings);
  if (loading) {
    const bar = <PlateLoading loading={loading} plates={step.plates} unit={unit} showsSum={false} />;
    return (
      <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[padding({ horizontal: Spacing.s })]}>
        {setup && onPlates ? (
          <Button onPress={() => onPlates(setup)} modifiers={[buttonStyle('plain'), accessibilityHint(t('keypadPlatesHint'))]}>
            <HStack modifiers={[oneLine, minimumScaleFactor(0.8), frame({ minHeight: Keys.height }), contentShape(shapes.rectangle())]}>{bar}</HStack>
          </Button>
        ) : (
          bar
        )}
        <Text modifiers={[Type.rowDetail, monospacedDigit(), foregroundStyle(Ink.secondary), oneLine, minimumScaleFactor(0.8)]}>{loadingSum(loading, unit)}</Text>
      </VStack>
    );
  }
  return (
    <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.s }), frame({ minHeight: Keys.height }), oneLine, minimumScaleFactor(0.8)]}>
      <IconLine title={t('keypadNotLoadable')} systemImage={Symbol.warning} modifiers={[Type.rowDetail, foregroundStyle(Colors.danger)]} />
      {nearestLoads(step, totalIn(set, unit)).map((value) => {
        // As the set shows it: a machine's own weight can be left out.
        const shown = value - (setup?.machineBase ?? 0);
        return (
          <QuietButton
            key={value}
            label={amountIn(shown, unit)}
            onPress={() => dispatch({ type: 'weight', value })}
            modifiers={[Type.rowDetail, monospacedDigit(), accessibilityLabel(t('keypadUseWeight', { weight: formatNumber(shown, 2), unit: weightSymbol(unit) }))]}
          />
        );
      })}
      <Spacer />
    </HStack>
  );
}

/** Reps worth a single tap, the last set's and the target's, and how many were left in reserve. */
function RepsChips({ work: { surroundings, dispatch }, exercise, set }: { work: Work; exercise: WorkoutExercise; set: WorkoutSet }) {
  const { setTargets, sets } = exercise;
  const number = setRound(rulesSet(set), rulesExercise(exercise));
  const target = set.isWarmup ? undefined : setTargets[Math.min(Math.max(number - 1, 0), setTargets.length - 1)];
  const lastReps = sets.findLast((one) => one.completedAt && !one.isWarmup && one.id !== set.id)?.reps;
  const choices = [
    lastReps === undefined ? undefined : { title: t('keypadLastSetChip', { reps: formatNumber(lastReps) }), reps: lastReps },
    target?.minReps === undefined ? undefined : { title: t('keypadMinChip', { reps: formatNumber(target.minReps) }), reps: target.minReps },
    target?.maxReps === undefined ? undefined : { title: t('keypadMaxChip', { reps: formatNumber(target.maxReps) }), reps: target.maxReps },
  ].filter((choice) => choice !== undefined);
  const chosen = exactRirChoice(set.rpe ?? null);
  return (
    <>
      {choices.length > 0 ? (
        <Chips>
          {choices.map(({ title, reps }) => (
            <KeyChip key={title} title={title} onPress={() => dispatch({ type: 'reps', reps })} />
          ))}
        </Chips>
      ) : null}
      {surroundings.settings.rirTracking || target?.rirTarget !== undefined ? (
        <Chips title={t('trackerRirShort')} spokenTitle={t('trackerRirTitle')}>
          {rirChoices.map((rir) => (
            <KeyChip
              key={rir}
              title={rirText(rir)}
              label={t('trackerRirChip', { value: rirText(rir) })}
              isSelected={chosen === rir}
              onPress={() => dispatch({ type: 'toggleRir', setId: set.id, rir })}
            />
          ))}
        </Chips>
      ) : null}
    </>
  );
}

const Chips = ({ title, spokenTitle = title, children }: { title?: string; spokenTitle?: string; children: ReactNode }) => (
  <ScrollView axes="horizontal" showsIndicators={false}>
    <HStack spacing={Keys.spacing}>
      {title ? (
        <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary), padding({ horizontal: Spacing.xs }), accessibilityLabel(spokenTitle ?? title)]}>{title}</Text>
      ) : null}
      {children}
    </HStack>
  </ScrollView>
);

/** A chip over the keys, drawn as one. */
const KeyChip = ({ title, label = title, isSelected = false, onPress }: { title: string; label?: string; isSelected?: boolean; onPress: () => void }) => (
  <Button onPress={picked(onPress)} modifiers={[buttonStyle('plain'), accessibilityLabel(label), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
    <Text
      modifiers={[
        isSelected ? Type.rowDetailStrong : Type.rowDetail,
        monospacedDigit(),
        foregroundStyle(isSelected ? Colors.onAccent : Ink.primary),
        padding({ horizontal: Spacing.m }),
        frame({ minHeight: ControlSize.row }),
        background(isSelected ? Colors.accent : Colors.surface, keyShape),
      ]}>
      {title}
    </Text>
  </Button>
);

type KeyProps = {
  text?: string;
  symbol?: SymbolName;
  label: string;
  hint?: string;
  width?: number;
  isKey?: boolean;
  isPlain?: boolean;
  isProminent?: boolean;
  isSelected?: boolean;
  onPress: () => void;
};

function Key({ text, symbol, label, hint, width, isKey = false, isPlain = false, isProminent = false, isSelected = false, onPress }: KeyProps) {
  const face = [
    isProminent ? Type.keyStrong : Type.key,
    foregroundStyle(isProminent ? Colors.onAccent : Ink.primary),
    frame({ maxWidth: Infinity, minHeight: Keys.height }),
    ...(isPlain ? [] : [background(isProminent ? Colors.accent : Colors.surface, keyShape)]),
    contentShape(shapes.rectangle()),
  ];
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(label),
        ...(hint ? [accessibilityHint(hint)] : []),
        ...(isKey ? [accessibilityAddTraits(['isKeyboardKey'])] : []),
        ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : []),
        ...(width ? [frame({ width })] : []),
      ]}>
      {symbol ? <Image systemName={symbol} modifiers={face} /> : <Text modifiers={face}>{text}</Text>}
    </Button>
  );
}

/** Holds an empty place in the grid. */
function BlankKey({ width }: { width?: number }) {
  return <Text modifiers={[font({ size: 1 }), opacity(0), ...(width ? [frame({ width })] : [frame({ maxWidth: Infinity })])]}> </Text>;
}
