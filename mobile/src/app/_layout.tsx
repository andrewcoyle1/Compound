import { DarkTheme, DefaultTheme, Stack, ThemeProvider } from 'expo-router';
import { useState } from 'react';
import { useColorScheme } from 'react-native';

import { WorkoutProvider } from '@/features/workout/WorkoutProvider';
import { launchScenario, scenarioWorkout } from '@/sample/scenario';

export const unstable_settings = { anchor: '(tabs)' };

export default function RootLayout() {
  const isDark = useColorScheme() === 'dark';
  const [initial] = useState(() => scenarioWorkout(launchScenario(), Date.now()));
  return (
    <ThemeProvider value={isDark ? DarkTheme : DefaultTheme}>
      <WorkoutProvider initial={initial}>
        <Stack screenOptions={{ headerShown: false }}>
          <Stack.Screen name="(tabs)" />
          <Stack.Screen name="workout" options={{ presentation: 'fullScreenModal' }} />
        </Stack>
      </WorkoutProvider>
    </ThemeProvider>
  );
}
