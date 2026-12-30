import { checkFlavor, flavorOf } from './flavor';

const production = flavorOf('com.andrewcoyle.compound');
const development = flavorOf('com.andrewcoyle.compound.dev');

it('attests the app that ships, and only that one', () => {
  expect(production).toMatchObject({ isProduction: true, projectId: 'dialed-c3cb5', appCheck: 'appAttestWithDeviceCheckFallback' });
  expect(development).toMatchObject({ isProduction: false, projectId: 'compound-development', appCheck: 'debug' });
  expect(flavorOf(undefined)).toBe(development);
});

it('refuses the other project', () => {
  const revenueCatKey = 'key';
  expect(() => checkFlavor(production, { projectId: 'dialed-c3cb5', revenueCatKey })).not.toThrow();
  expect(() => checkFlavor(production, { projectId: 'compound-development', revenueCatKey })).toThrow('dialed-c3cb5');
  expect(() => checkFlavor(development, { projectId: 'dialed-c3cb5', revenueCatKey })).toThrow('compound-development');
});

it('needs a store in production, where everyone would be a subscriber without one', () => {
  expect(() => checkFlavor(production, { projectId: 'dialed-c3cb5', revenueCatKey: undefined })).toThrow('RevenueCat');
  expect(() => checkFlavor(development, { projectId: 'compound-development', revenueCatKey: undefined })).not.toThrow();
});
