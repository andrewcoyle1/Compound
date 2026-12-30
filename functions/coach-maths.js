// Generated from maths/src by `npm run build` in maths/. Do not edit: change the TypeScript there.

// src/dayKey.ts
var DAY_MS = 864e5;
function utcMs(dayKey) {
  const [y, m, d] = dayKey.split("-").map(Number);
  return Date.UTC(y, m - 1, d);
}
function addDays(dayKey, days) {
  return new Date(utcMs(dayKey) + days * DAY_MS).toISOString().slice(0, 10);
}
function daysBetween(from, to) {
  return Math.round((utcMs(to) - utcMs(from)) / DAY_MS);
}

// src/energyDensity.ts
var ENERGY_DENSITY = { conventionalKcalPerKg: 7700, fatKcalPerKg: 9440, leanKcalPerKg: 1816, forbesConstantKg: 10.4 };
function energyDensityKcalPerKg(weightKg, bodyFatPercent) {
  if (weightKg == null || bodyFatPercent == null || !Number.isFinite(weightKg) || !(bodyFatPercent > 0 && bodyFatPercent < 100)) {
    return ENERGY_DENSITY.conventionalKcalPerKg;
  }
  const fatMassKg = weightKg * bodyFatPercent / 100;
  if (!(fatMassKg > 0)) return ENERGY_DENSITY.conventionalKcalPerKg;
  const fatShare = fatMassKg / (fatMassKg + ENERGY_DENSITY.forbesConstantKg);
  return fatShare * ENERGY_DENSITY.fatKcalPerKg + (1 - fatShare) * ENERGY_DENSITY.leanKcalPerKg;
}

// src/numbers.ts
function roundHalfAway(value) {
  return Math.sign(value) * Math.round(Math.abs(value));
}
function clamp(value, low, high, whenNotFinite) {
  return Number.isFinite(value) ? Math.min(Math.max(value, low), high) : whenNotFinite;
}
function mean(values) {
  return values.reduce((a, b) => a + b, 0) / values.length;
}
function median(values) {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
}

