import { catalogueGym, itemOf, updatingItem } from './gym';
import { barChoices, chosenBar, choosingBar, plateChoices, settingPlate, takingLoading } from './loading';

const catalogue = catalogueGym();
const barbell = itemOf(catalogue, 'loadableBars', 'barbell')!;
const bar = (id: string, baseWeight: number, unit: 'kilograms' | 'pounds' = 'kilograms', isActive = true) => ({ id, baseWeight, unit, isActive });
const withBars = (baseWeights: ReturnType<typeof bar>[], chosenBaseWeightId?: string, isActive = true) =>
  updatingItem(catalogue, 'loadableBars', barbell.id, (item) => ({ ...item, isActive, baseWeights, chosenBaseWeightId }));

const plate = (id: string, availableWeights: number, unit: 'kilograms' | 'pounds' = 'kilograms', isActive = true) => ({ id, availableWeights, unit, isActive, plateColour: undefined, count: undefined });
const [iron, bumper, dumbbells] = [
  ...catalogue.freeWeights.filter(({ isPlates }) => isPlates),
  ...catalogue.freeWeights.filter(({ isPlates }) => !isPlates),
].map((item) => ({ ...item, isActive: true }));
const withPlates = (ironPlates: ReturnType<typeof plate>[], bumperPlates: ReturnType<typeof plate>[] = []) => ({
  ...catalogue,
  freeWeights: [{ ...iron!, range: ironPlates }, { ...bumper!, range: bumperPlates }, { ...dumbbells!, isPlates: false, range: [plate('d', 40)] }],
});

describe('the bars', () => {
  const gym = withBars([bar('20', 20), bar('35 lb', 35, 'pounds'), bar('15', 15), bar('off', 25, 'kilograms', false)]);
  test('are those switched on, lightest first whatever their unit', () => expect(barChoices(gym, 'barbell').map(({ id }) => id)).toEqual(['15', '35 lb', '20']));
  test('load the heaviest until one is chosen', () => {
    expect(chosenBar(gym, 'barbell')?.id).toBe('20');
    expect(chosenBar(choosingBar(gym, 'barbell', '15'), 'barbell')?.id).toBe('15');
    expect(chosenBar(choosingBar(gym, 'barbell', 'off'), 'barbell')?.id).toBe('20');
  });
  test('load the first of two as heavy', () => expect(chosenBar(withBars([bar('a', 20), bar('b', 20)]), 'barbell')?.id).toBe('a'));
  test('are none where the gym has no such bar', () => {
    const without = withBars([bar('20', 20)], undefined, false);
    expect(barChoices(without, 'barbell')).toEqual([]);
    expect(chosenBar(without, 'barbell')).toBeUndefined();
    expect(choosingBar(without, 'barbell', '20')).toBe(without);
  });
});

describe('the plates', () => {
  test('are each weight once, heaviest first, on when any of it is', () => {
    const gym = withPlates([plate('a', 5), plate('b', 20, 'kilograms', false), plate('c', 45, 'pounds')], [plate('d', 20), plate('e', 10, 'kilograms', false)]);
    expect(plateChoices(gym, 'kilograms')).toEqual([{ weight: 20, isOn: true }, { weight: 10, isOn: false }, { weight: 5, isOn: true }]);
  });
  test('are converted when none is labeled in the unit', () => expect(plateChoices(withPlates([plate('a', 45, 'pounds')]), 'kilograms')).toEqual([{ weight: 20.412, isOn: true }]));
  test('go on and off together, iron and bumper', () => {
    const gym = settingPlate(withPlates([plate('a', 20), plate('b', 20, 'pounds')], [plate('c', 20)]), 20, 'kilograms', false);
    expect(gym.freeWeights.map(({ range }) => range.map(({ isActive }) => isActive))).toEqual([[false, true], [false], [true]]);
  });
});

test('only the bars chosen and the plates are taken from an edited gym', () => {
  const current = { ...withPlates([plate('a', 20)]), name: 'Renamed', loadableBars: withBars([bar('20', 20), bar('15', 15)]).loadableBars };
  const edited = settingPlate(choosingBar({ ...current, name: 'Before', cableMachines: [] }, 'barbell', '15'), 20, 'kilograms', false);
  const taken = takingLoading(current, edited);
  expect(taken).toMatchObject({ name: 'Renamed', cableMachines: current.cableMachines });
  expect(chosenBar(taken, 'barbell')?.id).toBe('15');
  expect(plateChoices(taken, 'kilograms')).toEqual([{ weight: 20, isOn: false }]);
  expect(taken.freeWeights[2]).toBe(current.freeWeights[2]);
});
