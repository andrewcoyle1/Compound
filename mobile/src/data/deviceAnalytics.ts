import type { FirebaseApp } from '@react-native-firebase/app';
import { getAnalytics, logEvent, setUserId, setUserProperty } from '@react-native-firebase/analytics';
import { getCrashlytics, log, recordError, setAttribute, setUserId as setCrashUser } from '@react-native-firebase/crashlytics';
import { Mixpanel } from 'mixpanel-react-native';

import { type AnalyticsService, firebaseName, firebaseParameters } from './analytics';

const failed = (error: unknown) => console.warn('Analytics:', error);

/** Google's terms forbid personal data, so it never gets a name or an email. */
export function firebaseAnalytics(app: FirebaseApp): AnalyticsService {
  const analytics = getAnalytics(app);
  return {
    track: (name, parameters) => void logEvent(analytics, firebaseName(name), firebaseParameters(parameters)),
    trackScreen: (name) => void logEvent(analytics, 'screen_view', { firebase_screen: firebaseName(name), firebase_screen_class: firebaseName(name) }),
    identify(user) {
      void setUserId(analytics, user?.uid ?? null);
      if (user) void setUserProperty(analytics, 'uauth_is_anonymous', String(user.isAnonymous));
    },
    // Few are allowed, and Mixpanel has them.
    setProperties: () => undefined,
    recordError: () => undefined,
    forgetUser: () => undefined,
  };
}

/** Failures, each with what the user did before it. */
export function crashlytics(app: FirebaseApp): AnalyticsService {
  const reports = getCrashlytics(app);
  return {
    track: (name) => log(reports, name),
    trackScreen: (name) => log(reports, name),
    identify(user) {
      setCrashUser(reports, user?.uid ?? '').catch(failed);
      if (user) setAttribute(reports, 'uauth_is_anonymous', String(user.isAnonymous)).catch(failed);
    },
    setProperties: () => undefined,
    recordError(context, error) {
      log(reports, context);
      recordError(reports, error instanceof Error ? error : new Error(String(error)), context);
    },
    forgetUser: () => void setCrashUser(reports, '').catch(failed),
  };
}

/** The project the older apps send to. It keeps its data in the EU, which takes only events sent there. */
export function mixpanel(token: string, buildConfiguration: string): AnalyticsService {
  const client = new Mixpanel(token, true);
  client.init(false, { build_configuration: buildConfiguration, client: 'react_native' }, 'https://api-eu.mixpanel.com').catch(failed);
  const people = () => client.getPeople();
  return {
    track: (name, parameters) => client.track(name, parameters),
    trackScreen: (name, parameters) => client.track(name, parameters),
    identify(user) {
      if (!user) return client.reset();
      client.identify(user.uid).catch(failed);
      people().set({ uauth_is_anonymous: user.isAnonymous, ...(user.name && { $name: user.name }), ...(user.email && { $email: user.email }) });
    },
    setProperties: (properties) => people().set(properties),
    recordError: () => undefined,
    forgetUser: () => people().deleteUser(),
  };
}
