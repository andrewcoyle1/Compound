import { ContentUnavailableView, HStack, Mask, Rectangle, ScrollView, Slider, Spacer, Text, Toolbar, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityLabel, accessibilityValue, clipShape, foregroundStyle, frame, multilineTextAlignment, navigationBarTitleDisplayMode, navigationTitle, offset,
  onGeometryChange, padding,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';

import { useLive, useUserData, valueOf } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { LoadingView } from '@/design/components';
import { SegmentedChoice } from '@/design/rows';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, PhotoSize, Radius, Spacing, Type } from '@/design/tokens';
import * as format from '@/format';
import { t } from '@/l10n';
import type { ProgressPhoto } from '@/models/user';

import { BodyPhoto } from './BodyPhoto';
import { caption } from './progressPhotos';

type Layout = 'sideBySide' | 'slider';
type Pair = { before: ProgressPhoto; after: ProgressPhoto };

/** Two photos beside each other, or one over the other with a slider that wipes between them. */
export function ComparePhotosScreen({ before: beforeId, after: afterId, opensOn = 'sideBySide' }: { before: string; after: string; opensOn?: Layout }) {
  const { uid } = useUserData();
  const live = useLive(sources.progressPhotos(uid));
  const [layout, setLayout] = useState<Layout>(opensOn);
  const [before, after] = [beforeId, afterId].map((id) => valueOf(live)?.find((photo) => photo.id === id));
  const content = () => {
    if (live.status === 'loading') return <LoadingView />;
    // Deleted meanwhile on another device.
    if (!before || !after) return <ContentUnavailableView title={t('progressPhotosLoadFailed')} systemImage={Symbol.camera} />;
    return (
      <ScrollView>
        <VStack spacing={Spacing.l} modifiers={[padding({ all: Spacing.l }), frame({ maxWidth: PhotoSize.widest }), frame({ maxWidth: Infinity })]}>
          <SegmentedChoice options={{ sideBySide: t('progressPhotoCompareSideBySide'), slider: t('progressPhotoCompareSlider') }} selected={layout} onChange={setLayout} />
          {layout === 'sideBySide' ? <SideBySide before={before} after={after} /> : <Wipe before={before} after={after} />}
        </VStack>
      </ScrollView>
    );
  };
  return <Toolbar modifiers={[navigationTitle(t('progressPhotosCompare')), navigationBarTitleDisplayMode('inline')]}>{content()}</Toolbar>;
}

const useCaption = () => {
  const unit = useUserData().profile.submittedWeightUnitPreference ?? 'kilograms';
  return (photo: ProgressPhoto) => caption(photo, unit);
};

const small = [Type.label, foregroundStyle(Ink.secondary)];

function SideBySide({ before, after }: Pair) {
  const captionOf = useCaption();
  return (
    <HStack alignment="top" spacing={Spacing.s}>
      {[before, after].map((photo) => (
        <VStack key={photo.id} spacing={Spacing.s} modifiers={[accessibilityElement('combine')]}>
          <BodyPhoto photo={photo} />
          <Text modifiers={[...small, multilineTextAlignment('center')]}>{captionOf(photo)}</Text>
        </VStack>
      ))}
    </HStack>
  );
}

function Wipe({ before, after }: Pair) {
  const captionOf = useCaption();
  const [width, setWidth] = useState(0);
  /** How much of the older photo shows, from the leading edge. */
  const [split, setSplit] = useState(0.5);
  const edge = width * split;
  return (
    <VStack spacing={Spacing.m}>
      <ZStack
        alignment="leading"
        modifiers={[
          onGeometryChange((shape) => setWidth(shape.width)), clipShape('roundedRectangle', Radius.m), accessibilityElement('ignore'),
          accessibilityLabel(t('progressPhotoCompareOver', { before: captionOf(before), after: captionOf(after) })),
        ]}>
        <BodyPhoto photo={after} />
        <Mask alignment="leading">
          <BodyPhoto photo={before} />
          <Mask.Content>
            <Rectangle modifiers={[frame({ width: edge })]} />
          </Mask.Content>
        </Mask>
        <Rectangle modifiers={[foregroundStyle(Colors.onPhoto), frame({ width: PhotoSize.divider }), offset({ x: edge - PhotoSize.divider / 2 })]} />
      </ZStack>
      <Slider
        value={split}
        onValueChange={setSplit}
        label={<Text>{t('progressPhotoCompareReveal')}</Text>}
        minimumValueLabel={<Text modifiers={[Type.label]}>{t('progressPhotoCompareBefore')}</Text>}
        maximumValueLabel={<Text modifiers={[Type.label]}>{t('progressPhotoCompareAfter')}</Text>}
        modifiers={[accessibilityValue(format.percent(split))]}
      />
      <HStack alignment="top">
        <Text modifiers={small}>{captionOf(before)}</Text>
        <Spacer />
        <Text modifiers={[...small, multilineTextAlignment('trailing')]}>{captionOf(after)}</Text>
      </HStack>
    </VStack>
  );
}
