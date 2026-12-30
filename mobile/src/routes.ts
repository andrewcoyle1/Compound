import type { CoachContext } from '@/data/coach';
import type { StackList, WeightList } from '@/features/gyms/gym';
import type { Site } from '@/features/progress/body';
import type { Metric } from '@/features/progress/metrics';
import type { SectionId } from '@/features/progress/sections';
import type { SettingsPageId } from '@/features/settings/pages';
import type { PickedFile } from '@/features/importProgram/importProgram';
import type { SharedPlan } from '@/features/sharing/sharing';
import type { Report } from '@/models/social';
import type { EquipmentRef } from '@/models/training';

/** An exercise's four views. */
export type ExerciseTab = 'about' | 'history' | 'charts' | 'records';

/** A screen a tab can push, and what it needs to know. */
export type Route =
  | { screen: 'weeklyReview'; week: string }
  | { screen: 'exercises'; isCreating?: boolean; step?: 'muscles' | 'equipment' | 'details' }
  | { screen: 'exerciseDetail'; exerciseId: string; opensOn?: ExerciseTab }
  | { screen: 'workouts'; isCreating?: boolean }
  /** A planned workout. `microcycle`, from 1, is the one it was opened from; `isPreview` is a day that can't be started there. `editing` opens the editor over it. */
  | { screen: 'workoutPlan'; workoutId: string; mesocycleId?: string; microcycle?: number; isPreview?: boolean; editing?: { exerciseId?: string } }
  | { screen: 'mesocycles'; isCreating?: boolean }
  | { screen: 'prebuiltMesocycle'; mesocycleId: string }
  | { screen: 'macrocycles'; isCreating?: boolean; opens?: string }
  | { screen: 'mealDetail'; mealId: string; /** Its card on the Nutrition tab, which the page opens out of. */ opensFrom?: 'plate' }
  | { screen: 'mealItemAmount'; mealId: string; itemId: string }
  | { screen: 'nutritionOverview'; day: string }
  /** The user's foods, or recipes. `isCreating` opens the form for a new one. */
  | { screen: 'foods'; isCreating?: boolean }
  | { screen: 'foodDetail'; foodId: string }
  | { screen: 'recipes'; isCreating?: boolean }
  | { screen: 'recipeDetail'; recipeId: string }
  | { screen: 'progressSection'; section: SectionId }
  | { screen: 'metric'; metric: Metric }
  | { screen: 'metricData'; metric: Metric }
  | { screen: 'muscleBalance' }
  | { screen: 'progressPhotos' }
  /** Two progress photos, by id. */
  | { screen: 'comparePhotos'; before: string; after: string; opensOn?: 'slider' }
  | { screen: 'profile' }
  /** Someone else's page. */
  | { screen: 'person'; userId: string }
  /** `mutual` is whom the user and this person both follow. */
  | { screen: 'people'; list: 'followers' | 'following' | 'mutual'; userId: string }
  | { screen: 'notifications' }
  | { screen: 'challenge'; challengeId: string }
  | { screen: 'sharedItem'; shareId: string }
  | { screen: 'comments'; sessionId: string; authorId: string }
  /** The coach's chat today, or on another day. `about` is what it was opened from. */
  | { screen: 'coachChat'; about: CoachContext; chatId?: string }
  | { screen: 'coachChats'; about: CoachContext }
  /** In onboarding it is held open until there is a subscription. */
  | { screen: 'paywall'; isOnboarding?: boolean }
  | { screen: 'settings'; page?: SettingsPageId }
  /** One package's license. */
  | { screen: 'licence'; id: string }
  | { screen: 'gymProfiles' }
  /** `only` is the equipment to show, with a title for it: an exercise's, from a workout. */
  | { screen: 'gym'; gymId: string; isNew?: boolean; only?: { title: string; equipment: EquipmentRef[] } }
  | { screen: 'gymEquipment'; gymId: string; list: WeightList | StackList; itemId: string }
  | { screen: 'workoutHistory' }
  /** `authorId` is given for someone else's, which can only be read. */
  | { screen: 'workoutDetail'; sessionId: string; authorId?: string; editing?: 'workout' | 'start' | 'duration' };

/** A sheet any screen can open over its tab. `week` is when the week checked in on began. */
export type Sheet =
  | { sheet: 'logWeight' }
  | { sheet: 'logMeasurement'; site: Site }
  | { sheet: 'timelineActions'; day: string }
  | { sheet: 'checkIn'; week: number }
  | { sheet: 'coach'; about: CoachContext }
  | { sheet: 'paywall' }
  /** `isEditing` changes the running goal; without it a new one starts. */
  | { sheet: 'weightGoal'; isEditing?: boolean; opensOn?: 'target' | 'rate' | 'summary' }
  | { sheet: 'dietPlan'; opensOnPlan?: boolean }
  | { sheet: 'editProfile'; opensOn?: 'username' }
  | { sheet: 'weeklyGoal' }
  | { sheet: 'newChallenge' }
  | { sheet: 'inviteCode'; code?: string }
  | { sheet: 'importProgram'; opens?: PickedFile; /** Once the sheet is gone. */ onSaved: (macrocycleId: string) => void }
  | { sheet: 'sendToFriends'; plan: SharedPlan }
  | { sheet: 'report'; type: Report['targetType']; id: string; authorId: string };
