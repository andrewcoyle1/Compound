import {
  Button, Circle, HStack, Image, List, ScrollView, Section, Stepper, Text, TextField, type TextFieldRef, Toolbar, VStack, ZStack, useNativeState,
} from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityLabel, buttonStyle, contentShape, disabled, environment, foregroundStyle, frame, labelsHidden, multilineTextAlignment,
  navigationBarTitleDisplayMode, navigationTitle, onSubmit, padding, shapes, submitLabel, textInputAutocapitalization,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactElement, type ReactNode, useRef } from 'react';
import type { ColorValue } from 'react-native';

import { CallToActionButton, ListRow, ListRowButton, type SymbolName, bareRow } from '@/design/components';
import { CheckRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { type MessageKey, t } from '@/l10n';
import type { Mesocycle } from '@/models/training';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { mesocycleColor, mesocycleSymbol } from './MesocycleHeader';
import { mesocycleColors, mesocycleIcons, mostCycles } from './mesocycleDesign';
import { isRest } from './schedule';

type Change = (fields: Partial<Mesocycle>) => void;

function Page({ title, button, close, children }: { title: string; button?: ReactElement; close?: ReactNode; children: ReactElement }) {
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      <FootButton button={button}>{children}</FootButton>
      {close ? <Toolbar.Content>{close}</Toolbar.Content> : null}
    </Toolbar>
  );
}

/** The first thing asked of a new one. Today's date is in the field, selected, so typing replaces it. */
export function NameFirst({ name, onChange, onContinue, close }: { name: string; onChange: (name: string) => void; onContinue: () => void; close: ReactNode }) {
  const text = useNativeState(name);
  const field = useRef<TextFieldRef>(null);
  return (
    <Page title={t('programCreateMesocycle')} close={close} button={<CallToActionButton label={t('programContinue')} isDisabled={!name.trim()} onPress={onContinue} />}>
      <List>
        <Section title={t('programMesocycleNameHeader')} footer={<Text>{t('programMesocycleNameFooter')}</Text>}>
          <TextField
            ref={field}
            text={text}
            autoFocus
            placeholder={t('programMesocycleNameHint')}
            onTextChange={onChange}
            onFocusChange={(isFocused) => isFocused && void field.current?.setSelection(0, name.length)}
            modifiers={[textInputAutocapitalization('words'), submitLabel('continue'), onSubmit(onContinue), accessibilityLabel(t('programMesocycleNameHeader'))]}
          />
        </Section>
      </List>
    </Page>
  );
}

/** A name to change. Left blank, it stays as it was. */
export function NameStep({ title, name, label, onChange }: { title: string; name: string; label: string; onChange: (name: string) => void }) {
  const text = useNativeState(name);
  return (
    <Page title={title}>
      <List>
        <Section title={t('programName')}>
          <TextField
            text={text}
            autoFocus
            placeholder={label}
            onTextChange={(typed) => typed.trim() && onChange(typed.trim())}
            modifiers={[textInputAutocapitalization('words'), submitLabel('done'), accessibilityLabel(label)]}
          />
        </Section>
      </List>
    </Page>
  );
}

const colorNames = {
  '#000000': 'programColourDefault', '#FF3B30': 'programColourRed', '#FF9500': 'programColourOrange', '#FFCC00': 'programColourYellow', '#34C759': 'programColourGreen',
  '#007AFF': 'programColourBlue', '#AF52DE': 'programColourPurple',
} as const satisfies Record<(typeof mesocycleColors)[number], MessageKey>;

const iconNames = {
  'flag.pattern.checkered': 'programIconFlag', 'arcade.stick': 'programIconJoystick', gamecontroller: 'programIconController', 'figure.walk': 'programIconWalking',
  'airplane.up.right': 'programIconAirplane', 'sailboat.fill': 'programIconSailboat', 'gauge.with.dots.needle.bottom.100percent': 'programIconGauge',
} as const satisfies Record<(typeof mesocycleIcons)[number], MessageKey>;

