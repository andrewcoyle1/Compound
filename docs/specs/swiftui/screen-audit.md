# Every screen, sheet and state on iPhone: which design it has

Read from the code of `development` at `c06fdaab` on 31 Dec 2026, starting from what the app can open and following every way on.
Screens that nothing opens are left out. Each was marked from what its code draws; pictures of the main screens were checked too, but not of every one. "Old" means it is still made of system lists and forms with the old type; "partly" means one part of it is.

**At `c06fdaab`, the build of 31 Dec 2026, 01:50 UTC: 238 places: 167 new, 18 partly old, 53 old.** This corrects the first list, which said 233 places, 170 new, 10 partly old and 53 old: seven screens marked new had an old part, and five places were missing.

**Since then all 71 are moved to the new design**, merged in PR 379 on 31 Dec 2026. The names below are kept so that each can be checked.

Set aside: Why Subscribe and the paywall (no paywall for now) and the developer settings, which are also in the old look.

## Every sheet and full screen cover

Found from each place in the code that presents one, not from the list above. 89, not counting the developer settings, the paywall, and what iOS draws itself (camera, photo and file pickers, share sheets, alerts, confirmation dialogs).

At `c06fdaab`: 54 new, 3 partly old, 32 old.

**Old then (32):** calendar; timeline actions, copy a day; meal time (while logging, afterwards); all nutrients (while logging, of a meal or food); more nutrients of your own food; times and method of a recipe; how a figure is worked out (every ⓘ); expenditure start date; timer length, timer exercise; rest after a set; set plan; set target; equipment for one exercise; equipment for a new exercise; when it started; how long it took; rename a workout; match an exercise while importing; weekly goal; report; in the gym: new machine, band, bodyweight aid, fixed bar, free weight, loadable bar, loading accessory, weight stack.

**Partly old then (3):** add meal and the food library, in their lists of foods and recipes; swap exercise, behind Any Exercise.

**New then (54):** log weight, log a measurement, measure, step goal; coach; notifications, reminder hour; create food, barcode scanner, type a barcode, create recipe, why this protein; a meal: more, log again, note, move a food, make a recipe, fix its figures; edit profile, one setting; share to a friend, person more, comments, create challenge, week story; create exercise, create plan, import a plan, plan design, edit plan, create workout, exercises picker, plate calculator, workout notes, workout tracker; tracker: add, more, finish, still training, swap, move a set; past workouts: one you missed, two that look like one, deleted, who sees runs; finished workout: a set, a forgotten set, wrong exercise, time, left running, pounds, note, delete, nothing left.

## Old (53)

- About (`showAboutView`)
- Add one (`showAddBandView`)
- Add one (`showAddBodyWeightView`)
- Add one (`showAddFixedWeightBarView`)
- Add one (`showAddFreeWeightView`)
- New machine (`showAddGymMachineView`)
- Add one (`showAddLoadableBarView`)
- Add a stack (`showAddWeightStackView`)
- Calendar (`showCalendarViewZoom`)
- New gym (`showCreateGymProfileView`)
- Bands (`showEditBandView`)
- Bodyweight aids (`showEditBodyWeightView`)
- Fixed bars (`showEditFixedWeightBarView`)
- Dumbbells and plates (`showEditFreeWeightView`)
- Loading accessories (`showEditLoadableAccessoryView`)
- Bars you load (`showEditLoadableBarView`)
- A machine with several stacks (`showEditStackMachineView`)
- Equipment for a new exercise (`showEquipmentPickerView`)
- Exercises (estimated maxes) (`showExerciseAnalyticsView`)
- Exercise settings (`showExerciseSettingsView`)
- Followers and following (`showFollowersList`)
- Everything in the gym (`showGymEquipmentListView`)
- Match an exercise while importing (`showImportExercisePickerView`)
- Privacy and terms (`showLegalView`)
- Licenses (`showLicencesView`)
- Logger banner (`showLoggerBannerView`)
- Logger food tiles (`showLoggerFoodTilesView`)
- Nutrition Overview (`showNutritionOverviewView`)
- Everything You Track (`showProgressLibraryView`)
- Rename a workout (`showRenameWorkoutTemplateModelView`)
- Rest after a set (`showRestModal`)
- How long it took (`showSessionDurationView`)
- When it started (`showSessionStartTimeView`)
- One set: drops, holds, partials (`showSetPlanDetailView`)
- Sets and reps of an exercise (`showSetTargetView`)
- Something a friend shared (`showSharedItemView`)
- This Week (`showThisWeekView`)
- Timeline Actions (copy, clear a day) (`showTimelineActionsView`)
- Timeline food tiles (`showTimelineFoodTilesView`)
- Weekly goal (`showWeeklyGoalView`)
- Weekly targets (`showWeeklyTargetsView`)
- Equipment for one exercise (`showWorkoutExerciseEquipmentSheetView`)
- How a figure is worked out (every ⓘ)
- Changing a finished workout, set by set: with its own keypad
- Report someone or something
- Copy a day: pick the date
- Meal time, while logging
- Meal time, afterwards
- All nutrients, while logging
- All nutrients of a meal or food
- More Nutrients of your own food
- Times and Method of a recipe
- Expenditure: pick the start date

