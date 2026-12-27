import { readFileSync } from 'node:fs';
import { join } from 'node:path';

import { strToU8, zipSync } from 'fflate';

import { applyChanges } from '@/data/changes';
import { memoryStore } from '@/data/memoryStore';
import { systemExercises } from '@/features/library/exercises';
import type { Exercise } from '@/models/training';

import { ImportError } from './errors';
import { type Grid, csvGrid, decodedText, xlsxGrid } from './grid';
import { type ProgramFile, importedExercise, importedProgram, programFile, savingProgram, setTargets, summaryOf, unmatchedNames } from './importProgram';
import { nameMatcher } from './nameMatcher';
import { type ProgramSheet, columnsOf, programSheet, rangeOf, restOf } from './programSheet';

const bytesOf = (name: string) => new Uint8Array(readFileSync(join(__dirname, '../../../../contracts/fixtures/programs', name)));
const labels = { firstWeek: 'Week 1', firstDay: 'Day 1', untitled: 'Imported Program' };
const parsed = (csv: string) => programSheet(csvGrid(csv), labels);
const sample = (extension: 'xlsx' | 'csv' = 'csv') => (programFile({ name: `sample-program.${extension}`, bytes: bytesOf(`sample-program.${extension}`) }, labels) as { sheet: ProgramSheet }).sheet;
const problemOf = (act: () => unknown) => {
  try {
    act();
  } catch (error) {
    if (error instanceof ImportError) return error.problem;
    throw error;
  }
  return undefined;
};

const now = new Date(2026, 9, 15);
const ids = () => {
  let next = 0;
  return () => `id-${(next += 1)}`;
};
const made = () => ({ uid: 'me', now, newId: ids(), restDay: 'Rest Day' });
const named = (name: string, more: Partial<Exercise> = {}): Exercise => ({
  ...importedExercise(name, { name: '', mesocycles: [] }, made()), id: `ex-${name.toLowerCase().replaceAll(' ', '-')}`, isSystemExercise: true, ...more,
});

