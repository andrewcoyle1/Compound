import { type RemoteConfig, fetchAndActivate, getString } from '@react-native-firebase/remote-config';

import { remoteAbTests } from './remoteAbTests';

jest.mock('@react-native-firebase/remote-config', () => ({ fetchAndActivate: jest.fn(), getString: jest.fn(() => '') }));

it('reads the group Remote Config gives, and the default until it has', async () => {
  const tests = remoteAbTests({} as RemoteConfig);
  expect(tests.paywall()).toBe('custom');
  jest.mocked(fetchAndActivate).mockImplementation(async () => {
    jest.mocked(getString).mockReturnValue('revenueCat');
    return true;
  });
  await tests.fetch();
  expect(tests.paywall()).toBe('revenueCat');
  expect(getString).toHaveBeenLastCalledWith(expect.anything(), '_20241205_PaywallTest');
  expect(tests.choosePaywall).toBeUndefined();
});