// src/weightTrend.ts
var WEIGH_IN = {
  // R_W = (0.5% of body weight)², from a 0.53% day-to-day SD (Schneditz 2023).
  noiseFraction: 5e-3,
  // Design choice — tune by replay: the noise never drops below (0.3 kg)².
  noiseFloorKg: 0.3,
  // Design choice — tune by replay: q_L, real level shifts (water) per day.
  levelNoiseKgPerDay: 0.05,
  // Design choice — tune by replay: Huber threshold in innovation SDs.
  huberK: 2.5,
  // Design choice — tune by replay: a reading this far from the trend waits for confirmation.
  grossErrorKg: 3,
  grossErrorFraction: 0.04,
  // The trend starts at the median of this many first weigh-ins.
  seedWeighIns: 3
};
var WEIGHT_TREND = {
  // Design choice — tune by replay: slope random walk, about (q_E + q_T)/ρ² of the engine.
  slopeNoiseKgPerDay: 4e-3,
  initialSlopeSDKgPerDay: 0.1
};
function weighInVariance(levelKg) {
  return Math.max((WEIGH_IN.noiseFraction * levelKg) ** 2, WEIGH_IN.noiseFloorKg ** 2);
}
function isGrossWeighIn(innovation, levelKg) {
  return Math.abs(innovation) > Math.max(WEIGH_IN.grossErrorKg, WEIGH_IN.grossErrorFraction * levelKg);
}
function robustWeighInVariance(innovation, predictedVariance, levelKg) {
  const r = weighInVariance(levelKg);
  const ratio = Math.abs(innovation) / (WEIGH_IN.huberK * Math.sqrt(predictedVariance + r));
  return r * Math.max(1, ratio * ratio);
}
function weightTrend(values, days = null) {
  const n = values.length;
  if (n === 0) return [];
  const dayIndex = (i) => days ? daysBetween(days[0], days[i]) : i;
  const isFirstOfDay = (i) => i === 0 || dayIndex(i) !== dayIndex(i - 1);
  const seed = [];
  for (let i = 0; i < n && seed.length < WEIGH_IN.seedWeighIns; i++) if (isFirstOfDay(i)) seed.push(values[i]);
  let level = median(seed);
  let slope = 0;
  let p = [weighInVariance(level), 0, WEIGHT_TREND.initialSlopeSDKgPerDay ** 2];
  const qb = WEIGHT_TREND.slopeNoiseKgPerDay ** 2;
  const qL = WEIGH_IN.levelNoiseKgPerDay ** 2;
  const filtered = [];
  const predicted = [];
  const gaps = [];
  let held = null;
  let lastDay = dayIndex(0);
  for (let i = 0; i < n; i++) {
    const dt = dayIndex(i) - lastDay;
    lastDay = dayIndex(i);
    level += slope * dt;
    p = [
      p[0] + 2 * dt * p[1] + dt * dt * p[2] + qb * dt * dt * dt / 3 + qL * dt,
      p[1] + dt * p[2] + qb * dt * dt / 2,
      p[2] + qb * dt
    ];
    predicted.push({ level, slope, p });
    gaps.push(dt);
    if (i > 0 && isFirstOfDay(i)) {
      const innovation = values[i] - level;
      let r = null;
      if (!isGrossWeighIn(innovation, level)) {
        held = null;
        r = robustWeighInVariance(innovation, p[0], level);
      } else if (held != null && Math.sign(held) === Math.sign(innovation)) {
        held = null;
        p = [p[0] + innovation * innovation, p[1], p[2]];
        predicted[i] = { level, slope, p };
        r = weighInVariance(level);
      } else {
        held = innovation;
      }
      if (r != null) {
        const s = p[0] + r;
        const k0 = p[0] / s;
        const k1 = p[1] / s;
        level += k0 * innovation;
        slope += k1 * innovation;
        p = [(1 - k0) * p[0], (1 - k0) * p[1], p[2] - k1 * p[1]];
      }
    }
    filtered.push({ level, slope, p });
  }
  const smoothed = filtered.map((x) => x.level);
  let next = { level, slope };
  for (let i = n - 2; i >= 0; i--) {
    const f = filtered[i];
    const pr = predicted[i + 1];
    const dt = gaps[i + 1];
    const a = [f.p[0] + dt * f.p[1], f.p[1], f.p[1] + dt * f.p[2], f.p[2]];
    const det = pr.p[0] * pr.p[2] - pr.p[1] * pr.p[1];
    if (!(det > 0)) {
      next = { level: f.level, slope: f.slope };
      continue;
    }
    const inv = [pr.p[2] / det, -pr.p[1] / det, -pr.p[1] / det, pr.p[0] / det];
    const c = [a[0] * inv[0] + a[1] * inv[2], a[0] * inv[1] + a[1] * inv[3], a[2] * inv[0] + a[3] * inv[2], a[2] * inv[1] + a[3] * inv[3]];
    const dl = next.level - pr.level;
    const ds = next.slope - pr.slope;
    next = { level: f.level + c[0] * dl + c[1] * ds, slope: f.slope + c[2] * dl + c[3] * ds };
    smoothed[i] = next.level;
  }
  return smoothed;
}

