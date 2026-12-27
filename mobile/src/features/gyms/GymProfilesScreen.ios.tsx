import { Button, ContentUnavailableView, ContextMenu, List, Section, SwipeActions, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { buttonStyle, foregroundStyle, labelStyle, navigationBarTitleDisplayMode, navigationTitle, scrollIndicators, tint } from '@expo/ui/swift-ui/modifiers';

import { LoadFailure } from '@/data/LoadFailure';
import { useLive, useUserData } from '@/data/LiveProvider';
import { sources } from '@/data/sources';
import { ListRowButton, LoadingView } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors } from '@/design/tokens';
import { t } from '@/l10n';
import type { GymProfile } from '@/models/gym';
import { useNavigation } from '@/navigation';

import { activeEquipment } from './gym';
import { useGymActions } from './useGyms';

/** The gyms the user trains at, the usual one first. */
export function GymProfilesScreen() {
  const { push } = useNavigation();
  const { begin } = useGymActions();
  const add = () => push({ screen: 'gym', gymId: begin(), isNew: true });
  return (
    <Toolbar modifiers={[navigationTitle(t('gymProfilesTitle')), navigationBarTitleDisplayMode('inline')]}>
      <Gyms onAdd={add} />
      <Toolbar.Content>
        <ToolbarItem placement="topBarTrailing">
          <Button label={t('gymAddProfileLabel')} systemImage={Symbol.add} onPress={add} modifiers={[labelStyle('iconOnly')]} />
        </ToolbarItem>
      </Toolbar.Content>
    </Toolbar>
  );
}

function Gyms({ onAdd }: { onAdd: () => void }) {
  const { uid } = useUserData();
  const { favoriteId } = useGymActions();
  const live = useLive(sources.gyms(uid));
  if (live.status === 'loading') return <LoadingView />;
  if (live.status === 'failed') return <LoadFailure title={t('settingsLoadFailure')} />;

  const gyms = live.value;
  if (gyms.length === 0) {
    return (
      <ContentUnavailableView
        title={t('gymNoProfiles')}
        systemImage={Symbol.gym}
        description={t('gymNoProfilesMessage')}
        actions={
          <Button onPress={onAdd} modifiers={[buttonStyle('borderedProminent')]}>
            <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{t('gymAddProfile')}</Text>
          </Button>
        }
      />
    );
  }
  const favorite = gyms.find(({ id }) => id === favoriteId);
  const others = gyms.filter((gym) => gym !== favorite);
  return (
    <List modifiers={[scrollIndicators('hidden')]}>
      {favorite ? (
        <Section title={t('gymFavouriteProfile')}>
          <GymRow gym={favorite} isFavorite />
        </Section>
      ) : null}
      {others.length > 0 ? (
        <Section title={t('gymCount', { count: others.length })}>
          {others.map((gym) => (
            <GymRow key={gym.id} gym={gym} />
          ))}
        </Section>
      ) : null}
    </List>
  );
}

function GymRow({ gym, isFavorite = false }: { gym: GymProfile; isFavorite?: boolean }) {
  const { push } = useNavigation();
  const { favorite, remove } = useGymActions();
  // One set of actions, so the swipe and the context menu offer the same.
  const actions = (
    <>
      <Button label={t('gymDelete')} systemImage={Symbol.delete} role="destructive" onPress={() => void remove(gym)} />
      {isFavorite ? null : <Button label={t('gymFavourite')} systemImage={Symbol.rate} onPress={() => void favorite(gym)} modifiers={[tint(Colors.warning)]} />}
    </>
  );
  return (
    <SwipeActions>
      <ContextMenu>
        <ContextMenu.Trigger>
          <ListRowButton
            title={gym.name || t('onboardingUntitledGym')}
            subtitle={t('editorActiveEquipment', { count: activeEquipment(gym) })}
            systemImage={Symbol.gym}
            onPress={() => push({ screen: 'gym', gymId: gym.id })}
          />
        </ContextMenu.Trigger>
        <ContextMenu.Items>{actions}</ContextMenu.Items>
      </ContextMenu>
      <SwipeActions.Actions edge="trailing" allowsFullSwipe={false}>
        {actions}
      </SwipeActions.Actions>
    </SwipeActions>
  );
}