describe('a grid', () => {
  const texts = (grid: Grid) => grid.map((row) => row.map((cell) => cell?.text ?? null));
  const at = (grid: Grid, place: string) => grid[Number(place.slice(1)) - 1]?.[place.charCodeAt(0) - 65];

  it('of a CSV keeps quoted commas, quotes and lines', () => {
    expect(texts(csvGrid('\uFEFFa,,"Press, incline"\r\n"He said ""go""","Pause,\nthen drive"\rlast'))).toEqual([['a', null, 'Press, incline'], ['He said "go"', 'Pause,\nthen drive'], ['last']]);
    expect(texts(csvGrid('a,""'))).toEqual([['a', null]]);
    expect(decodedText(new Uint8Array([0x63, 0x61, 0x66, 0xe9]))).toBe('café');
    expect(decodedText(strToU8('café'))).toBe('café');
  });

  it('of a workbook reads dates, links and merged cells', () => {
    const grid = xlsxGrid(bytesOf('sample-program.xlsx'));
    expect(at(grid, 'A1')?.text).toBe('Sample Program');
    expect(at(grid, 'E6')).toEqual({ text: '2' });
    expect(at(grid, 'F6')).toEqual({ text: '2025-06-08', date: { month: 6, day: 8 } });
    expect(at(grid, 'B6')?.link).toBe('https://example.com/videos/incline-press');
    expect(['A6', 'A10', 'A11'].map((place) => at(grid, place)?.text)).toEqual(['Upper', 'Upper', 'Lower']);
  });

  it('of a workbook joins the runs of shared strings', () => {
    const grid = xlsxGrid(bytesOf('shared-stored.xlsx'));
    expect(at(grid, 'A2')?.text).toBe('Leg Curl & Raise ');
    expect(at(grid, 'D2')?.text).toBe('inline');
    expect(at(grid, 'B1')).toBeUndefined();
  });

  const workbook = {
    'xl/workbook.xml': '<workbook xmlns:r="r"><sheets><sheet name="S" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships><Relationship Id="rId1" Target="/xl/worksheets/s.xml"/></Relationships>',
  };
  const zipped = (files: Record<string, string>) => zipSync(Object.fromEntries(Object.entries(files).map(([name, text]) => [name, strToU8(text)])));

  it('of a workbook reads every kind of cell', () => {
    const grid = xlsxGrid(
      zipped({
        ...workbook,
        'xl/styles.xml':
          '<styleSheet><numFmts><numFmt numFmtId="164" formatCode="&quot;day&quot; [Red]0"/><numFmt numFmtId="165" formatCode="yyyy-mm"/></numFmts>' +
          '<cellXfs><xf numFmtId="0"/><xf numFmtId="164"/><xf numFmtId="165"/></cellXfs></styleSheet>',
        'xl/worksheets/s.xml':
          '<worksheet><sheetData><row><c r="A1" t="s"><v>7</v></c><c r="B1" t="str"><v>formula</v></c><c r="C1" t="b"><v>1</v></c><c r="D1" t="d"><v>2025-06-08T00:00:00</v></c>' +
          '<c r="E1" s="1"><v>2.5</v></c><c r="F1" s="2"><v>45816</v></c><c r="G1"/><c t="str"><v>nowhere</v></c></row><row><c r="A2" t="str"><v>merged</v></c></row></sheetData>' +
          '<mergeCells><mergeCell ref="A2:XFD3"/><mergeCell ref="A9"/></mergeCells></worksheet>',
      }),
    );
    expect(['A1', 'B1', 'C1', 'E1', 'F1', 'G1', 'B3'].map((place) => at(grid, place)?.text)).toEqual([undefined, 'formula', 'TRUE', '2.5', '2025-06-08', undefined, 'merged']);
    expect(at(grid, 'D1')?.date).toEqual({ month: 6, day: 8 });
    expect(grid[0]).toHaveLength(256);
  });

  it('is not made of anything else', () => {
    for (const bytes of [strToU8('Exercise,Sets'), zipped({ 'other.xml': '<a/>' }), zipped(workbook)]) expect(problemOf(() => xlsxGrid(bytes))).toEqual({ kind: 'unreadable' });
    expect(problemOf(() => programFile({ name: 'plan.pdf', bytes: strToU8('') }, labels))).toEqual({ kind: 'unreadable' });
  });
});

