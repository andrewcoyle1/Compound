import { BottomSheet, Button, HStack, List, Section, SwipeActions, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { contentShape, navigationBarTitleDisplayMode, navigationTitle, shapes } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { baseRestSeconds } from '@maths';

import { ListRow, ListRowButton, RowValue } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { CreateExerciseSheet } from '@/features/createExercise/CreateExerciseSheet';
import { DurationSheet, type Editing } from '@/features/settings/DurationSheet';
import { useSaveExerciseTimer } from '@/features/settings/useSaveExerciseTimer';
import { duration } from '@/format';
import { t } from '@/l10n';
import type { Exercise, WorkoutExercise } from '@/models/training';
import { useNavigation } from '@/navigation';
import { SheetScreens } from '@/screens';

import { isPerSide } from './load';
import { loadingOf } from './model';
import { rulesSettings } from './rules';
import { UnitMenu } from './SetTable';
import { usePinnedNotes } from './usePinnedNotes';
import type { Work } from './useWorkout';
import { NotesSheet } from './WorkoutSheets';

type ExerciseSettingsProps = { work: Work; exercise: WorkoutExercise; /** The same in the library. */ own: Exercise; onClose: () => void };

/** What is kept for an exercise wherever it is done: its units, rest and note. */
export const ExerciseSettingsSheet = (props: ExerciseSettingsProps) => (
  <SheetScreens>
    <ExerciseSettings {...props} />
  </SheetScreens>
);

const unitNames = { kilograms: 'unitKilograms', pounds: 'unitPounds', meters: 'unitMeters', miles: 'unitMiles' } as const;

function ExerciseSettings({ work, exercise: opened, own, onClose }: ExerciseSettingsProps) {
  const { tracker, surroundings } = work;
  const { settings, restOverrides } = surroundings;
  const exercise = tracker.session.exercises.find(({ id }) => id === opened.id) ?? opened;
  const { units } = loadingOf(exercise, surroundings);
  const { push } = useNavigation();
  const { pinnedNotes, pin } = usePinnedNotes();
  const saveRest = useSaveExerciseTimer();
  const [resting, setResting] = useState<Editing>();
  const [isNoting, setIsNoting] = useState(false);
  const [isCopying, setIsCopying] = useState(false);

  const note = pinnedNotes[own.id]?.trim() ?? '';
  const rest = restOverrides[own.id];
  const usualRest = baseRestSeconds(rulesSettings(settings), { exerciseType: own.type });
  const editRest = () => setResting({ title: t('workoutSettingsRestTimer'), seconds: rest ?? usualRest, save: (seconds) => saveRest(own.id, seconds) });
  const unitRow = (field: 'weight' | 'distance') => (
    <UnitMenu work={work} members={[exercise]} field={field} units={units}>
      <HStack modifiers={[contentShape(shapes.rectangle())]}>
        <ListRow
          title={t(field === 'weight' ? 'exerciseSettingsWeightUnit' : 'exerciseSettingsDistanceUnit')}
          systemImage={field === 'weight' ? Symbol.weight : Symbol.cardio}
          accessory={<RowValue>{t(unitNames[units[field]])}</RowValue>}
        />
      </HStack>
    </UnitMenu>
  );
  const restRow = (
    <ListRowButton
      title={t('workoutSettingsRestTimer')}
      subtitle={rest === undefined ? t('exerciseSettingsRestDefault', { duration: duration(usualRest) }) : t('exerciseSettingsRestCustom', { duration: duration(rest) })}
      systemImage={Symbol.rest}
      onPress={editRest}
    />
  );
  return (
    <CreateExerciseSheet isPresented={isCopying} copyOf={own} onClose={() => setIsCopying(false)}>
      <BottomSheet
        isPresented={isNoting}
        onIsPresentedChange={setIsNoting}
        anchor={
          <Toolbar modifiers={[navigationTitle(t('trackerExerciseSettings')), navigationBarTitleDisplayMode('inline')]}>
            <List>
              <Section title={own.name}>
                <ListRowButton
                  title={t('exerciseSettingsInfo')}
                  subtitle={own.description || t('exerciseSettingsInfoSubtitle')}
                  systemImage={Symbol.info}
                  onPress={() => push({ screen: 'exerciseDetail', exerciseId: own.id })}
                />
                {exercise.trackingMode === 'weightReps' ? unitRow('weight') : null}
                {exercise.trackingMode === 'distanceTime' ? unitRow('distance') : null}
                <DurationSheet editing={resting} onClose={() => setResting(undefined)}>
                  {rest === undefined ? (
                    restRow
                  ) : (
                    <SwipeActions>
                      {restRow}
                      <SwipeActions.Actions edge="trailing">
                        <Button label={t('timerDurationRemove')} systemImage={Symbol.delete} role="destructive" onPress={() => saveRest(own.id, 0)} />
                      </SwipeActions.Actions>
                    </SwipeActions>
                  )}
                </DurationSheet>
                {isPerSide(own) ? (
                  <ListRowButton
                    title={t('restTimerBetweenSides')}
                    subtitle={settings.restBetweenSideSets ? t('exerciseSettingsSideRest', { percent: String(Math.round(settings.sideSetRestScaling * 100)) }) : t('workoutSettingsOff')}
                    systemImage={Symbol.splitSides}
                    onPress={() => push({ screen: 'settings', page: 'restTimer' })}
                  />
                ) : null}
                <ListRowButton title={t('trackerExerciseNote')} subtitle={note ? note.split('\n')[0] : t('none')} systemImage={Symbol.note} onPress={() => setIsNoting(true)} />
                <ListRowButton title={t('exerciseSettingsEditDuplicate')} systemImage={Symbol.duplicate} onPress={() => setIsCopying(true)} />
              </Section>
            </List>
            <Toolbar.Content>
              <ToolbarItem placement="cancellationAction">
                <Button role="close" onPress={onClose} />
              </ToolbarItem>
            </Toolbar.Content>
          </Toolbar>
        }>
        <NotesSheet
          title={own.name}
          saveLabel={t('trackerSave')}
          fields={[{ label: t('trackerExerciseNote'), initial: note, footer: t('trackerExerciseNoteFooter') }]}
          onClose={() => setIsNoting(false)}
          onSave={([text = '']) => {
            if (text.trim() !== note) pin(own.id, text.trim());
            setIsNoting(false);
          }}
        />
      </BottomSheet>
    </CreateExerciseSheet>
  );
}
