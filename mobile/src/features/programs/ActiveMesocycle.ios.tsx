import { Button, ContextMenu, DisclosureGroup, HStack, Image, Menu, Picker, Section, Spacer, SwipeActions, Text } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHidden, accessibilityHint, accessibilityLabel, accessibilityValue, buttonStyle, contentShape, fixedSize, foregroundStyle, lineLimit,
  minimumScaleFactor, monospacedDigit, shapes, tag,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { AskCoachButton } from '@/features/coach/AskCoach';
import { WorkoutPlanRow, dayInsets } from '@/features/library/WorkoutPlanRow';
import { t } from '@/l10n';
import type { Macrocycle, Mesocycle, WorkoutSession } from '@/models/training';
import { useNavigation } from '@/navigation';
import { MethodInfoButton } from '@/science/MethodInfoButton';

import { MesocycleHeader } from './MesocycleHeader';
import { type Microcycle, type MicrocycleDay, microcycle } from './microcycle';
import { runFor, slotId } from './schedule';
import { useProgramActions } from './useProgramActions';

type Props = { mesocycle: Mesocycle; macrocycle?: Macrocycle; sessions: readonly WorkoutSession[]; now: Date; onEdit: () => void };

/** The mesocycle being followed, a microcycle at a time: each day opens, and any microcycle can be looked at. */
export function ActiveMesocycle({ mesocycle, macrocycle, sessions, now, onEdit }: Props) {
  const [viewed, setViewed] = useState<number>();
  const [isExpanded, setIsExpanded] = useState(true);
  const { deleteMesocycle } = useProgramActions();
  if (mesocycle.workoutTemplates.length === 0) {
    return (
      <Section title={t('programActiveMesocycle')}>
        <MesocycleHeader mesocycle={mesocycle} />
      </Section>
    );
  }
  const shown = microcycle(runFor(mesocycle, macrocycle, sessions), sessions, now, viewed);
  const header = (
    <HStack spacing={Spacing.s}>
      <Text modifiers={[lineLimit(1), minimumScaleFactor(0.75)]}>{t('programActiveMesocycle')}</Text>
      {shown.isDeload ? <MethodInfoButton method="training.deload" /> : null}
      <Spacer />
      <MicrocycleMenu
        cycle={shown}
        title={headerText(shown, mesocycle, macrocycle)}
        // The one the user is on is not a pick, so the list moves on with them.
        onChange={(index) => setViewed(index === shown.current ? undefined : index)}
      />
    </HStack>
  );
  return (
    <Section header={header} footer={<Text>{t('programMicrocycleMeaning', { count: shown.count })}</Text>}>
      <DisclosureGroup isExpanded={isExpanded} onIsExpandedChange={setIsExpanded}>
        <DisclosureGroup.Label>
          <ContextMenu>
            <ContextMenu.Trigger>
              <MesocycleHeader mesocycle={mesocycle} isDeload={shown.isDeload} phase={shown.phase} />
            </ContextMenu.Trigger>
            <ContextMenu.Items>
              <Button label={t('programInfo')} systemImage={Symbol.info} onPress={onEdit} />
              <AskCoachButton about={{ kind: 'mesocycle', id: mesocycle.id, title: mesocycle.name }} />
              <Button label={t('programDeleteMesocycle')} systemImage={Symbol.delete} role="destructive" onPress={() => void deleteMesocycle(mesocycle)} />
            </ContextMenu.Items>
          </ContextMenu>
        </DisclosureGroup.Label>
        {shown.days.map((day) => (
          <DayRow key={slotId(day.slot)} day={day} cycle={shown} mesocycle={mesocycle} />
        ))}
      </DisclosureGroup>
    </Section>
  );
}

/** "Meso 1/3 · Micro 2/6" */
function headerText({ shown, count }: Microcycle, mesocycle: Mesocycle, macrocycle?: Macrocycle): string {
  const micro = t('programMicroHeader', { number: shown + 1, count });
  if (!macrocycle || macrocycle.mesocycleIds.length < 2 || macrocycle.mesocycleIds[macrocycle.mesocycleIndex] !== mesocycle.id) return micro;
  return t('programMesoHeader', { number: macrocycle.mesocycleIndex + 1, count: macrocycle.mesocycleIds.length, micro });
}