describe('a sheet', () => {
  it('reads the same from a workbook and a CSV, but for links', () => {
    const [workbook, csv] = [sample('xlsx'), sample()];
    expect(workbook.blocks[0]!.weeks[0]!.days[0]!.rows[0]!.linkUrl).toBeDefined();
    const plain = (sheet: ProgramSheet) => JSON.parse(JSON.stringify(sheet, (key, value: unknown) => (key === 'linkUrl' ? undefined : value))) as unknown;
    expect(plain(workbook)).toEqual(plain(csv));
    expect(csv.title).toBe('Sample Program');
    expect(csv.blocks.map(({ name, weeks }) => [name, ...weeks.map(({ label }) => label)])).toEqual([['Build', 'Week 1', 'Week 2'], ['Peak', 'Week 1', 'Week 2']]);
    expect(csv.blocks[0]!.weeks[0]!.days.map(({ name, isRest, rows, row }) => [name, isRest, rows.length, row])).toEqual([['Upper', false, 5, 6], ['Lower', false, 4, 11], ['Rest Day', true, 0, 15]]);
  });

  it('reads how each value is written', () => {
    const [upper, lower] = sample().blocks[0]!.weeks[0]!.days;
    expect(upper!.rows[0]).toMatchObject({
      exerciseName: 'Incline Press', supersetTag: 'S1', technique: 'Failure', warmupSets: { low: 2, high: 3 }, reps: { low: 6, high: 8 }, earlyRpe: { low: 7, high: 8 }, rest: undefined,
      substitutions: ['Machine Press', 'DB Press'], notes: 'Pause at the bottom.', isPerSide: false,
    });
    expect(upper!.rows[1]!.rest).toEqual({ low: 60, high: 120 });
    expect(upper!.rows[2]!.rest).toEqual({ low: 30, high: 60 });
    expect(lower!.rows[1]).toMatchObject({ reps: { low: 10, high: 10 }, isPerSide: true });
    expect(sample().blocks[1]!.weeks[0]!.days[0]!.rows[2]!.rirPerSet).toEqual([1, 0, undefined]);
    expect(rangeOf({ text: '8—6' })).toEqual({ low: 6, high: 8 });
    expect(rangeOf({ text: 'heavy' })).toBeUndefined();
    expect(restOf({ text: '3' })).toEqual({ low: 180, high: 180 });
    expect(restOf({ text: '90' })).toEqual({ low: 90, high: 90 });
  });

  it('names what is not named', () => {
    const { blocks } = parsed('Exercise,Sets\nPress,3\n');
    expect(blocks).toMatchObject([{ name: 'Imported Program', weeks: [{ label: 'Week 1', days: [{ name: 'Day 1' }] }] }]);
    const titled = parsed('My Plan\nDay,Exercise,Working Sets\nWeek 1\nPush,Press,3\nDeload Week\nPush,Press,1\n');
    expect(titled.blocks.map(({ name, weeks }) => [name, ...weeks.map(({ label }) => label)])).toEqual([['My Plan', 'Week 1', 'Deload Week']]);
  });

  it('finds merged lines, rest days in any column, an empty week and RIR under the header', () => {
    const { title, blocks } = parsed(
      'Program,,,,,\n,,Block A,,,\n,,Intro Week,,,\nWeek 1,Exercise,Working Sets,Failure?,,\n,,,RIR (Set 1),RIR (Set 2),\nPush,Press,2,1,2,\n' +
        'Rest Day,Rest Day,Rest Day,Rest Day,Rest Day,Rest Day\n,,,,Rest Day,\nWeek 2,Exercise,Working Sets,Failure?,,\n,,,RIR (Set 1),RIR (Set 2),\nPush,Press,2,0,0,\n' +
        'Ramping,Ramping,Ramping,Ramping,Ramping,Ramping\nWeek 3,Exercise,Working Sets,,,\nPush,Press,3,,,\n',
    );
    expect(title).toBe('Program');
    expect(blocks.map(({ name, weeks }) => [name, ...weeks.map(({ label }) => label)])).toEqual([['Block A', 'Week 1', 'Week 2'], ['Ramping', 'Week 3']]);
    expect(blocks[0]!.weeks[0]!.days.map(({ isRest }) => isRest)).toEqual([false, true, true]);
    expect(blocks[0]!.weeks.map(({ days }) => days[0]!.rows[0]!.rirPerSet)).toEqual([[1, 2], [0, 0]]);
  });

  it('takes a line of its own as a day once a week has begun', () => {
    const { blocks } = parsed('Plan\nDay,Exercise,Sets\nWeek 1\nPush\n,Press,3\nPull\n,Row,3\nWeek 2,,x\nPush,Press,3\n');
    expect(blocks[0]!.weeks.map(({ days }) => days.map(({ name }) => name))).toEqual([['Push', 'Pull'], ['Push']]);
  });

  it('says what is wrong with it', () => {
    expect(problemOf(() => parsed('Week 1\nPush,Press,3\n'))).toEqual({ kind: 'noHeader' });
    expect(problemOf(() => parsed('Day,Exercise,Sets\nWeek 1\nRest Day\n'))).toEqual({ kind: 'noExercises' });
    expect(problemOf(() => parsed('Day,Exercise,Working Sets\nWeek 1\nPush,Press,N/A\n'))).toEqual({ kind: 'workingSets', row: 3 });
  });

  it('places the first column of each kind', () => {
    const header = (...names: string[]) => columnsOf(names.map((text) => ({ text })));
    expect(header('Exercise', 'Sets', 'Working Sets', 'RIR (Set 2)', 'RIR (Set 1)', 'Coach')).toMatchObject({ workingSets: 1, rir: [4, 3], marker: undefined });
    expect(header('Day', 'Exercise', 'Substitution Option 2', 'Substitution Option 1')).toMatchObject({ marker: 0, substitutions: [2, 3] });
    expect(header('Day', 'Sets')).toBeUndefined();
  });
});

