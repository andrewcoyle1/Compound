import { ContentUnavailableView, List, Section, Toolbar, useNativeState } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, onAppear, scrollIndicators, searchable } from '@expo/ui/swift-ui/modifiers';
import { type ReactElement, useDeferredValue, useMemo, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { CreateExerciseSheet, type PushedStep } from '@/features/createExercise/CreateExerciseSheet';
import { t } from '@/l10n';
import type { Exercise } from '@/models/training';
import { useNavigation } from '@/navigation';

import { ExerciseFilters } from './ExerciseFilters';
import { exerciseLibrary, findExercises } from './exercises';
import { isFiltering, matches, noFilters } from './filters';

/** Drawn at a time: every row is a picture. */
const pageSize = 30;

/** Every exercise, the user's own first, to search and filter. */
export function ExercisesScreen({ isCreating: opensCreating = false, step }: { isCreating?: boolean; step?: PushedStep }) {
  const { push } = useNavigation();
  const [isCreating, setIsCreating] = useState(opensCreating);
  return (
    <CreateExerciseSheet isPresented={isCreating} onClose={() => setIsCreating(false)} opensOn={step}>
      <Toolbar modifiers={[navigationTitle(t('trainingExercisesRow')), navigationBarTitleDisplayMode('inline')]}>
        <ExerciseList onPress={({ id }) => push({ screen: 'exerciseDetail', exerciseId: id })} onCreate={() => setIsCreating(true)} />
      </Toolbar>
    </CreateExerciseSheet>
  );
}

type ExerciseListProps = {
  onPress: (exercise: Exercise) => void;
  /** What a row ends with, in place of the chevron of one that opens. */
  accessoryFor?: (exercise: Exercise) => ReactElement;
  /** Exercises to show first, until the list is searched or filtered. */
  first?: { title: string; ids: readonly string[] };
  /** Offers to make a new one. */
  onCreate?: () => void;
};

/** The library as a list to search and filter. */
export function ExerciseList({ onPress, accessoryFor, first, onCreate }: ExerciseListProps) {
  const { uid } = useUserData();
  const own = useLive(sources.exercises(uid));
  const gyms = valueOf(useLive(sources.gyms(uid))) ?? [];
  const text = useNativeState('');
  const [typed, setTyped] = useState('');
  const query = useDeferredValue(typed.trim());
  const [filters, setFilters] = useState(noFilters);
  const exercises = valueOf(own);
  const library = useMemo(() => exerciseLibrary(exercises ?? []), [exercises]);
  // A gym deleted meanwhile no longer narrows the list.
  const gym = gyms.find(({ id }) => id === filters.gymId);

  const found = useMemo(() => {
    const allowed = library.filter((exercise) => matches(filters, exercise, gym));
    return query ? findExercises(allowed, query) : allowed;
  }, [library, filters, gym, query]);

  if (own.status === 'failed') return <LoadFailure title={t('exercisesLoadFailure')} />;
  if (!exercises) return <LoadingView />;

  const mine = found.filter(({ isSystemExercise }) => !isSystemExercise);
  const official = found.filter(({ isSystemExercise }) => isSystemExercise);
  const narrows = query !== '' || isFiltering(filters);
  const leading = narrows ? [] : (first?.ids ?? []).flatMap((id) => library.find((exercise) => exercise.id === id) ?? []);
  const row = { onPress, accessoryFor };
  return (
    <List modifiers={[scrollIndicators('hidden'), searchable(text, { placement: 'navigationBarDrawer', prompt: t('exercisesSearchHint'), onChange: setTyped })]}>
      <Section>
        <ExerciseFilters filters={filters} gyms={gyms} onChange={setFilters} />
      </Section>
      {found.length === 0 ? (
        <Section>
          {query ? (
            <ContentUnavailableView title={t('searchNoResults', { query })} systemImage={Symbol.search} description={t('searchNoResultsMessage')} />
          ) : (
            <ContentUnavailableView title={t('exercisesNoMatchesTitle')} systemImage={Symbol.filter} description={t('exercisesNoMatchesMessage')} />
          )}
        </Section>
      ) : null}
      {first && leading.length > 0 ? <ExerciseSection title={first.title} exercises={leading} {...row} /> : null}
      {onCreate ? (
        <Section>
          <ListRowButton title={t('createExerciseRow')} systemImage={Symbol.add} onPress={onCreate} />
        </Section>
      ) : null}
      {mine.length > 0 ? (
        <ExerciseSection key={`mine ${query}`} title={t('exercisesCustomHeader')} exercises={mine} {...row} />
      ) : narrows || accessoryFor ? null : (
        <Section title={t('exercisesCustomHeader')}>
          <ContentUnavailableView title={t('exercisesNoCustomTitle')} systemImage={Symbol.exercise} description={t('exercisesNoCustomMessage')} />
        </Section>
      )}
      {official.length > 0 ? <ExerciseSection key={`official ${query}`} title={t('exercisesOfficialHeader')} exercises={official} {...row} /> : null}
    </List>
  );
}

function ExerciseSection({ title, exercises, onPress, accessoryFor }: { title: string; exercises: readonly Exercise[] } & Pick<ExerciseListProps, 'onPress' | 'accessoryFor'>) {
  const [shown, setShown] = useState(pageSize);
  return (
    <Section title={title}>
      {exercises.slice(0, shown).map((exercise, index) => (
        <ListRowButton
          key={exercise.id}
          title={exercise.name}
          subtitle={exercise.description || undefined}
          picture={{ name: exercise.name, image: exercise.imageUrl }}
          accessory={accessoryFor?.(exercise)}
          onPress={() => onPress(exercise)}
          modifiers={index === shown - 1 ? [onAppear(() => setShown((count) => count + pageSize))] : []}
        />
      ))}
    </Section>
  );
}
