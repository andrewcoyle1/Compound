import type { ReactNode } from 'react';

import { EditProfileSheet } from '@/features/account/EditProfileSheet';
import { WeeklyGoalSheet } from '@/features/account/WeeklyGoalSheet';
import { LogMeasurementSheet, LogWeightSheet } from '@/features/body/LogBodySheet';
import { CheckInSheet } from '@/features/checkIn/CheckInSheet';
import { WeightGoalSheet } from '@/features/goal/WeightGoalSheet';
import { CoachChatsScreen } from '@/features/coach/CoachChatsScreen';
import { CoachScreen } from '@/features/coach/CoachScreen';
import { GymEquipmentScreen } from '@/features/gyms/GymEquipmentScreen';
import { GymProfilesScreen } from '@/features/gyms/GymProfilesScreen';
import { GymScreen } from '@/features/gyms/GymScreen';
import { OthersWorkoutScreen, WorkoutDetailScreen } from '@/features/history/WorkoutDetailScreen';
import { WorkoutHistoryScreen } from '@/features/history/WorkoutHistoryScreen';
import { ExerciseDetailScreen } from '@/features/library/ExerciseDetailScreen';
import { ExercisesScreen } from '@/features/library/ExercisesScreen';
import { WorkoutPlanScreen } from '@/features/library/WorkoutPlanScreen';
import { WorkoutsScreen } from '@/features/library/WorkoutsScreen';
import { DietPlanSheet } from '@/features/nutrition/DietPlanSheet';
import { FoodDetailScreen } from '@/features/nutrition/FoodDetailScreen';
import { FoodsScreen, RecipesScreen } from '@/features/nutrition/FoodLibraryScreens';
import { MealDetailScreen } from '@/features/nutrition/MealDetailScreen';
import { MealItemAmountScreen } from '@/features/nutrition/MealItemAmountScreen';
import { NutritionOverviewScreen } from '@/features/nutrition/NutritionOverviewScreen';
import { RecipeDetailScreen } from '@/features/nutrition/RecipeDetailScreen';
import { TimelineActionsSheet } from '@/features/nutrition/TimelineActionsSheet';
import { MacrocyclesScreen } from '@/features/programs/MacrocyclesScreen';
import { MesocyclesScreen } from '@/features/programs/MesocyclesScreen';
import { PrebuiltMesocycleScreen } from '@/features/programs/PrebuiltMesocycleScreen';
import { MetricDataScreen, MetricScreen } from '@/features/progress/MetricScreen';
import { MuscleBalanceScreen } from '@/features/progress/MuscleBalanceScreen';
import { ComparePhotosScreen } from '@/features/progressPhotos/ComparePhotosScreen';
import { ProgressPhotosScreen } from '@/features/progressPhotos/ProgressPhotosScreen';
import { ProgressSectionScreen } from '@/features/progress/ProgressSectionScreen';
import { LicencePage } from '@/features/settings/InformationPages';
import { SettingsScreen } from '@/features/settings/SettingsScreen';
import { ChallengeScreen } from '@/features/challenges/ChallengeScreen';
import { NewChallengeSheet } from '@/features/challenges/NewChallengeSheet';
import { NotificationsScreen } from '@/features/notifications/NotificationsScreen';
import { ImportProgramSheet } from '@/features/importProgram/ImportProgramSheet';
import { SendToFriendsSheet } from '@/features/sharing/SendToFriends';
import { SharedItemScreen } from '@/features/sharing/SharedItemScreen';
import { PaywallScreen } from '@/features/paywall/PaywallScreen';
import { CommentsScreen } from '@/features/social/CommentsScreen';
import { InviteCodeSheet } from '@/features/social/InviteCodeSheet';
import { PeopleScreen } from '@/features/social/PeopleScreen';
import { PersonScreen } from '@/features/social/PersonScreen';
import { ProfileScreen } from '@/features/social/ProfileScreen';
import { ReportSheet } from '@/features/social/ReportSheet';
import { WeeklyReviewScreen } from '@/features/today/WeeklyReviewScreen';

import type { TabName } from '@/features/notifications/links';
import { LeaveSheet } from '@/leaveSheet';
import { CloseBar, NavigationScreens, NavigationTab, type SheetClose, SheetPresenter } from './navigation';
import type { Route, Sheet } from './routes';

