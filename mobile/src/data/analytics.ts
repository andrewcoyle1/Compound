/** What the app tells its owner of how it is used and what fails (`analytics_repository`). Event names are the older apps', so reports carry on. */
export type EventParameters = Readonly<Record<string, string | number | boolean | undefined>>;

/** One place it is told. */
export interface AnalyticsService {
  track(name: string, parameters: EventParameters): void;
  trackScreen(name: string, parameters: EventParameters): void;
  /** Whose events follow; undefined once they sign out. */
  identify(user: { uid: string; name?: string; email?: string; isAnonymous: boolean } | undefined): void;
  setProperties(properties: EventParameters): void;
  /** Something that hurt the user, with what was being done. */
  recordError(context: string, error: unknown): void;
  /** Forgets whose events they were, once the account is deleted. */
  forgetUser(): void;
}

let services: readonly AnalyticsService[] = [];

/** Analytics must never break the app, so a service that throws is only noted. */
function each(tell: (service: AnalyticsService) => void) {
  for (const service of services) {
    try {
      tell(service);
    } catch (error) {
      console.warn('Analytics:', error);
    }
  }
}

/** Until this is called, and in a build with no Firebase project, nothing is sent. */
export const startAnalytics = (started: readonly AnalyticsService[]) => void (services = started);

export const track = (name: string, parameters: EventParameters = {}) => each((service) => service.track(name, parameters));
export const trackScreen = (view: string, parameters: EventParameters = {}) => each((service) => service.trackScreen(`${view}_Appear`, parameters));
export const identify: AnalyticsService['identify'] = (user) => each((service) => service.identify(user));
export const setAnalyticsProperties = (properties: EventParameters) => each((service) => service.setProperties(properties));
export const recordError = (context: string, error: unknown) => each((service) => service.recordError(context, error));
export const forgetAnalyticsUser = () => each((service) => service.forgetUser());

/** Firebase's limits. */
const nameLength = 40;
const textLength = 100;
const parameterCount = 25;

/** Clipped, with underscores for spaces. */
const clean = (text: string, length: number) => [...text].slice(0, length).join('').replaceAll(' ', '_');
export const firebaseName = (name: string) => clean(name, nameLength);
const firebaseText = (value: string | number | boolean) => clean(String(value), textLength);

/** As Firebase takes them: names and text clipped, a boolean as 1 or 0, and no more than 25. */
export const firebaseParameters = (parameters: EventParameters): Record<string, string | number> =>
  Object.fromEntries(
    Object.entries(parameters)
      .flatMap(([key, value]): [string, string | number][] =>
        value === undefined ? [] : [[firebaseName(key), typeof value === 'boolean' ? Number(value) : typeof value === 'number' ? value : firebaseText(value)]],
      )
      .slice(0, parameterCount),
  );
