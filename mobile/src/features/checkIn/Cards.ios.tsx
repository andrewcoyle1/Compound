import { Button, HStack, Section, Text, VStack } from '@expo/ui/swift-ui';
import { buttonStyle, foregroundStyle } from '@expo/ui/swift-ui/modifiers';

import type { TargetProposal } from '@maths';

import { QuietButton } from '@/design/components';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';
import { t } from '@/l10n';
import { useNavigation } from '@/navigation';
import { MethodInfoHeader } from '@/science/MethodInfoButton';

import { proposalText } from './text';
import { useCheckInActions } from './useCheckIn';

type Action = { label: string; onPress: () => void };
type DecisionProps = { title?: string; message: string; action: Action; other?: Action };

/** A question in a card, with its answers under it. */
function Decision({ title, message, action, other }: DecisionProps) {
  return (
    <VStack alignment="leading" spacing={Spacing.s}>
      {title ? <Text modifiers={[Type.sectionTitle]}>{title}</Text> : null}
      <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{message}</Text>
      <HStack spacing={Spacing.m}>
        <Button onPress={action.onPress} modifiers={[buttonStyle('borderedProminent')]}>
          <Text modifiers={[foregroundStyle(Colors.onAccent)]}>{action.label}</Text>
        </Button>
        {other ? <QuietButton label={other.label} onPress={other.onPress} /> : null}
      </HStack>
    </VStack>
  );
}

/** The week's check-in, while it waits. */
export function CheckInCard({ week }: { week: Date }) {
  const { present } = useNavigation();
  const { skip } = useCheckInActions();
  return (
    <Section>
      <Decision
        title={t('checkInReadyTitle')}
        message={t('checkInReadyMessage')}
        action={{ label: t('buttonStart'), onPress: () => present({ sheet: 'checkIn', week: week.getTime() }) }}
        other={{ label: t('checkInSkipWeek'), onPress: () => void skip(week) }}
      />
    </Section>
  );
}

/** An open logging break, which stops the check-ins, and the way out of it. */
export function LoggingBreakCard() {
  const { endBreak } = useCheckInActions();
  return (
    <Section>
      <Decision title={t('checkInOnBreakHeader')} message={t('checkInOnBreakDetail')} action={{ label: t('checkInEndBreak'), onPress: () => void endBreak() }} />
    </Section>
  );
}

type ProposalCardProps = { proposal: TargetProposal; onAccept: () => void; onDismiss: () => void };

export const ProposalCard = ({ proposal, onAccept, onDismiss }: ProposalCardProps) => (
  <Section header={<MethodInfoHeader title={t('checkInNewTargets')} method="target-proposal" />}>
    <Decision message={proposalText(proposal)} action={{ label: t('checkInAccept'), onPress: onAccept }} other={{ label: t('checkInNotNow'), onPress: onDismiss }} />
  </Section>
);