export function IconStep({ mesocycle, onChange, onContinue }: { mesocycle: Mesocycle; onChange: Change; onContinue: () => void }) {
  return (
    <Page title={t('programCreateMesocycle')} button={<CallToActionButton label={t('programContinue')} onPress={onContinue} />}>
      <List>
        <Section>
          <VStack modifiers={bareRow}>
            <Text modifiers={[Type.sectionTitle, multilineTextAlignment('center'), frame({ maxWidth: Infinity })]}>{t('programChooseIcon')}</Text>
          </VStack>
        </Section>
        <Swatches mesocycle={mesocycle} onChange={onChange} />
      </List>
    </Page>
  );
}

export const StyleStep = ({ mesocycle, onChange }: { mesocycle: Mesocycle; onChange: Change }) => (
  <Page title={t('programColourAndIcon')}>
    <List>
      <Swatches mesocycle={mesocycle} onChange={onChange} />
    </List>
  </Page>
);

/** The colors and the icons, each drawn as the mesocycle would be. */
function Swatches({ mesocycle: { icon, colour }, onChange }: { mesocycle: Mesocycle; onChange: Change }) {
  return (
    <>
      <Section>
        <HStack modifiers={bareRow}>
          {mesocycleColors.map((color) => (
            <Swatch key={color} symbol={icon as SymbolName} color={color} name={t(colorNames[color])} isSelected={color === colour.toUpperCase()} onPress={() => onChange({ colour: color })} />
          ))}
        </HStack>
      </Section>
      <Section>
        <HStack modifiers={bareRow}>
          {mesocycleIcons.map((symbol) => (
            <Swatch key={symbol} symbol={symbol} color={colour} name={t(iconNames[symbol])} isSelected={symbol === icon} onPress={() => onChange({ icon: symbol })} />
          ))}
        </HStack>
      </Section>
    </>
  );
}

