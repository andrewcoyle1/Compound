import { Capsule, ContentUnavailableView, HStack, Image, List, Picker, ScrollView, Section, Spacer, Text, Toolbar, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, accessibilityValue, font, foregroundStyle, frame, labelsHidden, listRowBackground, listRowInsets,
  monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, padding, pickerStyle, scrollIndicators, tag,
} from '@expo/ui/swift-ui/modifiers';
import { useMemo, useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { LoadFailure } from '@/data/LoadFailure';
import { sources } from '@/data/sources';
import { SeriesChart } from '@/design/charts';
import { Chip, ExerciseDisc, ListRow, ListRowButton, LoadingView, RowValue, Stat } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, IconSize, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import * as format from '@/format';
import { formatNumber, t } from '@/l10n';
import type { Exercise, Muscle } from '@/models/training';
import { useNavigation } from '@/navigation';
import type { ExerciseTab } from '@/routes';
import { AskCoachItem } from '@/features/coach/AskCoach';
import { useWeightUnits } from '@/features/workout/activeWorkout';
import { MethodInfoButton, MethodInfoHeader } from '@/science/MethodInfoButton';

import { DeleteExercise } from './DeleteMenu';
import { equipmentName } from './equipment';
import { exerciseLibrary, muscleName } from './exercises';
import { exerciseTypeName, lateralityName, metricName } from './names';
import { type Performance, heaviest, oneRepMaxRecords, performances } from './performances';

const tabs = { about: 'exerciseAboutTab', history: 'exerciseHistoryTab', charts: 'exerciseChartsTab', records: 'exerciseRecordsTab' } as const satisfies Record<ExerciseTab, string>;

/** One exercise: what it is, and the user's history, charts and records on it. */
export function ExerciseDetailScreen({ exerciseId, opensOn = 'about' }: { exerciseId: string; opensOn?: ExerciseTab }) {
  const { uid } = useUserData();
  const own = useLive(sources.exercises(uid));
  const exercises = valueOf(own);
  const exercise = useMemo(() => exerciseLibrary(exercises ?? []).find(({ id }) => id === exerciseId), [exercises, exerciseId]);
  return (
    <Toolbar modifiers={[navigationTitle(exercise?.name ?? ''), navigationBarTitleDisplayMode('inline')]}>
      {exercise ? (
        <Detail exercise={exercise} opensOn={opensOn} />
      ) : own.status === 'failed' ? (
        <LoadFailure title={t('exercisesLoadFailure')} />
      ) : own.status === 'loading' ? (
        <LoadingView />
      ) : (
        <ContentUnavailableView title={t('exerciseNotFound')} systemImage={Symbol.exercise} />
      )}
      {exercise ? (
        <Toolbar.Content>
          <DeleteExercise exercise={exercise} />
          <AskCoachItem about={{ kind: 'exercise', id: exercise.id, title: exercise.name }} />
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

function Detail({ exercise, opensOn }: { exercise: Exercise; opensOn: ExerciseTab }) {
  const { uid } = useUserData();
  const [tab, setTab] = useState(opensOn);
  const live = useLive(sources.sessions(uid));
  const sessions = valueOf(live);
  const done = useMemo(() => sessions && performances(sessions, exercise.id), [sessions, exercise.id]);
  const unit = useWeightUnits()(exercise.id);
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      <Section header={done ? <Summary done={done} unit={unit} /> : undefined}>
        <Picker
          selection={tab}
          onSelectionChange={setTab}
          modifiers={[pickerStyle('segmented'), labelsHidden(), listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 }), listRowBackground(Colors.clear)]}>
          {(Object.keys(tabs) as ExerciseTab[]).map((one) => (
            <Text key={one} modifiers={[tag(one)]}>
              {t(tabs[one])}
            </Text>
          ))}
        </Picker>
      </Section>
      {tab === 'about' ? (
        <About exercise={exercise} />
      ) : live.status === 'failed' ? (
        <Section>
          <LoadFailure title={t('exerciseHistoryLoadFailure')} />
        </Section>
      ) : !done ? (
        <Section>
          <LoadingView />
        </Section>
      ) : done.length === 0 ? (
        <Section>
          <ContentUnavailableView title={t('exerciseNotLoggedTitle')} systemImage={Symbol.history} description={t('exerciseNotLoggedMessage')} />
        </Section>
      ) : tab === 'history' ? (
        <History done={done} unit={unit} />
      ) : tab === 'charts' ? (
        <Charts done={done} unit={unit} />
      ) : (
        <Records done={done} unit={unit} />
      )}
    </List>
  );
}

type HistoryProps = { done: readonly Performance[]; unit: format.WeightUnit };

/**
 * The best estimate, or the reps where nothing was lifted, and when it was last done.
 * A section's header with the system's insets: without them the round corner cuts off its first letter.
 */
function Summary({ done, unit }: HistoryProps) {
  const [latest] = done;
  if (!latest) return <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{t('exerciseNoHistory')}</Text>;
  const best = Math.max(...done.map(({ oneRepMaxKg }) => oneRepMaxKg));
  const isNew = done.length > 1 && best > 0 && oneRepMaxRecords(done)[0] === latest;
  return (
    <VStack alignment="leading" spacing={Spacing.xs}>
      <HStack spacing={Spacing.s}>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{best > 0 ? t('exerciseEstimatedOneRepMax') : t('exerciseTotalReps')}</Text>
        {best > 0 ? <MethodInfoButton method="training.e1rm" /> : null}
        <Spacer />
        {isNew ? <Chip text={t('exerciseNewRecord')} systemImage={Symbol.personalRecord} iconInk={Colors.personalRecord} fill={Tinted.personalRecord} /> : null}
      </HStack>
      <Text modifiers={[Type.display, foregroundStyle(Ink.primary), monospacedDigit()]}>{best > 0 ? format.weight(best, unit) : formatNumber(total(done, 'reps'))}</Text>
      <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('exercisePerformed', { count: done.length, date: format.date(latest.date) })}</Text>
    </VStack>
  );
}

const total = (done: readonly Performance[], figure: 'sets' | 'reps' | 'volumeKg') => done.reduce((sum, one) => sum + one[figure], 0);

/** What an exercise is, as the sections of a list. */
export function About({ exercise }: { exercise: Exercise }) {
  const { uid } = useUserData();
  const gyms = valueOf(useLive(sources.gyms(uid))) ?? [];
  const { name, imageUrl, trackableMetrics, type, laterality, isBodyweight, muscleGroups, equipmentVariations, bodyWeightContribution } = exercise;
  const none = t('none');
  const muscles = (Object.keys(muscleGroups) as Muscle[]).map((muscle) => ({ name: muscleName(muscle), isPrimary: muscleGroups[muscle] !== 'secondary' }));
  muscles.sort((a, b) => Number(b.isPrimary) - Number(a.isPrimary) || a.name.localeCompare(b.name));
  return (
    <>
      {imageUrl ? (
        <Section>
          <HStack modifiers={[frame({ maxWidth: Infinity }), listRowBackground(Colors.clear), listRowInsets({ top: 0, leading: 0, bottom: 0, trailing: 0 })]}>
            <ExerciseDisc name={name} image={imageUrl} size={220} />
          </HStack>
        </Section>
      ) : null}
      <Section title={t('exerciseDefinitionHeader')}>
        <ListRow title={t('exerciseTrackableMetricsRow')} accessory={<RowValue>{trackableMetrics.map(metricName).join(' × ') || none}</RowValue>} />
        <ListRow title={t('filterType')} accessory={<RowValue>{type ? exerciseTypeName(type) : none}</RowValue>} />
        <ListRow title={t('filterLaterality')} accessory={<RowValue>{laterality ? lateralityName(laterality) : none}</RowValue>} />
        <ListRow title={t('exerciseBodyweightRow')} accessory={<RowValue>{isBodyweight ? t('yes') : t('no')}</RowValue>} />
      </Section>
      {muscles.length > 0 ? (
        <Section title={t('exerciseTargetMusclesHeader')}>
          <ScrollView axes="horizontal" showsIndicators={false}>
            <HStack spacing={Spacing.s}>
              {muscles.map((muscle) => (
                <HStack
                  key={muscle.name}
                  modifiers={[
                    accessibilityElement('ignore'),
                    accessibilityLabel(t(muscle.isPrimary ? 'muscleChipPrimary' : 'muscleChipSecondary', { muscle: muscle.name })),
                  ]}>
                  <Chip text={muscle.name} {...(muscle.isPrimary ? {} : { ink: Ink.secondary, fill: Tinted.secondary })} />
                </HStack>
              ))}
            </HStack>
          </ScrollView>
        </Section>
      ) : null}
      <Section title={t('exerciseMovementQualityHeader')}>
        <ListRow title={t('filterRangeOfMotion')} accessory={<Rating rating={exercise.rangeOfMotion} label={t('filterRangeOfMotion')} />} />
        <ListRow title={t('filterStability')} accessory={<Rating rating={exercise.stability} label={t('filterStability')} />} />
      </Section>
      {equipmentVariations.length === 0 ? (
        <Section title={t('exerciseEquipmentHeader')}>
          <ListRow title={none} />
        </Section>
      ) : (
        equipmentVariations.map(({ id, resistanceEquipment, supportEquipment }, index) => (
          <Section key={id} title={equipmentVariations.length === 1 ? t('exerciseEquipmentHeader') : t('exerciseVariationHeader', { number: index + 1 })}>
            {resistanceEquipment.length + supportEquipment.length === 0 ? <ListRow title={t('exerciseNoEquipment')} /> : null}
            {resistanceEquipment.map((ref) => (
              <ListRow key={`${ref.kind} ${ref.id}`} title={equipmentName(ref, gyms) ?? t('removedEquipment')} subtitle={t('exerciseResistanceLabel')} />
            ))}
            {supportEquipment.map((ref) => (
              <ListRow key={`support ${ref.kind} ${ref.id}`} title={equipmentName(ref, gyms) ?? t('removedEquipment')} subtitle={t('exerciseSupportLabel')} />
            ))}
          </Section>
        ))
      )}
      <Section title={t('exerciseAboutDetailsHeader')}>
        {bodyWeightContribution > 0 ? (
          <ListRow title={t('exerciseBodyWeightContributionRow')} accessory={<RowValue>{format.percent(bodyWeightContribution / 100)}</RowValue>} />
        ) : null}
        <TextRow title={t('exerciseAlternativeNamesRow')} text={exercise.alternateNames.join(', ') || none} />
        <TextRow title={t('exerciseDescriptionRow')} text={exercise.description || none} />
      </Section>
    </>
  );
}

/** Text of any length under what it is. */
const TextRow = ({ title, text }: { title: string; text: string }) => (
  <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[accessibilityElement('combine')]}>
    <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{title}</Text>
    <Text modifiers={[Type.rowTitle]}>{text}</Text>
  </VStack>
);

