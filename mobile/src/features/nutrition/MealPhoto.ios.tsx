import { Button, ContentUnavailableView, Image, List, Section, VStack } from '@expo/ui/swift-ui';
import { accessibilityHidden, aspectRatio, background, buttonStyle, clipShape, foregroundStyle, frame, resizable } from '@expo/ui/swift-ui/modifiers';
import { useState } from 'react';
import { Linking } from 'react-native';

import { bareRow, QuietButton } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { ChartSize, Colors, Radius, Spacing } from '@/design/tokens';
import { useSession } from '@/features/auth/SessionProvider';
import { t } from '@/l10n';
import { type PhotoSource, pickPhoto } from '@/photos';
import { tellFailure } from '@/tellFailure';

import { type EstimateActions, EstimateSection, Problem, Waiting } from './EstimateSection';
import { useEstimates } from './useEstimates';

/** A photo of a meal, in which the AI finds the foods. */
export function MealPhoto(actions: EstimateActions) {
  const { callables } = useSession();
  const [photo, setPhoto] = useState<string>();
  const [camera, setCamera] = useState<'ready' | 'denied' | 'unavailable'>('ready');
  const { state, ask, startOver } = useEstimates();

  const pick = async (from: PhotoSource) => {
    const picked = await pickPhoto(from);
    // A cancel leaves the last photo, and what was found in it.
    if (picked.status === 'cancelled') return;
    if (picked.status === 'unreadable') return tellFailure(t('onboardingPhotoLoadFailed'));
    if (picked.status !== 'picked') {
      startOver();
      setPhoto(undefined);
      return setCamera(picked.status);
    }
    setCamera('ready');
    setPhoto(picked.uri);
    await ask(() => callables.analyzeMealPhoto(picked.base64));
  };
  const choose = <QuietButton label={t('labelChooseFromLibrary')} onPress={() => void pick('library')} />;

  if (!photo) {
    const [title, description] =
      camera === 'denied'
        ? [t('aiScanCameraOffTitle'), t('aiScanCameraOffMessage')]
        : camera === 'unavailable'
          ? [t('aiScanCameraUnavailableTitle'), t('aiScanCameraUnavailableMessage')]
          : [t('addMealModeAi'), t('aiScanDisclosure')];
    return (
      <ContentUnavailableView
        modifiers={[background(Colors.canvas)]}
        title={title}
        systemImage={Symbol.camera}
        description={description}
        actions={
          <VStack spacing={Spacing.m}>
            {camera === 'unavailable' ? null : (
              <Button
                label={t(camera === 'denied' ? 'aiScanOpenSettings' : 'aiScanTakePhoto')}
                onPress={() => void (camera === 'denied' ? Linking.openSettings() : pick('camera'))}
                modifiers={[buttonStyle('borderedProminent'), foregroundStyle(Colors.onAccent)]}
              />
            )}
            {choose}
          </VStack>
        }
      />
    );
  }
  return (
    <List>
      <Section modifiers={bareRow}>
        <Image
          uiImage={photo}
          modifiers={[
            resizable(), aspectRatio({ contentMode: 'fill' }), frame({ maxWidth: Infinity }), frame({ height: ChartSize.wide }), clipShape('roundedRectangle', Radius.m), accessibilityHidden(true),
          ]}
        />
      </Section>
      {state.status === 'found' && state.estimates.length > 0 ? (
        <EstimateSection {...actions} estimates={state.estimates} />
      ) : (
        <Section>
          {state.status === 'found' ? (
            <ContentUnavailableView title={t('aiScanNoFoodsTitle')} systemImage={Symbol.food} description={t('aiScanNoFoodsMessage')} />
          ) : state.status === 'offline' || state.status === 'failed' ? (
            <Problem text={t(state.status === 'offline' ? 'aiScanOffline' : 'aiScanFailed')} />
          ) : (
            <Waiting text={t('aiScanAnalyzing')} />
          )}
        </Section>
      )}
      <Section>
        <Button label={t('aiScanRetake')} systemImage={Symbol.camera} onPress={() => void pick('camera')} />
        <Button label={t('labelChooseFromLibrary')} systemImage={Symbol.photo} onPress={() => void pick('library')} />
      </Section>
    </List>
  );
}
