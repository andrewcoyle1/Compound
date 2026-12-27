import { Button, List, ProgressView, Section, Text, Toolbar, ToolbarItem, VStack } from '@expo/ui/swift-ui';
import { accessibilityLabel, listSectionSpacing, navigationBarTitleDisplayMode, navigationTitle, padding, scrollDismissesKeyboard } from '@expo/ui/swift-ui/modifiers';
import { type ReactElement, type ReactNode, createContext, use } from 'react';

import { t } from '@/l10n';

import { CallToActionButton, type SymbolName } from './components';
import { CheckRow } from './rows';
import { Spacing, Type } from './tokens';
import { FootButton } from './views';

/** Where a run of questions sits in onboarding: how many come before it, of how many. None in a sheet. */
export const QuestionsBefore = createContext<{ before: number; total: number } | undefined>(undefined);

/** The bar of how far onboarding has come, and what the question is for. Nothing, in a sheet with neither. */
export function QuestionIntro({ index = 0, subtitle }: { index?: number; subtitle?: string }) {
  const place = use(QuestionsBefore);
  if (!place && !subtitle) return null;
  return (
    <Section
      header={
        <VStack alignment="leading" spacing={Spacing.m}>
          {place ? <ProgressView value={(place.before + index + 1) / place.total} modifiers={[accessibilityLabel(t('onboardingProgress'))]} /> : null}
          {subtitle ? <Text modifiers={[Type.rowDetail]}>{subtitle}</Text> : null}
        </VStack>
      }>
      {null}
    </Section>
  );
}

type Action = { label?: string; onPress: () => void; isDisabled?: boolean };

type QuestionScreenProps = {
  title: string;
  subtitle?: string;
  /** Its place among the questions it comes with, from 0. */
  index: number;
  /** What moves on from it: Continue, unless it is called something else. */
  action: Action;
  other?: Action & { label: string };
  /** At the top's leading edge of the first question; the others have a Back button there. */
  leave?: ReactElement;
  children: ReactNode;
};

/** One question of a few in a row, with the button to the next at its foot. */
export function QuestionScreen({ title, subtitle, index, action, other, leave, children }: QuestionScreenProps) {
  const isOnboarding = use(QuestionsBefore) !== undefined;
  const next = <CallToActionButton label={action.label ?? t('onboardingContinue')} isDisabled={action.isDisabled} onPress={action.onPress} />;
  return (
    <Toolbar modifiers={[navigationTitle(title), navigationBarTitleDisplayMode(isOnboarding ? 'large' : 'inline')]}>
      <FootButton
        isBar={other !== undefined}
        button={
          other ? (
            <VStack spacing={Spacing.s} modifiers={[padding({ bottom: Spacing.xs })]}>
              {next}
              <CallToActionButton {...other} isPrimary={false} />
            </VStack>
          ) : (
            next
          )
        }>
        <List modifiers={[scrollDismissesKeyboard('interactively'), listSectionSpacing('compact')]}>
          <QuestionIntro index={index} subtitle={subtitle} />
          {children}
        </List>
      </FootButton>
      {leave ? (
        <Toolbar.Content>
          <ToolbarItem placement="cancellationAction">{leave}</ToolbarItem>
        </Toolbar.Content>
      ) : null}
    </Toolbar>
  );
}

/** Closes a sheet's questions from the first of them. */
export const closeButton = (onClose?: () => void) => (onClose ? <Button role="close" onPress={onClose} /> : undefined);

type ChoicesProps<T extends string> = {
  options: readonly { value: T; label: string; about?: string; systemImage?: SymbolName }[];
  selected?: T;
  header?: ReactNode;
  footer?: string;
  onSelect: (value: T) => void;
};

/** A question's answers, each with what it means. */
export const Choices = <T extends string>({ options, selected, header, footer, onSelect }: ChoicesProps<T>) => (
  <Section header={header} footer={footer ? <Text>{footer}</Text> : undefined}>
    {options.map(({ value, label, about, systemImage }) => (
      <CheckRow key={value} title={label} subtitle={about} systemImage={systemImage} subtitleLines={6} isSelected={value === selected} onPress={() => onSelect(value)} />
    ))}
  </Section>
);
