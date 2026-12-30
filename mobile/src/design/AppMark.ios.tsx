import { RNHostView, VStack } from '@expo/ui/swift-ui';
import { accessibilityHidden, clipShape, frame } from '@expo/ui/swift-ui/modifiers';
import { Image } from 'react-native';

import { ControlSize, Radius } from './tokens';

/** The app's icon, as it is on the Home Screen. The app's name is always beside it. */
export const AppMark = () => (
  <VStack modifiers={[frame({ width: ControlSize.portrait, height: ControlSize.portrait }), clipShape('roundedRectangle', Radius.xl), accessibilityHidden(true)]}>
    <RNHostView>
      <Image source={require('@assets/mark.png')} style={{ width: '100%', height: '100%' }} />
    </RNHostView>
  </VStack>
);
