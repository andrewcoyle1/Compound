import { BottomSheet, Button, Group, HStack, List, NavigationStack, Picker, Section, Stepper, SwipeActions, Text, Toolbar, ToolbarItem, useNativeState } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, disabled, navigationBarTitleDisplayMode, navigationTitle, padding, pickerStyle, presentationDetents, searchable, tag,
} from '@expo/ui/swift-ui/modifiers';
import { type ReactElement, useDeferredValue, useMemo, useState } from 'react';
import { Alert } from 'react-native';

import { LoadFailure } from '@/data/LoadFailure';
import { statusOf, useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { paths, sources } from '@/data/sources';
import { removed } from '@/data/store';
import { ListRow, ListRowButton, LoadingView, RowValue, type SymbolName } from '@/design/components';
import { CheckRow, PickerRow, ToggleRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Spacing } from '@/design/tokens';
import { exerciseLibrary } from '@/features/library/exercises';
import { exerciseTypeName } from '@/features/library/names';
import { duration, percent } from '@/format';
import { type MessageKey, t } from '@/l10n';
import { type WorkoutSettings, exerciseSettings, exerciseType, initialLogFill, progressionAdjustmentMode } from '@/models/training';
import { useNavigation } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';
import { search } from '@/search';

import { DocumentPage } from './SettingsPage';
import { workout } from './documents';
import {
  addsWeightAtCeiling, amrapCeiling, amrapTargets, exerciseTimers, including, intraSetRest, intraSetRests, restFor, restScalingOptions, restScalings,
  supersetRests,
} from './rules';
import { saveFailed, useSettings } from './useSettings';

type Change = (change: Partial<WorkoutSettings>) => void;
type Flag = { [K in keyof WorkoutSettings]-?: NonNullable<WorkoutSettings[K]> extends boolean ? K : never }[keyof WorkoutSettings];
type Row = readonly [field: Flag, title: MessageKey, symbol: SymbolName];

/** Toggles whose detail is the title's key with "Subtitle" after it. `unset` is what a field that was never saved reads as. */
const ToggleRows = ({ rows, settings, change, unset = false }: { rows: readonly Row[]; settings: WorkoutSettings; change: Change; unset?: boolean }) =>
  rows.map(([field, title, symbol]) => (
    <ToggleRow
      key={field}
      title={t(title)}
      subtitle={t(`${title}Subtitle` as MessageKey)}
      systemImage={symbol}
      isOn={settings[field] ?? unset}
      onChange={(isOn) => change({ [field]: isOn })}
    />
  ));

const references = [
  ['anyExercise', 'workoutSettingsAnyExercise', 'workoutSettingsAnyExerciseSubtitle'],
  ['anyWorkout', 'workoutSettingsSameWorkout', 'workoutSettingsSameWorkoutSubtitle'],
  ['workoutsInProgram', 'workoutSettingsInMesocycle', 'workoutSettingsInMesocycleSubtitle'],
] as const;

export function WorkoutPage() {
  const { push } = useNavigation();
  return (
    <DocumentPage title={t('settingsWorkoutSettings')} document={workout}>
      {(settings, change) => {
        const toggles = (rows: readonly Row[], unset?: boolean) => <ToggleRows rows={rows} settings={settings} change={change} unset={unset} />;
        return (
          <>
            <Section title={t('settingsGeneralHeader')}>
              <ListRowButton
                title={t('workoutSettingsRestTimer')}
                subtitle={t('workoutSettingsRestTimerSubtitle')}
                systemImage={Symbol.rest}
                onPress={() => push({ screen: 'settings', page: 'restTimer' })}
              />
              <ListRowButton
                title={t('workoutSettingsSmartProgression')}
                subtitle={t('workoutSettingsSmartProgressionSubtitle')}
                systemImage={Symbol.smartProgression}
                onPress={() => push({ screen: 'settings', page: 'smartProgression' })}
              />
              {toggles([
                ['propagateChanges', 'workoutSettingsPropagateChanges', Symbol.propagate],
                ['rirTracking', 'workoutSettingsRirTracking', Symbol.effort],
                ['supersetAutoScroll', 'workoutSettingsSupersetAutoScroll', Symbol.autoScroll],
              ])}
              {/* 0 stands for none, as a picker's options need a value. */}
              <PickerRow
                title={t('workoutSettingsSupersetRest')}
                systemImage={Symbol.rest}
                options={supersetRests.map((seconds) => ({
                  value: seconds ?? 0,
                  label: seconds === undefined ? t('workoutSettingsOff') : t('workoutSettingsSeconds', { seconds }),
                }))}
                selected={settings.supersetTransitionRestSeconds ?? 0}
                onChange={(seconds) => change({ supersetTransitionRestSeconds: seconds || undefined })}
              />
              {toggles([['exerciseAutoNext', 'workoutSettingsExerciseAutoNext', Symbol.autoNext]])}
            </Section>
            <Section title={t('workoutSettingsPreviousReferenceHeader')} footer={<Text>{t('workoutSettingsPreviousReferenceFooter')}</Text>}>
              {references.map(([reference, title, detail]) => (
                <CheckRow
                  key={reference}
                  title={t(title)}
                  subtitle={t(detail)}
                  isSelected={settings.previousWorkoutReference === reference}
                  onPress={() => change({ previousWorkoutReference: reference })}
                />
              ))}
            </Section>
            <Section title={t('workoutSettingsDisplayHeader')}>
              {toggles([
                ['keepAlive', 'workoutSettingsKeepAlive', Symbol.keepAwake],
                ['showWorkoutTimer', 'workoutSettingsWorkoutTimer', Symbol.duration],
                ['showBodyweightContribution', 'workoutSettingsBodyweight', Symbol.scaleWeight],
              ])}
              {toggles([['showOnLockScreen', 'workoutSettingsLockScreen', Symbol.lockScreen]], true)}
              {toggles([['setPlanning', 'workoutSettingsSetPlan', Symbol.set]])}
            </Section>
            <Section title={t('workoutSettingsWarmUpHeader')}>{toggles([['addSmartWarmUps', 'workoutSettingsSmartWarmUps', Symbol.warmup]])}</Section>
          </>
        );
      }}
    </DocumentPage>
  );
}

const scalingName = {
  warmUpRestScaling: 'restTimerScalingWarmUp',
  betweenExercisesRestScaling: 'restTimerScalingBetweenExercises',
  sideSetRestScaling: 'restTimerScalingSides',
} as const;
const intraSetName = {
  myo: ['restTimerMyo', 'restTimerMyoSubtitle'],
  restPause: ['restTimerRestPause', 'restTimerRestPauseSubtitle'],
  cluster: ['restTimerCluster', 'restTimerClusterSubtitle'],
} as const;

export function RestTimerPage() {
  const { push } = useNavigation();
  return (
    <DocumentPage title={t('workoutSettingsRestTimer')} document={workout}>
      {(settings, change) => {
        const toggles = (rows: readonly Row[]) => <ToggleRows rows={rows} settings={settings} change={change} />;
        return (
          <>
            <Section title={t('restTimerBehaviorHeader')}>
              {toggles([['useRestTimers', 'restTimerUseRestTimers', Symbol.rest]])}
              <ListRowButton
                title={t('restTimerDuration')}
                subtitle={t('restTimerDurationSubtitle')}
                systemImage={Symbol.duration}
                onPress={() => push({ screen: 'settings', page: 'timerDuration' })}
              />
              {toggles([
                ['restAfterLastWarmUp', 'restTimerAfterLastWarmUp', Symbol.lastWarmUp],
                ['restBetweenExercises', 'restTimerBetweenExercises', Symbol.nextExercise],
                ['restBetweenSideSets', 'restTimerBetweenSides', Symbol.sides],
              ])}
            </Section>
            <Section title={t('restTimerNotificationsHeader')}>
              {toggles([
                ['restTimerPlaySound', 'restTimerPlaySound', Symbol.sound],
                ['restTimerVibrate', 'restTimerVibrate', Symbol.haptics],
              ])}
            </Section>
            <Section title={t('restTimerScalingHeader')}>
              {restScalings.map((field) => (
                <PickerRow
                  key={field}
                  title={t(scalingName[field])}
                  options={including(restScalingOptions, settings[field]).map((value) => ({ value, label: percent(value) }))}
                  selected={settings[field]}
                  onChange={(value) => change({ [field]: value })}
                />
              ))}
            </Section>
            {settings.setPlanning ? (
              <>
                <Section title={t('restTimerWithinSetHeader')} footer={<Text>{t('restTimerWithinSetFooter')}</Text>}>
                  <ListRow title={t('restTimerDropSet')} subtitle={t('restTimerDropSetSubtitle')} accessory={<RowValue>{t('restTimerNone')}</RowValue>} />
                  {intraSetRests.map(({ kind, field, options }) => {
                    const selected = intraSetRest(kind, settings);
                    const [title, detail] = intraSetName[kind];
                    return (
                      <PickerRow
                        key={kind}
                        title={`${t(title)}\n${t(detail)}`}
                        options={including(options, selected).map((seconds) => ({ value: seconds, label: t('workoutSettingsSeconds', { seconds }) }))}
                        selected={selected}
                        onChange={(seconds) => change({ [field]: seconds })}
                      />
                    );
                  })}
                </Section>
                <FailureSets settings={settings} change={change} />
              </>
            ) : null}
          </>
        );
      }}
    </DocumentPage>
  );
}

/** When a set taken to failure keeps beating its target. */
function FailureSets({ settings, change }: { settings: WorkoutSettings; change: Change }) {
  const raises = settings.amrapRaisesTarget ?? true;
  const addsWeight = addsWeightAtCeiling(settings);
  const target = amrapCeiling(settings);
  return (
    <Section title={t('restTimerFailureSetsHeader')}>
      <ToggleRow
        title={t('restTimerRaiseTarget')}
        subtitle={t('restTimerRaiseTargetSubtitle')}
        systemImage={Symbol.raise}
        isOn={raises}
        onChange={(amrapRaisesTarget) => change({ amrapRaisesTarget })}
      />
      {/* A target that never rises never reaches the one that adds weight. */}
      <ToggleRow
        title={t('restTimerAddWeight')}
        subtitle={addsWeight ? t('restTimerAddWeightAt', { target }) : t('restTimerAddWeightOff')}
        systemImage={Symbol.add}
        isOn={addsWeight}
        isDisabled={!raises}
        onChange={(amrapAddsWeight) => change({ amrapAddsWeight })}
      />
      {addsWeight ? (
        <Stepper
          label={t('restTimerCeiling', { target })}
          value={target}
          {...amrapTargets}
          onValueChange={(value) => value !== target && change({ amrapAddsWeightAtTarget: value })}
          modifiers={[disabled(!raises), accessibilityLabel(t('restTimerCeilingLabel'))]}
        />
      ) : null}
    </Section>
  );
}

const fillName = {
  smartProgression: 'smartProgressionFillSmart',
  previousValues: 'smartProgressionFillPrevious',
  empty: 'smartProgressionFillEmpty',
} as const;
const modeName = { weightFirst: 'smartProgressionWeightFirst', repsFirst: 'smartProgressionRepsFirst' } as const;

export const SmartProgressionPage = () => (
  <DocumentPage title={t('workoutSettingsSmartProgression')} document={workout}>
    {(settings, change) => (
      <Section header={<MethodInfoHeader title={t('smartProgressionBehaviorHeader')} method="training.smartProgression" />}>
        <PickerRow
          title={t('smartProgressionInitialLogFill')}
          systemImage={Symbol.logFill}
          options={initialLogFill.values.map((value) => ({ value, label: t(fillName[value]) }))}
          selected={settings.smartProgressionInitialLogFill}
          onChange={(smartProgressionInitialLogFill) => change({ smartProgressionInitialLogFill })}
        />
        <ToggleRow
          title={t('smartProgressionApplyInSession')}
          subtitle={t('smartProgressionApplyInSessionSubtitle')}
          systemImage={Symbol.applyInSession}
          isOn={settings.smartProgressionApplyInSession}
          onChange={(smartProgressionApplyInSession) => change({ smartProgressionApplyInSession })}
        />
        <PickerRow
          title={t('smartProgressionAdjustmentMode')}
          systemImage={Symbol.adjustment}
          options={progressionAdjustmentMode.values.map((value) => ({ value, label: t(modeName[value]) }))}
          selected={settings.smartProgressionAdjustmentMode}
          onChange={(smartProgressionAdjustmentMode) => change({ smartProgressionAdjustmentMode })}
        />
      </Section>
    )}
  </DocumentPage>
);

type Editing = { title: string; seconds: number; save: (seconds: number) => void };

export function TimerDurationPage() {
  const { push } = useNavigation();
  const { uid } = useUserData();
  const own = valueOf(useLive(sources.exercises(uid)));
  const perExercise = valueOf(useLive(sources.exerciseSettings(uid)));
  const saveTimer = useSaveExerciseTimer();
  const timers = useMemo(() => exerciseTimers(perExercise ?? [], exerciseLibrary(own ?? [])), [perExercise, own]);
  const [editing, setEditing] = useState<Editing>();
  return (
    <DocumentPage title={t('restTimerDuration')} document={workout}>
      {(settings, change) => {
        const durations = settings.restDurationsByExerciseType;
        const reset = () =>
          Alert.alert(t('timerDurationResetTitle'), t('timerDurationResetMessage'), [
            { text: t('timerDurationCancel'), style: 'cancel' },
            { text: t('timerDurationResetConfirm'), style: 'destructive', onPress: () => change({ restDurationsByExerciseType: {} }) },
          ]);
        return (
          <>
            <Section
              header={<MethodInfoHeader title={t('timerDurationDefaultsHeader')} method="training.rest" />}
              footer={<Text>{t('timerDurationDefaultsFooter')}</Text>}>
              {exerciseType.values.map((type) => {
                const title = exerciseTypeName(type);
                const seconds = restFor(type, settings);
                const save = (next: number) => change({ restDurationsByExerciseType: { ...durations, [type]: next } });
                return <ListRowButton key={type} title={title} detail={duration(seconds)} onPress={() => setEditing({ title, seconds, save })} />;
              })}
            </Section>
            {Object.keys(durations).length > 0 ? (
              <Section>
                <Button label={t('timerDurationReset')} role="destructive" onPress={reset} />
              </Section>
            ) : null}
            <Section title={t('timerDurationExerciseHeader')} footer={<Text>{t('timerDurationExerciseFooter')}</Text>}>
              {timers.map(({ id, name, seconds }) => (
                <SwipeActions key={id}>
                  <ListRowButton title={name} detail={duration(seconds)} onPress={() => setEditing({ title: name, seconds, save: (next) => saveTimer(id, next) })} />
                  <SwipeActions.Actions edge="trailing">
                    <Button label={t('timerDurationRemove')} systemImage={Symbol.delete} role="destructive" onPress={() => saveTimer(id, 0)} />
                  </SwipeActions.Actions>
                </SwipeActions>
              ))}
              <DurationSheet editing={editing} onClose={() => setEditing(undefined)}>
                <ListRowButton
                  title={t('timerDurationAddExercise')}
                  subtitle={t('timerDurationAddExerciseSubtitle')}
                  systemImage={Symbol.add}
                  onPress={() => push({ screen: 'settings', page: 'exerciseTimer' })}
                />
              </DurationSheet>
            </Section>
          </>
        );
      }}
    </DocumentPage>
  );
}

/** Saves an exercise's own rest. None removes it and keeps the exercise's note. */
function useSaveExerciseTimer() {
  const { uid, store } = useUserData();
  const { keys } = exerciseSettings;
  return (id: string, seconds: number) => {
    const fields = { [keys.id]: id, [keys.authorId]: uid, [keys.restDurationOverride]: seconds > 0 ? seconds : removed };
    store.merge(`${paths.exerciseSettings(uid)}/${id}`, fields).catch(saveFailed);
  };
}

/** Drawn at a time. */
const pageSize = 50;

/** Picks an exercise to give a rest of its own. */
export function ExerciseTimerPage() {
  const { uid } = useUserData();
  const { pop } = useNavigation();
  const own = useLive(sources.exercises(uid));
  const perExercise = useLive(sources.exerciseSettings(uid));
  const { settings } = useSettings(workout);
  const saveTimer = useSaveExerciseTimer();
  const [editing, setEditing] = useState<Editing>();
  const typed = useNativeState('');
  const [query, setQuery] = useState('');
  const deferred = useDeferredValue(query.trim());

  const found = useMemo(() => {
    const timed = new Set((valueOf(perExercise) ?? []).filter(({ restDurationOverride }) => restDurationOverride !== undefined).map(({ id }) => id));
    const exercises = exerciseLibrary(valueOf(own) ?? []).filter(({ id }) => !timed.has(id));
    if (deferred) return search(exercises, deferred, ({ name, alternateNames }) => [[name], alternateNames]);
    return exercises.sort((a, b) => a.name.localeCompare(b.name));
  }, [own, perExercise, deferred]);

  const status = statusOf(own, perExercise);
  return (
    <Toolbar modifiers={[navigationTitle(t('timerDurationChooseExercise')), navigationBarTitleDisplayMode('inline')]}>
      {status === 'failed' ? (
        <LoadFailure title={t('exercisesLoadFailure')} />
      ) : status === 'loading' ? (
        <LoadingView />
      ) : (
        <List modifiers={[searchable(typed, { placement: 'navigationBarDrawer', prompt: t('exercisesSearchHint'), onChange: setQuery })]}>
          <Section>
            {found.slice(0, pageSize).map(({ id, name, imageUrl }) => (
              <ListRowButton
                key={id}
                title={name}
                picture={{ name, image: imageUrl }}
                onPress={() =>
                  setEditing({
                    title: name,
                    seconds: settings?.defaultRestDurationSeconds ?? workout.defaults.defaultRestDurationSeconds,
                    save: (seconds) => {
                      saveTimer(id, seconds);
                      pop();
                    },
                  })
                }
              />
            ))}
            <DurationSheet editing={editing} onClose={() => setEditing(undefined)} />
          </Section>
        </List>
      )}
    </Toolbar>
  );
}

/** The wheels that set a rest. Nothing is saved until the user confirms. */
/** Hangs from `children`, because in a list a sheet with nothing to hang from is an empty row. */
function DurationSheet({ editing, onClose, children }: { editing?: Editing; onClose: () => void; children?: ReactElement }) {
  // Kept while the sheet leaves, so it doesn't empty on its way out.
  const [shown, setShown] = useState(editing);
  if (editing && editing !== shown) setShown(editing);
  return (
    <BottomSheet isPresented={editing !== undefined} anchor={children} onIsPresentedChange={(isPresented) => !isPresented && onClose()}>
      <Group modifiers={[presentationDetents([{ height: 320 }])]}>{shown ? <DurationWheels key={shown.title} {...shown} onClose={onClose} /> : null}</Group>
    </BottomSheet>
  );
}

function DurationWheels({ title, seconds: initial, save, onClose }: Editing & { onClose: () => void }) {
  const [minutes, setMinutes] = useState(Math.floor(initial / 60));
  const [seconds, setSeconds] = useState(initial % 60);
  const wheel = (label: string, values: number[], selected: number, name: (value: number) => string, onChange: (value: number) => void) => (
    <Picker label={label} selection={selected} onSelectionChange={onChange} modifiers={[pickerStyle('wheel')]}>
      {values.map((value) => (
        <Text key={value} modifiers={[tag(value)]}>
          {name(value)}
        </Text>
      ))}
    </Picker>
  );
  return (
    <NavigationStack>
      <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
        <HStack modifiers={[padding({ horizontal: Spacing.l })]}>
          {wheel(t('timerDurationMinutes'), including([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], Math.floor(initial / 60)), minutes, (value) => t('timerDurationMinutesValue', { minutes: value }), setMinutes)}
          {wheel(t('timerDurationSeconds'), including([0, 15, 30, 45], initial % 60), seconds, (value) => t('timerDurationSecondsValue', { seconds: value }), setSeconds)}
        </HStack>
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">
            <Button role="close" onPress={onClose} />
          </ToolbarItem>
          <ToolbarItem placement="confirmationAction">
            <Button
              label={t('timerDurationSave')}
              systemImage={Symbol.selected}
              onPress={() => {
                onClose();
                save(minutes * 60 + seconds);
              }}
            />
          </ToolbarItem>
        </Toolbar.Content>
      </Toolbar>
    </NavigationStack>
  );
}
