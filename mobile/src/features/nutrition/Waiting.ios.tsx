import { HStack, ProgressView, Text } from '@expo/ui/swift-ui';
import { foregroundStyle } from '@expo/ui/swift-ui/modifiers';

import { IconLine } from '@/design/components';
import { Symbol } from '@/design/symbols';
import { Colors, Ink, Spacing, Type } from '@/design/tokens';

/** What went wrong. */
export const Problem = ({ text }: { text: string }) => <IconLine title={text} systemImage={Symbol.error} modifiers={[Type.rowDetail, foregroundStyle(Colors.danger)]} />;

export const Waiting = ({ text }: { text: string }) => (
  <HStack spacing={Spacing.s}>
    <ProgressView />
    <Text modifiers={[Type.rowDetail, foregroundStyle(Ink.secondary)]}>{text}</Text>
  </HStack>
);
