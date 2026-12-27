import { Button, ContentUnavailableView, Divider, Group, HStack, Image, List, Menu, Section, Text } from '@expo/ui/swift-ui';
import { buttonStyle, contentShape, foregroundStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, shapes } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useMemo, useRef, useState } from 'react';

import { confirmed } from '@/confirm';
import { track } from '@/data/analytics';
import { applyChanges } from '@/data/changes';
import { useLive, useUserData } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton, ListRow, ListRowButton, LoadingView, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Type } from '@/design/tokens';
import { FootButton, SheetLock } from '@/design/views';
import { exerciseLibrary } from '@/features/library/exercises';
import { ExerciseList } from '@/features/library/ExercisesScreen';
import { setTypeName } from '@/features/workout/text';
import { t } from '@/l10n';
import type { Exercise } from '@/models/training';
import { CloseBar, PathStack, type SheetClose, usePath } from '@/navigation';

import { ImportError, type ImportProblem } from './errors';
import { type PickedFile, type ProgramFile, importedExercise, importedProgram, programFile, savingProgram, summaryOf, unmatchedNames } from './importProgram';
import { nameMatcher } from './nameMatcher';
import { pickProgram } from './pickProgram';

type Match = { exercise: Exercise; isNew: boolean };
/** A file read, the names in it that nothing matches, and what it would make. */
type Loaded = { file: ProgramFile; unmatched: string[]; summary: ReturnType<typeof summaryOf> };

type Props = { /** A file to open with. */ opens?: PickedFile; onSaved: (macrocycleId: string) => void; onClose: SheetClose };

/** Makes a program of a spreadsheet, a CSV or the app's own JSON. Nothing is saved until every exercise in it is matched. */
export function ImportProgramSheet(props: Props) {
  const { uid } = useUserData();
  const own = useLive(sources.exercises(uid));
  if (own.status === 'ready') return <Importer {...props} own={own.value} />;
  return own.status === 'failed' ? <LoadFailure title={t('exercisesLoadFailure')} /> : <LoadingView />;
}

function Importer({ own, opens, onSaved, onClose }: Props & { own: Exercise[] }) {
  const { uid, store } = useUserData();
  const path = usePath<string>();
  const title = [navigationTitle(t('importTitle')), navigationBarTitleDisplayMode('inline')];
  const library = useMemo(() => exerciseLibrary(own), [own]);
  const matcher = useMemo(() => nameMatcher(library), [library]);
  const made = () => ({ uid, now: new Date(), newId, restDay: t('programRestDay') });

  const read = (picked: PickedFile): Loaded | { problem: ImportProblem } => {
    try {
      const file = programFile(picked, { firstWeek: t('importFirstWeek'), firstDay: t('importFirstDay'), untitled: t('importUntitled') });
      // Built once with stand-ins, so a sheet whose weeks disagree says so now and not on saving.
      const { mesocycles } = importedProgram(file, own, (one) => matcher.match(one) ?? importedExercise(one, file, made()), made());
      return { file, unmatched: unmatchedNames(file, matcher.match), summary: summaryOf(mesocycles) };
    } catch (error) {
      if (error instanceof ImportError) return { problem: error.problem };
      reportError('Could not read a program file', error);
      return { problem: { kind: 'unreadable' } };
    }
  };
  const [loaded, setLoaded] = useState(() => (opens ? read(opens) : undefined));
  const [matches, setMatches] = useState<Record<string, Match>>({});
  const [hasFailed, setHasFailed] = useState(false);
  const isSaving = useRef(false);
  const ready = loaded && 'file' in loaded ? loaded : undefined;
  const isMatched = ready?.unmatched.every((name) => matches[name]) ?? false;

  const choose = async () => {
    const picked = await pickProgram();
    if (!picked) return;
    const next = picked === 'failed' ? { problem: { kind: 'unreadable' } as const } : read(picked);
    if ('problem' in next) void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
    if ('file' in next) track('ImportProgramView_File_Loaded', { unmatched: next.unmatched.length });
    setLoaded(next);
    setMatches({});
    setHasFailed(false);
  };
  const match = (name: string, exercise: Exercise, isNew = false) => {
    void Haptics.selectionAsync();
    setMatches((current) => ({ ...current, [name]: { exercise, isNew } }));
  };
  const save = async () => {
    if (!ready || !isMatched || isSaving.current) return;
    isSaving.current = true;
    try {
      const program = importedProgram(ready.file, own, (name) => matches[name]?.exercise ?? matcher.match(name), made());
      const created = Object.values(matches).flatMap(({ exercise, isNew }) => (isNew ? [exercise] : []));
      await applyChanges(store, savingProgram(program, created, uid));
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
      track('ImportProgramView_Save_Success', { created_exercises: created.length });
      onClose(() => onSaved(program.macrocycle.id));
    } catch (error) {
      reportError('Could not save an imported program', error);
      void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Error);
      isSaving.current = false;
      setHasFailed(true);
    }
  };
  const hasMatches = Object.keys(matches).length > 0;
  const close = async () => {
    if (!hasMatches || (await confirmed(t('discardChangesTitle'), undefined, t('discardChangesButton')))) onClose();
  };

  const problem = loaded && 'problem' in loaded ? problemText(loaded.problem) : hasFailed ? t('programTryAgain') : undefined;
  return (
    <SheetLock isLocked={hasMatches}>
      <PathStack
        path={path}
        render={(name) => (
          <Group modifiers={[navigationTitle(name), navigationBarTitleDisplayMode('inline')]}>
            <ExerciseList
              onPress={(exercise) => {
                match(name, exercise);
                path.pop();
              }}
              accessoryFor={() => <Text>{''}</Text>}
              first={{ title: t('importNearest'), ids: matcher.suggestions(name).map(({ id }) => id) }}
            />
          </Group>
        )}>
        <CloseBar onClose={() => void close()}>
          {loaded ? (
            <FootButton button={ready ? <CallToActionButton label={t('importSave')} isDisabled={!isMatched} onPress={() => void save()} /> : undefined}>
              <List modifiers={[...title, scrollIndicators('hidden')]}>
                {problem ? (
                  <Section>
                    <ListRow title={t('importFailed')} subtitle={problem} subtitleLines={6} systemImage={Symbol.warning} tint={Colors.danger} />
                  </Section>
                ) : null}
                <Section>
                  <ListRowButton title={ready?.file.name ?? t('importChooseFile')} subtitle={ready && t('importChooseFile')} systemImage={Symbol.importFile} onPress={() => void choose()} />
                </Section>
                {ready && ready.unmatched.length > 0 ? (
                  <Section title={t('importUnmatchedHeader')} footer={<Text>{t('importUnmatchedFooter')}</Text>}>
                    {ready.unmatched.map((name) => (
                      <UnmatchedRow
                        key={name}
                        name={name}
                        matched={matches[name]}
                        suggestions={matcher.suggestions(name)}
                        onUse={(exercise) => match(name, exercise)}
                        onChoose={() => path.push(name)}
                        onCreate={() => match(name, importedExercise(name, ready.file, made()), true)}
                      />
                    ))}
                  </Section>
                ) : null}
                {ready ? <Summary summary={ready.summary} /> : null}
              </List>
            </FootButton>
          ) : (
            <ContentUnavailableView
              title={t('importTitle')}
              systemImage={Symbol.mesocycle}
              description={t('importFormats')}
              actions={
                <Button onPress={() => void choose()} modifiers={[buttonStyle('borderedProminent')]}>
                  <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('importChooseFile')}</Text>
                </Button>
              }
              modifiers={title}
            />
          )}
        </CloseBar>
      </PathStack>
    </SheetLock>
  );
}

