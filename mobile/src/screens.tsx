import type { ReactNode } from 'react';

import { WorkoutDetailScreen } from '@/features/history/WorkoutDetailScreen';
import { WorkoutHistoryScreen } from '@/features/history/WorkoutHistoryScreen';
import { WeeklyReviewScreen } from '@/features/today/WeeklyReviewScreen';

import { NavigationTab, type Route } from './navigation';

/** Every screen a tab can push. */
function render(route: Route): ReactNode {
  switch (route.screen) {
    case 'weeklyReview':
      return <WeeklyReviewScreen week={route.week} />;
    case 'workoutHistory':
      return <WorkoutHistoryScreen />;
    case 'workoutDetail':
      return <WorkoutDetailScreen sessionId={route.sessionId} />;
  }
}

/** A tab whose screens can push any other. */
export const Tab = ({ children, opens }: { children: ReactNode; opens?: Route }) => (
  <NavigationTab render={render} opens={opens}>
    {children}
  </NavigationTab>
);
