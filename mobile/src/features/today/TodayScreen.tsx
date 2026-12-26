import { Button, Circle, Divider, HStack, Host, Image, Label, List, Menu, NavigationStack, Section, Spacer, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement,
  accessibilityHint,
  accessibilityLabel,
  accessibilityValue,
  buttonStyle,
  contentShape,
  controlSize,
  foregroundStyle,
  frame,
  labelStyle,
  lineLimit,
  monospacedDigit,
  navigationTitle,
  opacity,
  padding,
  scrollIndicators,
  shapes,
  tint,
} from '@expo/ui/swift-ui/modifiers';
import { router } from 'expo-router';

import { Chevron, Chip, Glyph, ListRowButton, PictureDisc, Stat, type SymbolName } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Tinted, Type } from '@/design/tokens';
import { useWorkout } from '@/features/workout/WorkoutProvider';
import { figures } from '@/features/workout/text';
import { sampleDay } from '@/sample/day';
import { pullDay } from '@/sample/workout';

import { type ChecklistItem, type ChecklistKind, buildChecklist, socialPulse } from './checklist';

const rows: Record<ChecklistKind, { title: string; symbol: SymbolName }> = {
  training: { title: 'Train', symbol: Symbol.workout },
  nutrition: { title: 'Eat to Target', symbol: Symbol.meal },
  weighIn: { title: 'Weigh In', symbol: Symbol.scaleWeight },
  steps: { title: 'Steps', symbol: Symbol.steps },
};

/** Screens that are not part of the look review yet. */
const notBuilt = () => undefined;

/** The user's own day: a checklist to complete, today's workout, the week's streak and who trained. */
export function TodayScreen() {
  const { start } = useWorkout();
  const openWorkout = () => {
    start();
    router.push('/workout');
  };
  const items = buildChecklist({ ...sampleDay, training: { kind: 'planned', name: pullDay.name } });
  const pulse = socialPulse(sampleDay.friendsTrained);

  return (
    <Host style={{ flex: 1 }}>
      <NavigationStack modifiers={[tint(Colors.accent)]}>
        <Toolbar modifiers={[navigationTitle('Today')]}>
          <List modifiers={[scrollIndicators('hidden')]}>
            <DayChecklist items={items} onPress={(kind) => (kind === 'training' ? openWorkout() : notBuilt())} />
            <TodaysWorkout onStart={openWorkout} />
            <WeeklyStreak />
            {pulse ? (
              <Section>
                <ListRowButton title={pulse} systemImage={Symbol.friends} onPress={notBuilt} />
              </Section>
            ) : null}
          </List>
          <Toolbar.Content>
            <ToolbarItem placement="topBarTrailing">
              <Button label="Ask Coach" systemImage={Symbol.coach} onPress={notBuilt} modifiers={[labelStyle('iconOnly')]} />
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Menu label="Log" systemImage={Symbol.add} modifiers={[labelStyle('iconOnly')]}>
                <Button label="Log Meal" systemImage={Symbol.meal} onPress={notBuilt} />
                <Button label="Log Weight" systemImage={Symbol.scaleWeight} onPress={notBuilt} />
                <Button label="Start Empty Workout" systemImage={Symbol.workout} onPress={notBuilt} />
              </Menu>
            </ToolbarItem>
            <ToolbarItem placement="topBarTrailing">
              <Button label="Profile" systemImage={Symbol.profile} onPress={notBuilt} modifiers={[labelStyle('iconOnly')]} />
            </ToolbarItem>
          </Toolbar.Content>
        </Toolbar>
      </NavigationStack>
    </Host>
  );
}

function DayChecklist({ items, onPress }: { items: ChecklistItem[]; onPress: (kind: ChecklistKind) => void }) {
  const done = items.filter((item) => item.isDone).length;
  return (
    <Section
      header={
        <HStack>
          <Text>Your Day</Text>
          <Spacer />
          {done === items.length ? (
            <Chip text="Day Complete" systemImage={Symbol.success} ink={Colors.success} />
          ) : (
            <Text modifiers={[Type.label, foregroundStyle(Ink.secondary)]}>{`${done} of ${items.length} done`}</Text>
          )}
        </HStack>
      }
      footer={<Text>Calories count as on target within 10% either side.</Text>}>
      {items.map((item) => (
        <ListRowButton
          key={item.kind}
          title={rows[item.kind].title}
          subtitle={item.detail}
          systemImage={rows[item.kind].symbol}
          value={item.isDone ? 'Done' : 'Not done'}
          onPress={() => onPress(item.kind)}
          accessory={
            <Image
              systemName={item.isDone ? Symbol.success : Symbol.notDone}
              modifiers={[Type.rowTitle, foregroundStyle(item.isDone ? Colors.success : Ink.tertiary)]}
            />
          }
        />
      ))}
    </Section>
  );
}