// src/expenditureEngine.ts
var EXPENDITURE = {
  // Energy density used when none is passed: the conventional figure (EnergyDensity.swift).
  kcalPerKg: 7700,
  windowDays: 28,
  // Calibrating until all four hold (design choice — tune by replay; Hall & Chow 2011 for the
  // order of magnitude): 21 days, 14 weigh-ins, SD below 200 kcal and 80% of the window logged.
  minDays: 21,
  minWeighIns: 14,
  maxCalibratedSDKcal: 200,
  calibratedLoggedFraction: 0.8,
  // Design choice — tune by replay: below 60% logged, a logged day is trusted half as much.
  inflatedNoiseBelowLoggedFraction: 0.6,
  intakeNoiseInflation: 2,
  // Design choice: a logged day below half the current estimate is read as partly logged.
  partialDayFraction: 0.5,
  // σ_I: the user's own SD of logged intake, held inside 300–500 kcal (design choice).
  intakeNoiseMinKcal: 300,
  intakeNoiseMaxKcal: 500,
  intakeNoiseDefaultKcal: 400,
  intakeNoiseMinDays: 7,
  // Process noise per day (design choice — tune by replay): q_E and q_T.
  intakeDriftKcalPerDay: 30,
  expenditureDriftKcalPerDay: 13,
  // Prior on T: the formula, SD the larger of 15% and 340 kcal (NASEM 2023 RMSE).
  priorSDFraction: 0.15,
  priorSDFloorKcal: 340,
  // Design choice: E starts at the prior with SD 500 kcal.
  initialIntakeSDKcal: 500,
  // Guard only: the figure shown never leaves 60–160% of the formula.
  priorBoundLow: 0.6,
  priorBoundHigh: 1.6,
  // Step nowcast: net walking cost (ACSM equation, ≈0.0004 kcal per step per kg).
  kcalPerStepPerKg: 4e-4,
  maxStepNowcastKcal: 300,
  nowcastRecentDays: 7,
  // The adherence check averages this many days of logged intake.
  recentIntakeDays: 7
};
var mat = {
  mul: (a, b) => Array.from({ length: 9 }, (_, i) => {
    const r = Math.floor(i / 3) * 3;
    const c = i % 3;
    return a[r] * b[c] + a[r + 1] * b[3 + c] + a[r + 2] * b[6 + c];
  }),
  transpose: (a) => [0, 3, 6, 1, 4, 7, 2, 5, 8].map((i) => a[i])
};
function expenditureFilterStart({ levelKg, priorKcal }) {
  const priorSD = Math.max(EXPENDITURE.priorSDFloorKcal, EXPENDITURE.priorSDFraction * priorKcal);
  return {
    x: [levelKg, priorKcal, priorKcal],
    p: [weighInVariance(levelKg), 0, 0, 0, EXPENDITURE.initialIntakeSDKcal ** 2, 0, 0, 0, priorSD ** 2],
    held: null
  };
}
function expenditureFilterPredict(state, kcalPerKg) {
  const a = 1 / kcalPerKg;
  const f = [1, a, -a, 0, 1, 0, 0, 0, 1];
  const [l, e, t] = state.x;
  const p = mat.mul(mat.mul(f, state.p), mat.transpose(f));
  p[0] += WEIGH_IN.levelNoiseKgPerDay ** 2;
  p[4] += EXPENDITURE.intakeDriftKcalPerDay ** 2;
  p[8] += EXPENDITURE.expenditureDriftKcalPerDay ** 2;
  return { ...state, x: [l + (e - t) * a, e, t], p };
}
function observe(state, index, value, variance) {
  const innovation = value - state.x[index];
  const s = state.p[index * 4] + variance;
  if (!(s > 0) || !Number.isFinite(s)) return state;
  const gain = (row) => state.p[row * 3 + index] / s;
  const [l, e, t] = state.x;
  const x = [l + gain(0) * innovation, e + gain(1) * innovation, t + gain(2) * innovation];
  const p = state.p.map((v, i) => v - gain(Math.floor(i / 3)) * state.p[index * 3 + i % 3]);
  return { ...state, x, p };
}
function expenditureFilterWeighIn(state, weightKg) {
  const level = state.x[0];
  const innovation = weightKg - level;
  if (!isGrossWeighIn(innovation, level)) {
    return { state: observe({ ...state, held: null }, 0, weightKg, robustWeighInVariance(innovation, state.p[0], level)), used: true };
  }
  if (state.held != null && Math.sign(state.held) === Math.sign(innovation)) {
    const p = [...state.p];
    p[0] += innovation * innovation;
    return { state: observe({ ...state, p, held: null }, 0, weightKg, weighInVariance(level)), used: true };
  }
  return { state: { ...state, held: innovation }, used: false };
}
function expenditureFilterIntake(state, intakeKcal, sdKcal) {
  return observe(state, 1, intakeKcal, sdKcal * sdKcal);
}
function priorEstimate(day, kcal, fixed) {
  return {
    day,
    kcal: roundHalfAway(kcal),
    source: fixed ? "fixed" : "prior",
    isProvisional: !fixed,
    trendWeightKg: null,
    weeklyTrendChangeKg: null,
    loggedDays: 0,
    weighInCount: 0,
    windowDays: 0,
    stepAdjustmentKcal: 0,
    sdKcal: null,
    weeklyTrendChangeSDKg: null,
    recentIntakeKcal: null
  };
}
function standardDeviation(values) {
  const m = mean(values);
  return Math.sqrt(values.reduce((a, v) => a + (v - m) ** 2, 0) / (values.length - 1));
}
function windowStats(window, usedIntake, trendWeightKg) {
  const loggedDays = window.filter((s) => usedIntake.has(s.day)).length;
  const weighInCount = window.filter((s) => s.weightKg != null).length;
  const daysPresent = window.length;
  const recent = window.slice(-EXPENDITURE.recentIntakeDays).filter((s) => usedIntake.has(s.day)).map((s) => s.intakeKcal);
  const stepNowcast = () => {
    const steps = window.flatMap((s) => s.steps ?? []);
    if (steps.length * 2 < daysPresent || steps.length === 0 || trendWeightKg == null) return 0;
    const raw = (mean(steps.slice(-EXPENDITURE.nowcastRecentDays)) - mean(steps)) * EXPENDITURE.kcalPerStepPerKg * trendWeightKg;
    return clamp(raw, -EXPENDITURE.maxStepNowcastKcal, EXPENDITURE.maxStepNowcastKcal, 0);
  };
  return {
    loggedDays,
    weighInCount,
    daysPresent,
    stepNowcast,
    loggedFraction: daysPresent > 0 ? loggedDays / daysPresent : 0,
    recentIntakeKcal: recent.length > 0 ? mean(recent) : null
  };
}
function intakeNoise(day, byDay, usedIntake) {
  const values = [];
  let present = 0;
  for (let offset = -(EXPENDITURE.windowDays - 1); offset <= 0; offset++) {
    const d = addDays(day, offset);
    const sample = byDay.get(d);
    if (!sample) continue;
    present += 1;
    if (usedIntake.has(d)) values.push(sample.intakeKcal);
  }
  const sd = values.length >= EXPENDITURE.intakeNoiseMinDays ? clamp(standardDeviation(values), EXPENDITURE.intakeNoiseMinKcal, EXPENDITURE.intakeNoiseMaxKcal, EXPENDITURE.intakeNoiseDefaultKcal) : EXPENDITURE.intakeNoiseDefaultKcal;
  return values.length < EXPENDITURE.inflatedNoiseBelowLoggedFraction * present ? sd * EXPENDITURE.intakeNoiseInflation : sd;
}
function expenditureHistory({ samples, priorKcal, settings = {}, today, kcalPerKg = EXPENDITURE.kcalPerKg }) {
  const prior = Number.isFinite(priorKcal) ? priorKcal : 0;
  const rho = Number.isFinite(kcalPerKg) && kcalPerKg > 0 ? kcalPerKg : EXPENDITURE.kcalPerKg;
  const fixed = settings.calculationMode === "fixed";
  const usable = samples.filter((s) => s.day < today && (settings.calculationStartDay == null || s.day >= settings.calculationStartDay)).sort((a, b) => a.day < b.day ? -1 : a.day > b.day ? 1 : 0);
  const firstDay = usable[0]?.day;
  if (firstDay === void 0) return [priorEstimate(today, prior, fixed)];
  const byDay = new Map(usable.map((sample) => [sample.day, sample]));
  const seed = median(usable.flatMap((s) => s.weightKg ?? []).slice(0, WEIGH_IN.seedWeighIns));
  const usedIntake = /* @__PURE__ */ new Set();
  let state = null;
  let weighInsUsed = 0;
  const estimates = [];
  for (let day = firstDay; day <= today; day = addDays(day, 1)) {
    estimates.push(estimateFor(day));
    if (day < today) process(day);
  }
  return estimates;
  function process(day) {
    const sample = byDay.get(day);
    let isFirstFilterDay = false;
    if (state) {
      state = expenditureFilterPredict(state, rho);
    } else if (sample?.weightKg != null) {
      state = expenditureFilterStart({ levelKg: seed, priorKcal: prior });
      weighInsUsed = 1;
      isFirstFilterDay = true;
    }
    if (!sample) return;
    if (state && !isFirstFilterDay && sample.weightKg != null) {
      const result = expenditureFilterWeighIn(state, sample.weightKg);
      state = result.state;
      if (result.used) weighInsUsed += 1;
    }
    if (sample.intakeKcal == null || sample.isExcluded) return;
    const expenditure = state ? state.x[2] : prior;
    if (!sample.isFastingDay && sample.intakeKcal < EXPENDITURE.partialDayFraction * expenditure) return;
    usedIntake.add(day);
    if (state) state = expenditureFilterIntake(state, sample.intakeKcal, intakeNoise(day, byDay, usedIntake));
  }
  function estimateFor(day) {
    const window = [];
    for (let offset = -EXPENDITURE.windowDays; offset <= -1; offset++) {
      const sample = byDay.get(addDays(day, offset));
      if (sample) window.push(sample);
    }
    const trendWeightKg = state ? state.x[0] : null;
    const stats = windowStats(window, usedIntake, trendWeightKg);
    const base = {
      day,
      trendWeightKg,
      loggedDays: stats.loggedDays,
      weighInCount: stats.weighInCount,
      windowDays: stats.daysPresent,
      recentIntakeKcal: stats.recentIntakeKcal
    };
    const daysOfData = daysBetween(firstDay, day);
    const enoughWeighIns = state != null && daysOfData >= EXPENDITURE.minDays && weighInsUsed >= EXPENDITURE.minWeighIns;
    const rate = state != null && enoughWeighIns ? {
      weeklyTrendChangeKg: (state.x[1] - state.x[2]) * 7 / rho,
      weeklyTrendChangeSDKg: Math.sqrt(Math.max(0, state.p[4] + state.p[8] - 2 * state.p[5])) * 7 / rho
    } : { weeklyTrendChangeKg: null, weeklyTrendChangeSDKg: null };
    const sdKcal = state ? Math.sqrt(Math.max(0, state.p[8])) : null;
    if (fixed) {
      return { ...base, ...rate, kcal: roundHalfAway(prior), source: "fixed", isProvisional: false, stepAdjustmentKcal: 0, sdKcal: null };
    }
    const calibrated = enoughWeighIns && sdKcal != null && sdKcal < EXPENDITURE.maxCalibratedSDKcal && stats.loggedFraction >= EXPENDITURE.calibratedLoggedFraction;
    if (!calibrated || state == null) {
      return { ...base, ...rate, kcal: roundHalfAway(prior), source: "prior", isProvisional: true, stepAdjustmentKcal: 0, sdKcal };
    }
    const bounded = prior > 0 ? clamp(state.x[2], prior * EXPENDITURE.priorBoundLow, prior * EXPENDITURE.priorBoundHigh, prior) : state.x[2];
    const nowcast = settings.stepInformedUpdates ? stats.stepNowcast() : 0;
    return { ...base, ...rate, kcal: roundHalfAway(bounded + nowcast), source: "adaptive", isProvisional: false, stepAdjustmentKcal: nowcast, sdKcal };
  }
}