describe('a name', () => {
  const matcher = nameMatcher(['Dumbbell Bench Press', 'Barbell Row', 'Single-Arm Cable Row', 'Smith Machine Squat', 'Lat Pull-Down', 'Cable Fly'].map((name) => named(name)).concat(named('Leg Curl', { alternateNames: ['Hamstring Curl'] })));
  const app = nameMatcher(systemExercises());

  it.each([
    ['Hamstring Curl', 'Leg Curl'], ['LEG-CURL', 'Leg Curl'], ['DB Bench Press', 'Dumbbell Bench Press'], ['One-Arm Cable Row', 'Single-Arm Cable Row'], ['SM Squat', 'Smith Machine Squat'],
    ['Lat Pulldown', 'Lat Pull-Down'], ['Cable Flye', 'Cable Fly'], ['Bench Press DB', 'Dumbbell Bench Press'], ['Seated Leg Curl', 'Leg Curl'],
  ])('%s is %s', (name, exercise) => expect(matcher.match(name)?.name).toBe(exercise));

  it.each(['Leg Curls', 'Dumbbell Press', 'Row', 'Flye', '--', 'Reverse Leg Curl'])('%s is nothing', (name) => expect(matcher.match(name)).toBeUndefined());

  it('that fits two is neither', () => {
    const both = nameMatcher([named('Pull-Down'), named('Pull Down', { id: 'mine' })]);
    expect(both.match('pull down')).toBeUndefined();
    expect(both.match('Pull-Down')?.name).toBe('Pull-Down');
  });

  // From `program_exercise_coverage_test.dart`.
  it.each([
    ['Pull-Up (Wide Grip)', 'system-wide-grip-pull-up'], ['45° Incline Barbell Press', 'system-barbell-incline-bench-press'], ['DB Row', 'system-single-arm-row'],
    ['Cable Crossover Ladder', 'system-cable-fly'], ['EZ-Bar Cable Curl', 'system-cable-bicep-curl-straight-bar'], ['Seated Calf Raise', 'system-seated-plate-loaded-machine-calf-raise'],
    ['Snatch-Grip RDL', 'system-barbell-romanian-deadlift'], ['DB RDL', 'system-dumbbell-romanian-deadlift'], ['Reverse Pec Deck', 'system-reverse-fly'],
    ['Bayesian Cable Curl', 'system-single-arm-bayesian-curl'], ['Machine Crunch', 'system-machine-crunch-with-overhead-handles'], ['Lean-Back Lat Pulldown', 'system-overhand-grip-cable-lat-pulldown'],
  ])('%s is the app’s %s', (name, id) => expect(app.match(name)?.id).toBe(id));

  it('gets the nearest three to choose from', () => {
    expect(matcher.suggestions('Seated Cable Row').map(({ name }) => name)).toEqual(['Single-Arm Cable Row', 'Barbell Row', 'Cable Fly']);
    expect(matcher.suggestions('Plank')).toEqual([]);
  });
});

