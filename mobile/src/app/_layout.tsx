import { DarkTheme, DefaultTheme, Stack, ThemeProvider, usePathname } from 'expo-router';
import { useEffect } from 'react';
import { useColorScheme } from 'react-native';

import { LiveProvider } from '@/data/LiveProvider';
import { trackScreen } from '@/data/analytics';
import { SessionProvider, useSession } from '@/features/auth/SessionProvider';
import { onboardingStep, onboardingSteps } from '@/features/onboarding/onboarding';
import { needsSubscription } from '@/features/paywall/premium';
import { pathNames } from '@/screenNames';

export { ScreenError as ErrorBoundary } from '@/ScreenError';

export const unstable_settings = { anchor: '(tabs)' };

export default function RootLayout() {
  const isDark = useColorScheme() === 'dark';
  return (
    <ThemeProvider value={isDark ? DarkTheme : DefaultTheme}>
      <SessionProvider>
        <Screens />
      </SessionProvider>
    </ThemeProvider>
  );
}

/** The app once the profile is read and set up; until then the sign-in screen, the wait for it, or the step of onboarding it is at. */
function Screens() {
  const { session, store, premium } = useSession();
  const { status } = session;
  const step = session.status === 'ready' ? onboardingStep(session.profile) : undefined;
  const mustSubscribe = session.status === 'ready' && needsSubscription(premium, step !== undefined);
  const view = pathNames[usePathname()];
  useEffect(() => {
    if (view) trackScreen(view);
  }, [view]);
  const user = session.status === 'ready' ? { uid: session.user.uid, profile: session.profile } : undefined;
  return (
    <LiveProvider user={user} store={store}>
      <Stack screenOptions={{ headerShown: false }}>
        <Stack.Protected guard={status === 'ready' && !step && !mustSubscribe}>
          <Stack.Screen name="(tabs)" />
          <Stack.Screen name="workout" options={{ presentation: 'fullScreenModal' }} />
          {/* Over the screen it opened from, whose card at the foot it takes on: the logger's own page rises behind that. */}
          <Stack.Screen name="meal" options={{ presentation: 'transparentModal', animation: 'fade' }} />
        </Stack.Protected>
        {onboardingSteps.map((name) => (
          <Stack.Protected key={name} guard={step === name && !mustSubscribe}>
            <Stack.Screen name={`onboarding/${name}`} options={{ animation: 'fade' }} />
          </Stack.Protected>
        ))}
        <Stack.Protected guard={mustSubscribe}>
          <Stack.Screen name="subscribe" options={{ animation: 'fade' }} />
        </Stack.Protected>
        <Stack.Protected guard={status === 'signedOut'}>
          <Stack.Screen name="sign-in" options={{ animation: 'fade' }} />
        </Stack.Protected>
        <Stack.Protected guard={status === 'loading' || status === 'failed'}>
          <Stack.Screen name="launch" options={{ animation: 'fade' }} />
        </Stack.Protected>
      </Stack>
    </LiveProvider>
  );
}
