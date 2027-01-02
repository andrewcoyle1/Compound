/**
 * The React Native half of the Firestore contract (docs/specs/flutter/firestore-contract.md).
 * Every fixture in contracts/firestore must be read, and the canonical ones written back exactly.
 * No code here may write to a collection whose model fails.
 */
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

import type { Codec } from './codec';
import * as gym from './gym';
import * as nutrition from './nutrition';
import * as social from './social';
import { fromTagged } from './tagged';
import * as training from './training';
import * as trainingPlan from './trainingPlan';
import * as user from './user';

type ContractModel = Codec<any> & { keys: Record<string, string> };

/** Each folder in contracts/firestore with its model. A new folder fails until it is listed here. */
const models: Record<string, ContractModel> = {
  activity_notification: social.activityNotification,
  analytics_settings: user.analyticsSettings,
  body_measurement: user.bodyMeasurement,
  cardio_session: trainingPlan.cardioSession,
  challenge: social.challenge,
  challenge_progress: social.challengeProgress,
  check_in_record: nutrition.checkInRecord,
  coach_chat: social.coachChat,
  daily_macro_target: nutrition.dailyMacroTarget,
  diet_plan: nutrition.dietPlan,
  equipment_variation: training.equipmentVariation,
  exercise_model: training.exercise,
  exercise_settings: training.exerciseSettings,
  follow_request: social.followRequest,
  food_log_settings: nutrition.foodLogSettings,
  food_model: nutrition.food,
  gym_accessory_equipment: gym.plainEquipment,
  gym_bands: gym.bands,
  gym_body_weights: gym.bodyWeights,
  gym_cable_machine: gym.stackMachine,
  gym_fixed_weight_bars: gym.fixedWeightBars,
  gym_free_weights: gym.freeWeights,
  gym_loadable_accessory_equipment: gym.loadableAccessoryEquipment,
  gym_loadable_bars: gym.loadableBars,
  gym_pin_loaded_machine: gym.stackMachine,
  gym_plate_loaded_machine: gym.plateLoadedMachine,
  gym_profile: gym.gymProfile,
  gym_support_equipment: gym.plainEquipment,
  invite: social.invite,
  logging_break: nutrition.loggingBreak,
  macrocycle: training.macrocycle,
  meal_item: nutrition.mealItem,
  meal_log: nutrition.mealLog,
  mesocycle: training.mesocycle,
  nutrient_map: { ...nutrition.nutrientMap, keys: Object.fromEntries(nutrition.nutrientKey.values.map((key) => [key, key])) },
  nutrition_day_annotation: nutrition.nutritionDayAnnotation,
  nutrition_strategy_settings: nutrition.nutritionStrategySettings,
  plan_week: trainingPlan.planWeek,
  private_user_settings: user.privateUserSettings,
  progress_photo: user.progressPhoto,
  recipe_template: nutrition.recipeTemplate,
  report: social.report,
  session_comment: social.sessionComment,
  set_target: training.setTarget,
  share: social.share,
  shortcut_settings: user.shortcutSettings,
  steps: user.steps,
  strava_imported_activity: training.stravaImportedActivity,
  training_plan: trainingPlan.trainingPlan,
  user_model: user.user,
  username_reservation: user.usernameReservation,
  weight_goal: user.weightGoal,
  workout_exercise: training.workoutExercise,
  workout_notes: training.workoutNotes,
  friend_status: social.friendStatus,
  group: social.group,
  group_week: social.groupWeek,
  workout_session: training.workoutSession,
  workout_set: training.workoutSet,
  workout_settings: training.workoutSettings,
  workout_template: training.workoutTemplate,
  workout_template_exercise: training.workoutTemplateExercise,
};

