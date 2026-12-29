import { useLocalSearchParams } from 'expo-router';

import { type OpeningSheet, WorkoutScreen } from '@/features/workout/WorkoutScreen';

export { CoverError as ErrorBoundary } from '@/ScreenError';

export default function Workout() {
  const { opens } = useLocalSearchParams<{ opens?: OpeningSheet }>();
  return <WorkoutScreen opens={opens} />;
}
