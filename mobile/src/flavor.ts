/** What differs between the app that ships and the development one (`main_production.dart`, `main_development.dart`). */
import Constants from 'expo-constants';

export type Flavor = {
  isProduction: boolean;
  /** The Firebase project it may talk to. */
  projectId: string;
  /** What proves to the backend that a request is from the app. App Attest, and DeviceCheck where a device has none. */
  appCheck: 'debug' | 'appAttestWithDeviceCheckFallback';
  /** What Mixpanel calls it. */
  buildConfiguration: 'dev' | 'prod';
};

const productionId = 'com.andrewcoyle.compound';
const production: Flavor = { isProduction: true, projectId: 'dialed-c3cb5', appCheck: 'appAttestWithDeviceCheckFallback', buildConfiguration: 'prod' };
const development: Flavor = { isProduction: false, projectId: 'compound-development', appCheck: 'debug', buildConfiguration: 'dev' };

/** Only the exact id of the app that ships makes it production. */
export const flavorOf = (bundleId: string | undefined): Flavor => (bundleId === productionId ? production : development);

export const flavor = flavorOf(Constants.expoConfig?.ios?.bundleIdentifier);

/** Stops a build that mixes the two, and one that would give everyone a subscription. */
export function checkFlavor({ projectId, isProduction }: Flavor, config: { projectId: string | undefined; revenueCatKey: string | undefined }) {
  if (config.projectId !== projectId) throw new Error(`This build runs only on ${projectId}, not ${config.projectId}`);
  if (isProduction && !config.revenueCatKey) throw new Error('A production build needs its RevenueCat key');
}