const enums = {
  ActivityLevel: user.activityLevel,
  ActivityType: social.activityType,
  BMREquation: nutrition.bmrEquation,
  CardioFitnessLevel: user.cardioFitnessLevel,
  CoachMessageRole: social.coachMessageRole,
  DeloadType: training.deloadType,
  DistanceUnitPreference: user.distanceUnitPreference,
  EquipmentKind: training.equipmentKind,
  ExerciseFrequency: user.exerciseFrequency,
  ExerciseType: training.exerciseType,
  ExerciseWeightUnit: training.exerciseWeightUnit,
  ExpenditureAlgorithmVersion: nutrition.expenditureAlgorithmVersion,
  ExpenditureCalculationMode: nutrition.expenditureCalculationMode,
  ExpenditureEstimationMethod: nutrition.expenditureEstimationMethod,
  FollowRequestStatus: social.followRequestStatus,
  Gender: user.gender,
  GoalStatus: user.goalStatus,
  IngredientAmountUnit: nutrition.ingredientAmountUnit,
  InitialLogFillOption: training.initialLogFill,
  Laterality: training.laterality,
  LengthUnitPreference: user.lengthUnitPreference,
  MacrocycleStatus: training.macrocycleStatus,
  MealItemSourceType: nutrition.mealItemSourceType,
  MeasurementMethod: nutrition.measurementMethod,
  MuscleTargetType: training.muscleTargetType,
  Muscles: training.muscle,
  NutrientKey: nutrition.nutrientKey,
  OverarchingObjective: user.overarchingObjective,
  PreviousWorkoutReferenceOption: training.previousWorkoutReference,
  ProgressPhotoPose: user.progressPhotoPose,
  ProgressionAdjustmentMode: training.progressionAdjustmentMode,
  ReportContentType: social.reportContentType,
  ReportReason: social.reportReason,
  SetKind: training.setKind,
  SetSide: training.setSide,
  SetTargetSetType: training.setTargetSetType,
  ShareStatus: social.shareStatus,
  StepsSource: user.stepsSource,
  TimestampSide: nutrition.timestampSide,
  TrackableExerciseMetric: training.trackableExerciseMetric,
  TrackingMode: training.trackingMode,
  WeightSource: user.weightSource,
  WeightUnitPreference: user.weightUnitPreference,
};

const root = join(__dirname, '../../../contracts/firestore');
const read = (...path: string[]): unknown => JSON.parse(readFileSync(join(root, ...path), 'utf8'));

it('has a model for every folder', () => {
  const folders = readdirSync(root, { withFileTypes: true }).filter((entry) => entry.isDirectory());
  expect(folders.map((folder) => folder.name).sort()).toEqual(Object.keys(models).sort());
});

it('spells every enum as the contract does', () => {
  const contract = read('enums.json') as Record<string, string[]>;
  // Only the SwiftUI app shows these, and this one leaves out a notification of a type it doesn't know.
  const swiftOnly = ['challenge_invited', 'group_invited'];
  contract.ActivityType = contract.ActivityType!.filter((type) => !swiftOnly.includes(type));
  expect(Object.fromEntries(Object.entries(enums).map(([name, codec]) => [name, codec.values]))).toEqual(contract);
});

describe.each(Object.entries(models))('%s', (folder, model) => {
  const cases = readdirSync(join(root, folder)).filter((name) => name.endsWith('.json') && !name.endsWith('.expected.json'));

  it('has full and minimal fixtures', () => {
    expect(cases).toEqual(expect.arrayContaining(['full.json', 'minimal.json']));
  });

  it.each(cases)('%s', (name) => {
    const expected = name.startsWith('legacy-') ? name.replace('.json', '.expected.json') : name;
    const written = model.encode(model.decode(fromTagged(read(folder, name))));
    // Strict: a key written as undefined is not the same as one left out.
    expect(written).toStrictEqual(fromTagged(read(folder, expected)));
  });

  it("names exactly the full fixture's fields", () => {
    expect(Object.values(model.keys).sort()).toEqual(Object.keys(read(folder, 'full.json') as object).sort());
  });
});
