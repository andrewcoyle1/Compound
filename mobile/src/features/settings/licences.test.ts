import { dependencies } from '../../../package.json';

import { packages } from './licences';

test('every dependency has its license, at the version in use', () => {
  // Run scripts/mobile-licences.mjs when this fails.
  const installed = Object.keys(dependencies).map((name) => `${name}@${(jest.requireActual(`../../../node_modules/${name}/package.json`) as { version: string }).version}`);
  expect(packages.map(({ id }) => id)).toEqual(expect.arrayContaining(installed));
  expect(packages.filter(({ text }) => !text)).toEqual([]);
  expect(new Set(packages.map(({ id }) => id)).size).toBe(packages.length);
});
