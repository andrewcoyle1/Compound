import { Button, ContentUnavailableView, Group, HStack, Image, List, Section, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import {
  accessibilityLabel, buttonStyle, contentShape, foregroundStyle, frame, navigationBarTitleDisplayMode, navigationTitle, presentationDetents, presentationDragIndicator, shapes,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useEffect, useRef } from 'react';

import { useLive, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { CheckRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Type } from '@/design/tokens';
import { t } from '@/l10n';
import type { WorkoutExercise } from '@/models/training';
import { useNavigation } from '@/navigation';
import { SheetScreens } from '@/screens';

import { variationsOf } from './load';
import { variationText } from './text';
import type { Work } from './useWorkout';

type EquipmentSheetProps = {
  work: Work;
  exercise: WorkoutExercise;
  /** Its equipment changed in the gym, so its sets may no longer be weights that can be made. */
  onGymEdited: () => void;
  onClose: () => void;
};

/** The ways an exercise can be loaded, one to pick, and what the gym has for each. */
export const EquipmentSheet = (props: EquipmentSheetProps) => (
  <Group modifiers={[presentationDetents(['medium', 'large']), presentationDragIndicator('visible')]}>
    <SheetScreens>
      <Variations {...props} />
    </SheetScreens>
  </Group>
);

function Variations({ work: { surroundings, dispatch }, exercise, onGymEdited, onClose }: EquipmentSheetProps) {
  const { uid, gym, library } = surroundings;
  const { push } = useNavigation();
  const gyms = valueOf(useLive(sources.gyms(uid))) ?? [];
  const variations = variationsOf(exercise, library);
  const chosenId = variations.find(({ id }) => id === exercise.chosenVariationId)?.id ?? variations[0]?.id;

  const opened = useRef(gym);
  useEffect(() => {
    if (gym !== opened.current) onGymEdited();
  }, [gym, onGymEdited]);

  const choose = (variationId: string) => {
    if (variationId !== chosenId) {
      dispatch({ type: 'chooseVariation', exerciseId: exercise.id, variationId });
      void Haptics.selectionAsync();
    }
    onClose();
  };
  return (
    <Toolbar modifiers={[navigationTitle(exercise.name), navigationBarTitleDisplayMode('inline')]}>
      {variations.length === 0 ? (
        <ContentUnavailableView title={t('equipmentNone')} systemImage={Symbol.equipment} description={t('equipmentNoVariations')} />
      ) : (
        <List>
          <Section>
            {variations.map((variation, index) => {
              const title = t('equipmentVariation', { number: String(index + 1) });
              const equipment = [...variation.resistanceEquipment, ...variation.supportEquipment];
              return (
                <HStack key={variation.id}>
                  <CheckRow title={title} subtitle={variationText(variation, { gyms, gym })} subtitleLines={4} isSelected={variation.id === chosenId} onPress={() => choose(variation.id)} />
                  {gym && equipment.length > 0 ? (
                    <Button
                      onPress={() => push({ screen: 'gym', gymId: gym.id, only: { title, equipment } })}
                      modifiers={[buttonStyle('borderless'), accessibilityLabel(t('equipmentEdit', { name: title }))]}>
                      <Image systemName={Symbol.more} modifiers={[Type.rowTitle, foregroundStyle(Colors.accent), frame({ width: ControlSize.row, height: ControlSize.row }), contentShape(shapes.rectangle())]} />
                    </Button>
                  ) : null}
                </HStack>
              );
            })}
          </Section>
        </List>
      )}
      <Toolbar.Content>
        <ToolbarItem placement="cancellationAction">
          <Button role="close" onPress={onClose} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}
