import { Button, Menu } from '@expo/ui/swift-ui';
import { disabled } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { t } from '@/l10n';
import { type PhotoSource, type PhotoUse, photoToKeep } from '@/photos';

import { Symbol } from './symbols';

type PhotoMenuProps = { label: ReactNode; use: PhotoUse; isDisabled?: boolean; onPick: (uri: string) => void; /** Given while there is a photo to remove. */ onRemove?: () => void };

/** What sets a picture: a new photo, one from the library, or none. */
export function PhotoMenu({ label, use, isDisabled = false, onPick, onRemove }: PhotoMenuProps) {
  const pick = async (from: PhotoSource) => {
    const uri = await photoToKeep(from, use);
    if (uri) onPick(uri);
  };
  return (
    <Menu label={label} modifiers={[disabled(isDisabled)]}>
      <Button label={t('aiScanTakePhoto')} systemImage={Symbol.camera} onPress={() => void pick('camera')} />
      <Button label={t('labelChooseFromLibrary')} systemImage={Symbol.photo} onPress={() => void pick('library')} />
      {onRemove ? <Button label={t('onboardingRemovePhoto')} systemImage={Symbol.delete} role="destructive" onPress={onRemove} /> : null}
    </Menu>
  );
}
