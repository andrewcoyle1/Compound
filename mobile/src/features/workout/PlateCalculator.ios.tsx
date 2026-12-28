import { Button, Group, HStack, LabeledContent, List, NavigationStack, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, foregroundStyle, monospacedDigit, navigationBarTitleDisplayMode, navigationTitle, presentationDetents, presentationDragIndicator, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';
import { useState } from 'react';

import { CallToActionButton, ChoiceChip, IconLine, RowValue } from '@/design/components';
import { PickerRow } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { Flow, FootButton, SheetLock } from '@/design/views';
import { choosingBar, plateChoices, settingPlate, takingLoading } from '@/features/gyms/loading';
import { useGymEditor } from '@/features/gyms/useGyms';
import { amountIn } from '@/format';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';

import { PlateLoading } from './PlateLoading';
import { type PlateSetup, platePlan } from './plates';
import { notLoadableText } from './text';

type PlateCalculatorProps = { setup: PlateSetup; /** Where the workout is. */ gym: GymProfile; onClose: () => void };

/** A set's weight on the bar, the bar the gym loads, and the plates it has. Done keeps both for the gym; closing it changes nothing. */
export function PlateCalculator({ setup, gym: opened, onClose }: PlateCalculatorProps) {
  const { change } = useGymEditor(opened.id);
  const [gym, setGym] = useState(opened);
  const isChanged = gym !== opened;
  const { unit, carrier } = setup;
  const { step, load, loading, nearest, bars, bar } = platePlan(setup, gym);

  const edit = (next: GymProfile) => {
    setGym(next);
    void Haptics.selectionAsync();
  };
  const done = () => {
    if (isChanged) change((current) => takingLoading(current, gym));
    onClose();
  };
  return (
    <Group modifiers={[presentationDetents(['medium', 'large']), presentationDragIndicator('visible')]}>
      <SheetLock isLocked={isChanged}>
        <NavigationStack modifiers={[tint(Colors.accent)]}>
          <Toolbar modifiers={[navigationTitle(t('plateCalculatorTitle')), navigationBarTitleDisplayMode('inline')]}>
            <FootButton button={<CallToActionButton label={t('keypadDone')} onPress={done} />}>
              <List>
                <Section>
                  {loading ? (
                    <PlateLoading loading={loading} plates={step.plates} unit={unit} />
                  ) : (
                    <IconLine title={notLoadableText(nearest, unit)} systemImage={Symbol.warning} modifiers={[foregroundStyle(Colors.danger)]} />
                  )}
                </Section>
                {bars.length > 1 && bar ? (
                  <Section footer={<Text>{t('plateBarFooter')}</Text>}>
                    <PickerRow
                      title={t('plateBarWeight')}
                      selected={bar.id}
                      options={bars.map((one) => ({ value: one.id, label: amountIn(one.baseWeight, one.unit) }))}
                      onChange={(id) => edit(choosingBar(gym, carrier.id, id))}
                    />
                  </Section>
                ) : step.baseWeight !== null ? (
                  <Section>
                    <LabeledContent label={t(bar ? 'plateBarWeight' : 'plateBase')}>
                      <RowValue>{amountIn(step.baseWeight, unit)}</RowValue>
                    </LabeledContent>
                  </Section>
                ) : null}
                <Section title={t('plateAvailableWeights')}>
                  <Flow spacing={Spacing.s}>
                    {plateChoices(gym, unit).map(({ weight, isOn }) => (
                      <ChoiceChip key={weight} text={amountIn(weight, unit)} isOn={isOn} onPress={() => edit(settingPlate(gym, weight, unit, !isOn))} />
                    ))}
                  </Flow>
                </Section>
              </List>
            </FootButton>
            <Toolbar.Content>
              <ToolbarItem placement="cancellationAction">
                <Button role="close" onPress={onClose} />
              </ToolbarItem>
              {load === undefined ? null : (
                <ToolbarItem placement="principal">
                  <VStack spacing={0} modifiers={[accessibilityElement('combine')]}>
                    <Text modifiers={[Type.rowTitleStrong]}>{t('plateCalculatorTitle')}</Text>
                    <HStack modifiers={[Type.label, monospacedDigit(), foregroundStyle(Ink.secondary)]}>
                      <Text>{amountIn(load, unit)}</Text>
                    </HStack>
                  </VStack>
                </ToolbarItem>
              )}
            </Toolbar.Content>
          </Toolbar>
        </NavigationStack>
      </SheetLock>
    </Group>
  );
}
