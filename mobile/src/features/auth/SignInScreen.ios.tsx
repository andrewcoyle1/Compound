import { Button, Host, ProgressView, Spacer, Text, VStack } from '@expo/ui/swift-ui';
import {
  accessibilityAddTraits, accessibilityLabel, background, buttonStyle, controlSize, disabled, foregroundStyle, frame, multilineTextAlignment, padding, tint,
} from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';
import { Alert } from 'react-native';

import { reportError } from '@/data/store';
import { Colors, ControlSize, Ink, SignIn, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import type { SignInMethod } from './auth';
import { useSession } from './SessionProvider';
import { SignInButtons } from './SignInButtons';

/** Apple, Google or no account (`AuthView.swift`). The two brands' buttons keep their makers' look. */
export function SignInScreen() {
  const { auth } = useSession();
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
        <SignInButtons isDisabled={isSigningIn} onSignIn={(method) => void signIn(method)} />
        <Button label={t('signInAnonymouslyButton')} onPress={() => void signIn('anonymous')} modifiers={[buttonStyle('borderless'), controlSize('large'), disabled(isSigningIn), frame({ minHeight: ControlSize.row })]} />
      </VStack>
    </Host>
  );
}
