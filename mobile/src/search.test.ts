import { systemExercises } from '@/features/library/exercises';

import { search } from './search';

const names = (query: string) => search(systemExercises(), query, ({ name }) => [[name]]).map(({ name }) => name);

it('puts the closest match first', () => {
  const found = search(['Incline Bench Press', 'Bench', 'Bench Press', 'Workbench'], 'bench', (name) => [[name]]);
  expect(found).toEqual(['Bench', 'Bench Press', 'Incline Bench Press', 'Workbench']);
});

it('forgives typos in longer words, and only there', () => {
  expect(names('bnch prss').slice(0, 1)[0]).toMatch(/Bench Press/);
  expect(names('deadlfit').every((name) => name.includes('Deadlift'))).toBe(true);
  expect(names('deadlfit').length).toBeGreaterThan(0);
  expect(search(['Seated Row'], 'sqat', (name) => [[name]])).toEqual([]);
});

it('ignores case, accents and punctuation, and looks in earlier fields first', () => {
  expect(search(['Café au Lait'], 'CAFE-AU', (name) => [[name]])).toHaveLength(1);
  const items = [{ name: 'Row', note: 'curl' }, { name: 'Curl', note: '' }];
  expect(search(items, 'curl', ({ name, note }) => [[name], [note]]).map(({ name }) => name)).toEqual(['Curl', 'Row']);
  expect(search(items, ' - ', ({ name }) => [[name]])).toEqual([]);
});
