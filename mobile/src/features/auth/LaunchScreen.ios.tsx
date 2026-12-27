import { Host, ProgressView, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityLabel, background, frame, multilineTextAlignment, padding, tint } from '@expo/ui/swift-ui/modifiers';

import { reportError } from '@/data/store';
import { CallToActionButton } from '@/design/components';
import { Colors, SignIn, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';

import { useSession } from './SessionProvider';

/** Shown while the profile loads, or a new account is made; and when it can't be read (`launch_page.dart`). */
export function LaunchScreen() {
  const { session, auth, retry } = useSession();
  return (
    <Host style={{ flex: 1 }}>
      <VStack
        spacing={Spacing.l}
        modifiers={[tint(Colors.accent), padding({ all: Spacing.xl }), frame({ maxWidth: Infinity, maxHeight: Infinity }), background(Colors.surface, { ignoresSafeAreaEdges: 'all' })]}>
        {session.status === 'failed' ? (
          <VStack spacing={Spacing.l} modifiers={[frame({ maxWidth: SignIn.maxWidth })]}>
            <Text modifiers={[Type.rowTitle, multilineTextAlignment('center')]}>{t('launchProfileFailure')}</Text>
            <CallToActionButton label={t('tryAgainButton')} onPress={retry} />
            <CallToActionButton
              label={t('signOutButton')}
              isPrimary={false}
              onPress={() => void auth.signOut().catch((error: unknown) => reportError('Could not sign out', error))}
            />
          </VStack>
        ) : (
          <ProgressView modifiers={[accessibilityLabel(t('launchLoading'))]} />
        )}
      </VStack>
    </Host>
  );
}
