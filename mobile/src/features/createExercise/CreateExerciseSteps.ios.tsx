import { Button, ContentUnavailableView, Grid, HStack, Image, List, Section, Spacer, Stepper, Text, TextField, Toolbar, VStack, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityLabel, accessibilityValue, background, buttonStyle, contentShape, foregroundStyle, frame, keyboardType, labelsHidden,
  lineLimit, listRowInsets, multilineTextAlignment, navigationBarTitleDisplayMode, navigationTitle, padding, searchable, shapes, strokeBorder, textInputAutocapitalization,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useDeferredValue, useMemo, useState } from 'react';
import { useWindowDimensions } from 'react-native';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { Chip, IconLine, ListRow, ListRowButton, RowValue, bareRow } from '@/design/components';
import { RequiredHeader } from '@/design/fields';
import { CheckRow, PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Radius, Spacing, Type } from '@/design/tokens';
import { equipmentName, equipmentTypes } from '@/features/library/equipment';
import { About, Rating } from '@/features/library/ExerciseDetailScreen';
import { muscleName } from '@/features/library/exercises';
import { equipmentKindName, exerciseTypeName, lateralityName, metricName } from '@/features/library/names';
import * as format from '@/format';
import { t } from '@/l10n';
import {
  type EquipmentKind, type EquipmentRef, type Laterality, type Muscle, type MuscleTargetType, type TrackableMetric, exerciseType, laterality as lateralities, trackableExerciseMetric,
} from '@/models/training';
import { search } from '@/search';

import {
  type EquipmentPart, type ExerciseForm, addingVariation, contributionOf, contributionText, createdExercise, deletingVariation, isSupport, lowerMuscles, mostAlternateNames, sameEquipment,
  tapped, targetCount, tracksLoadOnBodyweight, upperMuscles,
} from './exerciseForm';

type StepProps = { form: ExerciseForm; onChange: (update: (form: ExerciseForm) => ExerciseForm) => void };

type OptionPickerProps<T extends string> = { title: string; options: readonly T[]; selected?: T; name: (option: T) => string; about?: (option: T) => string; onChange: (option?: T) => void };

/** A menu of every option and what it means, with None for one left out. */
const OptionPicker = <T extends string>({ title, options, selected, name, about, onChange }: OptionPickerProps<T>) => (
  <PickerRow<string>
    title={title}
    selected={selected ?? ''}
    options={[{ value: '', label: t('none') }, ...options.map((option) => ({ value: option, label: name(option), about: about?.(option) }))]}
    onChange={(value) => onChange(options.find((option) => option === value))}
  />
);

const metricAbout = (metric: TrackableMetric) => t(`metric${metric[0]!.toUpperCase()}${metric.slice(1)}Description` as `metric${Capitalize<TrackableMetric>}Description`);
const lateralityAbout = (laterality: Laterality) => t(`laterality${laterality[0]!.toUpperCase()}${laterality.slice(1)}Description` as `laterality${Capitalize<Laterality>}Description`);

export function NameStep({ form, onChange }: StepProps) {
  const { metricA, metricB, type, laterality } = form;
  const name = useNativeState(form.name);
  const change = (fields: Partial<ExerciseForm>) => onChange((current) => ({ ...current, ...fields }));
  /** What the other metric is can't be picked twice. */
  const metrics = (other?: TrackableMetric) => trackableExerciseMetric.values.filter((metric) => metric !== other);
  return (
    <>
      <Section header={<RequiredHeader title={t('exerciseNameRow')} />}>
        <TextField text={name} placeholder={t('createExerciseAddName')} onTextChange={(typed) => change({ name: typed })} modifiers={[textInputAutocapitalization('words'), accessibilityLabel(t('exerciseNameRow'))]} />
      </Section>
      <Section header={<RequiredHeader title={t('createExerciseMetricHeader')} />}>
        <OptionPicker title={t('createExerciseMetricA')} options={metrics(metricB)} selected={metricA} name={metricName} about={metricAbout} onChange={(metric) => change({ metricA: metric })} />
        <OptionPicker title={t('createExerciseMetricB')} options={metrics(metricA)} selected={metricB} name={metricName} about={metricAbout} onChange={(metric) => change({ metricB: metric })} />
      </Section>
      <Section>
        <OptionPicker title={t('filterType')} options={exerciseType.values} selected={type} name={exerciseTypeName} onChange={(chosen) => change({ type: chosen })} />
        <OptionPicker title={t('filterLaterality')} options={lateralities.values} selected={laterality} name={lateralityName} about={lateralityAbout} onChange={(chosen) => change({ laterality: chosen })} />
      </Section>
    </>
  );
}