// src/expenditureSamples.ts
function expenditureSamples({
  meals = [],
  measurements = [],
  steps = [],
  annotations = [],
  loggingBreak = null,
  today
}) {
  const intake = /* @__PURE__ */ new Map();
  for (const meal of meals) intake.set(meal.dayKey, (intake.get(meal.dayKey) ?? 0) + (meal.calories ?? 0));
  const weights = /* @__PURE__ */ new Map();
  for (const { day, weightKg, deleted, at } of measurements) {
    if (deleted || weightKg == null || !Number.isFinite(weightKg) || !(weightKg > 0)) continue;
    const current = weights.get(day);
    if (!current || (at ?? 0) < current.at) weights.set(day, { at: at ?? 0, weightKg });
  }
  const stepCounts = /* @__PURE__ */ new Map();
  for (const { day, number, deleted } of steps) {
    if (!deleted) stepCounts.set(day, Math.max(stepCounts.get(day) ?? 0, number));
  }
  const annotationByDay = new Map(annotations.map((annotation) => [annotation.dayKey, annotation]));
  const first = [...intake.keys(), ...weights.keys(), ...stepCounts.keys()].filter((day) => day < today).sort()[0];
  if (first === void 0) return [];
  const inBreak = (day) => loggingBreak != null && day >= loggingBreak.startDay && (loggingBreak.endDay == null || day <= loggingBreak.endDay);
  const result = [];
  for (let day = first; day < today; day = addDays(day, 1)) {
    const annotation = annotationByDay.get(day);
    const isFastingDay = annotation?.isFastingDay ?? false;
    result.push({
      day,
      intakeKcal: intake.get(day) ?? (isFastingDay ? 0 : null),
      weightKg: weights.get(day)?.weightKg ?? null,
      steps: stepCounts.get(day) ?? null,
      isExcluded: (annotation?.isPartiallyLogged ?? false) || inBreak(day),
      isFastingDay
    });
  }
  return result;
}

