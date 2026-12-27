import type { Route, Sheet } from './routes';

/** What each screen and sheet is called in analytics: the older apps' name where they have it. */
export const screenNames: Record<Route['screen'], string> = {
  weeklyReview: 'WeeklyReviewView', exercises: 'ExercisesView', exerciseDetail: 'ExerciseModelDetailView', workouts: 'WorkoutsView', workoutPlan: 'WorkoutTemplateDetailView',
  mesocycles: 'TrainingProgramLibraryView', prebuiltMesocycle: 'PrebuiltProgramDetailView', macrocycles: 'MacrocyclesView',
  mealDetail: 'MealDetailView', mealItemAmount: 'MealItemAmountView', nutritionOverview: 'NutritionOverviewView', foods: 'IngredientsView', foodDetail: 'FoodDetailView',
  recipes: 'RecipesView', recipeDetail: 'RecipeDetailView',
  progressSection: 'AnalyticsSectionView', metric: 'MetricDetailView', metricData: 'MetricDataView', muscleBalance: 'MuscleBalanceView',
  progressPhotos: 'ProgressPhotosView', comparePhotos: 'ComparePhotosView',
  profile: 'SocialProfileView', person: 'SocialProfileView', people: 'FollowersListView', notifications: 'NotificationsView', challenge: 'ChallengeDetailView',
  sharedItem: 'SharedItemView', comments: 'CommentsView', coachChat: 'CoachView', coachChats: 'CoachChatsView', paywall: 'PaywallView',
  settings: 'ProfileView', licence: 'LicenseView', gymProfiles: 'GymProfilesView', gym: 'GymProfileView', gymEquipment: 'GymEquipmentView',
  workoutHistory: 'WorkoutHistoryView', workoutDetail: 'WorkoutSessionDetailView',
};
export const sheetNames: Record<Sheet['sheet'], string> = {
  logWeight: 'LogWeightView', logMeasurement: 'LogMeasurementView', timelineActions: 'TimelineActionsView', checkIn: 'CheckInView', coach: 'CoachView', paywall: 'PaywallView',
  weightGoal: 'WeightGoalView', dietPlan: 'DietView', editProfile: 'AccountView', weeklyGoal: 'WeeklyGoalView', newChallenge: 'CreateChallengeView', inviteCode: 'InviteCodeView',
  importProgram: 'ImportProgramView', sendToFriends: 'ShareToFollowerView', report: 'ReportFlow',
};

/** Those the router shows: the tabs, and what covers them. */
export const pathNames: Partial<Record<string, string>> = {
  '/': 'TodayView', '/training': 'TrainingView', '/nutrition': 'NutritionView', '/progress': 'AnalyticsView', '/social': 'SocialView',
  '/workout': 'WorkoutTrackerView', '/meal': 'AddMealView', '/subscribe': 'SubscriptionInfoView', '/sign-in': 'SignInView',
  '/onboarding/account': 'NamePhotoView', '/onboarding/disclaimer': 'HealthDisclaimerView', '/onboarding/goal': 'OverarchingObjectiveView', '/onboarding/gym': 'CreateGymProfileView',
  '/onboarding/program': 'CreateProgramView', '/onboarding/diet': 'DietView',
};

/** Which one of several, where one name covers them. Never an id, which could be a person's. */
export function screenParameters(route: Route): Record<string, string> | undefined {
  switch (route.screen) {
    case 'settings':
      return route.page && { page: route.page };
    case 'metric':
    case 'metricData':
      return { metric: route.metric.of };
    case 'progressSection':
      return { section: route.section };
    case 'people':
      return { list: route.list };
    default:
      return undefined;
  }
}
