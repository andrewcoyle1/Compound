import { Button, HStack, Host, ProgressView, RNHostView, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityElement, accessibilityLabel, background, buttonStyle, clipped, controlSize, disabled, foregroundStyle, frame, multilineTextAlignment, padding, shapes,
  strokeBorder, tint,
} from '@expo/ui/swift-ui/modifiers';
import * as Apple from 'expo-apple-authentication';
import { useState } from 'react';
import { Alert, useColorScheme } from 'react-native';

import { reportError } from '@/data/store';
import { BundledImage } from '@/design/components';
import { Colors, ControlSize, GoogleButton, Ink, SignIn, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import type { SignInMethod } from './auth';
import { useSession } from './SessionProvider';

/** Apple, Google or no account (`AuthView.swift`). The two brands' buttons keep their makers' look. */
export function SignInScreen() {
  const { auth } = useSession();
  const isDark = useColorScheme() === 'dark';
  const [isSigningIn, setSigningIn] = useState(false);

  const signIn = async (method: SignInMethod) => {
    if (isSigningIn) return;
    setSigningIn(true);
    try {
      await auth.signIn(method);
    } catch (error) {
      reportError(`Could not sign in with ${method}`, error);
      Alert.alert(t('signInFailure'));
    } finally {
      setSigningIn(false);
    }
  };

  return (
    <Host style={{ flex: 1 }}>
      <VStack
        spacing={Spacing.s}
        modifiers={[
          tint(Colors.accent),
          padding({ horizontal: Spacing.l, vertical: Spacing.l }),
          frame({ maxWidth: Infinity, maxHeight: Infinity }),
          background(Colors.surface, { ignoresSafeAreaEdges: 'all' }),
        ]}>
        <Text modifiers={[Type.wordmark, padding({ all: Spacing.l }), accessibilityLabel('Compound'), accessibilityAddTraits(['isHeader'])]}>COMPOUND</Text>
        <Spacer />
        <Text modifiers={[Type.title, multilineTextAlignment('center'), frame({ maxWidth: SignIn.maxWidth })]}>{t('signInTitle')}</Text>
        <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), multilineTextAlignment('center'), frame({ maxWidth: SignIn.maxWidth }), padding({ bottom: Spacing.l })]}>
          {t('signInSubtitle')}
        </Text>
        <Spacer />
        {isSigningIn ? <ProgressView /> : null}
        <HStack modifiers={[frame({ maxWidth: SignIn.maxWidth, minHeight: SignIn.height, maxHeight: SignIn.height })]}>
          <RNHostView key={isDark ? 'dark' : 'light'}>
            <Apple.AppleAuthenticationButton
              buttonType={Apple.AppleAuthenticationButtonType.CONTINUE}
              buttonStyle={isDark ? Apple.AppleAuthenticationButtonStyle.WHITE : Apple.AppleAuthenticationButtonStyle.BLACK}
              cornerRadius={SignIn.height / 2}
              style={{ flex: 1 }}
              onPress={() => void signIn('apple')}
            />
          </RNHostView>
        </HStack>
        <Button onPress={() => void signIn('google')} modifiers={[buttonStyle('plain'), disabled(isSigningIn), accessibilityElement('ignore'), accessibilityLabel(t('signInWithGoogleButton')), accessibilityAddTraits(['isButton'])]}>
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
        <Button label={t('signInAnonymouslyButton')} onPress={() => void signIn('anonymous')} modifiers={[buttonStyle('borderless'), controlSize('large'), disabled(isSigningIn), frame({ minHeight: ControlSize.row })]} />
      </VStack>
    </Host>
  );
}
