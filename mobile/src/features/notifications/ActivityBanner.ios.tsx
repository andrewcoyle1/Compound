import { Button, HStack, Host, Image, Spacer, Text } from '@expo/ui/swift-ui';
import { accessibilityHidden, accessibilityHint, buttonStyle, glassEffect, lineLimit, padding } from '@expo/ui/swift-ui/modifiers';
import { useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, PanResponder } from 'react-native';
import Animated, { FadeInUp, FadeOutUp } from 'react-native-reanimated';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import type { ReceivedNotification } from '@/data/sources';
import { Symbol } from '@/design/symbols';
import { Radius, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { arrivedSince, groupTitle } from './inbox';
import { links } from './links';
import { useInbox } from './useInbox';

const shownFor = 4000;
/** How far up a finger moves to send it away. */
const swipe = 8;

/** What someone just did, over the tabs for a moment. A tap opens the inbox. */
export function ActivityBanner() {
  const { visible } = useInbox();
  const { top } = useSafeAreaInsets();
  const [openedAt] = useState(() => new Date());
  const seen = useRef(new Set<string>());
  const [shown, setShown] = useState<ReceivedNotification>();

  useEffect(() => {
    const arrived = arrivedSince(visible, openedAt).filter(({ id }) => !seen.current.has(id));
    const [newest] = arrived;
    if (!newest) return;
    for (const { id } of arrived) seen.current.add(id);
    setShown(newest);
    // It appears over whatever the user is doing, so VoiceOver has to be told.
    AccessibilityInfo.announceForAccessibility(titleOf(newest));
  }, [visible, openedAt]);
  useEffect(() => {
    if (!shown) return;
    const timer = setTimeout(() => setShown(undefined), shownFor);
    return () => clearTimeout(timer);
  }, [shown]);

  const [{ panHandlers }] = useState(() =>
    PanResponder.create({ onMoveShouldSetPanResponderCapture: (_, { dy }) => dy < -swipe, onPanResponderGrant: () => setShown(undefined) }),
  );

  if (!shown) return null;
  const open = () => {
    setShown(undefined);
    links.hold({ to: 'notifications' });
  };
  return (
    <Animated.View
      key={shown.id}
      {...panHandlers}
      entering={FadeInUp}
      exiting={FadeOutUp}
      style={{ position: 'absolute', top: top + Spacing.s, left: Spacing.xl, right: Spacing.xl }}>
      <Host matchContents={{ vertical: true }}>
        <Button onPress={open} modifiers={[buttonStyle('plain'), accessibilityHint(t('activityBannerHint'))]}>
          <HStack
            spacing={Spacing.m}
            modifiers={[
              padding({ horizontal: Spacing.l, vertical: Spacing.m }),
              glassEffect({ glass: { variant: 'regular', interactive: true }, shape: 'roundedRectangle', cornerRadius: Radius.xl }),
            ]}>
            <Image systemName={Symbol.notificationsNew} modifiers={[Type.rowDetail, accessibilityHidden(true)]} />
            <Text modifiers={[Type.rowDetailStrong, lineLimit(3)]}>{titleOf(shown)}</Text>
            <Spacer minLength={0} />
          </HStack>
        </Button>
      </Host>
    </Animated.View>
  );
}

const titleOf = (notification: ReceivedNotification) => groupTitle({ newest: notification, members: [notification] });
