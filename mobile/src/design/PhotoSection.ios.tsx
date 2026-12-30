import { Section, Text } from '@expo/ui/swift-ui';

import { t } from '@/l10n';
import type { PhotoUse } from '@/photos';

import { PhotoMenu } from './PhotoMenu';
import { HeroPicture } from './RemotePicture';

type PhotoSectionProps = { title?: string; url?: string; use: PhotoUse; add?: string; change?: string; isDisabled?: boolean; onChange: (uri: string) => void; onRemove?: () => void };

/** The picture of what is being edited, and what sets it. */
export const PhotoSection = ({ title, url, use, add = t('onboardingAddPhoto'), change = t('onboardingChangePhoto'), isDisabled, onChange, onRemove }: PhotoSectionProps) => (
  <Section title={title}>
    {url ? <HeroPicture url={url} /> : null}
    <PhotoMenu label={<Text>{url ? change : add}</Text>} use={use} isDisabled={isDisabled} onPick={onChange} onRemove={url ? onRemove : undefined} />
  </Section>
);
