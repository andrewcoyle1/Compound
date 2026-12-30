/** A training program as a spreadsheet wrote it, before any exercise is matched (`program_sheet_parser.dart`). */
import { ImportError } from './errors';
import { type Cell, type Grid, isoDate } from './grid';

/** "6-8" is 6 to 8, and "20" is 20 to 20. */
export type Range = { low: number; high: number };

export type SheetRow = {
  /** Without its superset's tag. */
  exerciseName: string;
  /** "S1" of "S1: Incline Press". Rows of a day that share one are a superset. */
  supersetTag?: string;
  /** How the last set is taken further. */
  technique?: string;
  warmupSets?: Range;
  workingSets: number;
  reps?: Range;
  /** "10 per leg" */
  isPerSide: boolean;
  earlyRpe?: Range;
  lastRpe?: Range;
  /** The "RIR (Set 1)" columns, in order. */
  rirPerSet: (number | undefined)[];
  /** In seconds. */
  rest?: Range;
  substitutions: string[];
  notes?: string;
  linkUrl?: string;
};
/** `row` is the sheet's own that the day starts on, counted from 1. */
export type SheetDay = { name: string; isRest: boolean; rows: SheetRow[]; row: number };
export type SheetWeek = { label: string; days: SheetDay[] };
export type SheetBlock = { name: string; weeks: SheetWeek[] };
export type ProgramSheet = { title?: string; blocks: SheetBlock[] };

/** What to call the parts a sheet doesn't name. */
export type SheetLabels = { firstWeek: string; firstDay: string; untitled: string };

// Columns

const rules = {
  technique: (name: string) => name.includes('intensity') || name.includes('technique'),
  warmupSets: (name: string) => name.startsWith('warm'),
  workingSets: (name: string) => name.startsWith('working sets') || name === 'sets',
  reps: (name: string) => name.startsWith('reps') || name.startsWith('rep range'),
  earlyRpe: (name: string) => name.startsWith('early') && name.includes('rpe'),
  lastRpe: (name: string) => name.startsWith('last') && name.includes('rpe'),
  rest: (name: string) => name.startsWith('rest'),
  notes: (name: string) => name.startsWith('notes'),
};
type Kind = keyof typeof rules;

export type Columns = Partial<Record<Kind, number>> & {
  exercise: number;
  /** Where weeks and days are named: the first column with a name before the exercises'. */
  marker?: number;
  rir: number[];
  substitutions: number[];
};

const nameOf = (cell: Cell | undefined) => (cell?.text ?? '').trim().toLowerCase();

function rirColumns(names: readonly string[]): number[] {
  const found = names.flatMap((name, column) => (name.startsWith('rir') ? [{ column, set: Number(/\d+/.exec(name)?.[0] ?? NaN) }] : []));
  return found
    .map(({ column, set }, index) => ({ column, set: Number.isNaN(set) ? index + 1 : set }))
    .sort((a, b) => a.set - b.set)
    .map(({ column }) => column);
}

/** The columns a header row names, or none when no cell of it reads "Exercise". The first of a kind counts; others are ignored. */
export function columnsOf(header: readonly (Cell | undefined)[]): Columns | undefined {
  const names = header.map(nameOf);
  const exercise = names.indexOf('exercise');
  if (exercise < 0) return undefined;
  const first = names.findIndex((name) => name !== '');
  const columns: Columns = { exercise, marker: first < exercise ? first : undefined, rir: rirColumns(names), substitutions: [] };
  names.forEach((name, column) => {
    if (column === exercise || name === '' || name.startsWith('rir')) return;
    if (name.startsWith('substitution')) return void columns.substitutions.push(column);
    const kind = (Object.keys(rules) as Kind[]).find((one) => rules[one](name));
    if (kind) columns[kind] ??= column;
  });
  return columns;
}

// The sheet

/**
 * - A row with a cell reading "Exercise" names the columns, until the next such row.
 * - The first column carries the structure: "Week 2" and "Deload Week" start a week, "Rest Day" is one, and a name beside
 *   an exercise starts a day, which carries on down.
 * - A line of its own before a week or a header starts a block. The first of the sheet is the program's title.
 */