// src/formulaExpenditure.ts
var ACTIVITY_PAL = { sedentary: 1.4, light: 1.55, moderate: 1.7, active: 1.85, very_active: 2 };
var MIFFLIN_SEX = { male: 5, female: -161, prefer_not_to_say: -78 };
var MINIMUM_TOTAL_KCAL = 1e3;
var usableBodyFat = (percentage) => percentage != null && percentage > 0 && percentage < 100;
function restingKcal({ gender, weightKg, heightCm, ageYears }, { equation = "mifflinStJeor", bodyFatPercentage = null } = {}) {
  const sex = gender === "male" || gender === "female" ? gender : "prefer_not_to_say";
  const weight = clamp(weightKg ?? 70, 30, 500, 70);
  const height = clamp(heightCm ?? 175, 120, 260, 175);
  const age = ageYears ?? 30;
  if (equation === "harrisBenedict") {
    const male = 88.362 + 13.397 * weight + 4.799 * height - 5.677 * age;
    const female = 447.593 + 9.247 * weight + 3.098 * height - 4.33 * age;
    return sex === "male" ? male : sex === "female" ? female : (male + female) / 2;
  }
  if (equation === "katchMcArdle" && usableBodyFat(bodyFatPercentage)) return 500 + 22 * (weight * (1 - bodyFatPercentage / 100));
  return 10 * weight + 6.25 * height - 5 * age + MIFFLIN_SEX[sex];
}
function estimateTDEE(profile, equation) {
  const { activity } = profile;
  const pal = Object.hasOwn(ACTIVITY_PAL, activity ?? "") ? ACTIVITY_PAL[activity] : ACTIVITY_PAL.moderate;
  return Math.max(MINIMUM_TOTAL_KCAL, restingKcal(profile, equation) * pal);
}
function resolvedBMREquation(settings, bodyFatPercentage) {
  const equation = settings?.bmr_equation ?? "mifflinStJeor";
  return settings?.estimation_method === "bodyFatAware" && usableBodyFat(bodyFatPercentage) ? "katchMcArdle" : equation;
}