const MicrocycleMenu = ({ cycle, title, onChange }: { cycle: Microcycle; title: string; onChange: (index: number) => void }) => (
  <Menu
    label={
      <HStack spacing={Spacing.xxs} modifiers={[foregroundStyle(Ink.secondary)]}>
        <Text modifiers={[Type.label, monospacedDigit(), lineLimit(1), fixedSize()]}>{title}</Text>
        <Image systemName={Symbol.choose} modifiers={[Type.label]} />
      </HStack>
    }
    modifiers={[accessibilityLabel(t('programChooseMicrocycle')), accessibilityValue(title)]}>
    <Picker label={t('programMicrocycle')} selection={cycle.shown} onSelectionChange={onChange}>
      {Array.from({ length: cycle.count }, (_, index) => (
        <Text key={index} modifiers={[tag(index)]}>
          {t(index === cycle.current ? 'programMicrocycleCurrent' : 'programMicrocycleNumber', { number: index + 1 })}
        </Text>
      ))}
    </Picker>
  </Menu>
);

function spokenState({ slot }: MicrocycleDay, { timing }: Microcycle): string {
  switch (slot.status) {
    case 'done':
      return t('programDayCompleted');
    case 'skipped':
      return t('programDaySkipped');
    case 'beforeStart':
      return t('programNotTracked');
    case 'open':
      return t(timing === 'future' ? 'programDayUpcoming' : 'programDayNotStarted');
  }
}

function DayRow({ day, cycle, mesocycle }: { day: MicrocycleDay; cycle: Microcycle; mesocycle: Mesocycle }) {
  const { push } = useNavigation();
  const { skip, tickRest } = useProgramActions();
  const { slot, isRest, isToday, canTickRest, canSkip } = day;
  const isDone = slot.status === 'done';
  const row = (
    <HStack
      modifiers={[
        contentShape(shapes.rectangle()),
        accessibilityElement('combine'),
        accessibilityValue(spokenState(day, cycle)),
        ...(canTickRest ? [accessibilityHint(t(isDone ? 'programRestUntickHint' : 'programRestTickHint'))] : []),
      ]}>
      <WorkoutPlanRow plan={slot.dayPlan} isCurrent={isToday} badge={isToday ? t('calendarToday') : slot.status === 'beforeStart' ? t('programNotTracked') : undefined} />
      <Spacer />
      <Image
        systemName={isDone ? Symbol.success : slot.status === 'skipped' ? Symbol.skip : Symbol.notDone}
        modifiers={[Type.doneMark, foregroundStyle(isDone ? Colors.success : Ink.tertiary), accessibilityHidden(true)]}
      />
    </HStack>
  );
  // A rest day that can't be ticked opens nothing, so it is no button.
  if (isRest && !canTickRest) return <HStack modifiers={[dayInsets]}>{row}</HStack>;

  const press = () => {
    if (isRest) return void tickRest(slot, mesocycle.id);
    if (slot.completedSessionId) return push({ screen: 'workoutDetail', sessionId: slot.completedSessionId });
    push({
      screen: 'workoutPlan',
      workoutId: slot.dayPlan.workoutId,
      mesocycleId: mesocycle.id,
      microcycle: cycle.shown + 1,
      isPreview: cycle.timing !== 'current' || slot.status === 'skipped',
    });
  };
  const button = (
    <Button onPress={press} modifiers={[buttonStyle('plain')]}>
      {row}
    </Button>
  );
  if (!canSkip) return <HStack modifiers={[dayInsets]}>{button}</HStack>;
  return (
    <SwipeActions modifiers={[dayInsets]}>
      <ContextMenu>
        <ContextMenu.Trigger>{button}</ContextMenu.Trigger>
        <ContextMenu.Items>
          <Button label={t('programSkip')} systemImage={Symbol.skip} onPress={() => void skip(slot)} />
        </ContextMenu.Items>
      </ContextMenu>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        <Button label={t('programSkip')} systemImage={Symbol.skip} onPress={() => void skip(slot)} />
      </SwipeActions.Actions>
    </SwipeActions>
  );
}
