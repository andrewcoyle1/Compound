import { BottomSheet, Button, Circle, ContentUnavailableView, HStack, List, Section, Spacer, SwipeActions, Text, Toggle, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityHidden, foregroundStyle, frame, labelStyle, labelsHidden, navigationBarTitleDisplayMode, navigationTitle, scrollDismissesKeyboard, scrollIndicators,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { newId } from '@/data/newId';
import { bareRow } from '@/design/components';
import { NumberField } from '@/design/fields';
import { Symbol } from '@/design/symbols';
import { IconSize, Ink, Spacing, Type } from '@/design/tokens';
import { enteredFigure } from '@/features/nutrition/logMeal';
import { mesocycleColor } from '@/features/programs/MesocycleHeader';
import { Swatch } from '@/features/programs/MesocycleSteps';
import { type WeightUnit, weightSymbol } from '@/format';
import { formatNumber, t } from '@/l10n';
import type { GymProfile } from '@/models/gym';

import {
  type WeightEntry, type WeightList, addWeightProblem, collarShown, collarStored, inOrder, itemOf, openingUnit, plateCount, updatingItem, weightsOf, withWeights,
} from './gym';
import { GymSheet, NameSection, Problem, UnitChoice } from './GymSheet';
import { addNames, addWeightProblems, colorNames, weightText } from './gymText';
import type { ChangeGym } from './useGyms';

type WeightsScreenProps = { gym: GymProfile; list: WeightList; id: string; change: ChangeGym };

/** The weights there are of one piece of equipment, a unit at a time. */
export function WeightsScreen({ gym, list, id, change }: WeightsScreenProps) {
  const [unit, setUnit] = useState(() => openingUnit(gym, list, id));
  const [isAdding, setIsAdding] = useState(false);
  const weights = weightsOf(gym, list, id);
  const shown = inOrder(weights, unit);
  const isPlates = list === 'freeWeights' && itemOf(gym, list, id)?.isPlates === true;
  const setWeights = (edit: (weights: WeightEntry[]) => WeightEntry[]) => change((current) => withWeights(current, list, id, edit(weightsOf(current, list, id))));
  const set = (entryId: string, fields: Partial<WeightEntry>) => setWeights((all) => all.map((entry) => (entry.id === entryId ? { ...entry, ...fields } : entry)));
  const add = <Button label={t(addNames[list])} systemImage={Symbol.add} onPress={() => setIsAdding(true)} modifiers={[labelStyle('iconOnly')]} />;
  return (
    <BottomSheet
      isPresented={isAdding}
      onIsPresentedChange={setIsAdding}
      anchor={
        <Toolbar modifiers={[navigationTitle(itemOf(gym, list, id)?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
          <List modifiers={[scrollIndicators('hidden'), scrollDismissesKeyboard('interactively')]}>
            <Section
              header={
                <HStack>
                  <Text>{t('gymWeights')}</Text>
                  <Spacer />
                  <UnitChoice unit={unit} onChange={setUnit} />
                </HStack>
              }>
              {shown.length === 0 ? <NoWeights unit={unit} /> : null}
              {shown.map((entry) => (
                <SwipeActions key={entry.id}>
                  <WeightRow entry={entry} list={list} isPlates={isPlates} onChange={(fields) => set(entry.id, fields)} />
                  <SwipeActions.Actions edge="trailing">
                    <Button label={t('gymDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => setWeights((all) => all.filter((one) => one.id !== entry.id))} />
                  </SwipeActions.Actions>
                </SwipeActions>
              ))}
            </Section>
            {list === 'loadableBars' ? <Collars key={unit} weight={itemOf(gym, list, id)?.collarWeight ?? 0} unit={unit} onChange={(collarWeight) => change((current) => updatingItem(current, list, id, (bar) => ({ ...bar, collarWeight })))} /> : null}
          </List>
          <Toolbar.Content>
            <ToolbarItem placement="topBarTrailing">{add}</ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      }>
      <AddWeightSheet
        gym={gym}
        list={list}
        id={id}
        unit={unit}
        onClose={() => setIsAdding(false)}
        onAdd={(entry) => {
          setWeights((all) => [...all, { ...entry, id: newId(), isActive: true }]);
          void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
          setIsAdding(false);
        }}
      />
    </BottomSheet>
  );
}

export const NoWeights = ({ unit }: { unit: WeightUnit }) => (
  <ContentUnavailableView
    title={t('gymNoUnitWeights', { unit: t(unit === 'pounds' ? 'unitPounds' : 'unitKilograms').toLowerCase() })}
    systemImage={Symbol.equipment}
    description={t('gymNoUnitWeightsMessage')}
  />
);

function WeightRow({ entry, list, isPlates, onChange }: { entry: WeightEntry; list: WeightList; isPlates: boolean; onChange: (fields: Partial<WeightEntry>) => void }) {
  const figure = weightText(entry.value, entry.unit);
  const isBand = list === 'bands';
  const title = isBand && entry.name ? entry.name : figure;
  return (
    <VStack spacing={Spacing.s}>
      <HStack spacing={Spacing.m}>
        {entry.color ? <Circle modifiers={[foregroundStyle(mesocycleColor(entry.color).ink), frame({ width: IconSize.medium, height: IconSize.medium }), accessibilityHidden(true)]} /> : null}
        <VStack alignment="leading" spacing={Spacing.xxs}>
          <Text modifiers={[Type.rowTitle]}>{title}</Text>
          {isBand ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('gymUpTo', { weight: figure })}</Text> : null}
        </VStack>
        <Spacer />
        <Toggle label={`${title}, ${t('gymAvailable')}`} isOn={entry.isActive} onIsOnChange={(isActive) => onChange({ isActive })} modifiers={[labelsHidden()]} />
      </HStack>
      {/* Plates run out: with two 20s the calculator must reach for the 15s. */}
      {isPlates && entry.isActive ? (
        <NumberField
          name={t('gymHowMany')}
          placeholder={t('gymNoLimit')}
          typed={entry.count === undefined ? '' : String(entry.count)}
          onTextChange={(typed) => onChange({ count: plateCount(enteredFigure(typed)) })}
        />
      ) : null}
    </VStack>
  );
}

function Collars({ weight, unit, onChange }: { weight: number; unit: WeightUnit; onChange: (weight: number) => void }) {
  const shown = collarShown(weight, unit);
  return (
    <Section title={t('gymCollars')} footer={<Text>{t('gymCollarsFooter')}</Text>}>
      <NumberField
        name={t('gymEachCollar')}
        typed={shown === undefined ? '' : formatNumber(shown, 3)}
        unit={weightSymbol(unit)}
        onTextChange={(typed) => onChange(collarStored(enteredFigure(typed), unit))}
      />
    </Section>
  );
}

type AddWeightSheetProps = Omit<WeightsScreenProps, 'change'> & { unit: WeightUnit; onClose: () => void; onAdd: (entry: Omit<WeightEntry, 'id' | 'isActive'>) => void };

function AddWeightSheet({ gym, list, id, unit, onClose, onAdd }: AddWeightSheetProps) {
  const [typed, setTyped] = useState('');
  const [count, setCount] = useState<number>();
  const [name, setName] = useState('');
  const [color, setColor] = useState('#000000');
  const free = list === 'freeWeights' ? itemOf(gym, list, id) : undefined;
  const hasColor = list === 'bands' || free?.needsColour === true;
  const draft = { value: enteredFigure(typed) ?? 0, unit, count, name: list === 'bands' ? name.trim() : undefined, color: hasColor ? color : undefined };
  const problem = addWeightProblem(list, weightsOf(gym, list, id), draft);
  const isStarted = typed !== '';
  return (
    <GymSheet title={t(addNames[list])} onClose={onClose} add={{ isDisabled: problem !== undefined || !isStarted, onPress: () => onAdd(draft) }}>
      {list === 'bands' ? <NameSection title={t('gymLabel')} name="" autoFocus onChange={setName} /> : null}
      <Section footer={free?.isPlates ? <Text>{t('gymPairsFooter')}</Text> : undefined}>
        <NumberField name={t('gymWeight')} unit={weightSymbol(unit)} autoFocus={list !== 'bands'} onTextChange={setTyped} />
        {free?.isPlates ? <NumberField name={t('gymHowMany')} placeholder={t('gymNoLimit')} onTextChange={(text) => setCount(plateCount(enteredFigure(text)))} /> : null}
        {/* Nothing is wrong before anything is typed. */}
        {problem && isStarted ? <Problem>{t(addWeightProblems[problem])}</Problem> : null}
      </Section>
      {hasColor ? (
        <Section title={t(list === 'bands' ? 'gymBandColour' : 'gymPlateColour')}>
          <HStack modifiers={bareRow}>
            {(Object.keys(colorNames) as (keyof typeof colorNames)[]).map((one) => (
              <Swatch key={one} symbol={Symbol.equipment} color={one} name={t(colorNames[one])} isSelected={one === color} onPress={() => setColor(one)} />
            ))}
          </HStack>
        </Section>
      ) : null}
    </GymSheet>
  );
}
