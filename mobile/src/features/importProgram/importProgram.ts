/** Making a program from a file (`program_importer.dart`). */
import type { Change } from '@/data/changes';
import { paths } from '@/data/sources';
import { copiedDays, savingExercise } from '@/features/library/copies';
import { mesocycleColors, mesocycleIcons } from '@/features/programs/mesocycleDesign';
import type { Value } from '@/models/codec';
import { type Exercise, type Macrocycle, type Mesocycle, type WorkoutTemplate, type WorkoutTemplateExercise, macrocycle as macrocycleModel, mesocycle as mesocycleModel, setTarget } from '@/models/training';

import { ImportError } from './errors';
import { csvGrid, decodedText, xlsxGrid } from './grid';
import { type ProgramSheet, type Range, type SheetBlock, type SheetLabels, type SheetRow, programSheet } from './programSheet';

export type PickedFile = { name: string; bytes: Uint8Array };
type SetTarget = Value<typeof setTarget>;
/** What a file holds: a spreadsheet's program, or the app's own mesocycles. */
export type ProgramFile = { name: string } & ({ sheet: ProgramSheet } | { mesocycles: Mesocycle[] });

/** Reads an `.xlsx`, `.csv` or `.json` file. Throws an `ImportError`. */
export function programFile({ name: fileName, bytes }: PickedFile, labels: SheetLabels): ProgramFile {
  const [, name = fileName, extension = ''] = /^(.*)\.([^.]*)$/s.exec(fileName) ?? [];
  switch (extension.toLowerCase()) {
    case 'xlsx':
      return { name, sheet: programSheet(xlsxGrid(bytes), labels) };
    case 'csv':
      return { name, sheet: programSheet(csvGrid(decodedText(bytes)), labels) };
    case 'json':
      return { name, mesocycles: mesocyclesIn(decodedText(bytes)) };
    default:
      throw new ImportError({ kind: 'unreadable' });
  }
}

/** The SwiftUI app's JSON: a list of mesocycles or one, with dates as seconds since 1 January 2001. */
function mesocyclesIn(text: string): Mesocycle[] {
  try {
    const read: unknown = withDates(JSON.parse(text));
    return (Array.isArray(read) ? read : [read]).map((one) => mesocycleModel.decode(one));
  } catch {
    throw new ImportError({ kind: 'unreadable' });
  }
}

function withDates(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(withDates);
  if (typeof value !== 'object' || value === null) return value;
  return Object.fromEntries(
    Object.entries(value).map(([key, one]) => [key, typeof one === 'number' && (key === 'date_created' || key === 'date_modified') ? new Date(Date.UTC(2001, 0, 1) + one * 1000) : withDates(one)]),
  );
}

// Matching

export type Resolve = (name: string) => Exercise | undefined;

/** The exercises and alternatives that nothing matches, once each, in the sheet's order. */
export function unmatchedNames(file: ProgramFile, resolve: Resolve): string[] {
  if (!('sheet' in file)) return [];
  const names = rowsOf(file.sheet).flatMap(({ exerciseName, substitutions }) => [exerciseName, ...substitutions]);
  return [...new Set(names)].filter((name) => !resolve(name));
}

const rowsOf = ({ blocks }: ProgramSheet) => blocks.flatMap(({ weeks }) => weeks.flatMap(({ days }) => days.flatMap(({ rows }) => rows)));

/** An exercise the sheet names and the user hasn't got. It counts each side when the sheet does. */
export function importedExercise(name: string, file: ProgramFile, { uid, now, newId }: Made): Exercise {
  const isPerSide = 'sheet' in file && rowsOf(file.sheet).some((row) => row.exerciseName === name && row.isPerSide);
  return {
    id: newId(), authorId: uid, name, trackableMetrics: ['weight', 'reps'], laterality: isPerSide ? 'unilateral' : 'bilateral', muscleGroups: {}, isBodyweight: false,
    equipmentVariations: [], rangeOfMotion: 0, stability: 0, bodyWeightContribution: 0, alternateNames: [], isSystemExercise: false, dateCreated: now, dateModified: now,
    clickCount: 0, bookmarkCount: 0, favouriteCount: 0,
  };
}

// Building

type Made = { uid: string; now: Date; newId: () => string; /** What a day without exercises is called. */ restDay: string };
export type ImportedProgram = { macrocycle: Macrocycle; mesocycles: Mesocycle[]; /** Those a file from the app brings with it. */ exercises: Exercise[] };

