import { ContentUnavailableView, Host } from '@expo/ui/swift-ui';

import { t } from '@/l10n';

import type { SymbolName } from './components';

/** A tab whose screen is still to be ported. */
export function NotBuiltScreen({ title, systemImage }: { title: string; systemImage: SymbolName }) {
  return (
    <Host style={{ flex: 1 }}>
      <ContentUnavailableView title={title} systemImage={systemImage} description={t('sampleNotBuilt')} />
    </Host>
  );
}
