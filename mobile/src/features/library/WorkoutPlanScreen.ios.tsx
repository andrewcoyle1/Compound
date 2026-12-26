import { Button, ContentUnavailableView, Divider, HStack, Label, Link, List, Menu, ScrollView, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, background, buttonStyle, contentShape, foregroundStyle, frame, labelStyle, listRowBackground, listRowInsets, monospacedDigit,
  navigationBarTitleDisplayMode, navigationTitle, padding, scrollIndicators, shapes,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';
import { Alert } from 'react-native';

import { confirmed } from '@/confirm';
import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { paths, sources } from '@/data/sources';
import { reportError } from '@/data/store';
import { CallToActionButton, Chip, ExerciseDisc, ListRow, LoadingView, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { Flow, FootButton } from '@/design/views';
import { isDeload } from '@/features/programs/schedule';
import { useProgramActions } from '@/features/programs/useProgramActions';
import { useStartWorkout } from '@/features/workout/useStartWorkout';
import { WorkoutEditorSheet } from '@/features/workoutEditor/WorkoutEditorSheet';
import { formatNumber, t } from '@/l10n';
import type { Exercise, SetTarget, WorkoutTemplate, WorkoutTemplateExercise } from '@/models/training';
import { useNavigation } from '@/navigation';
import { notBuilt } from '@/notBuilt';
import type { Route } from '@/routes';
import { MethodInfoButton, MethodInfoHeader } from '@/science/MethodInfoButton';

import { exerciseLibrary } from './exercises';
import { MuscleChips } from './WorkoutPlanRow';
import { alternativeNames, findPlan, muscleTags, planLink, plannedMuscles, plannedSetsText, repsText, setupText, supersetLetters, targetsIn, targetsText } from './workouts';

type Props = Omit<Extract<Route, { screen: 'workoutPlan' }>, 'screen'>;

/** A planned workout: the muscles it trains and what each exercise asks for. */
export function WorkoutPlanScreen({ workoutId, mesocycleId, microcycle, isPreview = false, editing }: Props) {
  const { uid } = useUserData();
  const own = useLive(sources.workouts(uid));
  const cycles = useLive(sources.mesocycles(uid));
  const { startPlan, isUnderWay } = useStartWorkout();
  const [isEditing, setIsEditing] = useState(editing !== undefined);
  const found = findPlan({ workouts: valueOf(own) ?? [], mesocycles: valueOf(cycles) ?? [] }, workoutId, mesocycleId);
  const plan = found && { ...found.plan, exercises: found.plan.exercises.map((exercise) => ({ ...exercise, setTargets: targetsIn(exercise, microcycle) })) };
  const day = mesocycleId && found?.mesocycle ? { mesocycleId, microcycle, isDeload: microcycle !== undefined && isDeload(microcycle, found.mesocycle) } : undefined;
  const status = statusOf(own, cycles);
  const canStart = plan !== undefined && !isPreview && plan.exercises.length > 0;
  return (
    <WorkoutEditorSheet isPresented={isEditing && found !== undefined} plan={found?.plan} opensOn={editing} onClose={() => setIsEditing(false)}>
      <Toolbar modifiers={[navigationTitle(plan?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
        {plan ? (
          <FootButton button={canStart ? <CallToActionButton label={t(isUnderWay(plan) ? 'trackerResume' : 'startWorkout')} onPress={() => startPlan(found.plan, day)} /> : undefined}>
            <Plan plan={plan} microcycle={microcycle} isDeload={day?.isDeload ?? false} />
          </FootButton>
        ) : status === 'loading' ? (
          <LoadingView />
        ) : status === 'failed' ? (
          <LoadFailure title={t('workoutsLoadFailure')} />
        ) : (
          <ContentUnavailableView title={t('workoutNotFound')} systemImage={Symbol.workout} />
        )}
        <Toolbar.Content>
          {plan?.authorId === uid ? (
            <ToolbarItem placement="topBarTrailing">
              <Options plan={found!.plan} isDay={found?.mesocycle !== undefined} own={valueOf(own) ?? []} onEdit={() => setIsEditing(true)} />
            </ToolbarItem>
          ) : null}
        </Toolbar.Content>
      </Toolbar>
    </WorkoutEditorSheet>
  );
}

/** A day lives in its mesocycle: it is changed there, and kept apart only as a copy. */
function Options({ plan, isDay, own, onEdit }: { plan: WorkoutTemplate; isDay: boolean; own: readonly WorkoutTemplate[]; onEdit: () => void }) {
  const { uid, store } = useUserData();
  const { pop } = useNavigation();
  const { saveCopy } = useProgramActions();
  const remove = async () => {
    if (!(await confirmed(t('editorDeleteWorkout'), t('editorDeleteMessage', { name: plan.name }), t('editorDelete')))) return;
    try {
      await store.delete(`${paths.workouts(uid)}/${plan.workoutId}`);
      pop();
    } catch (error) {
      reportError('Could not delete a workout', error);
      Alert.alert(t('editorDeleteFailed'), t('editorTryAgain'));
    }
  };
  return (
    <Menu label={t('editorWorkoutOptions')} systemImage={Symbol.more} modifiers={[labelStyle('iconOnly')]}>
      {isDay ? (
        <>
          <Button label={t('programEditMesocycle')} systemImage={Symbol.edit} onPress={notBuilt} />
          <Button label={t('programSaveCopy')} systemImage={Symbol.add} onPress={() => void saveCopy(plan, own)} />
          <Button label={t('shareWithFriends')} systemImage={Symbol.share} onPress={notBuilt} />
        </>
      ) : (
        <>
          <Button label={t('editorEditWorkout')} systemImage={Symbol.edit} onPress={onEdit} />
          <Button label={t('shareWithFriends')} systemImage={Symbol.share} onPress={notBuilt} />
          <Divider />
          <Button label={t('editorDeleteWorkout')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove()} />
        </>
      )}
    </Menu>
  );
}

function Plan({ plan, microcycle, isDeload: isLight }: { plan: WorkoutTemplate; microcycle?: number; isDeload: boolean }) {
  const { uid } = useUserData();
  const own = valueOf(useLive(sources.exercises(uid)));
  const library = useMemo(() => exerciseLibrary(own ?? []), [own]);
  const letters = supersetLetters(plan.exercises);
  const description = plan.description?.trim();
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {description || microcycle ? (
        <Section>
          <VStack alignment="leading" spacing={Spacing.s} modifiers={bareRow}>
            {microcycle ? (
              <HStack spacing={Spacing.s}>
                <Chip text={t('programMicrocycleNumber', { number: microcycle })} ink={Ink.secondary} fill={Tinted.secondary} />
                {isLight ? <Chip text={t('programDeloadWeek')} ink={Ink.secondary} fill={Tinted.secondary} /> : null}
                {isLight ? <MethodInfoButton method="training.deload" /> : null}
              </HStack>
            ) : null}
            {description ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{description}</Text> : null}
          </VStack>
        </Section>
      ) : null}
      <TargetMuscles exercises={plan.exercises} />
      <Section title={t('workoutExercisesHeader', { count: plan.exercises.length })}>
        {plan.exercises.map((exercise) => (
          <PlannedExercise key={exercise.id} exercise={exercise} superset={letters.get(exercise.supersetGroupId ?? '')} library={library} />
        ))}
      </Section>
    </List>
  );
}

/** The sets planned for each muscle. */
export function TargetMuscles({ exercises }: { exercises: readonly WorkoutTemplateExercise[] }) {
  const muscles = plannedMuscles(exercises);
  return (
    <Section header={<MethodInfoHeader title={t('exerciseTargetMusclesHeader')} method="volume.plannedSets" />}>
      {muscles.length === 0 ? (
        <ListRow title={t('workoutNoTargetMuscles')} systemImage={Symbol.muscleGroup} />
      ) : (
        <ScrollView axes="horizontal" showsIndicators={false} modifiers={bareRow}>
          <HStack spacing={Spacing.s}>
            {muscles.map(({ muscle, name, sets, exercises: count }) => (
              <VStack
                key={muscle}
                alignment="leading"
                spacing={Spacing.xxs}
                modifiers={[
                  padding({ all: Spacing.m }),
                  background(Colors.surface, shapes.roundedRectangle({ cornerRadius: Radius.m, roundedCornerStyle: 'continuous' })),
                  accessibilityElement('combine'),
                ]}>
                <Text modifiers={[Type.rowDetailStrong]}>{name}</Text>
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('targetSetsValue', { sets: plannedSetsText(sets) })}</Text>
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('exerciseCount', { count })}</Text>
              </VStack>
            ))}
          </HStack>
        </ScrollView>
      )}
    </Section>
  );
}

function PlannedExercise({ exercise: planned, superset, library }: { exercise: WorkoutTemplateExercise; superset?: string; library: readonly Exercise[] }) {
  const { push } = useNavigation();
  const { exercise, setTargets } = planned;
  const setup = setupText(planned);
  const notes = planned.notes?.trim();
  const alternatives = alternativeNames(planned, library);
  const link = planLink(planned);
  const secondary = [Type.rowDetail, foregroundStyle(Ink.secondary)];
  return (
    <>
      <Button onPress={() => push({ screen: 'exerciseDetail', exerciseId: exercise.id })} modifiers={[buttonStyle('plain')]}>
        <HStack alignment="top" spacing={Spacing.m} modifiers={[contentShape(shapes.rectangle())]}>
          <ExerciseDisc name={exercise.name} image={exercise.imageUrl} size={60} />
          <VStack alignment="leading" spacing={Spacing.xs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
            <Text modifiers={[Type.rowTitleStrong, foregroundStyle(Ink.primary)]}>{exercise.name}</Text>
            <Text modifiers={secondary}>{targetsText(setTargets)}</Text>
            {areAlike(setTargets) ? null : <SetTargets targets={setTargets} />}
            {superset ? <Chip text={t('supersetLabel', { letter: superset })} systemImage={Symbol.superset} /> : null}
            {setup ? <Text modifiers={secondary}>{setup}</Text> : null}
            {notes ? <Labelled title={t('planNotesLabel')} value={notes} /> : null}
            {alternatives.length > 0 ? <Labelled title={t('alternativesLabel')} value={alternatives.join(', ')} /> : null}
            <MuscleChips muscles={muscleTags({ exercises: [planned] })} />
          </VStack>
        </HStack>
      </Button>
      {link ? (
        <Link destination={link} modifiers={[accessibilityLabel(t('templateWatchLabel', { name: exercise.name }))]}>
          <Label title={t('templateWatch')} systemImage={Symbol.openExternally} />
        </Link>
      ) : null}
    </>
  );
}

/** Whether every set asks for the same reps, which the summary already says. */
const areAlike = (targets: readonly SetTarget[]) => targets.every((target) => repsText(target) === repsText(targets[0]!));

const SetTargets = ({ targets }: { targets: readonly SetTarget[] }) => (
  <Flow spacing={Spacing.s}>
    {targets.map((target) => (
      <HStack
        key={target.id}
        spacing={Spacing.xs}
        modifiers={[accessibilityElement('ignore'), accessibilityLabel(t('templateSetLabel', { number: target.setNumber, target: repsText(target) }))]}>
        <Text
          modifiers={[
            Type.labelStrong, monospacedDigit(), padding({ horizontal: Spacing.xs, vertical: Spacing.xxs }), background(Tinted.secondary, shapes.capsule()),
          ]}>
          {formatNumber(target.setNumber)}
        </Text>
        <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{repsText(target)}</Text>
      </HStack>
    ))}
  </Flow>
);

const Labelled = ({ title, value }: { title: string; value: string }) => (
  <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[accessibilityElement('combine')]}>
    <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{title}</Text>
    <Text modifiers={[Type.rowDetail]}>{value}</Text>
  </VStack>
);