type UnmatchedRowProps = { name: string; matched?: Match; suggestions: Exercise[]; onUse: (exercise: Exercise) => void; onChoose: () => void; onCreate: () => void };

/** A name in the file, and a menu of what it could be. */
function UnmatchedRow({ name, matched, suggestions, onUse, onChoose, onCreate }: UnmatchedRowProps) {
  const names = suggestions.map((exercise) => exercise.name);
  const last = names.pop();
  const suggested = last && t('importSuggested', { names: names.length > 0 ? `${names.join(', ')} ${t('importOr')} ${last}` : last });
  const subtitle = matched ? (matched.isNew ? t('importNewExercise') : matched.exercise.name) : (suggested ?? t('importNotMatched'));
  const mark = <Image systemName={matched ? Symbol.success : Symbol.notDone} modifiers={[Type.rowTitle, foregroundStyle(matched ? Colors.accent : Ink.tertiary)]} />;
  return (
    <Menu
      label={
        <HStack modifiers={[contentShape(shapes.rectangle())]}>
          <ListRow title={name} subtitle={subtitle} subtitleLines={3} accessory={mark} />
        </HStack>
      }
      modifiers={[buttonStyle('plain')]}>
      {suggestions.map((exercise) => (
        <Button key={exercise.id} label={t('importUseSuggestion', { name: exercise.name })} onPress={() => onUse(exercise)} />
      ))}
      {suggestions.length > 0 ? <Divider /> : null}
      <Button label={t('importChooseFromLibrary')} systemImage={Symbol.search} onPress={onChoose} />
      <Button label={t('importCreateExercise', { name })} systemImage={Symbol.add} onPress={onCreate} />
    </Menu>
  );
}

/** What saving would make. */
function Summary({ summary: { blocks, weeks, days, exercises, techniques, withWarmups, withRest } }: { summary: Loaded['summary'] }) {
  const names = [...new Set(techniques.map((type) => setTypeName(type === 'failure' ? 'amrap' : type)))].sort((a, b) => a.localeCompare(b));
  const share = (count: number) => <RowValue>{t('importCountOf', { count, total: exercises })}</RowValue>;
  return (
    <Section title={t('importSummary')} footer={<Text>{t('importSummaryFooter')}</Text>}>
      <ListRow title={t('importBlocks', { count: blocks })} />
      <ListRow title={t('streakWeeks', { weeks })} />
      <ListRow title={t('importDays', { count: days })} />
      <ListRow title={t('exerciseCount', { count: exercises })} />
      {names.length > 0 ? <ListRow title={t('importTechniques')} subtitle={names.join(', ')} subtitleLines={4} /> : null}
      <ListRow title={t('importWarmups')} accessory={share(withWarmups)} />
      <ListRow title={t('importRest')} accessory={share(withRest)} />
    </Section>
  );
}

function problemText(problem: ImportProblem): string {
  const inRow = (message: string) => ('row' in problem ? t('importErrorRow', { row: problem.row, message }) : message);
  switch (problem.kind) {
    case 'unreadable':
      return t('importErrorUnreadable');
    case 'noHeader':
      return t('importErrorNoHeader');
    case 'noExercises':
      return t('importErrorNoExercises');
    case 'workingSets':
      return inRow(t('importErrorWorkingSets'));
    case 'daysDiffer':
      return inRow(t('importErrorDaysDiffer', { week: problem.week }));
    case 'exercisesDiffer':
      return inRow(t('importErrorExercisesDiffer', { week: problem.week, day: problem.day }));
  }
}
