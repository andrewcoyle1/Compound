import { ContentUnavailableView, List, Section, Text, VStack } from '@expo/ui/swift-ui';
import { foregroundStyle, frame, multilineTextAlignment, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators } from '@expo/ui/swift-ui/modifiers';
import * as Haptics from 'expo-haptics';

import { useLive, useUserData, useWhileShown, valueOf } from '@/data/LiveProvider';
import { newId } from '@/data/newId';
import { sources } from '@/data/sources';
import { CallToActionButton, ListRow, LoadingView, RowValue, bareRow } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Ink, Spacing, Type } from '@/design/tokens';
import { FootButton } from '@/design/views';
import { MesocycleHeader } from '@/features/programs/MesocycleHeader';
import { fullName } from '@/features/social/profile';
import { useSocialSaveOnce } from '@/features/social/usePeople';
import { t } from '@/l10n';
import type { Share } from '@/models/social';
import { useNavigation } from '@/navigation';

import { accepting, daysIn, declining } from './sharing';

/** A workout or a mesocycle a friend sent, to keep or decline. */
export function SharedItemScreen({ shareId }: { shareId: string }) {
  const live = useWhileShown(sources.share(shareId));
  const share = valueOf(live);
  if (share) return <SharedItem share={share} />;
  if (live.status === 'loading') return <LoadingView />;
  return <ContentUnavailableView title={t('sharedItemNotFound')} systemImage={Symbol.workout} modifiers={[navigationBarTitleDisplayMode('inline')]} />;
}

function SharedItem({ share }: { share: Share }) {
  const { uid } = useUserData();
  const { pop } = useNavigation();
  const save = useSocialSaveOnce();
  const library = valueOf(useLive(sources.exercises(uid)));
  const sender = valueOf(useWhileShown(sources.publicProfile(share.fromUserId)));
  const senderName = sender && fullName(sender);

  const keep = async () => {
    if (!library || !(await save(accepting(share, library, { uid, now: new Date(), newId }), t('sharedItemAddFailed'), 'SharedItemView_Accept'))) return;
    void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
    pop();
  };
  const decline = async () => {
    if (await save([declining(share)], t('sharedItemDeclineFailed'), 'SharedItemView_Dismiss')) pop();
  };
  const foot =
    share.status === 'pending' ? (
      <VStack spacing={Spacing.s}>
        <CallToActionButton label={t('sharedItemAddToLibrary')} isDisabled={!library} onPress={() => void keep()} />
        <CallToActionButton label={t('sharedItemDecline')} isPrimary={false} onPress={() => void decline()} />
      </VStack>
    ) : (
      <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), multilineTextAlignment('center'), frame({ maxWidth: Infinity })]}>
        {t(share.status === 'accepted' ? 'sharedItemAdded' : 'sharedItemDismissed')}
      </Text>
    );
  return (
    <FootButton button={foot}>
      <List modifiers={[navigationTitle(share.payload.name), navigationBarTitleDisplayMode('inline'), scrollIndicators('hidden')]}>
        {senderName ? <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary), ...bareRow]}>{t('sharedItemSharedBy', { name: senderName })}</Text> : null}
        {share.kind === 'mesocycle' ? (
          <Section>
            <MesocycleHeader mesocycle={share.payload} />
          </Section>
        ) : null}
        {daysIn(share)
          .filter(({ exercises }) => exercises.length > 0)
          .map(({ workoutId, name, exercises }) => (
            <Section key={workoutId} title={name}>
              {exercises.map(({ id, exercise, setTargets }) => (
                <ListRow key={id} title={exercise.name} picture={{ name: exercise.name, image: exercise.imageUrl }} accessory={<RowValue>{t('setCount', { count: setTargets.length })}</RowValue>} />
              ))}
            </Section>
          ))}
      </List>
    </FootButton>
  );
}
