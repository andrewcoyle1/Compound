/**
 * What the coach draws under an answer: `compound.coach.v1`, sent as A2UI messages
 * (`a2ui.dart` and `coach_catalog.dart` in `compound_models`). Every figure is the server's.
 */
import type { CoachBlock } from '@/models/social';

const version = 'v0.9';
const catalog = 'compound.coach.v1';

const trendMetrics = ['weight', 'exercise_e1rm', 'expenditure', 'steps'] as const;
const units = ['kg', 'lb', 'kg_per_week', 'lb_per_week', 'kcal', 'g', 'steps'] as const;
const nutrients = ['calories', 'protein', 'carbs', 'fat'] as const;
const statKeys = [
  'weight_trend', 'weight_rate_per_week', 'goal_weight', 'expenditure', 'calorie_target', 'protein_target', 'today_calories', 'today_protein', 'steps_average', 'exercise_e1rm',
] as const;
const actionKinds = ['log_weight', 'log_meal', 'start_workout', 'open_exercise', 'open_metric', 'open_check_in', 'open_diet_plan'] as const;
const openMetrics = ['weight', 'expenditure', 'steps'] as const;

export type CoachUnit = (typeof units)[number];
export type StatKey = (typeof statKeys)[number];
export type TrendMetric = (typeof trendMetrics)[number];
/** `day` is a local day. */
export type CoachPoint = { day: string; value: number };
/** A missing `value` is one the coach didn't have. */
export type CoachStat = { key: StatKey; value?: number; unit: CoachUnit; exerciseName?: string };
export type TargetRow = { nutrient: (typeof nutrients)[number]; value?: number; target?: number; unit: CoachUnit };
export type CoachAction =
  | { kind: Exclude<(typeof actionKinds)[number], 'open_exercise' | 'open_metric'> }
  | { kind: 'open_exercise'; exerciseId: string; exerciseName?: string }
  | { kind: 'open_metric'; metric: (typeof openMetrics)[number] };

export type CoachDrawing =
  | { kind: 'trend'; metric: TrendMetric; points: CoachPoint[]; trend?: CoachPoint[]; unit: CoachUnit; exerciseName?: string }
  | { kind: 'targets'; /** Today's when missing. */ day?: string; rows: TargetRow[] }
  | { kind: 'stats'; stats: CoachStat[] }
  | { kind: 'actions'; actions: CoachAction[] }
  | { kind: 'followUps'; questions: string[] };

type Json = Record<string, unknown>;

function object(value: unknown): Json {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new TypeError('Not an object');
  return value as Json;
}
function list(value: unknown): unknown[] {
  if (!Array.isArray(value)) throw new TypeError('Not a list');
  return value;
}
function text(value: unknown): string {
  if (typeof value !== 'string') throw new TypeError('Not text');
  return value;
}
function number(value: unknown): number {
  if (typeof value !== 'number') throw new TypeError('Not a number');
  return value;
}
function one<const T extends string>(known: readonly T[], value: unknown): T {
  const found = known.find((one) => one === value);
  if (!found) throw new TypeError(`Unknown: ${String(value)}`);
  return found;
}
const optional = <T>(read: (value: unknown) => T, value: unknown): T | undefined => (value == null ? undefined : read(value));

/** A JSON pointer's keys; none for the root. */
const keysOf = (path: string) =>
  path
    .split('/')
    .filter(Boolean)
    .map((key) => key.replaceAll('~1', '/').replaceAll('~0', '~'));

const written = (root: unknown, [key, ...rest]: string[], value: unknown): unknown => {
  if (key === undefined) return value;
  const current = typeof root === 'object' && root !== null && !Array.isArray(root) ? (root as Json) : {};
  return { ...current, [key]: written(current[key], rest, value) };
};

const readAt = (root: unknown, path: string) =>
  keysOf(path).reduce<unknown>((at, key) => (typeof at === 'object' && at !== null ? (at as Json)[key] : undefined), root);

