# React Native parity

Every screen and platform feature of the Flutter app, in the order they are ported. The names are
those of [the Flutter table](../flutter/parity.md), which says where each one lives in `app/lib/`.
A screen is **done** when it does what Flutter's does, passes its tests and works offline.
**Partial** names what is missing.

As of 26 Dec 2026, of 198 screens: 1 done, 15 partial, 179 to do, 3 dropped.

## Repairs

Where this app differs from Flutter on purpose, because Flutter's behavior was a bug or got in the
user's way (owner, 26 Dec 2026: "spot bugs/ bad ux as you go and repair in the same pass"). The
Flutter app keeps its behavior.

| Screen | In Flutter | Here |
|---|---|---|
| Today | Left open overnight, it stayed on yesterday until something was logged | The day follows the clock, and is checked when the app comes back to the front (`useNow`) |
| Today | A new account was told "Weekly Check-In Ready" with nothing to review | The check-in waits until a diet plan has run into a second week (`dueCheckIn`) |
| Today | The weigh-in row said "this week" about a change that could be months old | The change shows only when the latest weigh-in is less than a week old (`weighIn`) |
| Today | A failed load was a dead end | It has a Try Again button (`live.retry`) |
| Today | The workout card said "No Active Mesocycle" for a moment before the programs arrived | The screen waits for everything the day needs |
| Today | The step goal could only be changed by a long press that nothing pointed to | The line under the list is a menu as well |
| Today | A week of only rest days or deleted workouts counted as ready to review | It needs a finished workout or a meal (`hasWeekToReview`) |
| Weekly review | "Your weekly review is ready" opened the week under way, except on its first day | It opens the week that is ready |
| Weekly review | Midweek it said "2 more sessions would have hit your goal" | Until the week is over it says "2 more sessions to hit your goal" (`takeaway`) |
| Weekly review | A meal logged for a day counted toward the day it was saved, if that was in another week | It counts toward the day it was logged for |
| Workout history | Deleted workouts still showed | They don't (`finishedWorkouts`) |
| Workout history | Every workout was built at once | Fifteen at a time as the list is scrolled |
| Workout detail | A set that was planned but never done looked like one that was | Only finished sets are listed, as the set count already did |
| Workout detail | A bodyweight set read "0 kg × 12 reps", and a timed exercise "3 sets · 0 kg volume" | "12 reps" and "3 sets" |
| Today | People the user had blocked took up places among the 30 followed live | They are left out first (`followedIds`) |

## Step 2: read-only screens

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| TabBar | TabBar | partial | Five native tabs, each with its own stack; three still say they are not built |
| Today | Today | partial | `features/today/`, live. Not yet: iPad's two columns, and the screens its rows open that are listed below |
| Today | WeeklyReview | partial | `features/today/WeeklyReviewScreen.tsx`. Not yet: Share, Ask Coach and the Strava section |
| Training | Training | partial | `features/programs/TrainingScreen.tsx`: the library, of which only the history opens |
| Training | TodaysWorkoutCard | partial | `features/programs/TodaysWorkoutCard.tsx`. Not yet: Skip, Repeat and Choose Mesocycle, which wait for programs; targets come from the plan, not the last workout |
| Training | WorkoutStreak | partial | `features/today/StreakCard.tsx`, on Today |
| Training | ExerciseModelDetail | todo |  |
| Training | Exercises | todo |  |
| Training | ActiveMesocycle | todo |  |
| Training | MesocycleIcon | todo |  |
| Training | Macrocycles | todo |  |
| Training | MacrocycleDetail | todo |  |
| Training | MesocycleLibrary | todo |  |
| Training | InactiveMesocycle | todo |  |
| Training | MesocycleDisclosureGroup | todo |  |
| Training | PrebuiltMesocycleDetail | todo |  |
| Training | WorkoutHistory | done | `features/history/WorkoutHistoryScreen.tsx` |
| Training | WorkoutSessionDetail | partial | `features/history/WorkoutDetailScreen.tsx`, read only. Not yet: editing, deleting, sharing, Ask Coach, Strava, and other people's workouts |
| Training | WeeklyTargets | todo |  |
| Training | WorkoutTemplateDetail | todo |  |
| Training | Workouts | todo |  |
| Nutrition | Nutrition | todo |  |
| Nutrition | MealHourHeader | todo |  |
| Nutrition | Foods | todo |  |
| Nutrition | FoodDetail | todo |  |
| Nutrition | MealDetail | todo |  |
| Nutrition | FoodLibrary | todo |  |
| Nutrition | NutritionOverview | todo |  |
| Nutrition | Recipes | todo |  |
| Nutrition | RecipeDetail | todo |  |
| Analytics | Analytics | todo |  |
| Analytics | BodyMetrics | todo |  |
| Analytics | ScaleWeight | todo |  |
| Analytics | ExerciseAnalytics | todo |  |
| Analytics | ExerciseDetail | todo |  |
| Analytics | FoodLoggingConsistency | todo |  |
| Analytics | Habits | todo |  |
| Analytics | InsightsAndAnalytics | todo |  |
| Analytics | EnergyBalance | todo |  |
| Analytics | ExpenditureDetail | todo |  |
| Analytics | GoalProgress | todo |  |
| Analytics | MuscleGroupDetail | todo |  |
| Analytics | Steps | todo |  |
| Analytics | WeightTrend | todo |  |
| Analytics | Workout | todo |  |
| Analytics | MuscleBalance | todo |  |
| Analytics | MuscleGroups | todo |  |
| Analytics | NutritionAnalytics | todo |  |
| Analytics | NutritionMetricDetail | todo |  |
| Analytics | NutritionTargetChart | todo |  |
| Analytics | ProgressCarousel | todo |  |
| Analytics | WeighInConsistency | todo |  |
| Analytics | WorkoutConsistency | todo |  |
| Profile | Settings | todo |  |
| Profile | About | todo |  |
| Profile | Licences | todo |  |
| Profile | Legal | todo |  |
| Profile | MethodsAndSources | todo |  |
| Components | CalendarHeader | todo |  |
| Components | Calendar | todo |  |
| Components | AuthorHeader | todo |  |