describe('a program', () => {
  const library = ['Incline Press', 'Row', 'Lateral Raise', 'Triceps Pushdown', 'Squat', 'Split Squat', 'Leg Curl', 'Machine Press', 'Dumbbell Press', 'Cable Row', 'Hack Squat', 'Leg Press', 'Calf Raise'].map((name) => named(name));
  const { match } = nameMatcher(library);
  const built = (sheet = sample()) => importedProgram({ name: 'sample-program', sheet }, library, match, made());
  const [build, peak] = built(sample('xlsx')).mesocycles;
  const exerciseAt = (day: number, index: number, block = build!) => block.workoutTemplates[day]!.exercises[index]!;
  const rir = (targets: { rirTarget?: number }[]) => targets.map(({ rirTarget }) => rirTarget);

  it('is a mesocycle for each block, in a macrocycle not started', () => {
    const { macrocycle, mesocycles } = built();
    expect(mesocycles.map(({ name, numMicrocycles, authorId }) => [name, numMicrocycles, authorId])).toEqual([['Build', 2, 'me'], ['Peak', 2, 'me']]);
    expect(macrocycle).toMatchObject({ name: 'Sample Program', status: 'notStarted', mesocycleIds: mesocycles.map(({ id }) => id) });
    expect(built({ ...sample(), title: undefined }).macrocycle.name).toBe('Build');
    expect(build!.workoutTemplates.map(({ name, exercises }) => [name, exercises.length])).toEqual([['Upper', 5], ['Lower', 4], ['Rest Day', 0]]);
  });

  it('sets targets again only in a week that differs', () => {
    expect(exerciseAt(0, 0).setTargetsByMicrocycle.map(({ fromMicrocycle, setTargets: targets }) => [fromMicrocycle, targets.length])).toEqual([[2, 3]]);
    expect(build!.workoutTemplates.flatMap(({ exercises }) => exercises).filter(({ setTargetsByMicrocycle }) => setTargetsByMicrocycle.length > 0)).toHaveLength(1);
    expect(rir(exerciseAt(0, 1, peak).setTargets)).toEqual([2, 1, 1]);
    expect(rir(exerciseAt(0, 1, peak).setTargetsByMicrocycle[0]!.setTargets)).toEqual([2, 1, 0]);
  });

  it('keeps supersets, notes, links, alternatives, warm-ups and rest', () => {
    const incline = exerciseAt(0, 0);
    expect(incline).toMatchObject({ notes: 'Pause at the bottom.', linkUrl: 'https://example.com/videos/incline-press', substituteExerciseIds: ['ex-machine-press', 'ex-dumbbell-press'], warmupSetCount: 3 });
    expect(incline.supersetGroupId).toBeDefined();
    expect(exerciseAt(0, 1).supersetGroupId).toBe(incline.supersetGroupId);
    expect(exerciseAt(0, 2).supersetGroupId).toBeUndefined();
    expect([exerciseAt(0, 0), exerciseAt(0, 1), exerciseAt(0, 2), exerciseAt(1, 0)].map(({ restSeconds }) => restSeconds)).toEqual([undefined, 90, 45, 180]);
    expect([exerciseAt(0, 3), exerciseAt(0, 4)].map(({ warmupSetCount }) => warmupSetCount)).toEqual([0, undefined]);
  });

  it('takes effort from RPE, and the last set further', () => {
    expect(rir(exerciseAt(0, 1).setTargets)).toEqual([2, 2, 1]);
    const last = (day: number, index: number, block?: typeof build) => exerciseAt(day, index, block).setTargets.at(-1);
    expect(last(0, 0)).toMatchObject({ setType: 'amrap', rirTarget: 0, minReps: 6, maxReps: 8 });
    expect(last(0, 1)).toMatchObject({ setType: 'myo', miniSetCount: 3 });
    expect(last(0, 2)).toMatchObject({ setType: 'drop', dropCount: 2, dropStepPercent: 25 });
    expect(last(0, 3)).toMatchObject({ setType: 'standard', minReps: 20, maxReps: 20 });
    expect(last(0, 4)).toMatchObject({ setType: 'partials' });
    expect(last(1, 1)).toMatchObject({ setType: 'stretch', holdSeconds: 30 });
    expect(last(1, 2)).toMatchObject({ setType: 'hold', holdSeconds: 20 });
    expect(last(0, 2, peak)).toMatchObject({ setType: 'drop', dropCount: 3, dropStepPercent: 20 });
    const row = { exerciseName: 'Press', workingSets: 1, isPerSide: false, rirPerSet: [], substitutions: [] };
    expect(setTargets({ ...row, technique: '2x drop' }, ids())[0]).toMatchObject({ dropCount: 2 });
    expect(setTargets({ ...row, technique: 'Tempo', lastRpe: { low: 3, high: 3 } }, ids())[0]).toMatchObject({ setType: 'standard', rirTarget: 5 });
  });

  it('must have the same days and exercises each week', () => {
    const changed = (change: (sheet: ProgramSheet) => void) => {
      const sheet = sample();
      change(sheet);
      return problemOf(() => built(sheet));
    };
    expect(changed(({ blocks }) => (blocks[0]!.weeks[1]!.days[1]!.rows[0]!.exerciseName = 'Hack Squat'))).toEqual({ kind: 'exercisesDiffer', week: 'Week 2', day: 'Lower', row: 22 });
    expect(changed(({ blocks }) => blocks[1]!.weeks[1]!.days.pop())).toEqual({ kind: 'daysDiffer', week: 'Week 2', row: 41 });
  });

  it('lists what nothing matches, and saves what is made for it', async () => {
    const file: ProgramFile = { name: 'plan', sheet: sample() };
    const fewer = nameMatcher(library.filter(({ name }) => name !== 'Split Squat' && name !== 'Leg Press')).match;
    expect(unmatchedNames(file, fewer)).toEqual(['Leg Press', 'Split Squat']);
    const split = importedExercise('Split Squat', file, { ...made(), newId: () => 'mine' });
    expect(split.laterality).toBe('unilateral');
    const program = importedProgram(file, library, (name) => (name === 'Split Squat' ? split : match(name)), made());
    const store = memoryStore({});
    await applyChanges(store, savingProgram(program, [split], 'me'));
    expect(await store.readFromServer('exercise_templates/mine')).toMatchObject({ name: 'Split Squat' });
    expect(await store.readFromServer(`users/me/macrocycles/${program.macrocycle.id}`)).toMatchObject({ status: 'notStarted' });
    expect(await store.readFromServer(`users/me/mesocycles/${program.mesocycles[1]!.id}`)).toMatchObject({ name: 'Peak' });
  });

  it('from the app’s JSON is a copy, with the exercises the user has not got', () => {
    const file = programFile({ name: 'sample-program.JSON', bytes: bytesOf('sample-program.json') }, labels) as { name: string; mesocycles: ReturnType<typeof built>['mesocycles'] };
    expect(file.mesocycles[0]!.dateCreated.getFullYear()).toBe(2026);
    const { mesocycles, exercises, macrocycle } = importedProgram(file, [], match, made());
    expect(macrocycle.name).toBe('sample-program');
    expect(mesocycles.map(({ name, workoutTemplates, authorId, icon }) => [name, workoutTemplates.length, authorId, icon])).toEqual([['Build', 3, 'me', 'flag'], ['Peak', 3, 'me', 'flag']]);
    expect(exercises.map(({ name, authorId }) => [name, authorId])).toEqual([['Calf Raise', 'me']]);
    const used = mesocycles.flatMap(({ workoutTemplates }) => workoutTemplates.flatMap((day) => day.exercises)).filter(({ exercise }) => exercise.name === 'Calf Raise');
    expect(new Set(used.map(({ exercise }) => exercise.id))).toEqual(new Set([exercises[0]!.id]));
    const [one] = file.mesocycles;
    const alone = importedProgram({ name: 'file', mesocycles: [{ ...one!, workoutTemplates: [] }] }, [], match, made());
    expect(alone.macrocycle.name).toBe('Build');
    expect(alone.mesocycles[0]!.workoutTemplates.map(({ name }) => name)).toEqual(['Rest Day']);
    expect(problemOf(() => programFile({ name: 'a.json', bytes: strToU8('{"name": 1}') }, labels))).toEqual({ kind: 'unreadable' });
    expect(problemOf(() => importedProgram({ name: 'a', mesocycles: [] }, [], match, made()))).toEqual({ kind: 'noExercises' });
  });

  it('is summed up before it is saved', () => {
    const { techniques, ...counts } = summaryOf(built().mesocycles);
    expect(counts).toEqual({ blocks: 2, weeks: 4, days: 4, exercises: 17, withWarmups: 16, withRest: 16 });
    expect(techniques).toHaveLength(6);
  });
});
