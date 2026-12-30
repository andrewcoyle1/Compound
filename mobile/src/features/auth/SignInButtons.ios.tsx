import { Button, HStack, RNHostView, Text } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityLabel, background, buttonStyle, clipped, disabled, foregroundStyle, frame, padding, shapes, strokeBorder,
} from '@expo/ui/swift-ui/modifiers';
import * as Apple from 'expo-apple-authentication';
import { useColorScheme } from 'react-native';

import { BundledImage } from '@/design/components';
import { GoogleButton, SignIn, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import type { SignInMethod } from './auth';

/** Apple and Google, whose buttons keep their makers' look. */
export function SignInButtons({ isDisabled, onSignIn }: { isDisabled: boolean; onSignIn: (method: Exclude<SignInMethod, 'anonymous'>) => void }) {
  const isDark = useColorScheme() === 'dark';
  return (
    <>
      <HStack modifiers={[frame({ maxWidth: SignIn.maxWidth, minHeight: SignIn.height, maxHeight: SignIn.height })]}>
        <RNHostView key={isDark ? 'dark' : 'light'}>
          <Apple.AppleAuthenticationButton
            buttonType={Apple.AppleAuthenticationButtonType.CONTINUE}
            buttonStyle={isDark ? Apple.AppleAuthenticationButtonStyle.WHITE : Apple.AppleAuthenticationButtonStyle.BLACK}
            cornerRadius={SignIn.height / 2}
            style={{ flex: 1 }}
            onPress={() => onSignIn('apple')}
          />
        </RNHostView>
      </HStack>
      <Button onPress={() => onSignIn('google')} modifiers={[buttonStyle('plain'), disabled(isDisabled), accessibilityElement('ignore'), accessibilityLabel(t('signInWithGoogleButton')), accessibilityAddTraits(['isButton'])]}>
        <HStack
          spacing={Spacing.xs}
          modifiers={[
            padding({ horizontal: Spacing.l }),
            frame({ maxWidth: SignIn.maxWidth, minHeight: SignIn.height }),
            background(GoogleButton.fill, shapes.capsule()),
            strokeBorder({ color: GoogleButton.border, style: { lineWidth: 1 }, shape: 'capsule' }),
          ]}>
          <BundledImage
            source={isDark ? require('@assets/google/dark.png') : require('@assets/google/light.png')}
            modifiers={[
              frame({ width: GoogleButton.art, height: GoogleButton.art }),
              frame({ width: GoogleButton.mark, height: GoogleButton.mark }),
              clipped(),
              frame({ width: GoogleButton.box, height: GoogleButton.box }),
            ]}
          />
          <Text modifiers={[Type.button, foregroundStyle(GoogleButton.ink)]}>{t('signInWithGoogleButton')}</Text>
        </HStack>
      </Button>
    </>
  );
}
