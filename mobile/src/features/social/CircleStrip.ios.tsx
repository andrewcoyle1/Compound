import { Button, HStack, Image, ScrollView, Text, VStack, ZStack } from '@expo/ui/swift-ui';
import {
  accessibilityElement, accessibilityHint, accessibilityLabel, background, buttonStyle, contentShape, controlSize, foregroundStyle, frame, grayscale, lineLimit, minimumScaleFactor, opacity,
  padding, shapes,
} from '@expo/ui/swift-ui/modifiers';

import { bordered } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, ControlSize, Ink, Spacing, Type } from '@/design/tokens';
import { Ring } from '@/design/views';
import { t } from '@/l10n';

import { Avatar } from './Avatar';
import { type Member, commonName } from './circle';
import { useOpenPerson } from './People';
import { firstName, fullName, profilePicture } from './profile';

type StripProps = {
  members: readonly Member[];
  onNudge: (member: Member) => void;
  /** Under the user's own face while they have no weekly goal. */
  onSetGoal?: () => void;
};

const ringWidth = 3;

/**
 * The faces of the circle: in color with a check for whoever has trained today, each ringed with their week.
 * The nudge is a button, not a long press, as no one would find it there.
 */
export const CircleStrip = ({ members, onNudge, onSetGoal }: StripProps) => (
  <ScrollView axes="horizontal" showsIndicators={false}>
    <HStack alignment="top" spacing={Spacing.l} modifiers={[padding({ horizontal: Spacing.l, top: Spacing.s, bottom: Spacing.m })]}>
      {members.map((member) => (
        <VStack key={member.user.userId} spacing={Spacing.xs} modifiers={[frame({ width: ControlSize.faceCell })]}>
          <Face member={member} />
          {member.canNudge ? (
            <Pill title={t('socialNudge')} spoken={t('socialNudgeLabel', { name: commonName(member.user) ?? t('socialUnknown') })} onPress={() => onNudge(member)} />
          ) : member.isMe && onSetGoal ? (
            <Pill title={t('socialSetGoal')} spoken={t('socialSetGoalLabel')} onPress={onSetGoal} />
          ) : null}
        </VStack>
      ))}
    </HStack>
  </ScrollView>
);

function Face({ member: { user, trainedToday, sessions, goal, toGo } }: { member: Member }) {
  const open = useOpenPerson();
  const name = commonName(user) ?? t('socialUnknown');
  const spoken = { name, sessions, goal };
  const oneLine = [lineLimit(1), minimumScaleFactor(0.8)];
  return (
    <Button
      onPress={() => open(user.userId)}
      modifiers={[
        buttonStyle('plain'), accessibilityElement('ignore'), accessibilityLabel(trainedToday ? t('socialMemberTrained', spoken) : t('socialMemberNotTrained', spoken)),
        accessibilityHint(t('socialOpensProfile')),
      ]}>
      <VStack spacing={Spacing.xs} modifiers={[contentShape(shapes.rectangle())]}>
        <ZStack alignment="bottomTrailing">
          <ZStack>
            <HStack modifiers={[grayscale(trainedToday ? 0 : 1), opacity(trainedToday ? 1 : 0.5)]}>
              <Avatar url={profilePicture(user)} name={fullName(user) ?? user.displayName} size={ControlSize.face} />
            </HStack>
            <Ring
              to={Math.min(1, sessions / goal)}
              color={sessions >= goal ? Colors.success : Colors.accent}
              lineWidth={ringWidth}
              modifiers={[frame({ width: ControlSize.face + 2 * Spacing.s, height: ControlSize.face + 2 * Spacing.s })]}
            />
          </ZStack>
          {trainedToday ? <Image systemName={Symbol.success} modifiers={[Type.rowTitle, foregroundStyle(Colors.success), background(Colors.surface, shapes.circle())]} /> : null}
        </ZStack>
        {toGo === undefined ? (
          // A full name under a face is cut off, so the first name.
          <Text modifiers={[Type.label, foregroundStyle(trainedToday ? Ink.primary : Ink.secondary), ...oneLine]}>{firstName(user) ?? name}</Text>
        ) : (
          <Text modifiers={[Type.labelStrong, foregroundStyle(Colors.warning), ...oneLine]}>{t('socialToGo', { count: toGo })}</Text>
        )}
      </VStack>
    </Button>
  );
}

const Pill = ({ title, spoken, onPress }: { title: string; spoken: string; onPress: () => void }) => (
  <Button onPress={onPress} modifiers={[...bordered, controlSize('mini'), accessibilityLabel(spoken)]}>
    <Text modifiers={[Type.labelStrong, foregroundStyle(Ink.primary), lineLimit(1)]}>{title}</Text>
  </Button>
);
