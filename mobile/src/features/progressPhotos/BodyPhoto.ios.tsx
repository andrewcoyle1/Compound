import { HStack, Overlay, RNHostView, Rectangle, ZStack } from '@expo/ui/swift-ui';
import { aspectRatio, background, clipShape, foregroundStyle, frame, padding, shapes, strokeBorder } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';
import { Image, View } from 'react-native';

import { Glyph } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, PhotoSize, Radius, Spacing } from '@/design/tokens';
import type { ProgressPhoto } from '@/models/user';

type BodyPhotoProps = { photo: ProgressPhoto; isPicked?: boolean; /** Laid over the picture. */ children?: ReactNode };

/** A progress photo, filling its shape. */
export const BodyPhoto = ({ photo, isPicked = false, children }: BodyPhotoProps) => (
  <Overlay modifiers={[clipShape('roundedRectangle', Radius.m), ...(isPicked ? [strokeBorder({ content: Colors.accent, shape: 'roundedRectangle', cornerRadius: Radius.m, style: { lineWidth: PhotoSize.picked } })] : [])]}>
    <Rectangle modifiers={[foregroundStyle(Colors.secondaryFill), aspectRatio({ ratio: PhotoSize.ratio, contentMode: 'fit' })]} />
    <Overlay.Content>
      <ZStack modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity })]}>
        {photo.imageUrl ? (
          <RNHostView>
            {/* Taps are for the button it is in. */}
            <View pointerEvents="none" style={{ width: '100%', height: '100%' }}>
              <Image source={{ uri: photo.imageUrl }} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
            </View>
          </RNHostView>
        ) : null}
        {children}
        {isPicked ? (
          <HStack modifiers={[frame({ maxWidth: Infinity, maxHeight: Infinity, alignment: 'topTrailing' }), padding({ all: Spacing.s })]}>
            <HStack modifiers={[background(Colors.onAccent, shapes.circle())]}>
              <Glyph name={Symbol.success} />
            </HStack>
          </HStack>
        ) : null}
      </ZStack>
    </Overlay.Content>
  </Overlay>
);