export function MusclesStep({ form, onChange }: StepProps) {
  // Fewer, wider tiles at large text, so names wrap instead of being cut off.
  const { fontScale } = useWindowDimensions();
  const across = fontScale >= 2.5 ? 1 : fontScale > 1.4 ? 2 : 3;
  const grid = (muscles: readonly Muscle[]) => (
    <Grid horizontalSpacing={Spacing.s} verticalSpacing={Spacing.s} modifiers={bareRow}>
      {Array.from({ length: Math.ceil(muscles.length / across) }, (_, row) => {
        const inRow = muscles.slice(row * across, (row + 1) * across);
        return (
          <Grid.Row key={row}>
            {inRow.map((muscle) => (
              <MuscleTile
                key={muscle}
                muscle={muscle}
                target={form.muscleGroups[muscle]}
                onPress={() => {
                  void Haptics.selectionAsync();
                  onChange((current) => tapped(current, muscle));
                }}
              />
            ))}
          </Grid.Row>
        );
      })}
    </Grid>
  );
  return (
    <>
      <Section>
        {/* Inset, or the section's round corner cuts off the first letter. */}
        <VStack alignment="leading" spacing={Spacing.xs} modifiers={[...bareRow, listRowInsets({ top: 0, leading: Spacing.l, bottom: 0, trailing: Spacing.l })]}>
          <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('createExerciseMuscleInstruction')}</Text>
          <Text modifiers={[Type.rowDetailStrong]}>{t('createExerciseMuscleCounts', { primary: targetCount(form, 'primary'), secondary: targetCount(form, 'secondary') })}</Text>
        </VStack>
      </Section>
      <Section title={t('muscleRegionUpper')}>{grid(upperMuscles)}</Section>
      <Section title={t('muscleRegionLower')}>{grid(lowerMuscles)}</Section>
    </>
  );
}

/** One muscle. Primary has the thicker ring, and the chip says which, so the two never differ by color alone. */
function MuscleTile({ muscle, target, onPress }: { muscle: Muscle; target?: MuscleTargetType; onPress: () => void }) {
  const said = t(target === 'primary' ? 'musclePrimary' : target ? 'muscleSecondary' : 'createExerciseNotSelected');
  const shape = shapes.roundedRectangle({ cornerRadius: Radius.l, roundedCornerStyle: 'continuous' });
  const ring = target
    ? [strokeBorder({ content: Colors.accent, style: { lineWidth: target === 'primary' ? Spacing.xs : Spacing.xxs }, shape: 'roundedRectangle', cornerRadius: Radius.l })]
    : [];
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityElement('ignore'),
        accessibilityLabel(muscleName(muscle)),
        accessibilityValue(said),
        accessibilityAddTraits(target ? ['isButton', 'isSelected'] : ['isButton']),
      ]}>
      <VStack
        spacing={Spacing.xs}
        modifiers={[padding({ all: Spacing.s }), frame({ maxWidth: Infinity, minHeight: ControlSize.portrait }), background(Colors.surface, shape), ...ring, contentShape(shape)]}>
        <Text modifiers={[Type.rowDetail, multilineTextAlignment('center')]}>{muscleName(muscle)}</Text>
        {target ? <Chip text={said} {...(target === 'primary' ? { ink: Colors.onAccent, fill: Colors.accent } : {})} /> : null}
      </VStack>
    </Button>
  );
}

type EquipmentStepProps = StepProps & { onPick: (variationId: string, part: EquipmentPart) => void };