function TodaysWorkout({ onStart }: { onStart: () => void }) {
  const { workout } = useWorkout();
  return (
    <Section title="Today's Workout">
      <VStack alignment="leading" spacing={Spacing.m}>
        <Button onPress={onStart} modifiers={[buttonStyle('plain'), accessibilityHint("Opens today's workout")]}>
          <VStack alignment="leading" spacing={Spacing.s} modifiers={[contentShape(shapes.rectangle())]}>
            <HStack spacing={-Spacing.xl}>
              {pullDay.exercises.slice(0, 4).map((exercise) => (
                <PictureDisc key={exercise.id} source={exercise.image} />
              ))}
            </HStack>
            <Divider />
            <HStack spacing={Spacing.m}>
              <Glyph name={Symbol.workout} />
              <VStack alignment="leading" spacing={Spacing.xxs}>
                <Text modifiers={[Type.sectionTitle, lineLimit(1)]}>{pullDay.name}</Text>
                <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>{pullDay.subtitle}</Text>
              </VStack>
              <Spacer />
              <Chevron />
            </HStack>
            <VStack alignment="leading" spacing={Spacing.xxs}>
              {pullDay.exercises.slice(0, 4).map((exercise) => {
                const first = exercise.sets.find((set) => !set.isWarmup);
                return (
                  <Text key={exercise.id} modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), lineLimit(1)]}>
                    {[exercise.name, first && figures(first)].filter(Boolean).join(' · ')}
                  </Text>
                );
              })}
            </VStack>
          </VStack>
        </Button>
        <Button onPress={onStart} modifiers={[buttonStyle('borderedProminent'), controlSize('large')]}>
          <Label
            title={workout ? 'Resume Workout' : 'Start Workout'}
            systemImage={Symbol.start}
            modifiers={[foregroundStyle(Colors.onAccent), frame({ maxWidth: Infinity })]}
          />
        </Button>
      </VStack>
    </Section>
  );
}

const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'] as const;
const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] as const;
const weeks = (count: number) => `${count} ${count === 1 ? 'week' : 'weeks'}`;

function WeeklyStreak() {
  const { streak } = sampleDay;
  const today = (new Date().getDay() + 6) % 7;
  return (
    <Section title="Weekly Streak">
      <VStack alignment="leading" spacing={Spacing.l}>
        <HStack spacing={Spacing.s}>
          <Glyph name={Symbol.streak} style={Colors.metric.workouts} />
          <VStack alignment="leading" spacing={Spacing.xxs} modifiers={[accessibilityElement('combine')]}>
            <Text modifiers={[Type.display, foregroundStyle(Colors.metric.workouts)]}>{weeks(streak.weeks)}</Text>
            <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), monospacedDigit()]}>
              {`${streak.sessionsThisWeek} of ${streak.goal} this week`}
            </Text>
          </VStack>
          <Spacer />
          {streak.sessionsThisWeek >= streak.goal ? (
            <Chip text="Goal Met" systemImage={Symbol.success} ink={Colors.metric.workouts} fill={Tinted.workouts} />
          ) : null}
        </HStack>
        <HStack spacing={0}>
          {weekdays.map((letter, day) => {
            const trained = streak.trainedDays.includes(day);
            return (
              <VStack
                key={day}
                spacing={Spacing.xs}
                modifiers={[
                  frame({ maxWidth: Infinity }),
                  accessibilityElement('ignore'),
                  accessibilityLabel(weekdayNames[day] ?? letter),
                  accessibilityValue(trained ? 'Workout logged' : 'No workout'),
                ]}>
                <Text modifiers={[day === today ? Type.caption2Strong : Type.caption2, foregroundStyle(day === today ? Ink.primary : Ink.secondary)]}>
                  {letter}
                </Text>
                <Circle
                  modifiers={[
                    foregroundStyle(trained ? Colors.metric.workouts : Colors.fill),
                    opacity(trained ? 1 : day > today ? 0.4 : 0.9),
                    frame({ width: 10, height: 10 }),
                  ]}
                />
              </VStack>
            );
          })}
        </HStack>
        <Divider />
        <HStack modifiers={[padding({ bottom: Spacing.xs })]}>
          <Stat value={weeks(streak.best)} label="Best streak" />
          <Spacer />
          <Stat value={`${streak.totalWorkouts}`} label="Total workouts" alignment="trailing" />
        </HStack>
      </VStack>
    </Section>
  );
}
