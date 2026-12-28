import { Button, ContextMenu, HStack, Image, ProgressView, ScrollView, Section, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityHint, accessibilityLabel, accessibilityValue, background, buttonStyle, clipShape, contentShape, fixedSize, foregroundStyle, frame,
  padding, progressViewStyle, shapes, strokeBorder, tint,
} from '@expo/ui/swift-ui/modifiers';

import { type StripItem, stripItems } from '@maths';

import { ExercisePicture } from '@/design/components';
import { picked } from '@/design/picked';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Radius, Spacing, Tinted, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { canDoLater, currentExercise } from './model';
import { rulesSession } from './rules';
import type { Work } from './useWorkout';

/** The workout as a row of thumbnails, a superset as one, each underlined with its progress. A tap opens it, and + adds an exercise. */
/** A long press moves one. */
export function ExerciseStrip({ work: { tracker, dispatch }, onAdd }: { work: Work; onAdd: () => void }) {
  const items = stripItems(rulesSession(tracker.session).exercises, currentExercise(tracker)?.id ?? null);
  return (
    <ScrollView axes="horizontal" showsIndicators={false} modifiers={[fixedSize({ horizontal: false, vertical: true })]}>
      <HStack alignment="top" spacing={Spacing.s} modifiers={[padding({ horizontal: Spacing.l, bottom: Spacing.xs })]}>
        {items.map((item, index) => {
          const { id, isCurrent, isComplete } = item;
          const exercise = tracker.session.exercises.find((one) => one.id === id);
          const move = (to: number) => picked(() => dispatch({ type: 'moveBlock', blockId: id, index: to }))();
          const tile = <Item key={id} item={item} onPress={() => dispatch({ type: 'openExercise', exerciseId: id })} />;
          if (items.length < 2) return tile;
          return (
            <ContextMenu key={id}>
              <ContextMenu.Trigger>{tile}</ContextMenu.Trigger>
              <ContextMenu.Items>
                {!isCurrent && !isComplete ? (
                  <Section>
                    <Button label={t('trackerDoNext')} systemImage={Symbol.doNext} onPress={() => dispatch({ type: 'doNext', exerciseId: id })} />
                    {exercise && canDoLater(tracker, exercise) ? (
                      <Button label={t('trackerDoLater')} systemImage={Symbol.doLater} onPress={() => dispatch({ type: 'doLater', exerciseId: id })} />
                    ) : null}
                  </Section>
                ) : null}
                {index > 0 ? <Button label={t('trackerMoveEarlier')} systemImage={Symbol.moveEarlier} onPress={() => move(index - 1)} /> : null}
                {index < items.length - 1 ? <Button label={t('trackerMoveLater')} systemImage={Symbol.moveLater} onPress={() => move(index + 1)} /> : null}
              </ContextMenu.Items>
            </ContextMenu>
          );
        })}
        <Button onPress={onAdd} modifiers={[buttonStyle('plain'), accessibilityLabel(t('trackerAddExercise'))]}>
          <Image
            systemName={Symbol.add}
            modifiers={[
              Type.rowDetailStrong,
              frame({ width: ControlSize.strip, height: ControlSize.strip }),
              background(Tinted.secondary, shapes.roundedRectangle({ cornerRadius: Radius.s, roundedCornerStyle: 'continuous' })),
              padding({ vertical: Spacing.xs }),
              frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }),
              contentShape(shapes.rectangle()),
            ]}
          />
        </Button>
      </HStack>
    </ScrollView>
  );
}

function Item({ item: { names, imageNames, supersetLetter, doneSets, totalSets, isComplete, isCurrent }, onPress }: { item: StripItem; onPress: () => void }) {
  const progress = t('trackerStripProgress', { done: doneSets, total: totalSets });
  const name = names.join(', ');
  const width = ControlSize.strip * names.length;
  return (
    <Button
      onPress={onPress}
      modifiers={[
        buttonStyle('plain'),
        accessibilityLabel(supersetLetter ? `${t('supersetLabel', { letter: supersetLetter })}, ${name}` : name),
        accessibilityValue(isCurrent ? t('trackerStripCurrent', { progress }) : progress),
        accessibilityHint(t('trackerOpensExercise')),
        ...(isCurrent ? [accessibilityAddTraits(['isSelected'])] : []),
      ]}>
      <VStack spacing={Spacing.xs} modifiers={[padding({ vertical: Spacing.xs }), frame({ minWidth: ControlSize.row, minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
        <ZStack alignment="bottomTrailing">
          <HStack
            spacing={0}
            modifiers={[
              background(Colors.surface),
              clipShape('roundedRectangle', Radius.s),
              // Ringed as well as tinted, so the current exercise is not marked by color alone.
              ...(isCurrent ? [strokeBorder({ color: Colors.accent, style: { lineWidth: 2 }, shape: 'roundedRectangle', cornerRadius: Radius.s })] : []),
            ]}>
            {names.map((one, index) => (
              <ExercisePicture key={index} name={one} image={imageNames[index] ?? undefined} side={ControlSize.strip} />
            ))}
          </HStack>
          {supersetLetter ? (
            <Text
              modifiers={[
                Type.caption2Strong, foregroundStyle(Colors.onAccent), padding({ horizontal: Spacing.xs }), background(Colors.accent, shapes.capsule()), padding({ all: Spacing.xxs }),
              ]}>
              {supersetLetter}
            </Text>
          ) : null}
        </ZStack>
        <ProgressView
          value={totalSets > 0 ? doneSets / totalSets : 0}
          modifiers={[progressViewStyle('linear'), tint(isComplete ? Colors.success : isCurrent ? Colors.accent : 'secondary'), frame({ width })]}
        />
      </VStack>
    </Button>
  );
}
