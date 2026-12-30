/**
 * kcal per kg of weight change: Forbes' partition of a change into fat and fat-free mass (Forbes
 * 1987; Hall 2007) times their energy densities (Hall 2008); 7,700 when body fat is unknown.
 */
export const ENERGY_DENSITY = { conventionalKcalPerKg: 7700, fatKcalPerKg: 9440, leanKcalPerKg: 1816, forbesConstantKg: 10.4 } as const;

export function energyDensityKcalPerKg(weightKg: number | null | undefined, bodyFatPercent: number | null | undefined): number {
  if (weightKg == null || bodyFatPercent == null || !Number.isFinite(weightKg) || !(bodyFatPercent > 0 && bodyFatPercent < 100)) {
    return ENERGY_DENSITY.conventionalKcalPerKg;
  }
  const fatMassKg = (weightKg * bodyFatPercent) / 100;
  if (!(fatMassKg > 0)) return ENERGY_DENSITY.conventionalKcalPerKg;
  const fatShare = fatMassKg / (fatMassKg + ENERGY_DENSITY.forbesConstantKg);
  return fatShare * ENERGY_DENSITY.fatKcalPerKg + (1 - fatShare) * ENERGY_DENSITY.leanKcalPerKg;
}

/** The daily energy difference that moves weight by `weeklyChangeKg` a week. */
export function dailyKcalForWeeklyChange(weeklyChangeKg: number, kcalPerKg: number = ENERGY_DENSITY.conventionalKcalPerKg): number {
  return (weeklyChangeKg * kcalPerKg) / 7;
}
