import { Button, HStack, Image, ProgressView, Section, Spacer, Text } from '@expo/ui/swift-ui';
import { accessibilityLabel, buttonBorderShape, buttonStyle, contentShape, foregroundStyle, shapes } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { bordered, IconLine, ListRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import type { Estimate } from './foodEstimates';
import { estimateDetail } from './text';

export type EstimateActions = {
  /** Opens its amount, to check or change before it is added. */
  onOpen: (estimate: Estimate) => void;
  onAddAll: (estimates: readonly Estimate[]) => void;
};

/** The foods the AI found, to add at once or one at a time. */
export function EstimateSection({ estimates, onOpen, onAddAll }: EstimateActions & { estimates: readonly Estimate[] }) {
  const [isAdded, setIsAdded] = useState(false);
  return (
    <Section
      header={
        <HStack>
          <Text>{t('aiEstimateHeader')}</Text>
          <Spacer />
          {isAdded ? (
            <IconLine title={t('aiEstimateAdded')} systemImage={Symbol.selected} modifiers={[Type.rowDetail]} />
          ) : (
            <Button
              label={t('aiEstimateAddAll', { count: estimates.length })}
              onPress={() => {
                setIsAdded(true);
                onAddAll(estimates);
              }}
              modifiers={[Type.rowDetailStrong]}
            />
          )}
        </HStack>
      }
      footer={<Text>{t('aiEstimateFooter')}</Text>}>
      {estimates.map((estimate, index) => (
        <HStack key={index} spacing={Spacing.s}>
          <Button onPress={() => onOpen(estimate)} modifiers={[buttonStyle('plain')]}>
            <HStack modifiers={[contentShape(shapes.rectangle())]}>
              <ListRow title={estimate.name} subtitle={estimateDetail(estimate)} />
            </HStack>
          </Button>
          <Button onPress={() => onOpen(estimate)} modifiers={[...bordered, buttonBorderShape('circle'), accessibilityLabel(t('aiEstimateAdd', { name: estimate.name }))]}>
            <Image systemName={Symbol.add} modifiers={[Type.rowTitle, foregroundStyle(Ink.primary)]} />
          </Button>
        </HStack>
      ))}
    </Section>
  );
}

/** What went wrong, in a list. */
export const Problem = ({ text }: { text: string }) => <IconLine title={text} systemImage={Symbol.error} modifiers={[Type.rowDetail, foregroundStyle(Colors.danger)]} />;

export const Waiting = ({ text }: { text: string }) => (
  <HStack spacing={Spacing.s}>
    <ProgressView />
    <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{text}</Text>
  </HStack>
);
