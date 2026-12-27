import { ContentUnavailableView, HStack, List, Section, Spacer, Text, TextField, type TextFieldRef, useNativeState } from '@expo/ui/swift-ui';
import { accessibilityLabel, lineLimit, monospacedDigit, scrollDismissesKeyboard } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useRef, useState } from 'react';

import { CallToActionButton, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { useSession } from '@/features/auth/SessionProvider';
import { formatNumber, t } from '@/l10n';

import { type EstimateActions, EstimateSection, Problem, Waiting } from './EstimateSection';
import { longestDescription } from './foodEstimates';
import { useEstimates } from './useEstimates';

/** A meal in the user's own words, which the AI turns into foods. */
export function DescribeMeal({ opensWith = '', ...actions }: EstimateActions & { /** Already described, and asked about at once. */ opensWith?: string }) {
  const { callables } = useSession();
  const field = useRef<TextFieldRef>(null);
  const [description, setDescription] = useState(opensWith);
  const text = useNativeState(opensWith);
  const { state, ask } = useEstimates();
  const isAsking = state.status === 'asking';

  const analyze = () => ask(() => callables.describeMeal(description.trim()));
  const asksAtOnce = useRef(opensWith !== '');
  useEffect(() => {
    if (asksAtOnce.current) void analyze();
    asksAtOnce.current = false;
  });

  const type = (typed: string) => {
    const letters = [...typed];
    const kept = letters.slice(0, longestDescription).join('');
    if (kept !== typed) void field.current?.setText(kept);
    setDescription(kept);
  };
  return (
    <List modifiers={[scrollDismissesKeyboard('interactively')]}>
      <Section
        header={
          <HStack>
            <Text>{t('describeHeader')}</Text>
            <Spacer />
            <Text modifiers={[monospacedDigit()]}>{`${formatNumber([...description].length)}/${formatNumber(longestDescription)}`}</Text>
          </HStack>
        }
        footer={<Text>{t('describeFooter')}</Text>}>
        <TextField ref={field} text={text} axis="vertical" placeholder={t('describePrompt')} onTextChange={type} modifiers={[lineLimit({ min: 3, max: 8 }), accessibilityLabel(t('describePrompt'))]} />
      </Section>
      <Section modifiers={bareRow}>
        <CallToActionButton
          label={t('describeAnalyze')}
          isDisabled={!description.trim() || isAsking}
          onPress={() => {
            void field.current?.blur();
            void analyze();
          }}
        />
      </Section>
      {state.status === 'asking' ? (
        <Section>
          <Waiting text={t('aiScanAnalyzing')} />
        </Section>
      ) : state.status === 'found' && state.estimates.length > 0 ? (
        <EstimateSection {...actions} estimates={state.estimates} />
      ) : state.status === 'found' ? (
        <Section>
          <ContentUnavailableView title={t('aiScanNoFoodsTitle')} systemImage={Symbol.food} description={t('describeNoFoodsMessage')} />
        </Section>
      ) : state.status === 'idle' ? null : (
        <Section>
          <Problem text={state.status === 'offline' ? `${t('offlineTitle')}. ${t('offlineMessage')}` : t('describeFailed')} />
        </Section>
      )}
    </List>
  );
}