// src/muscleVolume.ts
var MIN_HARD_SET_RPE = 6;
var MINI_SET_CREDIT = 0.5;
var MAX_CREDIT_PER_SET = 2;
var muscleFactor = (target) => target === "secondary" ? 0.5 : 1;
var isHardSet = (set) => !set.isWarmup && set.completed === true && (set.rpe == null || set.rpe >= MIN_HARD_SET_RPE);
function setCredit(set, sets) {
  const extras = sets.filter(
    (piece) => piece.parentSetId != null && piece.parentSetId === set.id && !piece.isWarmup && piece.completed && (piece.kind === "drop" || set.kind === "myo" || set.kind === "restPause")
  ).length;
  return Math.min(MAX_CREDIT_PER_SET, 1 + MINI_SET_CREDIT * extras);
}
function hardSets(exercise) {
  const sets = exercise.sets ?? [];
  let total = 0;
  let previous = null;
  for (const set of sets) {
    if (set.isWarmup || !set.completed || set.parentSetId != null) continue;
    const credit = isHardSet(set) ? setCredit(set, sets) : 0;
    total += set.side === "right" && previous?.side === "left" ? Math.max(0, credit - previous.credit) : credit;
    previous = { side: set.side ?? null, credit };
  }
  return total;
}
function weeklyMuscleSets(sessions, templates, endDay, weeks = 12, muscles = []) {
  const result = Object.fromEntries(muscles.map((muscle) => [muscle, Array(weeks).fill(0)]));
  for (const session of sessions) {
    const daysAgo = daysBetween(session.day, endDay);
    if (daysAgo < 0 || daysAgo >= weeks * 7) continue;
    const bucket = weeks - 1 - Math.floor(daysAgo / 7);
    for (const [muscle, sets] of weightedSets(session, templates)) {
      const buckets = result[muscle] ??= Array(weeks).fill(0);
      buckets[bucket] += sets;
    }
  }
  return result;
}
function* weightedSets(session, templates) {
  for (const exercise of session.exercises ?? []) {
    const groups = templates[exercise.templateId];
    if (!groups) continue;
    const sets = hardSets(exercise);
    if (sets <= 0) continue;
    for (const [muscle, target] of Object.entries(groups)) yield [muscle, sets * muscleFactor(target)];
  }
}