export function EquipmentStep({ form, onChange, onPick }: EquipmentStepProps) {
  const { uid } = useUserData();
  const gyms = valueOf(useLive(sources.gyms(uid))) ?? [];
  const names = (refs: readonly EquipmentRef[]) => refs.map((ref) => equipmentName(ref, gyms) ?? t('removedEquipment')).join(', ');
  const { isBodyweight, variations } = form;
  return (
    <>
      <Section>
        <ToggleRow
          title={t('createExerciseBodyweight')}
          subtitle={t('createExerciseBodyweightMessage')}
          isOn={isBodyweight}
          onChange={(isOn) => onChange((current) => ({ ...current, isBodyweight: isOn }))}
        />
        {tracksLoadOnBodyweight(form) ? (
          <IconLine title={t('createExerciseLoadOnBodyweight')} systemImage={Symbol.warning} modifiers={[Type.rowDetail, foregroundStyle(Colors.warning)]} />
        ) : null}
      </Section>
      {variations.map(({ id, resistance, support }, index) => (
        <Section
          key={id}
          header={
            <HStack>
              <Text>{t('exerciseVariationHeader', { number: index + 1 })}</Text>
              <Spacer />
              {variations.length > 1 ? (
                <Button onPress={() => onChange((current) => deletingVariation(current, id))} modifiers={[buttonStyle('plain'), accessibilityLabel(t('createExerciseDeleteVariation'))]}>
                  <Image
                    systemName={Symbol.delete}
                    modifiers={[foregroundStyle(Colors.danger), frame({ minWidth: ControlSize.row, minHeight: ControlSize.row, alignment: 'trailing' }), contentShape(shapes.rectangle())]}
                  />
                </Button>
              ) : null}
            </HStack>
          }>
          <ListRowButton
            title={t('filterResistance')}
            subtitle={names(resistance) || `${t('createExerciseResistancePrompt')} · ${t(isBodyweight ? 'editorOptional' : 'createExerciseRequired')}`}
            onPress={() => onPick(id, 'resistance')}
          />
          <ListRowButton title={t('filterSupport')} subtitle={names(support) || `${t('createExerciseSupportPrompt')} · ${t('editorOptional')}`} onPress={() => onPick(id, 'support')} />
        </Section>
      ))}
      <Section>
        <Button label={t('createExerciseAddVariation')} systemImage={Symbol.add} onPress={() => onChange((current) => addingVariation(current, newId()))} />
      </Section>
    </>
  );
}

type EquipmentPickerProps = { part: EquipmentPart; chosen: readonly EquipmentRef[]; onToggle: (ref: EquipmentRef) => void };

/** Everything that loads an exercise, or supports it, by kind. */
export function EquipmentPicker({ part, chosen, onToggle }: EquipmentPickerProps) {
  const { uid } = useUserData();
  const gyms = valueOf(useLive(sources.gyms(uid)));
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());
  const sections = useMemo(() => {
    const offered = equipmentTypes(gyms ?? []).filter(({ kind }) => isSupport(kind) === (part === 'support'));
    const byKind = new Map<EquipmentKind, typeof offered>();
    for (const type of query ? search(offered, query, ({ name }) => [[name]]) : offered) byKind.set(type.kind, [...(byKind.get(type.kind) ?? []), type]);
    return [...byKind]
      .map(([kind, types]) => ({ title: equipmentKindName(kind), kind, types: types.sort((a, b) => a.name.localeCompare(b.name)) }))
      .sort((a, b) => a.title.localeCompare(b.title));
  }, [gyms, part, query]);
  return (
    <Toolbar modifiers={[navigationTitle(t(part === 'support' ? 'createExerciseSupportEquipment' : 'createExerciseResistanceEquipment')), navigationBarTitleDisplayMode('inline')]}>
      <List modifiers={[searchable(text, { placement: 'navigationBarDrawer', prompt: t('createExerciseFilterEquipment'), onChange: setTyped })]}>
        {sections.length === 0 ? (
          <Section>
            <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
          </Section>
        ) : null}
        {sections.map(({ title, kind, types }) => (
          <Section key={kind} title={title}>
            {types.map((type) => (
              <CheckRow key={type.id} title={type.name} isSelected={chosen.some((ref) => sameEquipment(ref, type))} onPress={() => onToggle(type)} />
            ))}
          </Section>
        ))}
      </List>
    </Toolbar>
  );
}

