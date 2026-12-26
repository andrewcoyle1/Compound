import type { Metric } from '@/features/progress/metrics';
import type { SectionId } from '@/features/progress/sections';
import type { SettingsPageId } from '@/features/settings/pages';

/** An exercise's four views. */
export type ExerciseTab = 'about' | 'history' | 'charts' | 'records';

/** A screen a tab can push, and what it needs to know. */
export type Route =
  | { screen: 'weeklyReview'; week: string }
  | { screen: 'exercises' }
  | { screen: 'exerciseDetail'; exerciseId: string; opensOn?: ExerciseTab }
  | { screen: 'mealDetail'; mealId: string }
  | { screen: 'nutritionOverview'; day: string }
  | { screen: 'foods' }
  | { screen: 'foodDetail'; foodId: string }
  | { screen: 'recipes' }
  | { screen: 'recipeDetail'; recipeId: string }
  | { screen: 'progressSection'; section: SectionId }
  | { screen: 'metric'; metric: Metric }
  | { screen: 'metricData'; metric: Metric }
  | { screen: 'muscleBalance' }
  | { screen: 'profile' }
  | { screen: 'settings'; page?: SettingsPageId }
  | { screen: 'workoutHistory' }
  | { screen: 'workoutDetail'; sessionId: string };