## Step 3: first writes

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| Training | TrainingAccessory | partial | `features/workout/WorkoutAccessory.tsx`, over the tab bar |
| Training | ExerciseTracker | partial | as WorkoutTracker |
| Training | ExerciseSettings | todo |  |
| Training | SetTrackerRow | partial | as WorkoutTracker |
| Training | PlateCalculator | todo |  |
| Training | SetKeyboard | partial | as WorkoutTracker |
| Training | SwapExercisePicker | todo |  |
| Training | WorkoutExerciseEquipmentSheet | todo |  |
| Training | WorkoutNotes | todo |  |
| Training | WorkoutTracker | partial | `features/workout/`, on one sample workout; nothing is saved |
| Training | ExercisesPicker | todo |  |
| Nutrition | CheckIn | todo |  |
| Nutrition | MealAccessory | todo |  |
| Nutrition | AddMeal | todo |  |
| Nutrition | IngredientAmount | todo |  |
| Nutrition | MealItemAmountView | todo |  |
| Nutrition | NutritionLibraryPicker | todo |  |
| Nutrition | FoodItemQuickAdd | todo |  |
| Nutrition | FoodItemSearch | todo |  |
| Nutrition | RecipeAmount | todo |  |
| Nutrition | TimelineActions | todo |  |
| Analytics | LogMeasurement | todo |  |
| Analytics | LogWeight | todo |  |

## Step 4: everything else