## Partly old (18)

- Body ratio: the screening band (`showBodyRatioView`)
- Expenditure detail: the estimate at the top (`showExpenditureDetailView`)
- Muscle group detail: the advice on sets (`showMuscleGroupDetailView`)
- Swap exercise picker: the full library behind Any Exercise (`showSwapExercisePickerView`)
- Timer duration: its two sheets: pick an exercise, set the time (`showTimerDurationView`)
- Training tab: search results
- Every Entry (behind each metric): plain rows
- Unlogged meal, above the tabs: old type and icon
- Messages that slide in: old type
- A friend’s activity, sliding in: old type
- Add meal: the search results for foods and recipes (`showAddMealView`)
- Nutrition library picker: the lists of foods and recipes (`showNutritionLibraryPickerView`)
- Body measurement detail: the range picker on its chart (`showBodyMeasurementDetailView`)
- Nutrition metric detail: the range picker on its chart (`showNutritionMetricDetailView`)
- Weight trend: the range picker on its chart (`showWeightTrendView`)
- Visual body fat: the range picker on its chart (`showVisualBodyFatView`)
- Goal progress: the range picker on its chart (`showGoalProgressView`)
- How bodyweight counts, from the badge beside an exercise: old type (a popover)

## New (167)

- About you (`showAboutYouView`)
- Auth (`showAuthView`)
- Balance plan (`showBalancePlanView`)
- Balance scale (`showBalanceScaleView`)
- Bar people (`showBarPeopleView`)
- Bar weigh (`showBarWeighView`)
- Barcode scanner (`barcodeScannerView`, a panel in the foot card since 31 Dec)
- Block end (`showBlockEndView`)
- Block next (`showBlockNextView`)
- Body metrics (`showBodyMetricsView`)
- Challenge detail (`showChallengeDetailView`)
- Circle people (`showCirclePeopleView`)
- Coach (`showCoach`)
- Coach chats (`showCoachChatsView`)
- Coach settings (`showCoachSettingsView`)
- Comments (`showCommentsView`)
- Create challenge (`showCreateChallengeView`)
- Create exercise (`showCreateExerciseView`)
- Create food (`showCreateFoodView`)
- Create plan (`showCreateMesocycleView`)
- Create recipe (`showCreateRecipeView`)
- Create workout (`showCreateWorkoutView`)
- Customise analytics (`showCustomiseAnalyticsView`)
- Delete account (`showDeleteAccountView`)
- Edit plan (`showEditMesocycleView`)
- Edit plate loaded machine (`showEditPlateLoadedMachineView`)
- Edit profile (`showEditProfileView`)
- Edit username (`showEditUsernameView`)
- Edit weight range (`showEditWeightRangeView`)
- Energy balance (`showEnergyBalanceView`)
- Exercise detail (`showExerciseDetailView`)
- Exercise model detail (`showExerciseModelDetailView`)
- Exercises picker (`showExercisesPickerView`)
- Exercises (`showExercisesView`)
- Expenditure settings (`showExpenditureSettingsView`)
- Find people (`showFindPeopleView`)
- Find setting (`showFindSettingView`)
- Finished blocks (`showFinishedBlocksView`)
- Food amount (`showFoodAmountView`)
- Food log settings (`showFoodLogSettingsView`)
- Food units (`showFoodUnitsView`)
- Foods (`showFoodsView`)
- Goal reached (`showGoalReachedView`)
- Gone (`showGoneView`)
- Gym pick (`showGymPickView`)
- Gym profiles (`showGymProfilesView`)
- Habit day (`showHabitDayView`)
- Habit help (`showHabitHelpView`)
- Habit line (`showHabitLineView`)
- Habit year (`showHabitYearView`)
- Habits (`showHabitsView`)
- Import program (`showImportProgramView`)
- Integrations (`showIntegrationsView`)
- Invite code (`showInviteCodeView`)
- Invite friend (`showInviteFriendView`)
- Log measurement (`showLogMeasurementView`)
- Log weight (`showLogWeightView`)
- Machine levels (`showMachineLevelsView`)
- Macrocycle detail (`showMacrocycleDetailView`)
- Macrocycles (`showMacrocyclesView`)
- Meal detail (`showMealDetailView`)
- Measure (`showMeasureView`)
- Plan design (`showMesocycleDesignView`)
- Plan library (`showMesocycleLibraryView`)
- Methods and sources (`showMethodsAndSourcesView`)
- Muscle balance (`showMuscleBalanceView`)
- Muscle groups (`showMuscleGroupsView`)
- Muscle (`showMuscleView`)
- Notification settings (`showNotificationSettingsView`)
- Notifications (`showNotificationsView`)
- Nutrition analytics (`showNutritionAnalyticsView`)
- Person more (`showPersonMoreView`)
- Photo disclosure (`showPhotoDisclosure`)
- Plan add day (`showPlanAddDayView`)
- Plan break (`showPlanBreakView`)
- Plan changes (`showPlanChangesView`)
- Plan exercise (`showPlanExerciseView`)
- Plan gaps (`showPlanGapsView`)
- Plan gym (`showPlanGymView`)
- Plan length (`showPlanLengthView`)
- Plan name (`showPlanNameView`)
- Plan pick (`showPlanPickView`)
- Plan rounds (`showPlanRoundsView`)
- Plan stop (`showPlanStopView`)
- Plan swap (`showPlanSwapView`)
- Plan time (`showPlanTimeView`)
- Plan workout (`showPlanWorkoutView`)
- Plate calculator (`showPlateCalculatorView`)
- Prebuilt plan detail (`showPrebuiltMesocycleDetailView`)
- Profile (`showProfileViewZoom`)
- Progress compare (`showProgressCompareView`)
- Progress metric (`showProgressMetricView`)
- Progress photo compare (`showProgressPhotoCompareView`)
- Progress photos (`showProgressPhotosView`)
- Rack add (`showRackAddView`)
- Rack item (`showRackItemView`)
- Rack machines (`showRackMachinesView`)
- Recipe detail (`showRecipeDetailView`)
- Recipes (`showRecipesView`)
- Rest timer settings (`showRestTimerSettingsView`)
- Scale weight (`showScaleWeightView`)
- Setting page (`showSettingPageView`)
- Settings (`showSettingsView`)
- Share to follower (`showShareToFollowerView`)
- Siri (`showSiriView`)
- Smart progression settings (`showSmartProgressionSettingsView`)
- Social profile (`showSocialProfileView`)
- Steps (`showStepsView`)
- Take data out (`showTakeDataOutView`)
- Training only (`showTrainingOnlyView`)
- Undone block (`showUndoneBlockView`)
- Unsent work (`showUnsentWorkView`)
- Visit gym (`showVisitGymView`)
- Week story (`showWeekStoryView`)
- What counts (`showWhatCountsView`)
- Who sees (`showWhoSeesView`)
- Workout history (`showWorkoutHistoryView`)
- Workout notes (`showWorkoutNotesView`)
- Workout session detail (`showWorkoutSessionDetailView`)
- Workout settings (`showWorkoutSettingsView`)
- Workout template detail (`showWorkoutTemplateDetailView`)
- Workout tracker (`showWorkoutTrackerView`)
- Workout (`showWorkoutView`)
- Workout year (`showWorkoutYearView`)
- Workouts (`showWorkoutsView`)
- Your plan part (`showYourPlanPart`)
- Your plan (`showYourPlanView`)
- Your weeks (`showYourWeeksView`)
- Today tab
- Nutrition tab
- Progress tab
- Social tab
- Welcome
- Type a barcode
- Why this protein
- Meal: more
- Meal: log again
- Meal: note
- Meal: move a food
- Meal: make a recipe
- Meal: fix its figures
- One setting, opened
- Reminder hour
- Step goal
- Past workouts: add one you missed
- Past workouts: the same one twice
- Past workouts: deleted
- Past workouts: who sees runs
- Finished workout: fix a set
- Finished workout: a forgotten set
- Finished workout: wrong exercise
- Finished workout: time
- Finished workout: left running
- Finished workout: pounds
- Finished workout: note
- Finished workout: delete
- Tracker: add
- Tracker: more
- Tracker: finish
- Tracker: still training
- Tracker: swap
- Tracker: move a set
- Workout under way, above the tabs
- Exercise assessment (`showExerciseAssessmentView`)
- One coach chat (`showCoachChatView`)
- A day of food, from the energy balance (`showFoodDayView`)
- Finished workout: nothing left in it