export function DetailsStep({ form, onChange }: StepProps) {
  const { profile } = useUserData();
  const contribution = useNativeState(contributionText(form));
  const names = useNativeState(form.alternateNames);
  const description = useNativeState(form.description);
  const change = (fields: Partial<ExerciseForm>) => onChange((current) => ({ ...current, ...fields }));
  const share = contributionOf(form);
  const kilograms = profile.submittedWeightKilograms;
  const rating = (title: string, value: number, set: (value: number) => void) => (
    <HStack>
      <VStack alignment="leading" spacing={Spacing.s}>
        <Text modifiers={[Type.rowTitle]}>{title}</Text>
        <Rating rating={value} label={title} />
      </VStack>
      <Spacer />
      <Stepper label={title} value={value} min={0} max={5} onValueChange={set} modifiers={[labelsHidden(), accessibilityValue(t('ratingOutOfFive', { rating: value }))]} />
    </HStack>
  );
  return (
    <>
      <Section>
        {rating(t('filterRangeOfMotion'), form.rangeOfMotion, (rangeOfMotion) => change({ rangeOfMotion }))}
        {rating(t('filterStability'), form.stability, (stability) => change({ stability }))}
      </Section>
      <Section
        title={t('exerciseBodyWeightContributionRow')}
        footer={
          <Text>
            {kilograms === undefined || share === undefined
              ? t('createExerciseContributionFooter')
              : t('createExerciseContributionMoved', { weight: format.weight((kilograms * share) / 100, profile.submittedWeightUnitPreference ?? 'kilograms', 0) })}
          </Text>
        }>
        <HStack>
          <TextField
            text={contribution}
            placeholder="0"
            onTextChange={(typed) => typed !== contributionText(form) && change({ contribution: typed })}
            modifiers={[keyboardType('ascii-capable-number-pad'), accessibilityLabel(t('createExerciseContributionLabel'))]}
          />
          <Text modifiers={[foregroundStyle(Ink.secondary)]}>%</Text>
        </HStack>
        {share === undefined ? <IconLine title={t('createExerciseContributionRange')} systemImage={Symbol.error} modifiers={[Type.rowDetail, foregroundStyle(Colors.danger)]} /> : null}
      </Section>
      <Section
        header={
          <HStack>
            <Text>{t('createExerciseAlternateNames')}</Text>
            <Spacer />
            <Text>{`${form.alternateNames.length}/${mostAlternateNames}`}</Text>
          </HStack>
        }
        footer={<Text>{t('createExerciseAlternateNamesFooter')}</Text>}>
        <TextField
          text={names}
          axis="vertical"
          placeholder={t('createExerciseAlternateNamesHint')}
          onTextChange={(typed) => {
            const kept = typed.slice(0, mostAlternateNames);
            if (kept !== typed) names.value = kept;
            change({ alternateNames: kept });
          }}
          modifiers={[lineLimit({ min: 1, max: 3 }), textInputAutocapitalization('words'), accessibilityLabel(t('createExerciseAlternateNames'))]}
        />
      </Section>
      <Section title={t('exerciseDescriptionRow')}>
        <TextField
          text={description}
          axis="vertical"
          placeholder={t('createExerciseDescriptionHint')}
          onTextChange={(typed) => change({ description: typed })}
          modifiers={[lineLimit({ min: 2, max: 6 }), accessibilityLabel(t('exerciseDescriptionRow'))]}
        />
      </Section>
    </>
  );
}

/** The exercise as its own screen will show it. */
export function ReviewStep({ form }: { form: ExerciseForm }) {
  const { uid } = useUserData();
  const exercise = createdExercise(form, { id: '', uid, now: new Date(0) });
  if (!exercise) return null;
  return (
    <>
      <Section>
        <ListRow title={t('exerciseNameRow')} accessory={<RowValue>{exercise.name}</RowValue>} />
      </Section>
      <About exercise={exercise} />
    </>
  );
}
