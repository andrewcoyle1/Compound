import { Button, Section, Text } from '@expo/ui/swift-ui';
import { disabled } from '@expo/ui/swift-ui/modifiers';

import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';

import { type Fillable, useFill } from './fill';

/** Answers a question from Apple Health, for the user to check. */
export function HealthFill({ question, weights, onFill }: { question: Fillable; weights: { min: number; max: number }; onFill: Parameters<typeof useFill>[2] }) {
  const { state, fill, isAvailable } = useFill(question, weights, onFill);
  if (!isAvailable) return null;
  const outcome = state === 'filled' ? t('healthFilledApple') : state === 'notFound' ? t('healthNotFoundApple') : undefined;
  return (
    <Section footer={outcome ? <Text>{outcome}</Text> : undefined}>
      <Button label={t('healthFillApple')} systemImage={Symbol.health} onPress={() => void fill()} modifiers={[disabled(state === 'reading')]} />
    </Section>
  );
}