export function programSheet(grid: Grid, labels: SheetLabels): ProgramSheet {
  const builder = new Builder(labels);
  let columns: Columns | undefined;

  grid.forEach((cells, index) => {
    const row = index + 1;
    const lines = distinct(cells);
    if (lines.length === 0) return;
    const at = (column: number | undefined) => (column === undefined ? undefined : cells[column]);

    const header = columnsOf(cells);
    if (header) {
      columns = header;
      builder.sawHeader = true;
      const marker = cellText(at(header.marker));
      if (marker && isWeekLabel(marker)) builder.startWeek(marker);
      return;
    }
    const exercise = columns && cellText(at(columns.exercise));
    // Some sheets name these on the line below, under "Failure?".
    if (columns && !exercise && lines.some((line) => line.toLowerCase().startsWith('rir'))) {
      if (columns.rir.length === 0) columns = { ...columns, rir: rirColumns(cells.map(nameOf)) };
      return;
    }
    if (lines.length === 1) return structuralLine(lines[0]!, index, grid, builder);
    const marker = cellText(at(columns ? columns.marker : 0));
    if (columns && exercise) {
      const day = marker && dayNameOf(marker);
      if (day && !isWeekLabel(day) && day !== builder.dayName) builder.startDay(day, row);
      builder.append(sheetRow(exercise, at, columns, row), row);
    } else {
      const line = marker ?? (columns && columns.marker === undefined ? cellText(cells[0]) : undefined);
      if (line) structuralLine(line, index, grid, builder);
    }
  });

  if (!builder.sawHeader) throw new ImportError({ kind: 'noHeader' });
  const sheet = builder.finish();
  if (!sheet.blocks.some(({ weeks }) => weeks.some(({ days }) => days.some(({ rows }) => rows.length > 0)))) throw new ImportError({ kind: 'noExercises' });
  return sheet;
}

const distinct = (cells: readonly (Cell | undefined)[]) => [...new Set(cells.flatMap((cell) => cellText(cell) ?? []))];

/** A line with no exercise: a week, a rest day, the title, a block or a day. */
function structuralLine(line: string, index: number, grid: Grid, builder: Builder) {
  if (isWeekLabel(line)) builder.startWeek(line);
  else if (line.toLowerCase().startsWith('rest')) builder.addRestDay(line, index + 1);
  else if (builder.title === undefined && !builder.sawHeader && builder.blocks.length === 0) builder.title = line;
  else if (startsBlock(index, grid)) builder.nextBlock = line;
  else if (builder.hasWeek) builder.startDay(dayNameOf(line), index + 1);
}

/** Whether what comes next is a week or a header. */
function startsBlock(index: number, grid: Grid): boolean {
  const next = grid.slice(index + 1).find((cells) => distinct(cells).length > 0);
  if (!next) return false;
  const lines = distinct(next);
  return columnsOf(next) !== undefined || (lines.length === 1 && isWeekLabel(lines[0]!));
}

function sheetRow(name: string, at: (column: number | undefined) => Cell | undefined, columns: Columns, row: number): SheetRow {
  const workingSets = Math.round(rangeOf(at(columns.workingSets))?.high ?? 0);
  if (workingSets <= 0) throw new ImportError({ kind: 'workingSets', row });
  const [, tag, tagged] = /^([A-Za-z]{1,2}\d{1,2})\s*:\s*(.+)$/.exec(name) ?? [];
  return {
    exerciseName: tagged?.trim() ?? name,
    supersetTag: tag?.toUpperCase(),
    technique: cellText(at(columns.technique)),
    warmupSets: rangeOf(at(columns.warmupSets)),
    workingSets,
    reps: rangeOf(at(columns.reps)),
    isPerSide: /(per|each) (leg|side|arm)/i.test(at(columns.reps)?.text ?? ''),
    earlyRpe: rangeOf(at(columns.earlyRpe)),
    lastRpe: rangeOf(at(columns.lastRpe)),
    rirPerSet: columns.rir.map((column) => {
      const rir = rangeOf(at(column));
      return rir && Math.round(rir.low);
    }),
    rest: restOf(at(columns.rest)),
    substitutions: columns.substitutions.flatMap((column) => cellText(at(column)) ?? []),
    notes: cellText(at(columns.notes)),
    linkUrl: at(columns.exercise)?.link,
  };
}