/** A rating as five bars. */
export const Rating = ({ rating, label }: { rating: number; label: string }) => (
  <HStack spacing={Spacing.xs} modifiers={[accessibilityElement('ignore'), accessibilityLabel(label), accessibilityValue(t('ratingOutOfFive', { rating }))]}>
    {[1, 2, 3, 4, 5].map((bar) => (
      <Capsule key={bar} modifiers={[frame({ width: Spacing.l, height: Spacing.s }), foregroundStyle(bar <= rating ? Colors.accent : Colors.fill)]} />
    ))}
  </HStack>
);

function History({ done, unit }: HistoryProps) {
  const { push } = useNavigation();
  return (
    <Section title={t('exerciseHistoryTab')}>
      {done.map((one) => {
        const amount = { sets: t('setCount', { count: one.sets }), reps: t('repCount', { count: one.reps }) };
        return (
          <ListRowButton
            key={one.sessionId}
            title={one.workoutName}
            subtitle={one.heaviestKg > 0 ? t('exerciseHistoryDetail', { ...amount, top: format.weight(one.heaviestKg, unit) }) : `${amount.sets} · ${amount.reps}`}
            detail={format.date(one.date)}
            onPress={() => push({ screen: 'workoutDetail', sessionId: one.sessionId })}
          />
        );
      })}
    </Section>
  );
}

