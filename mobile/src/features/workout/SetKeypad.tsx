import { Button, Grid, HStack, Image, ScrollView, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits,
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
  monospacedDigit,
  opacity,
  padding,
  shapes,
} from '@expo/ui/swift-ui/modifiers';

import type { SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Type } from '@/design/tokens';

import { t } from '@/l10n';

import { type Action, type Keypad, type WorkoutSet, rirChoices, rirText } from './model';

/** The system keypad's measurements (`SetKeyboardView.swift`). */
const Keys = { height: 48, spacing: 6, rowSpacing: 7 } as const;
const sideColumn = ControlSize.row * 2 + Keys.spacing;
const keyShape = shapes.roundedRectangle({ cornerRadius: Radius.m, roundedCornerStyle: 'continuous' });

type SetKeypadProps = { keypad: Keypad; set: WorkoutSet; dispatch: (action: Action) => void; onLog: (setId: string) => void };

export function SetKeypad({ keypad, set, dispatch, onLog }: SetKeypadProps) {
  const isWeight = keypad.field === 'weight';
  const digit = (key: string) => <Key text={key} label={key} isKey onPress={() => dispatch({ type: 'key', key })} />;
  const finish = () => (set.completedAt === undefined ? onLog(set.id) : dispatch({ type: 'closeKeypad' }));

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
      {isWeight ? null : <RepsAccessories set={set} dispatch={dispatch} />}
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
          <BlankKey width={sideColumn} />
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
          {isWeight ? <Key text="." label={t('keypadDecimal')} isKey isPlain onPress={() => dispatch({ type: 'key', key: '.' })} /> : <BlankKey />}
          {digit('0')}
          <Key symbol={Symbol.deleteBackward} label={t('keypadDelete')} isKey isPlain onPress={() => dispatch({ type: 'backspace' })} />
          {isWeight ? (
            <Key symbol={Symbol.nextField} label={t('keypadNext', { field: t('keypadFieldReps') })} isProminent width={sideColumn} onPress={() => dispatch({ type: 'nextField' })} />
          ) : (
            <Key symbol={Symbol.selected} label={t(set.completedAt === undefined ? 'keypadLogSet' : 'keypadDone')} isProminent width={sideColumn} onPress={finish} />
          )}
        </Grid.Row>
      </Grid>
    </VStack>
  );
}

function RepsAccessories({ set, dispatch }: { set: WorkoutSet; dispatch: (action: Action) => void }) {
  return (
    <ScrollView axes="horizontal" showsIndicators={false}>
      <HStack spacing={Keys.spacing}>
        <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.secondary), padding({ horizontal: Spacing.xs }), accessibilityLabel(t('trackerRirTitle'))]}>
          {t('trackerRirShort')}
        </Text>
        {rirChoices.map((rir) => {
          const isSelected = set.rir === rir;
          return (
            <Button
              key={rir}
              onPress={() => dispatch({ type: 'toggleRir', setId: set.id, rir })}
              modifiers={[
                buttonStyle('plain'),
                accessibilityLabel(t('trackerRirChip', { value: rirText(rir) })),
                ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : []),
              ]}>
              <Text
                modifiers={[
                  isSelected ? Type.rowDetailStrong : Type.rowDetail,
                  monospacedDigit(),
                  foregroundStyle(isSelected ? Colors.onAccent : Ink.primary),
                  padding({ horizontal: Spacing.m }),
                  frame({ minHeight: ControlSize.row }),
                  background(isSelected ? Colors.accent : Colors.surface, keyShape),
                ]}>
                {rirText(rir)}
              </Text>
            </Button>
          );
        })}
      </HStack>
    </ScrollView>
  );
}

type KeyProps = {
  text?: string;
  symbol?: SymbolName;
  label: string;
  width?: number;
  isKey?: boolean;
  isPlain?: boolean;
  isProminent?: boolean;
  onPress: () => void;
};

function Key({ text, symbol, label, width, isKey = false, isPlain = false, isProminent = false, onPress }: KeyProps) {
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
        ...(isKey ? [accessibilityAddTraits(['isKeyboardKey'])] : []),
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
