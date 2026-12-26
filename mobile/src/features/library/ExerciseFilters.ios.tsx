import { Button, HStack, Image, Menu, Picker, ScrollView, Text, Toggle } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, accessibilityValue, background, buttonStyle, clipShape, foregroundStyle, frame, glassEffect,
  lineLimit, listRowBackground, listRowInsets, listRowSeparator, menuActionDismissBehavior, padding, pickerStyle, shapes, tag,
} from '@expo/ui/swift-ui/modifiers';

import type { SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { formatNumber, t } from '@/l10n';
import type { GymProfile } from '@/models/gym';
import type { EquipmentKind, ExerciseType, Laterality } from '@/models/training';

import { type Filters, isFiltering, noFilters } from './filters';
import { equipmentKindName, exerciseTypeName, lateralityName } from './names';

const types: ExerciseType[] = ['compoundUpper', 'compoundLower', 'isolationUpper', 'isolationLower', 'core'];
const lateralities: Laterality[] = ['bilateral', 'unilateral', 'assymetrical', 'unilateralBilateral'];
const resistance: EquipmentKind[] = [
  'freeWeight', 'loadableBar', 'fixedWeightBar', 'bands', 'bodyWeight', 'cableMachine', 'plateLoadedMachine', 'pinLoadedMachine', 'loadableAccessoryEquipment',
];
const support: EquipmentKind[] = ['supportEquipment', 'accessoryEquipment'];
const libraries: Filters['library'][] = ['all', 'mine', 'official'];
const libraryNames = { all: 'exercisesAllOption', mine: 'exercisesCustomHeader', official: 'exercisesOfficialHeader' } as const;

type FiltersProps = { filters: Filters; gyms: readonly GymProfile[]; onChange: (filters: Filters) => void };

/** The row of menus that narrow the exercise list. */
export function ExerciseFilters({ filters, gyms, onChange }: FiltersProps) {
  const gym = gyms.find(({ id }) => id === filters.gymId);
  const change = (changed: Partial<Filters>) => onChange({ ...filters, ...changed });
  return (
    <ScrollView
      axes="horizontal"
      showsIndicators={false}
      modifiers={[
        listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 }),
        listRowBackground(Colors.clear),
        listRowSeparator('hidden'),
      ]}>
      <HStack spacing={Spacing.s} modifiers={[padding({ vertical: Spacing.xs })]}>
        {isFiltering(filters) ? (
          <Button onPress={() => onChange(noFilters)} modifiers={[buttonStyle('plain'), accessibilityLabel(t('filterClear'))]}>
            <Image
              systemName={Symbol.close}
              modifiers={[frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), glassEffect({ glass: { variant: 'regular', interactive: true } })]}
            />
          </Button>
        ) : null}
        {gyms.length > 0 ? (
          <Choice
            title={gym?.name ?? t('filterGym')}
            name={t('filterGym')}
            systemImage={Symbol.gym}
            isActive={gym !== undefined}
            options={[{ value: '', label: t('filterAnyEquipment') }, ...gyms.map(({ id, name }) => ({ value: id, label: name }))]}
            selected={gym?.id ?? ''}
            onSelect={(id) => change({ gymId: id || undefined })}
          />
        ) : null}
        <Choices title={t('filterType')} systemImage={Symbol.exerciseType} options={types} name={exerciseTypeName} chosen={filters.types} onChange={(chosen) => change({ types: chosen })} />
        <Choices
          title={t('filterLaterality')}
          systemImage={Symbol.laterality}
          options={lateralities}
          name={lateralityName}
          chosen={filters.lateralities}
          onChange={(chosen) => change({ lateralities: chosen })}
        />
        <Choices
          title={t('filterResistance')}
          systemImage={Symbol.equipment}
          options={resistance}
          name={equipmentKindName}
          chosen={filters.resistance}
          onChange={(chosen) => change({ resistance: chosen })}
        />
        <Choices title={t('filterSupport')} systemImage={Symbol.support} options={support} name={equipmentKindName} chosen={filters.support} onChange={(chosen) => change({ support: chosen })} />
        <Rating title={t('filterRangeOfMotion')} systemImage={Symbol.rangeOfMotion} rating={filters.rangeOfMotion} onChange={(rangeOfMotion) => change({ rangeOfMotion })} />
        <Rating title={t('filterStability')} systemImage={Symbol.stability} rating={filters.stability} onChange={(stability) => change({ stability })} />
        <Choice
          title={filters.library === 'all' ? t('filterLibrary') : t(libraryNames[filters.library])}
          name={t('filterLibrary')}
          systemImage={Symbol.library}
          isActive={filters.library !== 'all'}
          options={libraries.map((library) => ({ value: library, label: t(libraryNames[library]) }))}
          selected={filters.library}
          onSelect={(library) => change({ library })}
        />
      </HStack>
    </ScrollView>
  );
}

