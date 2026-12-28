import { deviceAbTests, paywallShown, testProperties } from './abTests';
import { memoryDeviceStore } from './deviceStore';

jest.mock('expo-sqlite/kv-store', () => ({}));

it('shows our own paywall until another is chosen, and keeps the choice', () => {
  const device = memoryDeviceStore();
  expect(deviceAbTests(device).paywall()).toBe('custom');
  deviceAbTests(device).choosePaywall?.('storeKit');
  expect(deviceAbTests(device).paywall()).toBe('storeKit');
  expect(testProperties(deviceAbTests(device))).toEqual({ test_20241205_PaywallTest: 'storeKit' });
});

it('takes an unknown group for the default', () => {
  const device = memoryDeviceStore();
  device.set('_20241205_PaywallTest', 'removed');
  expect(deviceAbTests(device).paywall()).toBe('custom');
});

it('shows our own where there is no store', () => {
  const tests = { ...deviceAbTests(memoryDeviceStore()), paywall: () => 'revenueCat' as const };
  expect(paywallShown(tests, { hasStore: false })).toBe('custom');
  expect(paywallShown(tests, { hasStore: true })).toBe('revenueCat');
});