| Area | Screen | Status | React Native (`mobile/src/`) |
|---|---|---|---|
| Training | CreateExercise | todo |  |
| Training | EquipmentPicker | todo |  |
| Training | ExerciseEquipment | todo |  |
| Training | ExerciseSave | todo |  |
| Training | FinalExerciseDetails | todo |  |
| Training | MuscleGroupPicker | todo |  |
| Training | ExerciseListBuilder | todo |  |
| Training | CreateMesocycle | todo |  |
| Training | EditDayOrder | todo |  |
| Training | EditDeload | todo |  |
| Training | EditMesocycleColourIcon | todo |  |
| Training | MesocycleDesign | todo |  |
| Training | MesocycleSettings | todo |  |
| Training | NameMesocycle | todo |  |
| Training | RenameWorkoutTemplateModel | todo |  |
| Training | ImportProgram | todo |  |
| Training | ChooseGymProfile | todo |  |
| Training | DefineWorkout | todo |  |
| Training | DefineWorkoutWrapper | todo |  |
| Training | NameWorkout | todo |  |
| Training | SetTarget | todo |  |
| Nutrition | IngredientListBuilder | todo |  |
| Nutrition | RecipeListBuilder | todo |  |
| Nutrition | CreateFood | todo |  |
| Nutrition | FoodDefinition | todo |  |
| Nutrition | FoodPackaging | todo |  |
| Nutrition | PortionDefinition | todo |  |
| Nutrition | BarcodeScanner | todo |  |
| Nutrition | FoodPhotoScanner | todo |  |
| Nutrition | MealDescribe | todo |  |
| Nutrition | CreateRecipe | todo |  |
| Nutrition | RecipeIngredientAmount | todo |  |
| Nutrition | RecipePreparation | todo |  |
| Nutrition | RecipeStart | todo |  |
| Analytics | ProgressPhotos | todo |  |
| Profile | AppIcon | todo |  |
| Profile | EditProfile | todo |  |
| Profile | DeleteAccount | todo |  |
| Profile | EditUsername | todo |  |
| Profile | CustomiseAnalytics | todo |  |
| Profile | Integrations | todo |  |
| Profile | Siri | todo |  |
| Profile | Units | todo |  |
| Profile | ExpenditureSettings | todo |  |
| Profile | FoodLogSettings | todo |  |
| Profile | FavouriteMeasurements | todo |  |
| Profile | LoggerBanner | todo |  |
| Profile | LoggerFoodTiles | todo |  |
| Profile | TimelineFoodTiles | todo |  |
| Profile | StrategySettings | todo |  |
| Profile | ExerciseAssessment | dropped | As in Flutter |
| Profile | GymProfiles | todo |  |
| Profile | GymProfile | todo |  |
| Profile | AddGymMachine | todo |  |
| Profile | CreateGymProfile | todo |  |
| Profile | EditBand | todo |  |
| Profile | AddBand | todo |  |
| Profile | EditBodyWeight | todo |  |
| Profile | AddBodyWeight | todo |  |
| Profile | EditFixedWeightBar | todo |  |
| Profile | AddFixedWeightBar | todo |  |
| Profile | EditFreeWeight | todo |  |
| Profile | AddFreeWeight | todo |  |
| Profile | EditLoadableAccessory | todo |  |
| Profile | EditLoadableBar | todo |  |
| Profile | AddLoadableBar | todo |  |
| Profile | EditPlateLoadedMachine | todo |  |
| Profile | EditStackMachine | todo |  |
| Profile | AddWeightStack | todo |  |
| Profile | EditWeightRange | todo |  |
| Profile | WorkoutSettings | todo |  |
| Profile | RestTimerSettings | todo |  |
| Profile | TimerDuration | todo |  |
| Profile | SmartProgressionSettings | todo |  |
| Profile | Tutorials | dropped | As in Flutter |
| AppView | App | partial | Sign-in and the profile gate (`features/auth/SessionProvider.tsx`) |
| Onboarding | Welcome | todo |  |
| Onboarding | Auth | partial | `features/auth/SignInScreen.tsx`: Apple and Google. Not tried against a real project |
| Onboarding | Subscription | todo |  |
| Onboarding | NamePhoto | todo |  |
| Onboarding | Gender | todo |  |
| Onboarding | DateOfBirth | todo |  |
| Onboarding | Height | todo |  |
| Onboarding | Weight | todo |  |
| Onboarding | ExerciseFrequency | todo |  |
| Onboarding | Activity | todo |  |
| Onboarding | Expenditure | todo |  |
| Onboarding | HealthDisclaimer | todo |  |
| Onboarding | OverarchingObjective | todo |  |
| Onboarding | TargetWeight | todo |  |
| Onboarding | WeightRate | todo |  |
| Onboarding | GoalSummary | todo |  |
| Onboarding | CustomisingDietProgram | todo |  |
| Onboarding | PreferredDiet | todo |  |
| Onboarding | CalorieFloor | todo |  |
| Onboarding | CalorieDistribution | todo |  |
| Onboarding | ProteinIntake | todo |  |
| Onboarding | DietPlan | todo |  |
| Onboarding | OnboardingCompleted | dropped | As in Flutter |
| Paywalls | Paywall | todo |  |
| Social | Social | todo |  |
| Social | WeeklyGoal | todo |  |
| Social | SocialProfile | todo |  |
| Social | FollowersList | todo |  |
| Social | WorkoutSessionRow | partial | `features/history/WorkoutSummary.tsx`. Not yet: the author, likes, comments and the menu |
| Social | Comments | todo |  |
| Sharing | ShareToFollower | todo |  |
| Sharing | SharedItem | todo |  |
| Challenges | ChallengeDetail | todo |  |
| Challenges | CreateChallenge | todo |  |
| Coach | Coach | todo |  |
| Notifications | Notifications | todo |  |
| Notifications | NotificationSettings | todo |  |
| DevSettings | DevSettings | todo |  |

## Platform features

| Feature | Status | React Native (`mobile/src/`) |
|---|---|---|
| Sign in: Apple, Google, anonymous, account linking | partial | Apple and Google; no account linking |
| App Check | partial | Debug provider only |
| Offline data and sync | partial | `data/`: live reads and `writeLocally`; not tried against a real project |
| Device-local preferences | partial | `data/deviceStore.ts`, on `expo-sqlite` |
| Per-exercise unit preferences | todo |  |
| Analytics events (Mixpanel, Firebase, Crashlytics) | todo |  |
| Push notifications and deep links | todo |  |
| Local reminders | todo |  |
| Purchases and paywall (RevenueCat) | todo |  |
| A/B tests (Remote Config) | todo |  |
| App rating prompt | todo |  |
| HealthKit (iOS) and Health Connect (Android): steps, weight, workouts, meal import | todo |  |
| Live Activity and Dynamic Island (iOS); ongoing notification (Android) | todo |  |
| Home screen widgets | todo |  |
| Siri and Shortcuts (App Intents) | todo |  |
| Strava upload and import | todo |  |
| AI: food photo, meal description, nutrition label, image generation | todo |  |
| AI coach (streaming) | todo |  |
| Image upload and progress photos | todo |  |
| Reporting and moderation | todo |  |
| Haptics and sound effects | partial | Haptics on the screens built so far |
| Spanish localisation, 100% | done | `l10n/`; a test compares the two languages |
| iPad and wide layouts | todo |  |
| Mac (Catalyst) | dropped | Dropped by the owner, 16 Oct 2026 |
| Methods & Sources (citations) | partial | All 31 in `science/`; the Methods & Sources screen is not built |
