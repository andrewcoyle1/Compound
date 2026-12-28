/** The A/B tests this user is in (`ab_test_repository`). Remote Config assigns them in production (`remoteAbTests.ts`). */
import type { EventParameters } from './analytics';
import type { DeviceStore } from './deviceStore';

/** Compound's own paywall, the App Store's, or the one designed in RevenueCat. The names are Remote Config's. */
export const paywallTests = ['custom', 'storeKit', 'revenueCat'] as const;
export type PaywallTest = (typeof paywallTests)[number];

/** Remote Config's parameter, and the older apps' key on the device. */
export const paywallKey = '_20241205_PaywallTest';

export interface AbTests {
  paywall(): PaywallTest;
  /** Asks for the latest groups. */
  fetch(): Promise<void>;
  /** Puts this device in a group by hand. Missing where the server assigns them. */
  choosePaywall?(test: PaywallTest): void;
}

/** An unknown group is the default. */
export const paywallTestOf = (stored: string | undefined): PaywallTest => paywallTests.find((test) => test === stored) ?? 'custom';

/** For development. The Flutter app drew a group at random; here it is the default until one is chosen in Settings. */
export const deviceAbTests = (device: DeviceStore): AbTests => ({
  paywall: () => paywallTestOf(device.get(paywallKey)),
  fetch: async () => undefined,
  choosePaywall: (test) => device.set(paywallKey, test),
});

/** The groups as analytics knows them. */
export const testProperties = (tests: AbTests): EventParameters => ({ [`test${paywallKey}`]: tests.paywall() });

/** The paywall to show. The App Store's and RevenueCat's need a store behind them. */
export const paywallShown = (tests: AbTests, { hasStore }: { hasStore: boolean }): PaywallTest => (hasStore ? tests.paywall() : 'custom');