/** The program a file makes: a mesocycle for each block, in a macrocycle that hasn't started. Every name must resolve. */
export function importedProgram(file: ProgramFile, library: readonly Exercise[], resolve: Resolve, made: Made): ImportedProgram {
  const { mesocycles, exercises, title } = 'sheet' in file ? fromSheet(file.sheet, resolve, made) : fromMesocycles(file, library, made);
  if (mesocycles.length === 0) throw new ImportError({ kind: 'noExercises' });
  const { uid, now, newId } = made;
  return {
    mesocycles,
    exercises,
    macrocycle: {
      id: newId(), authorId: uid, name: title ?? mesocycles[0]!.name, mesocycleIds: mesocycles.map(({ id }) => id), status: 'notStarted', mesocycleIndex: 0,
      mesocycleStartedAt: now, skips: [], iteration: 1, dateCreated: now, dateModified: now,
    },
  };
}

type Built = { title?: string; mesocycles: Mesocycle[]; exercises: Exercise[] };

function fromSheet(sheet: ProgramSheet, resolve: Resolve, made: Made): Built {
  const { uid, now, newId } = made;
  const mesocycles = sheet.blocks
    .filter(({ weeks }) => weeks.length > 0)
    .map((block): Mesocycle => {
      checkWeeks(block);
      return {
        id: newId(), authorId: uid, name: block.name, icon: mesocycleIcons[0], colour: mesocycleColors[0], numMicrocycles: block.weeks.length, deload: 'none', periodisation: false,
        workoutTemplates: block.weeks[0]!.days.map((_, day) => dayPlan(block, day, resolve, made)), dateCreated: now, dateModified: now,
      };
    });
  return { title: sheet.title, mesocycles, exercises: [] };
}

function fromMesocycles(file: { name: string; mesocycles: Mesocycle[] }, library: readonly Exercise[], made: Made): Built {
  const { uid, now, newId } = made;
  // Copied together, so an exercise that several use is copied once.
  const { days, exercises } = copiedDays(file.mesocycles.flatMap(({ workoutTemplates }) => workoutTemplates), library, made);
  const mesocycles = file.mesocycles.map((mesocycle): Mesocycle => {
    const own = days.splice(0, mesocycle.workoutTemplates.length);
    return { ...mesocycle, id: newId(), authorId: uid, dateCreated: now, dateModified: now, workoutTemplates: own.length > 0 ? own : [restDay(made)] };
  });
  return { title: mesocycles.length > 1 ? file.name : undefined, mesocycles, exercises };
}

const restDay = ({ uid, now, newId, restDay: name }: Made): WorkoutTemplate => ({ workoutId: newId(), authorId: uid, name, exercises: [], dateCreated: now, dateModified: now });

/** A mesocycle repeats one set of days, so every week must have the first's, with the same exercises. */
function checkWeeks({ weeks: [first, ...others] }: SheetBlock) {
  const same = (a: readonly string[], b: readonly string[]) => a.length === b.length && a.every((name, index) => name === b[index]);
  for (const { label, days } of others) {
    if (!same(days.map(({ name }) => name), first!.days.map(({ name }) => name))) throw new ImportError({ kind: 'daysDiffer', week: label, row: days[0]!.row });
    days.forEach(({ name, rows, row }, index) => {
      const names = first!.days[index]!.rows.map(({ exerciseName }) => exerciseName);
      if (!same(rows.map(({ exerciseName }) => exerciseName), names)) throw new ImportError({ kind: 'exercisesDiffer', week: label, day: name, row });
    });
  }
}

function dayPlan(block: SheetBlock, index: number, resolve: Resolve, made: Made): WorkoutTemplate {
  const day = block.weeks[0]!.days[index]!;
  if (day.isRest) return restDay(made);
  const { uid, now, newId } = made;
  const supersets = new Map(day.rows.flatMap(({ supersetTag }) => (supersetTag ? [supersetTag] : [])).map((tag) => [tag, newId()]));
  return {
    workoutId: newId(), authorId: uid, name: day.name, dateCreated: now, dateModified: now,
    exercises: day.rows.map((row, place): WorkoutTemplateExercise => {
      const exercise = resolve(row.exerciseName);
      if (!exercise) throw new Error(`Nothing matches ${row.exerciseName}`);
      return {
        id: newId(), exercise, setRestTimers: false, notes: row.notes, warmupSetCount: row.warmupSets && Math.round(row.warmupSets.high), restSeconds: restSeconds(row.rest),
        substituteExerciseIds: row.substitutions.flatMap((name) => resolve(name)?.id ?? []), supersetGroupId: row.supersetTag && supersets.get(row.supersetTag), linkUrl: row.linkUrl,
        ...targetsByWeek(block.weeks.map(({ days }) => setTargets(days[index]!.rows[place]!, newId))),
      };
    }),
  };
}