function Charts({ done, unit }: HistoryProps) {
  const lifted = done.filter(({ heaviestKg }) => heaviestKg > 0);
  return (
    <>
      {lifted.length > 0 ? (
        <Section title={t('exerciseTopSet')}>
          <SeriesChart
            title={t('exerciseTopSet')}
            unit={format.weightSymbol(unit)}
            series={[
              {
                name: t('exerciseTopSet'),
                color: Colors.metric.exercises,
                readings: lifted.map(({ date, heaviestKg }) => ({ at: date, value: format.inUnit(heaviestKg, unit) })),
              },
            ]}
          />
        </Section>
      ) : null}
      <Section title={t('exerciseRepsPerSession')}>
        <SeriesChart
          title={t('exerciseRepsPerSession')}
          kind="bar"
          decimals={0}
          unit={t('exerciseRepsUnit')}
          series={[{ name: t('metricReps'), color: Colors.metric.exercises, readings: done.map(({ date, reps }) => ({ at: date, value: reps })) }]}
        />
      </Section>
    </>
  );
}

function Records({ done, unit }: HistoryProps) {
  const best = heaviest(done);
  const records = oneRepMaxRecords(done);
  const volume = total(done, 'volumeKg');
  return (
    <>
      <Section header={<MethodInfoHeader title={t('exercisePersonalBest')} method="training.e1rm" />}>
        {best ? (
          <HStack alignment="firstTextBaseline">
            <VStack alignment="leading" spacing={Spacing.xs} modifiers={[frame({ maxWidth: Infinity, alignment: 'leading' })]}>
              <Text modifiers={[Type.metric, monospacedDigit()]}>{`${format.weight(best.heaviestKg, unit)} × ${t('repCount', { count: best.repsAtHeaviest })}`}</Text>
              <HStack spacing={Spacing.xs}>
                <Image systemName={Symbol.personalRecord} modifiers={[font({ size: IconSize.small }), foregroundStyle(Colors.personalRecord)]} />
                <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{t('exerciseAchievedOn', { date: format.date(best.date) })}</Text>
              </HStack>
            </VStack>
            {records[0] ? <Stat value={format.weight(records[0].oneRepMaxKg, unit)} label={t('exerciseOneRepMaxLabel')} alignment="trailing" /> : null}
          </HStack>
        ) : (
          <ListRow title={t('exerciseNoWorkingSets')} />
        )}
      </Section>
      <Section header={<MethodInfoHeader title={t('exerciseRecentRecords')} method="training.e1rm" />}>
        {records.length === 0 ? <ListRow title={t('exerciseNoRecords')} /> : null}
        {records.map((record) => (
          <ListRow
            key={record.sessionId}
            title={format.date(record.date)}
            systemImage={Symbol.personalRecord}
            tint={Colors.personalRecord}
            accessory={<RowValue>{format.weight(record.oneRepMaxKg, unit)}</RowValue>}
          />
        ))}
      </Section>
      <Section header={<MethodInfoHeader title={t('exerciseAllTimeStats')} method="training.tonnage" />}>
        <HStack modifiers={[padding({ vertical: Spacing.xs })]}>
          <Stat value={formatNumber(total(done, 'sets'), 1)} label={t('exerciseTotalSets')} />
          <Spacer />
          <Stat value={formatNumber(total(done, 'reps'))} label={t('exerciseTotalReps')} />
          <Spacer />
          <Stat value={volume > 0 ? format.weight(volume, unit, 0) : format.placeholder} label={t('exerciseTotalVolume')} />
        </HStack>
      </Section>
    </>
  );
}
