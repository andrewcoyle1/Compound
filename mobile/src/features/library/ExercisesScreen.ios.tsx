import { ContentUnavailableView, List, Section, Toolbar, useNativeState } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle, onAppear, scrollIndicators, searchable } from '@expo/ui/swift-ui/modifiers';
import { useDeferredValue, useMemo, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';
import type { Exercise } from '@/models/training';
import { useNavigation } from '@/navigation';
import { search } from '@/search';

import { ExerciseFilters } from './ExerciseFilters';
import { exerciseLibrary, muscleName } from './exercises';
import { isFiltering, matches, noFilters } from './filters';

/** Drawn at a time: every row is a picture. */
const pageSize = 30;

/** Every exercise, the user's own first, to search and filter. */
export function ExercisesScreen() {
  return (
    <Toolbar modifiers={[navigationTitle(t('trainingExercisesRow')), navigationBarTitleDisplayMode('inline')]}>
      <Exercises />
    </Toolbar>
  );
}

function Exercises() {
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
    if (!query) return allowed;
    return search(allowed, query, ({ name, alternateNames, muscleGroups, description }) => [
      [name],
      alternateNames,
      Object.keys(muscleGroups).map((muscle) => muscleName(muscle as keyof typeof muscleGroups)),
      [description],
    ]);
  }, [library, filters, gym, query]);

  if (own.status === 'failed') return <LoadFailure title={t('exercisesLoadFailure')} />;
  if (!exercises) return <LoadingView />;

  const mine = found.filter(({ isSystemExercise }) => !isSystemExercise);
  const official = found.filter(({ isSystemExercise }) => isSystemExercise);
  const narrows = query !== '' || isFiltering(filters);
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
      {mine.length > 0 ? (
        <ExerciseSection key={`mine ${query}`} title={t('exercisesCustomHeader')} exercises={mine} />
      ) : narrows ? null : (
        <Section title={t('exercisesCustomHeader')}>
          <ContentUnavailableView title={t('exercisesNoCustomTitle')} systemImage={Symbol.exercise} description={t('exercisesNoCustomMessage')} />
        </Section>
      )}
      {official.length > 0 ? <ExerciseSection key={`official ${query}`} title={t('exercisesOfficialHeader')} exercises={official} /> : null}
    </List>
  );
}

function ExerciseSection({ title, exercises }: { title: string; exercises: readonly Exercise[] }) {
  const { push } = useNavigation();
  const [shown, setShown] = useState(pageSize);
  return (
    <Section title={title}>
      {exercises.slice(0, shown).map(({ id, name, description, imageUrl }, index) => (
        <ListRowButton
          key={id}
          title={name}
          subtitle={description || undefined}
          picture={{ name, image: imageUrl }}
          onPress={() => push({ screen: 'exerciseDetail', exerciseId: id })}
          modifiers={index === shown - 1 ? [onAppear(() => setShown((count) => count + pageSize))] : []}
        />
      ))}
    </Section>
  );
}