// src/oneRepMax.ts
var MAX_REPS_TO_FAILURE = 10;
function repsToFailure(reps, rpe) {
  const reserve = rpe == null ? 0 : Math.max(0, 10 - rpe);
  return reps + reserve;
}
function estimated1RM(weightKg, reps, rpe = null) {
  if (!(weightKg > 0) || !(reps >= 1)) return null;
  const toFailure = repsToFailure(reps, rpe);
  if (toFailure > MAX_REPS_TO_FAILURE) return null;
  if (toFailure <= 1) return weightKg;
  return weightKg * (1 + toFailure / 30);
}
function setEstimated1RM(set) {
  if (set.weightKg == null || set.reps == null) return null;
  return estimated1RM(set.weightKg, set.reps, set.rpe ?? null);
}
function recentBestSets(sessions) {
  const result = /* @__PURE__ */ new Map();
  for (const session of [...sessions].sort((a, b) => b.at - a.at)) {
    for (const exercise of session.exercises ?? []) {
      const best = (exercise.sets ?? []).filter((set) => !set.isWarmup && set.completed && set.parentSetId == null).reduce((highest, set) => Math.max(highest, setEstimated1RM(set) ?? 0), 0);
      if (!(best > 0)) continue;
      const current = result.get(exercise.templateId) ?? { name: exercise.name, points: [] };
      result.set(exercise.templateId, current);
      if (current.points.length < 7) current.points.push({ day: session.day, at: session.at, value: best });
    }
  }
  return result;
}
function exerciseOneRM(sessions) {
  return Object.fromEntries(
    [...recentBestSets(sessions)].map(([templateId, { name, points }]) => [
      templateId,
      { name, last7Workouts: points.map(({ day, value }) => ({ day, value })), latest1RM: Math.max(...points.map((point) => point.value)) }
    ])
  );
}

// src/workout.ts
function pairedSetCount(sets) {
  let count = 0;
  let previousSide = null;
  for (const set of sets) {
    if (set.parentSetId != null) continue;
    if (!(set.side === "right" && previousSide === "left")) count += 1;
    previousSide = set.side ?? null;
  }
  return count;
}
function completedWorkingSets(exercise) {
  return pairedSetCount((exercise.sets ?? []).filter((set) => !set.isWarmup && set.completed));
}
export {
  ENERGY_DENSITY,
  EXPENDITURE,
  MAX_CREDIT_PER_SET,
  MAX_REPS_TO_FAILURE,
  MINI_SET_CREDIT,
  MIN_HARD_SET_RPE,
  WEIGHT_TREND,
  WEIGH_IN,
  addDays,
  completedWorkingSets,
  daysBetween,
  energyDensityKcalPerKg,
  estimateTDEE,
  estimated1RM,
  exerciseOneRM,
  expenditureFilterIntake,
  expenditureFilterPredict,
  expenditureFilterStart,
  expenditureFilterWeighIn,
  expenditureHistory,
  expenditureSamples,
  hardSets,
  isGrossWeighIn,
  isHardSet,
  median,
  pairedSetCount,
  repsToFailure,
  resolvedBMREquation,
  robustWeighInVariance,
  roundHalfAway,
  setEstimated1RM,
  weeklyMuscleSets,
  weighInVariance,
  weightTrend
};