/** A symbol in one color, to pick it. */
export function Swatch({ symbol, color, name, isSelected, onPress }: { symbol: SymbolName; color: string; name: string; isSelected: boolean; onPress: () => void }) {
  const { ink, fill } = mesocycleColor(color);
  const circle = (style: ColorValue, side: number) => <Circle modifiers={[foregroundStyle(style), frame({ width: side, height: side })]} />;
  return (
    <Button onPress={onPress} modifiers={[buttonStyle('plain'), accessibilityLabel(name), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
      <ZStack modifiers={[frame({ maxWidth: Infinity, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        {isSelected ? circle(Colors.accent, ControlSize.row) : null}
        {circle(Colors.canvas, ControlSize.row - Spacing.s)}
        {circle(fill, ControlSize.row - Spacing.s)}
        <Image systemName={symbol} modifiers={[Type.rowTitle, foregroundStyle(ink)]} />
      </ZStack>
    </Button>
  );
}

const deloadNames = {
  none: { title: 'editorNone', about: 'programDeloadNoneDescription' },
  start: { title: 'programDeloadFirst', about: 'programDeloadFirstDescription' },
  end: { title: 'programDeloadLast', about: 'programDeloadLastDescription' },
} as const satisfies Record<Mesocycle['deload'], { title: MessageKey; about: MessageKey }>;

type SettingsStepProps = { mesocycle: Mesocycle; onChange: Change; onOpen: (step: 'name' | 'style' | 'order' | 'deload') => void };

/** How a mesocycle runs. */
export function SettingsStep({ mesocycle, onChange, onOpen }: SettingsStepProps) {
  const { name, numMicrocycles, colour, workoutTemplates, deload, periodisation } = mesocycle;
  const stepper = (
    <Stepper
      label={t('programNumberOfCycles')}
      value={numMicrocycles}
      min={1}
      max={Math.max(mostCycles, numMicrocycles)}
      onValueChange={(count) => onChange({ numMicrocycles: count })}
      modifiers={[labelsHidden()]}
    />
  );
  return (
    <Page title={t('programMesocycleSettings')}>
      <List>
        <Section>
          <ListRowButton title={t('programName')} subtitle={name} systemImage={Symbol.mesocycle} onPress={() => onOpen('name')} />
          <ListRow title={t('programNumberOfCycles')} subtitle={t('programCycleCount', { count: numMicrocycles })} systemImage="arrow.trianglehead.2.clockwise" accessory={stepper} />
          <ListRowButton title={t('programColourAndIcon')} systemImage={mesocycleSymbol(mesocycle)} tint={mesocycleColor(colour).ink} onPress={() => onOpen('style')} />
          <ListRowButton title={t('programDayOrder')} subtitle={workoutTemplates.map((day) => day.name).join(', ')} systemImage={Symbol.calendar} onPress={() => onOpen('order')} />
          <ListRowButton title={t('programDeload')} subtitle={t(deloadNames[deload].title)} systemImage="cloud.fill" onPress={() => onOpen('deload')} />
          <ToggleRow
            title={t('programPeriodization')}
            subtitle={t('programPeriodizationSubtitle')}
            systemImage="water.waves"
            isOn={periodisation}
            onChange={(isOn) => onChange({ periodisation: isOn })}
          />
        </Section>
      </List>
    </Page>
  );
}

export function OrderStep({ mesocycle: { workoutTemplates }, onMove }: { mesocycle: Mesocycle; onMove: (from: number[], to: number) => void }) {
  return (
    <Page title={t('programDayOrder')}>
      <List modifiers={[environment('editMode', 'active')]}>
        <List.ForEach data={workoutTemplates} keyExtractor={({ workoutId }) => workoutId} onMove={onMove}>
          {({ item: day }) => (
            <ListRow title={day.name} subtitle={t(isRest(day) ? 'programRest' : 'programWorkout')} systemImage={isRest(day) ? Symbol.restDay : Symbol.workout} />
          )}
        </List.ForEach>
      </List>
    </Page>
  );
}

export function DeloadStep({ selected, onChange }: { selected: Mesocycle['deload']; onChange: (deload: Mesocycle['deload']) => void }) {
  return (
    <Page title={t('programDeload')}>
      <List>
        <Section header={<MethodInfoHeader title={t('programDeloadWeek')} method="training.deload" />} footer={<Text>{t('programDeloadFooter')}</Text>}>
          {(['none', 'start', 'end'] as const).map((type) => (
            <CheckRow key={type} title={t(deloadNames[type].title)} subtitle={t(deloadNames[type].about)} isSelected={type === selected} onPress={() => onChange(type)} />
          ))}
        </Section>
      </List>
    </Page>
  );
}

type DayBarProps = { mesocycle: Mesocycle; selected: string; onSelect: (dayId: string) => void; onAdd: () => void; onRemove: () => void; onRename: () => void };

/** A button a day, and what can be done with the one shown. */
export function DayBar({ mesocycle: { workoutTemplates: days }, selected, onSelect, onAdd, onRemove, onRename }: DayBarProps) {
  return (
    <VStack alignment="leading" spacing={Spacing.s} modifiers={[padding({ vertical: Spacing.s })]}>
      <ScrollView axes="horizontal" showsIndicators={false}>
        <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l })]}>
          {days.map(({ workoutId, name }) =>
            workoutId === selected ? (
              <Button key={workoutId} onPress={() => undefined} modifiers={[buttonStyle('borderedProminent'), accessibilityAddTraits(['isSelected'])]}>
                <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Colors.onAccent)]}>{name}</Text>
              </Button>
            ) : (
              <Button key={workoutId} label={name} onPress={() => onSelect(workoutId)} modifiers={[buttonStyle('bordered')]} />
            ),
          )}
          <Button label={t('programAddDay')} systemImage={Symbol.add} onPress={onAdd} modifiers={[buttonStyle('bordered')]} />
        </HStack>
      </ScrollView>
      <HStack spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l })]}>
        <Button label={t('programRemoveDay')} systemImage={Symbol.delete} role="destructive" onPress={onRemove} modifiers={[buttonStyle('bordered'), disabled(days.length < 2)]} />
        <Button label={t('programRenameDay')} systemImage={Symbol.edit} onPress={onRename} modifiers={[buttonStyle('bordered')]} />
      </HStack>
    </VStack>
  );
}
