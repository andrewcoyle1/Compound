import { ContentUnavailableView, Host, NavigationStack } from '@expo/ui/swift-ui';
import { tint } from '@expo/ui/swift-ui/modifiers';
import { type ErrorBoundaryProps, router } from 'expo-router';
import { useEffect } from 'react';

import { reportError } from '@/data/store';
import { QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { t } from '@/l10n';
import { CloseBar } from '@/navigation';

/** What both say. It is all that is left of the screen, so it may use nothing the app provides. */
function Message({ error, retry }: ErrorBoundaryProps) {
  useEffect(() => reportError('A screen could not be drawn', error), [error]);
  return (
    <ContentUnavailableView
      title={t('screenErrorTitle')}
      systemImage={Symbol.warning}
      description={t('screenErrorMessage')}
      actions={<QuietButton label={t('tryAgainButton')} onPress={() => void retry()} />}
    />
  );
}

/** In place of a route that threw while it was drawn, so the rest of the app carries on. Each exports it as its `ErrorBoundary`. Try Again draws the route afresh, a tab from its first screen. */
export const ScreenError = (props: ErrorBoundaryProps) => (
  <Host style={{ flex: 1 }}>
    <NavigationStack modifiers={[tint(Colors.accent)]}>
      <Message {...props} />
    </NavigationStack>
  </Host>
);

/** The same for a route over the tabs, which can also be closed. */
export const CoverError = (props: ErrorBoundaryProps) => (
  <Host style={{ flex: 1 }}>
    <NavigationStack modifiers={[tint(Colors.accent)]}>
      <CloseBar onClose={() => router.back()}>
        <Message {...props} />
      </CloseBar>
    </NavigationStack>
  </Host>
);
