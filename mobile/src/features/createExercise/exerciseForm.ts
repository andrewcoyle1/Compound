/** Making an exercise of one's own (`exercise_draft.dart` and the cubits beside it): what is chosen, and the exercise it makes. */
import type { EquipmentKind, EquipmentRef, Exercise, ExerciseType, Laterality, Muscle, MuscleTargetType, TrackableMetric } from '@/models/training';

/** One way of doing the exercise: what loads it and what supports it. */
export type VariationForm = { id: string; resistance: EquipmentRef[]; support: EquipmentRef[] };

export type ExerciseForm = {
  name: string;
  metricA?: TrackableMetric;
  metricB?: TrackableMetric;
  type?: ExerciseType;
  laterality?: Laterality;
  muscleGroups: Partial<Record<Muscle, MuscleTargetType>>;
  isBodyweight: boolean;
  /** Never empty. */
  variations: VariationForm[];
  /** 0 to 5. */
  rangeOfMotion: number;
  stability: number;
  /** A percentage as typed, or none until it is: it then follows `isBodyweight`. */
  contribution?: string;
  /** As typed, separated by commas. */
  alternateNames: string;
  description: string;
};

const emptyVariation = (id: string): VariationForm => ({ id, resistance: [], support: [] });

export const emptyExercise = (variationId: string): ExerciseForm => ({
  name: '', muscleGroups: {}, isBodyweight: false, variations: [emptyVariation(variationId)], rangeOfMotion: 0, stability: 0, alternateNames: '', description: '',
});

/** Another exercise to change, all of it filled in. */
export const copiedExercise = (from: Exercise, name: string, variationId: string): ExerciseForm => ({
  name,
  metricA: from.trackableMetrics[0] ?? 'reps',
  metricB: from.trackableMetrics[1],
  type: from.type,
  laterality: from.laterality,
  muscleGroups: from.muscleGroups,
  isBodyweight: from.isBodyweight,
  variations:
    from.equipmentVariations.length > 0
      ? from.equipmentVariations.map(({ id, resistanceEquipment, supportEquipment }) => ({ id, resistance: resistanceEquipment, support: supportEquipment }))
      : [emptyVariation(variationId)],
  rangeOfMotion: from.rangeOfMotion,
  stability: from.stability,
  contribution: String(from.bodyWeightContribution),
  alternateNames: from.alternateNames.join(', '),
  description: from.description ?? '',
});

/** Whether closing would lose anything. */
export const hasExerciseChanges = (form: ExerciseForm, opened: ExerciseForm) => JSON.stringify(form) !== JSON.stringify(opened);

/** The upper body's muscles, then the lower's. */
export const upperMuscles: Muscle[] = [
  'triceps', 'upperTraps', 'obliques', 'neck', 'lats', 'forearms', 'sideDelts', 'rearDelts', 'frontDelts', 'chest', 'biceps', 'upperBack', 'lowerBack', 'abs', 'serratus',
];
export const lowerMuscles: Muscle[] = ['quads', 'hamstrings', 'glutes', 'calves', 'abductors', 'adductors', 'tibialis'];

/** Each tap takes a muscle from off to primary, to secondary, and off again. */
export function tapped(form: ExerciseForm, muscle: Muscle): ExerciseForm {
  const { [muscle]: target, ...others } = form.muscleGroups;
  if (target === 'secondary') return { ...form, muscleGroups: others };
  return { ...form, muscleGroups: { ...others, [muscle]: target ? 'secondary' : 'primary' } };
}

export const targetCount = ({ muscleGroups }: ExerciseForm, target: MuscleTargetType) => Object.values(muscleGroups).filter((one) => one === target).length;

/** The metrics in the order chosen, without a gap. */
export const metricsOf = ({ metricA, metricB }: ExerciseForm) => [metricA, metricB].filter((metric) => metric !== undefined);

/** Metrics that record a load. Assistance isn't one: an assisted machine is still body weight, less its help. */
const loadedMetrics: readonly TrackableMetric[] = ['weight', 'weightPerSide', 'weightPerSidePersistent'];

