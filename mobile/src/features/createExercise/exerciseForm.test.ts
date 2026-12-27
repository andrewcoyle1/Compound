import { type Exercise, exercise as model, muscle } from '@/models/training';

import {
  type ExerciseForm, addingVariation, contributionOf, contributionText, copiedExercise, createdExercise, deletingVariation, emptyExercise, hasExerciseChanges, isStepDone, lowerMuscles,
  metricsOf, tapped, targetCount, togglingEquipment, tracksLoadOnBodyweight, upperMuscles,
} from './exerciseForm';

const made = { id: 'new', uid: 'me', now: new Date(2026, 11, 26, 19) };
const barbell = { kind: 'loadableBar', id: 'barbell' } as const;
const bench = { kind: 'supportEquipment', id: 'bench' } as const;
const empty = emptyExercise('one');
const press: ExerciseForm = { ...empty, name: ' Floor Press ', metricA: 'reps', metricB: 'weight', variations: [{ id: 'one', resistance: [barbell], support: [] }] };

describe('the form for an exercise', () => {
  it('knows when closing it would lose something', () => {
    expect(hasExerciseChanges(empty, empty)).toBe(false);
    expect(hasExerciseChanges({ ...empty, name: 'P' }, empty)).toBe(true);
    expect(hasExerciseChanges(addingVariation(empty, 'two'), empty)).toBe(true);
    expect(hasExerciseChanges({ ...empty, metricA: undefined }, empty)).toBe(false);
  });

  it('starts from a copy of another, which makes the same exercise', () => {
    const first = createdExercise({ ...press, type: 'compoundUpper', muscleGroups: { chest: 'primary' }, alternateNames: 'Press, Floor' }, made)!;
    const copy = copiedExercise(first, 'Floor Press (Copy)', 'unused');
    expect(createdExercise(copy, { ...made, id: 'copy' })).toEqual({ ...first, id: 'copy', name: 'Floor Press (Copy)' });
    expect(copiedExercise({ ...first, equipmentVariations: [] }, 'Copy', 'fresh').variations).toEqual([{ id: 'fresh', resistance: [], support: [] }]);
  });

  it('needs a name and a metric, either one', () => {
    expect(isStepDone('name', { ...empty, metricA: 'reps' })).toBe(false);
    expect(isStepDone('name', { ...empty, name: '  ', metricA: 'reps' })).toBe(false);
    expect(isStepDone('name', { ...empty, name: 'Plank' })).toBe(false);
    expect(isStepDone('name', { ...empty, name: 'Plank', metricB: 'duration' })).toBe(true);
    expect(metricsOf({ ...empty, metricB: 'duration' })).toEqual(['duration']);
  });

  it('takes a muscle from off to primary, to secondary, and off', () => {
    const once = tapped(empty, 'chest');
    const twice = tapped(once, 'chest');
    expect(once.muscleGroups).toEqual({ chest: 'primary' });
    expect(twice.muscleGroups).toEqual({ chest: 'secondary' });
    expect(tapped(twice, 'chest').muscleGroups).toEqual({});
    expect([targetCount(tapped(twice, 'triceps'), 'primary'), targetCount(twice, 'secondary')]).toEqual([1, 1]);
  });

  it('offers every muscle once', () => {
    const all = [...upperMuscles, ...lowerMuscles];
    expect(new Set(all).size).toBe(22);
    expect(all.map((one) => muscle.decode(one))).toEqual(all);
  });

  it('needs resistance unless it is a bodyweight exercise', () => {
    expect(isStepDone('equipment', empty)).toBe(false);
    expect(isStepDone('equipment', togglingEquipment(empty, 'one', 'support', bench))).toBe(false);
    expect(isStepDone('equipment', togglingEquipment(empty, 'one', 'resistance', barbell))).toBe(true);
    expect(isStepDone('equipment', { ...empty, isBodyweight: true })).toBe(true);
  });

  it('refuses a load on a bodyweight exercise, but not assistance', () => {
    const loaded = { ...press, isBodyweight: true };
    expect(tracksLoadOnBodyweight(loaded)).toBe(true);
    expect(isStepDone('equipment', loaded)).toBe(false);
    expect(isStepDone('equipment', { ...loaded, metricB: 'weightPerSideAssistance' })).toBe(true);
  });

  it('adds and takes out equipment and variations', () => {
    const two = togglingEquipment(addingVariation(press, 'two'), 'two', 'support', bench);
    expect(two.variations).toEqual([press.variations[0], { id: 'two', resistance: [], support: [bench] }]);
    expect(togglingEquipment(press, 'one', 'resistance', barbell).variations[0]!.resistance).toEqual([]);
    expect(deletingVariation(two, 'one').variations.map(({ id }) => id)).toEqual(['two']);
    expect(deletingVariation(press, 'one')).toBe(press);
  });

  it('starts a bodyweight exercise at 75% until a share is typed', () => {
    expect(contributionText(press)).toBe('0');
    expect(contributionText({ ...press, isBodyweight: true })).toBe('75');
    expect(contributionText({ ...press, isBodyweight: true, contribution: '60' })).toBe('60');
    expect(['', '-5', '101', '4.5', '0', '100'].map((contribution) => contributionOf({ ...press, contribution }))).toEqual([undefined, undefined, undefined, undefined, 0, 100]);
    expect(isStepDone('details', { ...press, contribution: '' })).toBe(false);
  });
});

describe('the exercise it makes', () => {
  it('is the user’s own, and reads back from what is stored', () => {
    const exercise = createdExercise(
      { ...tapped(addingVariation(press, 'two'), 'chest'), type: 'compoundUpper', rangeOfMotion: 2, stability: 4, alternateNames: 'Ground press, , Floor bench ', description: ' On the floor. ' },
      made,
    );
    expect(exercise).toMatchObject({
      id: 'new', authorId: 'me', name: 'Floor Press', trackableMetrics: ['reps', 'weight'], muscleGroups: { chest: 'primary' }, isSystemExercise: false,
      equipmentVariations: [{ id: 'one', resistanceEquipment: [barbell], supportEquipment: [] }],
      alternateNames: ['Ground press', 'Floor bench'], description: 'On the floor.', bodyWeightContribution: 0, clickCount: 0,
    } satisfies Partial<Exercise>);
    expect(model.decode(model.encode(exercise!))).toEqual(exercise);
  });

  it('is not made while a step is missing something', () => {
    expect(createdExercise(empty, made)).toBeUndefined();
    expect(createdExercise({ ...press, isBodyweight: true }, made)).toBeUndefined();
    expect(createdExercise({ ...press, contribution: '200' }, made)).toBeUndefined();
  });
});