/** Every screen a tab can push. */
function render(route: Route): ReactNode {
  switch (route.screen) {
    case 'weeklyReview':
      return <WeeklyReviewScreen week={route.week} />;
    case 'exercises':
      return <ExercisesScreen isCreating={route.isCreating} step={route.step} />;
    case 'exerciseDetail':
      return <ExerciseDetailScreen exerciseId={route.exerciseId} opensOn={route.opensOn} />;
    case 'workouts':
      return <WorkoutsScreen isCreating={route.isCreating} />;
    case 'workoutPlan':
      return <WorkoutPlanScreen {...route} />;
    case 'mesocycles':
      return <MesocyclesScreen isCreating={route.isCreating} />;
    case 'prebuiltMesocycle':
      return <PrebuiltMesocycleScreen mesocycleId={route.mesocycleId} />;
    case 'macrocycles':
      return <MacrocyclesScreen isCreating={route.isCreating} opens={route.opens} />;
    case 'mealDetail':
      return <MealDetailScreen mealId={route.mealId} />;
    case 'mealItemAmount':
      return <MealItemAmountScreen mealId={route.mealId} itemId={route.itemId} />;
    case 'nutritionOverview':
      return <NutritionOverviewScreen day={route.day} />;
    case 'foods':
      return <FoodsScreen isCreating={route.isCreating} />;
    case 'foodDetail':
      return <FoodDetailScreen foodId={route.foodId} />;
    case 'recipes':
      return <RecipesScreen isCreating={route.isCreating} />;
    case 'recipeDetail':
      return <RecipeDetailScreen recipeId={route.recipeId} />;
    case 'progressSection':
      return <ProgressSectionScreen section={route.section} />;
    case 'metric':
      return <MetricScreen metric={route.metric} />;
    case 'metricData':
      return <MetricDataScreen metric={route.metric} />;
    case 'muscleBalance':
      return <MuscleBalanceScreen />;
    case 'progressPhotos':
      return <ProgressPhotosScreen />;
    case 'comparePhotos':
      return <ComparePhotosScreen {...route} />;
    case 'profile':
      return <ProfileScreen />;
    case 'person':
      return <PersonScreen userId={route.userId} />;
    case 'people':
      return <PeopleScreen list={route.list} userId={route.userId} />;
    case 'notifications':
      return <NotificationsScreen />;
    case 'challenge':
      return <ChallengeScreen challengeId={route.challengeId} />;
    case 'sharedItem':
      return <SharedItemScreen shareId={route.shareId} />;
    case 'comments':
      return <CommentsScreen sessionId={route.sessionId} authorId={route.authorId} />;
    case 'coachChat':
      return <CoachScreen about={route.about} chatId={route.chatId} />;
    case 'coachChats':
      return <CoachChatsScreen about={route.about} />;
    case 'paywall':
      return <PaywallScreen isOnboarding={route.isOnboarding} />;
    case 'settings':
      return <SettingsScreen page={route.page} />;
    case 'licence':
      return <LicencePage id={route.id} />;
    case 'gymProfiles':
      return <GymProfilesScreen />;
    case 'gym':
      return <GymScreen {...route} />;
    case 'gymEquipment':
      return <GymEquipmentScreen gymId={route.gymId} list={route.list} itemId={route.itemId} />;
    case 'workoutHistory':
      return <WorkoutHistoryScreen />;
    case 'workoutDetail':
      return route.authorId ? <OthersWorkoutScreen sessionId={route.sessionId} authorId={route.authorId} /> : <WorkoutDetailScreen sessionId={route.sessionId} editing={route.editing} />;
  }
}

function renderSheet(sheet: Sheet, closeThen: SheetClose): ReactNode {
  // A button may pass its event.
  const onClose = () => closeThen();
  switch (sheet.sheet) {
    case 'logWeight':
      return <LogWeightSheet onClose={onClose} />;
    case 'logMeasurement':
      return <LogMeasurementSheet site={sheet.site} onClose={onClose} />;
    case 'timelineActions':
      return <TimelineActionsSheet day={sheet.day} onClose={onClose} />;
    case 'checkIn':
      return (
        <SheetPresenter renderSheet={renderSheet}>
          <CheckInSheet week={new Date(sheet.week)} onClose={onClose} />
        </SheetPresenter>
      );
    case 'coach':
      return (
        <LeaveSheet value={closeThen}>
          <ScreenSheet route={{ screen: 'coachChat', about: sheet.about }} onClose={onClose} />
        </LeaveSheet>
      );
    case 'paywall':
      return (
        <LeaveSheet value={closeThen}>
          <ScreenSheet route={{ screen: 'paywall' }} onClose={onClose} />
        </LeaveSheet>
      );
    case 'weightGoal':
      return <WeightGoalSheet isEditing={sheet.isEditing} opensOn={sheet.opensOn} onClose={onClose} />;
    case 'dietPlan':
      return <DietPlanSheet opensOnPlan={sheet.opensOnPlan} onClose={onClose} />;
    case 'editProfile':
      return <EditProfileSheet opensOn={sheet.opensOn} onClose={onClose} />;
    case 'weeklyGoal':
      return <WeeklyGoalSheet onClose={onClose} />;
    case 'newChallenge':
      return <NewChallengeSheet onClose={onClose} />;
    case 'importProgram':
      return <ImportProgramSheet opens={sheet.opens} onSaved={sheet.onSaved} onClose={closeThen} />;
    case 'sendToFriends':
      return <SendToFriendsSheet plan={sheet.plan} onClose={onClose} />;
    case 'inviteCode':
      return <InviteCodeSheet code={sheet.code} onClose={onClose} />;
    case 'report':
      return <ReportSheet {...sheet} onClose={onClose} />;
  }
}

type TabProps = { name?: TabName; isDashboard?: boolean; children: ReactNode; opens?: Route; opensSheet?: Sheet };

/** A tab whose screens can push any other. */
export const Tab = ({ name, isDashboard, children, opens, opensSheet }: TabProps) => (
  <NavigationTab name={name} isDashboard={isDashboard} render={render} renderSheet={renderSheet} opens={opens} opensSheet={opensSheet}>
    {children}
  </NavigationTab>
);

/** A sheet whose screens can push any other. */
export const SheetScreens = ({ children }: { children: ReactNode }) => (
  <NavigationScreens render={render} renderSheet={renderSheet}>
    {children}
  </NavigationScreens>
);

/** Any screen in a sheet of its own. */
export const ScreenSheet = ({ route, onClose }: { route: Route; onClose: () => void }) => (
  <SheetScreens>
    <CloseBar onClose={onClose}>{render(route)}</CloseBar>
  </SheetScreens>
);