/** A bodyweight exercise can't also track a load. */
export const tracksLoadOnBodyweight = (form: ExerciseForm) => form.isBodyweight && metricsOf(form).some((metric) => loadedMetrics.includes(metric));

/** Equipment that assists. The rest adds load. */
export const isSupport = (kind: EquipmentKind) => kind === 'supportEquipment' || kind === 'accessoryEquipment';

export type EquipmentPart = 'resistance' | 'support';

export const sameEquipment = (a: EquipmentRef, b: EquipmentRef) => a.kind === b.kind && a.id === b.id;

/** Adds a piece of equipment to one variation, or takes it out. */
export const togglingEquipment = (form: ExerciseForm, variationId: string, part: EquipmentPart, { kind, id }: EquipmentRef): ExerciseForm => ({
  ...form,
  variations: form.variations.map((variation) => {
    if (variation.id !== variationId) return variation;
    const rest = variation[part].filter((one) => !sameEquipment(one, { kind, id }));
    return { ...variation, [part]: rest.length < variation[part].length ? rest : [...rest, { kind, id }] };
  }),
});

export const addingVariation = (form: ExerciseForm, id: string): ExerciseForm => ({ ...form, variations: [...form.variations, emptyVariation(id)] });

/** The last one stays. */
export const deletingVariation = (form: ExerciseForm, id: string): ExerciseForm =>
  form.variations.length > 1 ? { ...form, variations: form.variations.filter((variation) => variation.id !== id) } : form;

/** The share of body weight a bodyweight exercise starts at, in percent. */
const bodyweightContribution = 75;

export const contributionText = ({ contribution, isBodyweight }: ExerciseForm) => contribution ?? String(isBodyweight ? bodyweightContribution : 0);

/** The percentage typed, if it is a whole one from 0 to 100. */
export function contributionOf(form: ExerciseForm): number | undefined {
  const typed = contributionText(form).trim();
  return /^\d{1,3}$/.test(typed) && Number(typed) <= 100 ? Number(typed) : undefined;
}

export const mostAlternateNames = 300;

export type ExerciseFormStep = 'name' | 'muscles' | 'equipment' | 'details' | 'review';

/** Whether a step has what it needs to go on. Muscles can be skipped. */
export function isStepDone(step: ExerciseFormStep, form: ExerciseForm): boolean {
  switch (step) {
    case 'name':
      return form.name.trim() !== '' && metricsOf(form).length > 0;
    case 'equipment':
      return !tracksLoadOnBodyweight(form) && (form.isBodyweight || form.variations.some(({ resistance }) => resistance.length > 0));
    case 'details':
      return contributionOf(form) !== undefined;
    default:
      return true;
  }
}

/** The exercise as it will be saved, once every step is done. */
export function createdExercise(form: ExerciseForm, { id, uid, now }: { id: string; uid: string; now: Date }): Exercise | undefined {
  const contribution = contributionOf(form);
  if (contribution === undefined || !isStepDone('name', form) || !isStepDone('equipment', form)) return undefined;
  const { type, laterality, muscleGroups, isBodyweight, rangeOfMotion, stability } = form;
  return {
    id, authorId: uid, name: form.name.trim(), description: form.description.trim(), trackableMetrics: metricsOf(form), type, laterality, muscleGroups, isBodyweight,
    // One with nothing in it would count as possible in every gym.
    equipmentVariations: form.variations
      .filter(({ resistance, support }) => resistance.length + support.length > 0)
      .map((variation) => ({ id: variation.id, resistanceEquipment: variation.resistance, supportEquipment: variation.support })),
    rangeOfMotion, stability, bodyWeightContribution: contribution,
    alternateNames: form.alternateNames.split(',').map((name) => name.trim()).filter(Boolean),
    isSystemExercise: false, dateCreated: now, dateModified: now, clickCount: 0, bookmarkCount: 0, favouriteCount: 0,
  };
}
