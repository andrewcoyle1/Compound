import { List, Toolbar } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { LoadFailure } from '@/data/LoadFailure';
import { LoadingView } from '@/design/components';
import { t } from '@/l10n';

import type { SettingsDocument } from './documents';
import { useSettings } from './useSettings';

/** A settings screen: a titled list. */
export const SettingsPage = ({ title, children }: { title: string; children: ReactNode }) => (
  <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
    <List>{children}</List>
  </Toolbar>
);

type DocumentPageProps<T extends object> = {
  title: string;
  document: SettingsDocument<T>;
  children: (settings: T, change: (change: Partial<T>) => void) => ReactNode;
};

/** A settings screen that shows and changes one document. */
export function DocumentPage<T extends object>({ title, document, children }: DocumentPageProps<T>) {
  const { hasFailed, settings, change } = useSettings(document);
  if (settings) return <SettingsPage title={title}>{children(settings, change)}</SettingsPage>;
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
      {hasFailed ? <LoadFailure title={t('settingsLoadFailure')} /> : <LoadingView />}
    </Toolbar>
  );
}
