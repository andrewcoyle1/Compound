import { Button, HStack, Image, Text, VStack } from '@expo/ui/swift-ui';
import { accessibilityAddTraits, accessibilityElement, accessibilityHidden, accessibilityHint, buttonStyle, contentShape, fixedSize, foregroundStyle, frame, lineLimit, shapes } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { Symbol } from '@/design/symbols';
import { bordered } from '@/design/components';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';
import type { User } from '@/models/user';
import { useNavigation } from '@/navigation';
import { useUserData } from '@/data/LiveProvider';
import { picked } from '@/design/picked';

import { Avatar } from './Avatar';
import type { FollowState } from './circle';
import { firstName, fullName, profilePicture } from './profile';
import type { useFollowing } from './usePeople';

/** Opens a person's page: the user's own is the one the profile button opens. */
export function useOpenPerson() {
  const { uid } = useUserData();
  const { push } = useNavigation();
  return (userId: string) => push(userId === uid ? { screen: 'profile' } : { screen: 'person', userId });
}

const titles = { follow: 'socialFollow', following: 'socialFollowing', requested: 'socialRequested' } as const;

/** Follow is what the screen wants done, so it alone is filled. */
export const FollowButton = ({ state, onPress }: { state: FollowState; onPress: () => void }) => (
  <Button
    onPress={onPress}
    modifiers={[...(state === 'follow' ? [buttonStyle('borderedProminent')] : bordered), fixedSize({ horizontal: true }), ...(state === 'requested' ? [accessibilityHint(t('socialCancelRequestHint'))] : [])]}>
    <Text modifiers={[Type.rowDetailStrong, foregroundStyle(state === 'follow' ? Colors.onAccent : Colors.accent)]}>{t(titles[state])}</Text>
  </Button>
);

/** A person in a list. The row opens their page, and `accessory` is a button of its own. */
export function PersonRow({ person, detail, accessory }: { person: User; detail?: string; accessory?: ReactNode }) {
  const open = useOpenPerson();
  const { username } = person;
  const under = detail ?? (username ? t('profileUsernameHandle', { username }) : undefined);
  return (
    <HStack spacing={Spacing.m}>
      <Button onPress={() => open(person.userId)} modifiers={[buttonStyle('plain'), accessibilityHint(t('socialOpensProfile'))]}>
        <HStack spacing={Spacing.m} modifiers={[frame({ maxWidth: Infinity, minHeight: ControlSize.row, alignment: 'leading' }), contentShape(shapes.rectangle()), accessibilityElement('combine')]}>
          <Avatar url={profilePicture(person)} name={fullName(person) ?? person.displayName} size={ControlSize.row} />
          <VStack alignment="leading" spacing={Spacing.xxs}>
            <Text modifiers={[Type.rowTitle, lineLimit(1)]}>{fullName(person) ?? firstName(person) ?? person.displayName ?? t('socialUnknown')}</Text>
            {under ? <Text modifiers={[Type.label, foregroundStyle(Ink.secondary), lineLimit(1)]}>{under}</Text> : null}
          </VStack>
        </HStack>
      </Button>
      {accessory}
    </HStack>
  );
}

/** A person in a list of whom to choose from: the whole row ticks them. */
export const PersonCheckRow = ({ person, isSelected, onPress }: { person: User; isSelected: boolean; onPress: () => void }) => (
  <Button onPress={picked(onPress)} modifiers={[buttonStyle('plain'), ...(isSelected ? [accessibilityAddTraits(['isSelected'])] : [])]}>
    <HStack spacing={Spacing.m} modifiers={[frame({ minHeight: ControlSize.row }), contentShape(shapes.rectangle())]}>
      <Avatar url={profilePicture(person)} name={fullName(person) ?? person.displayName} size={ControlSize.thumbnail} />
      <Text modifiers={[Type.rowTitle, frame({ maxWidth: Infinity, alignment: 'leading' })]}>{fullName(person) ?? person.displayName ?? t('socialUnknown')}</Text>
      <Image systemName={isSelected ? Symbol.success : Symbol.notDone} modifiers={[Type.rowTitle, foregroundStyle(isSelected ? Colors.accent : Ink.tertiary), accessibilityHidden(true)]} />
    </HStack>
  </Button>
);

/** A person with the button to follow them, but for the user themselves. */
export function FollowRow({ person, social: { stateOf, pressFollow } }: { person: User; social: Pick<ReturnType<typeof useFollowing>, 'stateOf' | 'pressFollow'> }) {
  const { uid } = useUserData();
  return <PersonRow person={person} accessory={person.userId === uid ? null : <FollowButton state={stateOf(person.userId)} onPress={() => void pressFollow(person)} />} />;
}