/** The first component a surface's messages describe, with its values filled in from their data. */
function rootOf(messages: readonly unknown[]): { component: string; prop: (name: string) => unknown } {
  const [first, ...rest] = messages.map(object);
  const created = object(first?.createSurface);
  if (first?.version !== version || created.catalogId !== catalog) throw new TypeError('Not a surface this app draws');
  const surfaceId = text(created.surfaceId);
  let root: Json | undefined;
  let data: unknown;
  for (const message of rest) {
    const { updateComponents, updateDataModel } = message;
    const update = object(updateComponents ?? updateDataModel);
    if (message.version !== version || update.surfaceId !== surfaceId) throw new TypeError('Not for this surface');
    if (updateComponents) root = list(update.components).map(object).findLast(({ id }) => id === 'root') ?? root;
    else data = written(data, keysOf(text(update.path)), update.value);
  }
  if (!root) throw new TypeError('Nothing to draw');
  const component = root;
  return {
    component: text(component.component),
    prop(name) {
      const value = component[name];
      const isBound = typeof value === 'object' && value !== null && !Array.isArray(value) && Object.keys(value).length === 1 && 'path' in value;
      return isBound ? readAt(data, text(value.path)) : value;
    },
  };
}

const dayPattern = /^\d{4}-\d{2}-\d{2}/;
function day(value: unknown): string {
  const [key] = dayPattern.exec(text(value)) ?? [];
  if (!key) throw new TypeError('Not a day');
  return key;
}

function point(value: unknown): CoachPoint {
  const { x, y } = object(value);
  return { day: day(x), value: number(y) };
}

function stat(value: unknown): CoachStat {
  const stored = object(value);
  const [name, ...id] = text(stored.key).split(':');
  const key = one(statKeys, name);
  // An estimated 1RM names its exercise, and nothing else does.
  if ((key === 'exercise_e1rm') !== id.length > 0) throw new TypeError('Not a figure');
  return { key, value: optional(number, stored.value), unit: one(units, stored.unit), exerciseName: optional(text, stored.exerciseName) };
}

function targetRow(value: unknown): TargetRow {
  const stored = object(value);
  return { nutrient: one(nutrients, stored.nutrient), value: optional(number, stored.value), target: optional(number, stored.target), unit: one(units, stored.unit) };
}

function action(value: unknown): CoachAction {
  const stored = object(value);
  const kind = one(actionKinds, stored.kind);
  if (kind === 'open_exercise') return { kind, exerciseId: text(stored.exerciseId), exerciseName: optional(text, stored.exerciseName) };
  if (kind === 'open_metric') return { kind, metric: one(openMetrics, stored.metric) };
  return { kind };
}

/** What a block draws, or undefined when this app can't: its `fallback` is then shown in its place. */
export function drawingOf(block: CoachBlock): CoachDrawing | undefined {
  try {
    const { component, prop } = rootOf(block.messages);
    switch (component) {
      case 'TrendChart': {
        const trend = optional(list, prop('trend'))?.map(point);
        return {
          kind: 'trend', metric: one(trendMetrics, prop('metric')), points: list(prop('points')).map(point),
          // The server sends an empty one when it has none.
          trend: trend?.length ? trend : undefined,
          unit: one(units, prop('unit')), exerciseName: optional(text, prop('exerciseName')),
        };
      }
      case 'TargetBars': {
        const on = prop('day');
        return { kind: 'targets', day: on == null || on === 'today' ? undefined : day(on), rows: list(prop('rows')).map(targetRow) };
      }
      case 'StatRow':
        return { kind: 'stats', stats: list(prop('stats')).map(stat) };
      case 'Actions':
        return { kind: 'actions', actions: list(prop('actions')).map(action) };
      case 'FollowUps':
        return { kind: 'followUps', questions: list(prop('questions')).map(text) };
      default:
        return undefined;
    }
  } catch {
    return undefined;
  }
}
