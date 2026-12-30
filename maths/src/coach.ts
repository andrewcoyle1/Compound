/** What `functions/coach-maths.js` is written from: the figures the AI coach quotes. */
export { addDays, daysBetween } from './dayKey.ts';
export { ENERGY_DENSITY, energyDensityKcalPerKg } from './energyDensity.ts';
export {
  EXPENDITURE, expenditureFilterIntake, expenditureFilterPredict, expenditureFilterStart, expenditureFilterWeighIn, expenditureHistory,
} from './expenditureEngine.ts';
export { expenditureSamples } from './expenditureSamples.ts';
export { estimateTDEE, resolvedBMREquation } from './formulaExpenditure.ts';
export { MAX_CREDIT_PER_SET, MINI_SET_CREDIT, MIN_HARD_SET_RPE, hardSets, isHardSet, weeklyMuscleSets } from './muscleVolume.ts';
export { median, roundHalfAway } from './numbers.ts';
export { MAX_REPS_TO_FAILURE, estimated1RM, exerciseOneRM, repsToFailure, setEstimated1RM } from './oneRepMax.ts';
export { WEIGHT_TREND, WEIGH_IN, isGrossWeighIn, robustWeighInVariance, weighInVariance, weightTrend } from './weightTrend.ts';
export { completedWorkingSets, pairedSetCount } from './workout.ts';
