import { Button, List, Section, Text, Toolbar, ToolbarItem } from '@expo/ui/swift-ui';
import { navigationBarTitleDisplayMode, navigationTitle } from '@expo/ui/swift-ui/modifiers';
import type { ReactNode } from 'react';

import { CallToActionButton } from './components';
import { CheckRow } from './rows';
import { FootButton } from './views';

type QuestionScreenProps = {
  title: string;
  /** What moves on from it. */
  action: { label: string; onPress: () => void; isDisabled?: boolean };
  /** Shown on a sheet's first question; the others have a Back button. */
  onClose?: () => void;
  children: ReactNode;
};

/** One question of a few in a row, with the button to the next at its foot. */
export const QuestionScreen = ({ title, action, onClose, children }: QuestionScreenProps) => (
  <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode('inline')]}>
    <FootButton button={<CallToActionButton {...action} />}>
      <List>{children}</List>
    </FootButton>
    {onClose ? (
      <Toolbar.Content>
        <ToolbarItem placement="cancellationAction">
          <Button role="close" onPress={onClose} />
        </ToolbarItem>
      </Toolbar.Content>
    ) : null}
  </Toolbar>
);

type ChoicesProps<T extends string> = {
  options: readonly { value: T; label: string; about?: string }[];
  selected?: T;
  header?: ReactNode;
  footer?: string;
  onSelect: (value: T) => void;
};

/** A question's answers, each with what it means. */
export const Choices = <T extends string>({ options, selected, header, footer, onSelect }: ChoicesProps<T>) => (
  <Section header={header} footer={footer ? <Text>{footer}</Text> : undefined}>
    {options.map(({ value, label, about }) => (
      <CheckRow key={value} title={label} subtitle={about} subtitleLines={6} isSelected={value === selected} onPress={() => onSelect(value)} />
    ))}
  </Section>
);
