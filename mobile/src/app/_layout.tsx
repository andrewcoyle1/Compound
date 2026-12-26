import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { useColorScheme } from 'react-native';

import { LiveProvider } from '@/data/LiveProvider';
import { SessionProvider, useSession } from '@/features/auth/SessionProvider';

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

/** The app once the profile is read; until then the sign-in screen, or the wait for it. */
function Screens() {
  const { session, store } = useSession();
  const { status } = session;
  const user = session.status === 'ready' ? { uid: session.user.uid, profile: session.profile } : undefined;
  return (
    <LiveProvider user={user} store={store}>
      <Stack screenOptions={{ headerShown: false }}>
        <Stack.Protected guard={status === 'ready'}>
          <Stack.Screen name="(tabs)" />
          <Stack.Screen name="workout" options={{ presentation: 'fullScreenModal' }} />
          <Stack.Screen name="meal" options={{ presentation: 'fullScreenModal' }} />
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
