import { Button, ContentUnavailableView } from '@expo/ui/swift-ui';
import { buttonStyle } from '@expo/ui/swift-ui/modifiers';

import { Symbol } from '@/design/symbols';
import { t } from '@/l10n';

import { useUserData } from './LiveProvider';

/** Fills a screen that couldn't be read, with a button that asks again. */
export function LoadFailure({ title }: { title: string }) {
  const { live } = useUserData();
  return (
    <ContentUnavailableView
      title={title}
      systemImage={Symbol.warning}
      actions={<Button label={t('tryAgainButton')} onPress={live.retry} modifiers={[buttonStyle('bordered')]} />}
    />
  );
}
