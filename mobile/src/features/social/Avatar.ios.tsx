import { Circle, RNHostView, Text, ZStack } from '@expo/ui/swift-ui';
import { accessibilityHidden, clipShape, font, foregroundStyle, frame } from '@expo/ui/swift-ui/modifiers';
import { Image } from 'react-native';

import { Glyph, initials } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink } from '@/design/tokens';

/** A person's round picture; without one their initials, or a figure when they have no name. Their name is always beside it. */
export const Avatar = ({ url, name = '', size }: { url?: string; name?: string; size: number }) => (
  <ZStack modifiers={[frame({ width: size, height: size }), clipShape('circle'), accessibilityHidden(true)]}>
    {/* The fill is see-through, and faces can overlap. */}
    <Circle modifiers={[foregroundStyle(Colors.surface)]} />
    <Circle modifiers={[foregroundStyle(Colors.secondaryFill)]} />
    {initials(name) ? (
      <Text modifiers={[font({ size: size * 0.38, design: 'rounded', weight: 'semibold' }), foregroundStyle(Ink.secondary)]}>{initials(name)}</Text>
    ) : (
      <Glyph name={Symbol.person} size={size / 2} style={Ink.secondary} />
    )}
    {url ? (
      <RNHostView>
        <Image source={{ uri: url }} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
      </RNHostView>
    ) : null}
  </ZStack>
);