type FilterChipProps = { title: string; systemImage: SymbolName; isActive: boolean; count?: number };

/** A menu's label: glass, filled with the accent while its filter is on. */
function FilterChip({ title, systemImage, isActive, count = 0 }: FilterChipProps) {
  return (
    <HStack
      spacing={Spacing.xs}
      modifiers={[
        Type.rowTitle,
        lineLimit(1),
        foregroundStyle(isActive ? Colors.onAccent : Ink.primary),
        padding({ horizontal: Spacing.m }),
        frame({ minHeight: ControlSize.row }),
        glassEffect({ glass: { variant: 'regular', interactive: true, ...(isActive ? { tint: Colors.accent } : {}) } }),
        accessibilityElement('combine'),
      ]}>
      <Image systemName={systemImage} modifiers={[Type.rowTitle]} />
      <Text>{title}</Text>
      {count > 0 ? (
        <Text modifiers={[Type.label, padding({ horizontal: Spacing.xs }), background(Tinted.onAccent, shapes.capsule()), clipShape('capsule')]}>{formatNumber(count)}</Text>
      ) : null}
    </HStack>
  );
}

type ChoicesProps<T extends string> = {
  title: string;
  systemImage: SymbolName;
  options: readonly T[];
  name: (option: T) => string;
  chosen: readonly T[];
  onChange: (chosen: T[]) => void;
};

/** Any number of options. The menu stays open, so several can be chosen at once. */
function Choices<T extends string>({ title, systemImage, options, name, chosen, onChange }: ChoicesProps<T>) {
  return (
    <Menu
      label={<FilterChip title={title} systemImage={systemImage} isActive={chosen.length > 0} count={chosen.length} />}
      modifiers={[menuActionDismissBehavior('disabled'), accessibilityValue(chosen.map(name).join(', '))]}>
      {options.map((option) => (
        <Toggle
          key={option}
          label={name(option)}
          isOn={chosen.includes(option)}
          onIsOnChange={(isOn) => onChange(options.filter((one) => (one === option ? isOn : chosen.includes(one))))}
        />
      ))}
    </Menu>
  );
}

type ChoiceProps<T extends string> = {
  /** What is chosen, or the filter's name. */
  title: string;
  name: string;
  systemImage: SymbolName;
  isActive: boolean;
  options: readonly { value: T; label: string }[];
  selected: T;
  onSelect: (value: T) => void;
};

/** One option of a few. */
function Choice<T extends string>({ title, name, systemImage, isActive, options, selected, onSelect }: ChoiceProps<T>) {
  return (
    <Menu label={<FilterChip title={title} systemImage={systemImage} isActive={isActive} />}>
      <Picker label={name} selection={selected} onSelectionChange={onSelect} modifiers={[pickerStyle('inline')]}>
        {options.map(({ value, label }) => (
          <Text key={value} modifiers={[tag(value)]}>
            {label}
          </Text>
        ))}
      </Picker>
    </Menu>
  );
}

/** The least a rating may be. One is every exercise, so it isn't offered. */
function Rating({ title, systemImage, rating, onChange }: { title: string; systemImage: SymbolName; rating?: number; onChange: (rating?: number) => void }) {
  return (
    <Choice
      title={rating ? t('filterRatingChip', { title, rating }) : title}
      name={title}
      systemImage={systemImage}
      isActive={rating !== undefined}
      options={[{ value: '0', label: t('filterAny') }, ...[2, 3, 4, 5].map((least) => ({ value: `${least}`, label: least === 5 ? '5' : `${least}+` }))]}
      selected={`${rating ?? 0}`}
      onSelect={(least) => onChange(Number(least) || undefined)}
    />
  );
}