/** Gathers the blocks, weeks and days as the rows go by. */
class Builder {
  title: string | undefined;
  sawHeader = false;
  /** Its name, until its first week. */
  nextBlock: string | undefined;
  readonly blocks: SheetBlock[] = [];
  private week: SheetWeek | undefined;
  private day: SheetDay | undefined;

  constructor(private readonly labels: SheetLabels) {}

  get dayName() {
    return this.day?.name;
  }

  get hasWeek() {
    return this.week !== undefined;
  }

  startWeek(label: string): SheetWeek {
    this.closeWeek();
    if (this.nextBlock !== undefined) this.blocks.push({ name: this.nextBlock, weeks: [] });
    this.nextBlock = undefined;
    return (this.week = { label, days: [] });
  }

  startDay(name: string, row: number, isRest = false): SheetDay {
    const week = this.week ?? this.startWeek(this.labels.firstWeek);
    this.day = { name, isRest, rows: [], row };
    week.days.push(this.day);
    return this.day;
  }

  addRestDay(name: string, row: number) {
    this.startDay(name, row, true);
    this.day = undefined;
  }

  append(row: SheetRow, number: number) {
    (this.day ?? this.startDay(this.labels.firstDay, number)).rows.push(row);
  }

  finish(): ProgramSheet {
    this.closeWeek();
    return { title: this.title, blocks: this.blocks };
  }

  /** One with no days, such as "Intro Week" above a "Week 1" header, isn't a week of its own. */
  private closeWeek() {
    const week = this.week;
    this.day = undefined;
    this.week = undefined;
    if (!week || week.days.length === 0) return;
    if (this.blocks.length === 0) this.blocks.push({ name: this.title ?? this.labels.untitled, weeks: [] });
    this.blocks.at(-1)!.weeks.push(week);
  }
}

// Values

/** Nothing for a blank cell, a dash or "N/A". */
function cellText(cell: Cell | undefined): string | undefined {
  const text = cell?.text.trim() ?? '';
  return ['', '-', '–', '—', 'n/a', 'na'].includes(text.toLowerCase()) ? undefined : text;
}

/** A name can be wrapped over lines inside its cell. */
const dayNameOf = (text: string) => text.trim().replace(/\s+/g, ' ');

/** "Week 3", "Week 1 (Intro)", "Deload Week" */
const isWeekLabel = (text: string) => /^week\s*\d+.*$/i.test(text) || text.toLowerCase().endsWith(' week');

/** "6-8", "~8-9", "20", "10 per leg". Excel turns "6-8" into 8 June, so a date is its month to its day. */
export function rangeOf(cell: Cell | undefined): Range | undefined {
  const text = cellText(cell);
  if (!cell || !text) return undefined;
  const date = cell.date ?? isoDate(text);
  const [, first, second] = /^[~≈]?\s*(\d+(?:\.\d+)?)\s*(?:-\s*(\d+(?:\.\d+)?))?/.exec(text.replace(/[–—]/g, '-')) ?? [];
  const ends = date ? [date.month, date.day] : first ? [Number(first), Number(second ?? first)] : undefined;
  return ends && { low: Math.min(...ends), high: Math.max(...ends) };
}

/** In seconds. Up to 10 with no unit is minutes. */
export function restOf(cell: Cell | undefined): Range | undefined {
  const range = rangeOf(cell);
  if (!cell || !range) return undefined;
  const text = cell.text.toLowerCase();
  const isMinutes = text.includes('min') || (!text.includes('s') && range.high <= 10);
  return isMinutes ? { low: range.low * 60, high: range.high * 60 } : range;
}
