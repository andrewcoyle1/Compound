import { HStack, Picker, Section, Spacer, Text } from '@expo/ui/swift-ui';
import { labelsHidden, pickerStyle, tag } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { NumberField } from '@/design/fields';
import { bareRow } from '@/design/components';
import { PickerRow, ToggleRow } from '@/design/rows';
import { amountText, enteredAmount } from '@/features/nutrition/logMeal';
import type { WeightUnit } from '@/format';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';

import { type MachineList, catalogueGym, isCustom, itemOf, machineLists, updatingItem, visibleItems } from './gym';
import { GymSheet, NameSection, UnitChoice } from './GymSheet';
import type { ChangeGym } from './useGyms';

const kindNames = { cableMachines: 'gymKindCable', pinLoadedMachines: 'gymKindPinLoaded', plateLoadedMachines: 'gymKindPlateLoaded' } as const satisfies Record<MachineList, string>;

type AddMachineSheetProps = { onClose: () => void; onAdd: (list: MachineList, machine: { name: string; worksAs?: string }) => void };

/** A machine's kind, its name, and the catalogue machine it stands in for, if any. */
export function AddMachineSheet({ onClose, onAdd }: AddMachineSheetProps) {
  const [list, setList] = useState<MachineList>('cableMachines');
  const [name, setName] = useState('');
  const [worksAs, setWorksAs] = useState('');
  return (
    <GymSheet title={t('gymAddMachine')} onClose={onClose} add={{ isDisabled: !name.trim(), onPress: () => onAdd(list, { name, worksAs: worksAs || undefined }) }}>
      <Section>
        <Picker
          label={t('gymAddMachine')}
          selection={list}
          onSelectionChange={(chosen: MachineList) => {
            setList(chosen);
            // The one picked is of another kind.
            setWorksAs('');
          }}
          modifiers={[pickerStyle('segmented'), labelsHidden(), ...bareRow]}>
          {machineLists.map((kind) => (
            <Text key={kind} modifiers={[tag(kind)]}>
              {t(kindNames[kind])}
            </Text>
          ))}
        </Picker>
      </Section>
      <NameSection name="" autoFocus onChange={setName} />
      <Section footer={<Text>{t('gymWorksAsFooter')}</Text>}>
        <PickerRow
          title={t('gymWorksAs')}
          selected={worksAs}
          options={[{ value: '', label: t('gymNone') }, ...visibleItems(catalogueGym(), list).map((machine) => ({ value: machine.id, label: machine.name }))]}
          onChange={setWorksAs}
        />
      </Section>
    </GymSheet>
  );
}

function WeightSection({ value, unit, onValueChange, onUnitChange }: { value: number; unit: WeightUnit; onValueChange: (value: number) => void; onUnitChange: (unit: WeightUnit) => void }) {
  return (
    <Section
      header={
        <HStack>
          <Text>{t('gymWeight')}</Text>
          <Spacer />
          <UnitChoice unit={unit} onChange={onUnitChange} />
        </HStack>
      }>
      <NumberField name={t('gymBaseWeight')} typed={value > 0 ? amountText(value) : ''} onTextChange={(typed) => onValueChange(enteredAmount(typed))} />
    </Section>
  );
}

type ItemSheetProps = { gym: GymProfile; id: string; change: ChangeGym; onClose: () => void };

/** What a plate-loaded machine weighs empty, where its plates go, and what a set counts. */
export function PlateLoadedSheet({ gym, id, change, onClose }: ItemSheetProps) {
  const list = 'plateLoadedMachines';
  const machine = itemOf(gym, list, id);
  const [openedAs] = useState(machine?.name ?? '');
  if (!machine) return null;
  const set = (fields: Partial<typeof machine>) => change((current) => updatingItem(current, list, id, (item) => ({ ...item, ...fields })));
  return (
    <GymSheet title={machine.name} onClose={onClose}>
      {/* Left blank, it keeps the name it had. */}
      {isCustom(list, id) ? <NameSection name={openedAs} onChange={(name) => set({ name: name.trim() || openedAs })} /> : null}
      <WeightSection value={machine.baseWeight} unit={machine.unit} onValueChange={(baseWeight) => set({ baseWeight })} onUnitChange={(unit) => set({ unit })} />
      <Section title={t('gymPlatesGoOn')}>
        <Picker label={t('gymPlatesGoOn')} selection={machine.sleeves} onSelectionChange={(sleeves: number) => set({ sleeves })} modifiers={[pickerStyle('segmented'), labelsHidden(), ...bareRow]}>
          <Text modifiers={[tag(1)]}>{t('gymOneSide')}</Text>
          <Text modifiers={[tag(2)]}>{t('gymTwoSides')}</Text>
        </Picker>
      </Section>
      <Section footer={<Text>{t('gymPlatesOnlyFooter')}</Text>}>
        <ToggleRow title={t('gymPlatesOnly')} isOn={machine.excludesBaseFromLoad} onChange={(excludesBaseFromLoad) => set({ excludesBaseFromLoad })} />
      </Section>
    </GymSheet>
  );
}

/** What an accessory that takes plates weighs empty. */
export function AccessorySheet({ gym, id, change, onClose }: ItemSheetProps) {
  const list = 'loadableAccessoryEquipment';
  const accessory = itemOf(gym, list, id);
  if (!accessory) return null;
  const set = (fields: Partial<typeof accessory>) => change((current) => updatingItem(current, list, id, (item) => ({ ...item, ...fields })));
  return (
    <GymSheet title={accessory.name} onClose={onClose}>
      <WeightSection value={accessory.baseWeight} unit={accessory.unit} onValueChange={(baseWeight) => set({ baseWeight })} onUnitChange={(unit) => set({ unit })} />
    </GymSheet>
  );
}
