import { Circle, RNHostView, ZStack } from '@expo/ui/swift-ui';
import { accessibilityHidden, clipShape, foregroundStyle, frame } from '@expo/ui/swift-ui/modifiers';
import { Image } from 'react-native';

import { Glyph } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink } from '@/design/tokens';

/** A person's round picture, or a figure while there is none. Their name is always beside it. */
export const Avatar = ({ url, size }: { url?: string; size: number }) => (
  <ZStack modifiers={[frame({ width: size, height: size }), clipShape('circle'), accessibilityHidden(true)]}>
    <Circle modifiers={[foregroundStyle(Colors.canvas)]} />
    <Glyph name={Symbol.person} size={size / 2} style={Ink.secondary} />
    {url ? (
      <RNHostView>
        <Image source={{ uri: url }} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
      </RNHostView>
    ) : null}
  </ZStack>
);
