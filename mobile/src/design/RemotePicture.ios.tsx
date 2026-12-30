import { HStack, RNHostView } from '@expo/ui/swift-ui';
import { accessibilityHidden, clipShape, frame } from '@expo/ui/swift-ui/modifiers';
import { Image } from 'react-native';

import { ControlSize, Radius } from './tokens';

/** A food's or recipe's picture across the top of its page. Its name is in the title above. */
export const HeroPicture = ({ url }: { url: string }) => (
  <HStack modifiers={[frame({ height: ControlSize.hero }), clipShape('roundedRectangle', Radius.xl), accessibilityHidden(true)]}>
    <RNHostView>
      <Image source={{ uri: url }} style={{ width: '100%', height: '100%' }} resizeMode="cover" />
    </RNHostView>
  </HStack>
);
