import { t } from '@/l10n';
import type { EquipmentKind, ExerciseType, Laterality, TrackableMetric } from '@/models/training';

const capitalized = <T extends string>(text: T) => `${text[0]!.toUpperCase()}${text.slice(1)}` as Capitalize<T>;

/** "Upper Compound" */
export const exerciseTypeName = (type: ExerciseType): string => t(`exerciseType${capitalized(type)}`);
/** "Unilateral" */
export const lateralityName = (laterality: Laterality): string => t(`laterality${capitalized(laterality)}`);
/** "Reps Per Side" */
export const metricName = (metric: TrackableMetric): string => t(`metric${capitalized(metric)}`);
/** "Cable Machines" */
export const equipmentKindName = (kind: EquipmentKind): string => t(`equipmentKind${capitalized(kind)}`);