/** The first week's targets, and each later week's that differ from the week before's. */
function targetsByWeek(weeks: SetTarget[][]): Pick<WorkoutTemplateExercise, 'setTargets' | 'setTargetsByMicrocycle'> {
  const plain = (targets: SetTarget[]) => JSON.stringify(targets.map((target) => ({ ...target, id: '' })));
  return {
    setTargets: weeks[0]!,
    setTargetsByMicrocycle: weeks.flatMap((targets, index) => (index > 0 && plain(targets) !== plain(weeks[index - 1]!) ? [{ fromMicrocycle: index + 1, setTargets: targets }] : [])),
  };
}

/** The middle of the range, to the nearest 15 seconds and never none. */
const restSeconds = (rest: Range | undefined) => rest && Math.max(Math.round((rest.low + rest.high) / 2 / 15) * 15, 15);

/** A row's working sets. RIR columns count over RPE, and the technique is the last set's. */
export function setTargets({ workingSets, reps, rirPerSet, earlyRpe, lastRpe, technique }: SheetRow, newId: () => string): SetTarget[] {
  const hasRir = rirPerSet.some((rir) => rir !== undefined);
  return Array.from({ length: workingSets }, (_, index) => {
    const isLast = index === workingSets - 1;
    const rir = hasRir ? rirPerSet[index] : rirOf(isLast ? lastRpe : earlyRpe);
    const range = reps && { minReps: Math.round(reps.low), maxReps: Math.round(reps.high) };
    return { id: newId(), setNumber: index + 1, ...range, rirTarget: rir, setType: 'standard', ...(isLast && technique ? taken(technique) : undefined) };
  });
}

/** 10 less the upper RPE, rounded down and kept to 0 to 5. */
const rirOf = (rpe: Range | undefined) => rpe && Math.min(Math.max(Math.floor(10 - rpe.high), 0), 5);

/** How a technique changes the last set: "Two Drop Sets (~25%)", "Static Hold (20 sec)". "Failure" comes last, as others mention it. */
function taken(technique: string): Partial<SetTarget> {
  const text = technique.toLowerCase();
  const number = (pattern: RegExp) => {
    const found = pattern.exec(text)?.[1];
    return found === undefined ? undefined : Number(found);
  };
  const holdSeconds = () => number(/(\d+)\s*(?:s\b|sec)/);
  if (text.includes('drop')) {
    const word = /\b(one|two|three|four)\b/.exec(text)?.[1];
    const dropCount = word ? ['one', 'two', 'three', 'four'].indexOf(word) + 1 : number(/(\d+)\s*(?:x\s*)?drop/);
    return { setType: 'drop', dropCount, dropStepPercent: number(/(\d+)\s*%/) };
  }
  if (text.includes('myo')) return { setType: 'myo', miniSetCount: 3 };
  if (/llp|lengthened|extend/.test(text)) return { setType: 'partials' };
  if (text.includes('stretch')) return { setType: 'stretch', holdSeconds: holdSeconds() };
  if (text.includes('hold')) return { setType: 'hold', holdSeconds: holdSeconds() };
  return text.includes('failure') ? { setType: 'amrap', rirTarget: 0 } : {};
}

// Saving

/** `created` are the exercises the user had made for names that nothing matched. */
export const savingProgram = ({ macrocycle, mesocycles, exercises }: ImportedProgram, created: readonly Exercise[], uid: string): Change[] => [
  ...[...created, ...exercises].map(savingExercise),
  ...mesocycles.map((mesocycle) => ({ path: `${paths.mesocycles(uid)}/${mesocycle.id}`, stored: mesocycleModel.encode(mesocycle) })),
  { path: `${paths.macrocycles(uid)}/${macrocycle.id}`, stored: macrocycleModel.encode(macrocycle) },
];

/** What saving would make. */
export function summaryOf(mesocycles: readonly Mesocycle[]) {
  const days = mesocycles.flatMap(({ workoutTemplates }) => workoutTemplates).filter(({ exercises }) => exercises.length > 0);
  const exercises = days.flatMap((day) => day.exercises);
  const targets = exercises.flatMap((planned) => [planned.setTargets, ...planned.setTargetsByMicrocycle.map((week) => week.setTargets)].flat());
  return {
    blocks: mesocycles.length,
    weeks: mesocycles.reduce((sum, { numMicrocycles }) => sum + numMicrocycles, 0),
    days: days.length,
    exercises: exercises.length,
    techniques: [...new Set(targets.map(({ setType }) => setType))].filter((type) => type !== 'standard'),
    withWarmups: exercises.filter(({ warmupSetCount }) => warmupSetCount !== undefined).length,
    withRest: exercises.filter((planned) => planned.restSeconds !== undefined).length,
  };
}
