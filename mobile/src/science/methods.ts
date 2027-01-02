import type { MessageKey } from '../l10n';
import { type Citation, citations } from './citations';

/** What one calculation does and what it rests on. Text is held by message key. */
export type Method = {
  title: MessageKey;
  /** How the figure is worked out, in a few sentences. */
  summary: MessageKey;
  /** The equation as the code computes it: symbols and numbers, so not translated. */
  formula: string;
  /** How far to trust the figure. */
  limitations: MessageKey;
  /** The constants Compound chose itself, with no study behind them. */
  ownChoices?: MessageKey;
  citations: readonly Citation[];
};

/**
 * Every figure the app works out for the user, rather than reads back from their logs, in the order
 * Methods & Sources lists them: energy, nutrition, training, volume, habits. Change a method here in
 * the same change as its code in `maths/`.
 */
export const methods = {
  'weight-trend': {
    title: 'weightTrendTitle',
    summary: 'weightTrendMethodSummary',
    formula: `State: level L (kg), slope b (kg/day). Between weigh-ins Δt days apart:
  L ← L + b·Δt
  P ← F·P·Fᵀ + Q,  F = [[1, Δt], [0, 1]]
  Q = 0.004²·[[Δt³/3, Δt²/2], [Δt²/2, Δt]] + diag(0.05²·Δt, 0)
Weigh-in y: v = y − L,  R = max((0.005·L)², 0.3²),  S = P_LL + R
  R_eff = R·max(1, (|v| / (2.5·√S))²)       (robust, Huber-type)
  |v| > max(3 kg, 0.04·L): held until the next weigh-in agrees
  K = P[:,0] / (P_LL + R_eff);  x ← x + K·v
Start: L = median of the first 3 weigh-ins, b = 0 (SD 0.1 kg/day)
Chart: Rauch–Tung–Striebel smoother over the whole series`,
    limitations: 'weightTrendMethodLimitations',
    ownChoices: 'weightTrendMethodOwnChoices',
    citations: [citations.schneditz2023, citations.orsama2014, citations.turicchi2020, citations.walker, citations.rauch1965],
  },
  'adaptive-expenditure': {
    title: 'adaptiveExpenditureMethodTitle',
    summary: 'adaptiveExpenditureMethodSummary',
    formula: `State x = [L (kg), E (kcal/d), T (kcal/d)], one step per day:
  L ← L + (E − T)/ρ        ρ = energy per kg (see Energy in a kilogram)
  process SDs per day: L 0.05 kg, E 30 kcal, T 13 kcal
Weigh-in observes L (weight trend rules); complete logged day observes E:
  σ_I = SD of your logged days in the last 28, held in 300–500 kcal
        (400 with fewer than 7), ×2 if under 60% of days are logged
  a day below 0.5·T is skipped unless marked as a fast
Start: T = E = formula, SD(T) = max(0.15·formula, 340), SD(E) = 500
Calibrating until: ≥21 days, ≥14 weigh-ins, √P_TT < 200 kcal and ≥80% of the
  last 28 days logged. Until then the formula figure is shown.
Shown: clamp(T, 0.6·formula, 1.6·formula) + step nowcast
80% interval: T ± 1.28·√P_TT
Step nowcast (optional): (mean steps last 7 d − mean steps last 28 d)
  × 0.0004 kcal/step/kg × trend weight, capped at ±300 kcal`,
    limitations: 'adaptiveExpenditureMethodLimitations',
    ownChoices: 'adaptiveExpenditureMethodOwnChoices',
    citations: [citations.hall2011b, citations.sanghvi2015, citations.guo2020, citations.guo2017, citations.nasem2023, citations.lichtman1992, citations.martins2020, citations.nunes2022b, citations.acsm2021],
  },
  'energy-density': {
    title: 'energyDensityMethodTitle',
    summary: 'energyDensityMethodSummary',
    formula: `F = weight × body fat % / 100   (kg of fat)
p = F / (F + 10.4)              share of a change that is fat (Forbes)
ρ = p·9,440 + (1 − p)·1,816     kcal per kg
No body fat reading: ρ = 7,700
F = 15 kg → ρ ≈ 6,300;  25 kg → ≈ 7,200;  35 kg → ≈ 7,700`,
    limitations: 'energyDensityMethodLimitations',
    ownChoices: 'energyDensityMethodOwnChoices',
    citations: [citations.hall2008, citations.hall2011, citations.hall2007, citations.forbes1987, citations.wishnofsky1958, citations.heymsfield2012, citations.kreitzman1992],
  },
  'energy-balance': {
    title: 'energyBalanceTitle',
    summary: 'energyBalanceMethodSummary',
    formula: `balance = expenditure − mean(intake over logged days)
positive → deficit, negative → surplus
expenditure on a day = that day's adaptive estimate
  (last estimate after the history stops; formula before it starts)`,
    limitations: 'energyBalanceMethodLimitations',
    ownChoices: 'energyBalanceMethodOwnChoices',
    citations: [citations.sanghvi2015, citations.lichtman1992, citations.hall2011b],
  },
  'target-proposal': {
    title: 'targetProposalMethodTitle',
    summary: 'targetProposalMethodSummary',
    formula: `target = T + ρ·r/7                 r = goal rate, kg/week (negative to lose)
target = max(target, calorie floor)
suggest if |target − current| > max(50, SD of T)
       and the plan is ≥ 7 days old and the estimate is calibrated
new target = current + clamp(target − current, −150, +150)
adherence first: if lowering, last week's mean logged intake > 1.10 × current
       and the trend rate is above the goal rate → no change, a note instead`,
    limitations: 'targetProposalMethodLimitations',
    ownChoices: 'targetProposalMethodOwnChoices',
    citations: [citations.martin2015, citations.thomas2014, citations.macrofactor, citations.hall2011],
  },
  'check-in-rules': {
    title: 'checkInRulesMethodTitle',
    summary: 'checkInRulesMethodSummary',
    formula: `incomplete or in a break → intake not read; weigh-in still used
fast → intake read as logged (0 kcal if nothing logged)
logged < 0.5 × expenditure and not a fast → treated as partial
weigh-in step shown when the latest weigh-in is > 3 days old`,
    limitations: 'checkInRulesMethodLimitations',
    ownChoices: 'checkInRulesMethodOwnChoices',
    citations: [citations.lichtman1992, citations.guo2017, citations.hall2011b],
  },
  'formula-expenditure': {
    title: 'formulaExpenditureMethodTitle',
    summary: 'formulaExpenditureMethodSummary',
    formula: `TDEE = RMR × PAL
PAL: sedentary 1.40, light 1.55, moderate 1.70, active 1.85, very active 2.00
TDEE ≥ 1,000 kcal
(FAO/WHO/UNU bands: sedentary or light 1.40–1.69, active 1.70–1.99, vigorous 2.00–2.40)`,
    limitations: 'formulaExpenditureMethodLimitations',
    ownChoices: 'formulaExpenditureMethodOwnChoices',
    citations: [citations.fao2004, citations.pontzer2016, citations.pontzer2012, citations.boning2018, citations.pontzer2021, citations.frankenfield2005, citations.madden2016],
  },
  'resting-metabolic-rate': {
    title: 'restingCaloriesMethodTitle',
    summary: 'restingCaloriesMethodSummary',
    formula: `Mifflin-St Jeor: 10 × kg + 6.25 × cm − 5 × age + s
  s = +5 (male), −161 (female), −78 (not stated)
Harris-Benedict (revised):
  male 88.362 + 13.397 × kg + 4.799 × cm − 5.677 × age
  female 447.593 + 9.247 × kg + 3.098 × cm − 4.330 × age
Cunningham: 500 + 22 × fat-free kg
  fat-free kg = kg × (1 − body fat % ÷ 100)`,
    limitations: 'restingCaloriesMethodLimitations',
    ownChoices: 'restingCaloriesMethodOwnChoices',
    citations: [citations.mifflin1990, citations.frankenfield2005, citations.madden2016, citations.roza1984, citations.cunningham1980, citations.oneill2023, citations.tinsley2019, citations.tenHaaf2014],
  },
  'thermic-effect-of-food': {
    title: 'digestionMethodTitle',
    summary: 'digestionMethodSummary',
    formula: `Digestion = 0.10 × TDEE
Activity = TDEE − resting − digestion`,
    limitations: 'digestionMethodLimitations',
    citations: [citations.westerterp2004],
  },
  'protein-target': {
    title: 'proteinTargetMethodTitle',
    summary: 'proteinTargetMethodSummary',
    formula: `g/kg: low 1.6, moderate 2.0, high 2.2, very high 2.6
protein = g/kg × reference weight
reference weight = weight, if BMI < 30
  otherwise min(weight, max(30 × height(m)², goal weight))
age ≥ 65: g/kg ≥ 1.2`,
    limitations: 'proteinTargetMethodLimitations',
    ownChoices: 'proteinTargetMethodOwnChoices',
    citations: [citations.morton2018, citations.nunes2022, citations.helms2014, citations.devries2018, citations.weijs2025, citations.dekker2022, citations.bauer2013, citations.thomas2016],
  },
  'macro-split': {
    title: 'macroSplitMethodTitle',
    summary: 'macroSplitMethodSummary',
    formula: `remaining = calories − 4 × protein g
fat kcal: balanced 0.30 × calories, low fat 0.20 × calories,
  low carb remaining − 0.20 × calories, keto remaining − min(4 × 30, remaining)
fat kcal = min(remaining, max(fat kcal, 9 × 0.5 × reference kg, 0.20 × calories))
carb g = (remaining − fat kcal) ÷ 4
Atwater factors: protein 4, carbs 4, fat 9 kcal/g`,
    limitations: 'macroSplitMethodLimitations',
    ownChoices: 'macroSplitMethodOwnChoices',
    citations: [citations.iom2005, citations.thomas2016, citations.whittaker2021, citations.iraki2019, citations.feinman2015, citations.henselmans2022, citations.fao2003],
  },
  'calorie-floor': {
    title: 'calorieFloorMethodTitle',
    summary: 'calorieFloorMethodSummary',
    formula: `floor = 1,200 (female), 1,500 (male), 1,350 (not stated)
target = max(floor, expenditure − min(goal deficit, 0.25 × expenditure))`,
    limitations: 'calorieFloorMethodLimitations',
    ownChoices: 'calorieFloorMethodOwnChoices',
    citations: [citations.jensen2014, citations.niddk, citations.nice2025],
  },
  'calorie-cycling': {
    title: 'calorieCyclingMethodTitle',
    summary: 'calorieCyclingMethodSummary',
    formula: `N = training days in the program (1–6)
bonus = min(0.10, 0.15 × (7 − N) ÷ N)
high day = target × (1 + bonus)
other days = target × (1 − bonus × N ÷ (7 − N))
weekly total = 7 × target`,
    limitations: 'calorieCyclingMethodLimitations',
    ownChoices: 'calorieCyclingMethodOwnChoices',
    citations: [citations.campbell2020, citations.peos2021],
  },
  'weight-change-rate': {
    title: 'weightChangeRateMethodTitle',
    summary: 'weightChangeRateMethodSummary',
    formula: `lose: 0.25% to min(1% × weight, 1.5 kg) a week
  default 0.5% (BMI < 25) or 0.75%; warning above 0.75% if BMI < 25
gain: 0.1% to min(1% × weight, 1.5 kg) a week
  default 0.25%; warning above 0.5%
daily kcal = weekly kg × 7,700 ÷ 7`,
    limitations: 'weightChangeRateMethodLimitations',
    ownChoices: 'weightChangeRateMethodOwnChoices',
    citations: [citations.helms2014b, citations.garthe2011, citations.purcell2014, citations.iraki2019, citations.helms2023, citations.wishnofsky1958, citations.hall2008],
  },
  'goal-timeline': {
    title: 'goalTimelineMethodTitle',
    summary: 'goalTimelineMethodSummary',
    formula: `weeks = ⌈|target weight − current weight| ÷ weekly rate⌉
target change by goal ≈ 24 kcal/day × kg to go`,
    limitations: 'goalTimelineMethodLimitations',
    citations: [citations.hall2011, citations.guo2018, citations.martins2020, citations.thomas2014],
  },
  'goal-progress': {
    title: 'progressGoalProgress',
    summary: 'goalProgressMethodSummary',
    formula: 'progress = clamp(|start − trend weight| ÷ |start − target|, 0, 1)',
    limitations: 'goalProgressMethodLimitations',
    citations: [citations.schneditz2023],
  },
  'training.e1rm': {
    title: 'e1rmMethodTitle',
    summary: 'e1rmMethodSummary',
    formula: `n = reps + (10 − RPE)   (RPE logged)
n = reps                (no RPE)
e1RM = weight                 if n ≤ 1
e1RM = weight × (1 + n / 30)  if 1 < n ≤ 10
no estimate                   if n > 10`,
    limitations: 'e1rmMethodLimitations',
    ownChoices: 'e1rmMethodOwnChoices',
    citations: [citations.reynolds2006, citations.epley1985, citations.zourdos2016, citations.halperin2022, citations.richens2014, citations.ribeiro2024],
  },
  'training.smartProgression': {
    title: 'smartProgressionMethodTitle',
    summary: 'smartProgressionMethodSummary',
    formula: `step = max(weight × p, smallest increment), rounded to equipment
  p = 5% lower compound, 2.5% upper compound or untyped, 5% isolation/core
if step > 10% of weight and weight × (1 + reps/30) < (weight + step) × (1 + min/30):
  reps + 1 instead
reset weight = e1RM ÷ (1 + (min reps + RIR target)/30)
  clamped to 85–95% of the weight missed; 90% when there is no estimate
nothing heavier, no weight, or body weight → reps + 1
no range → 8–12, and reps under 8 are not a miss
time → max(round5(s × 1.1), s + 5); distance → max(round(m × 1.05), m + step)
  step = 1 m under 200 m, 10 m under 2 km, else 50 m
live: missed by 2+ → 5% lighter, rounded down; beat max by 2 at RPE ≤ 8 → + step
  only sets asked for the same as the one logged; drops and pieces are left alone`,
    limitations: 'smartProgressionMethodLimitations',
    ownChoices: 'smartProgressionMethodOwnChoices',
    citations: [citations.acsm2009, citations.plotkin2022, citations.helms2018, citations.robinson2024, citations.epley1985, citations.zourdos2016, citations.halperin2022, citations.rippetoe2011, citations.wendler2009],
  },
  'training.deload': {
    title: 'programDeloadWeek',
    summary: 'deloadMethodSummary',
    formula: `sets kept = max(1, ⌈planned working sets × 0.5⌉)
weight = planned weight × 0.90, rounded down to equipment
assistance = planned assistance × 1.10
progression afterwards reads past the deload week`,
    limitations: 'deloadMethodLimitations',
    ownChoices: 'deloadMethodOwnChoices',
    citations: [citations.bell2023, citations.rogerson2024, citations.bell2022, citations.coleman2024],
  },
  'training.warmups': {
    title: 'warmupSetsMethodTitle',
    summary: 'warmupSetsMethodSummary',
    formula: `count: isolation/core 1; compound reps ≤ 6 → 3, 7–12 → 2, > 12 → 1, unknown → 2
loads: 1 → 60%; 2 → 50, 75%; 3 → 45, 65, 82%; 4+ → 45, 60, 75, 85, 90…%
reps: ≤ 50% → 8, ≤ 70% → 5, ≤ 85% → 3, above → 2
no plan count: a warm-up rounded up to the working weight is dropped
no plan count and no load (bodyweight, assistance): no warm-ups
assisted, planned: assistance × (2 − share)`,
    limitations: 'warmupSetsMethodLimitations',
    ownChoices: 'warmupSetsMethodOwnChoices',
    citations: [citations.ribeiro2020, citations.ribeiro2021],
  },
  'training.rest': {
    title: 'restIntervalsMethodTitle',
    summary: 'restIntervalsMethodSummary',
    formula: `compound, reps ≤ 6 → 180 s; compound otherwise → 120 s
isolation → 90 s; core → 60 s; no type → your default (90 s)`,
    limitations: 'restIntervalsMethodLimitations',
    ownChoices: 'restIntervalsMethodOwnChoices',
    citations: [citations.acsm2009, citations.singer2024],
  },
  'training.tonnage': {
    title: 'tonnageMethodTitle',
    summary: 'tonnageMethodSummary',
    formula: `volume = Σ (external load × weights held + bodyweight × share − assistance) × reps × sides
bodyweight share = exercise's bodyweight contribution (setting on, your own workouts)`,
    limitations: 'tonnageMethodLimitations',
    ownChoices: 'tonnageMethodOwnChoices',
    citations: [citations.ebben2011, citations.suprak2011],
  },
  'volume.hardSets': {
    title: 'hardSetsMethodTitle',
    summary: 'hardSetsMethodSummary',
    formula: `hard set = completed AND not warm-up AND (RPE missing OR RPE ≥ 6)
set credit = min(2, 1 + 0.5 × finished drops or myo/rest-pause mini-sets)
muscle sets = Σ set credit × (1 if primary, 0.5 if secondary)
left + right pair = one set, worth its better half`,
    limitations: 'hardSetsMethodLimitations',
    ownChoices: 'hardSetsMethodOwnChoices',
    citations: [citations.pelland2026, citations.robinson2024, citations.refalo2023, citations.schoenfeld2021, citations.schoenfeld2017b],
  },
  'volume.tiers': {
    title: 'volumeTiersMethodTitle',
    summary: 'volumeTiersMethodSummary',
    formula: `< 4 sets/week    below maintenance
4 to < 10        maintaining
10–20            productive
> 20             high`,
    limitations: 'volumeTiersMethodLimitations',
    ownChoices: 'volumeTiersMethodOwnChoices',
    citations: [citations.pelland2026, citations.schoenfeld2017, citations.bazvalle2022, citations.spiering2021, citations.pelland],
  },
  'volume.plannedSets': {
    title: 'plannedSetsMethodTitle',
    summary: 'plannedSetsMethodSummary',
    formula: 'planned sets = Σ planned sets × (1 if primary, 0.5 if secondary)',
    limitations: 'plannedSetsMethodLimitations',
    citations: [citations.pelland2026],
  },
  'volume.recommendation': {
    title: 'volumeRecommendationTitle',
    summary: 'volumeRecommendationMethodSummary',
    formula: `baseline = median weekly hard sets, last 4 weeks
  (fewer than 4 trained weeks: clamped into 10–20)
trend = median over primary exercises of
        least-squares slope of e1RM ÷ mean e1RM × 7 × 100  (%/week)
adherence < 80%                  → be consistent first
trend < −0.5 OR RPE drift ≥ +1   → reduce 20–33%
trend > +0.5                     → keep
otherwise                        → add max(10%, 1 set) to 20%
floor 4 sets (6 from age 60); suggestions rounded to whole sets`,
    limitations: 'volumeRecommendationMethodLimitations',
    ownChoices: 'volumeRecommendationMethodOwnChoices',
    citations: [citations.scarpelli2022, citations.camargo2026, citations.spiering2021, citations.pelland2026],
  },
  'habits.weeklyGoal': {
    title: 'weeklyGoalMethodTitle',
    summary: 'weeklyGoalSparesMethodSummary',
    formula: `week met = sessions in the week ≥ goal
streak = met weeks since the last short week with no spare,
         this week included once met
short week = 1 to goal − 1 sessions; a week with none is passed over
spare weeks: +1 at every 4th met week in a row, 2 at most
a short week, once over, uses 1 spare and keeps the streak
default goal 3; range 1–7`,
    limitations: 'weeklyGoalSparesMethodLimitations',
    ownChoices: 'weeklyGoalSparesMethodOwnChoices',
    citations: [citations.bull2020, citations.currier2026, citations.lally2010, citations.sharif2021],
  },
  'habits.stepGoal': {
    title: 'stepGoalMethodTitle',
    summary: 'stepGoalMethodSummary',
    formula: `goal = your chosen goal, else
       8,000 steps/day under 60
       7,000 steps/day from 60`,
    limitations: 'stepGoalMethodLimitations',
    ownChoices: 'stepGoalMethodOwnChoices',
    citations: [citations.paluch2022, citations.ding2025],
  },
  'habits.adherenceBand': {
    title: 'adherenceBandMethodTitle',
    summary: 'adherenceBandMethodSummary',
    formula: `calories on target: |eaten − target| ≤ 10% × target
protein on target: eaten ≥ target`,
    limitations: 'adherenceBandMethodLimitations',
    ownChoices: 'adherenceBandMethodOwnChoices',
    citations: [citations.cfr21],
  },
  'habits.waistToHeight': {
    title: 'waistToHeightMethodTitle',
    summary: 'waistToHeightMethodSummary',
    formula: `ratio = waist (cm) ÷ height (cm)
< 0.50       under half your height (0.40–0.49 healthy)
0.50–0.59    increased risk
≥ 0.60       high risk`,
    limitations: 'waistToHeightMethodLimitations',
    citations: [citations.nice2025],
  },
  'habits.waistToHip': {
    title: 'waistToHipMethodTitle',
    summary: 'waistToHipMethodSummary',
    formula: `ratio = waist (cm) ÷ hip (cm)
substantially increased risk: ≥ 0.90 (men), ≥ 0.85 (women)`,
    limitations: 'waistToHipMethodLimitations',
    citations: [citations.who2011, citations.nice2025],
  },
} as const satisfies Record<string, Method>;

export type MethodId = keyof typeof methods;
